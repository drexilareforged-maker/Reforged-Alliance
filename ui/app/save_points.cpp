// Save points of a replay's simulation: see save_points.h.
#include "app/save_points.h"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <map>
#include <set>
#include <unordered_map>
#include <thread>

#include "core/log.h"
#include "core/sim_heap.h"
#include "sim/command_stream.h"

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#endif

// (ui/app/sim_heap_new.cpp, a test's tracking of the memory made outside the block: MOHO64UI_SPTRACK)
bool SimHeapTrackOn();
bool SimHeapTrackLookup(const void* p, uint32_t* frames);
void SimHeapTrackEach(void (*fn)(void* ctx, uintptr_t p, const uint32_t* frames), void* ctx);

namespace moho::ui {

namespace {

constexpr size_t kPage = simheap::kPage;

double NowMs() { return std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now().time_since_epoch()).count(); }

// ---- the page's hash: four independent multiply chains over 512 words ----
inline uint64_t HashPage(const uint8_t* p, size_t n) {
  const uint64_t K = 0x9e3779b97f4a7c15ull;
  uint64_t a = 0x1234567, b = 0x2345678, c = 0x3456789, d = 0x456789a;
  const uint64_t* w = reinterpret_cast<const uint64_t*>(p);
  const size_t words = n / 8;
  size_t i = 0;
  for (; i + 4 <= words; i += 4) {
    a = (a ^ w[i]) * K;
    b = (b ^ w[i + 1]) * K;
    c = (c ^ w[i + 2]) * K;
    d = (d ^ w[i + 3]) * K;
    a ^= a >> 32;
    b ^= b >> 32;
    c ^= c >> 32;
    d ^= d >> 32;
  }
  uint64_t h = a ^ (b * 3) ^ (c * 5) ^ (d * 7);
  h ^= h >> 29;
  h *= K;
  h ^= h >> 32;
  return h ? h : 1;  // (0 is never a hash: an empty slot)
}

// ---- LZ4's block format, for pages of at most 65,535 bytes ----
size_t Lz4Compress(const uint8_t* src, size_t n, uint8_t* dst, size_t cap) {
  uint16_t table[1 << 12];
  std::memset(table, 0, sizeof table);
  const uint8_t* ip = src;
  const uint8_t* anchor = src;
  const uint8_t* const iend = src + n;
  uint8_t* op = dst;
  uint8_t* const oend = dst + cap;
  auto put_len = [&](size_t len) -> bool {
    while (len >= 255) {
      if (op >= oend) return false;
      *op++ = 255;
      len -= 255;
    }
    if (op >= oend) return false;
    *op++ = static_cast<uint8_t>(len);
    return true;
  };
  if (n >= 13) {
    const uint8_t* const mflimit = iend - 12;
    const uint8_t* const matchlimit = iend - 5;
    while (ip < mflimit) {
      uint32_t seq;
      std::memcpy(&seq, ip, 4);
      const uint32_t h = (seq * 2654435761u) >> 20;
      const uint32_t r = table[h];
      table[h] = static_cast<uint16_t>(ip - src + 1);
      if (r) {
        const uint8_t* ref = src + r - 1;
        uint32_t rs;
        std::memcpy(&rs, ref, 4);
        if (rs == seq && ip - ref <= 65535) {
          size_t mlen = 4;
          while (ip + mlen < matchlimit && ip[mlen] == ref[mlen]) ++mlen;
          const size_t lit = static_cast<size_t>(ip - anchor);
          if (op + 1 + lit + 2 + 8 > oend) return 0;
          uint8_t* token = op++;
          *token = static_cast<uint8_t>((lit >= 15 ? 15 : lit) << 4);
          if (lit >= 15 && !put_len(lit - 15)) return 0;
          if (op + lit > oend) return 0;
          std::memcpy(op, anchor, lit);
          op += lit;
          const size_t off = static_cast<size_t>(ip - ref);
          *op++ = static_cast<uint8_t>(off);
          *op++ = static_cast<uint8_t>(off >> 8);
          const size_t ml = mlen - 4;
          *token |= static_cast<uint8_t>(ml >= 15 ? 15 : ml);
          if (ml >= 15 && !put_len(ml - 15)) return 0;
          ip += mlen;
          anchor = ip;
          continue;
        }
      }
      ++ip;
    }
  }
  const size_t lit = static_cast<size_t>(iend - anchor);
  if (op + 1 + lit + lit / 255 + 1 > oend) return 0;
  uint8_t* token = op++;
  *token = static_cast<uint8_t>((lit >= 15 ? 15 : lit) << 4);
  if (lit >= 15 && !put_len(lit - 15)) return 0;
  std::memcpy(op, anchor, lit);
  op += lit;
  return static_cast<size_t>(op - dst);
}

bool Lz4Decompress(const uint8_t* src, size_t n, uint8_t* dst, size_t raw) {
  const uint8_t* ip = src;
  const uint8_t* const iend = src + n;
  uint8_t* op = dst;
  uint8_t* const oend = dst + raw;
  for (;;) {
    if (ip >= iend) return false;
    const unsigned token = *ip++;
    size_t lit = token >> 4;
    if (lit == 15) {
      unsigned b;
      do {
        if (ip >= iend) return false;
        b = *ip++;
        lit += b;
      } while (b == 255);
    }
    if (ip + lit > iend || op + lit > oend) return false;
    std::memcpy(op, ip, lit);
    ip += lit;
    op += lit;
    if (op == oend) return true;
    if (ip + 2 > iend) return false;
    const size_t off = ip[0] | (static_cast<size_t>(ip[1]) << 8);
    ip += 2;
    size_t ml = token & 15;
    if (ml == 15) {
      unsigned b;
      do {
        if (ip >= iend) return false;
        b = *ip++;
        ml += b;
      } while (b == 255);
    }
    ml += 4;
    if (off == 0 || static_cast<size_t>(op - dst) < off || op + ml > oend) return false;
    const uint8_t* m = op - off;
    for (size_t i = 0; i < ml; ++i) op[i] = m[i];
    op += ml;
  }
}

template <class F>
void ParallelFor(size_t n, size_t minPerThread, F&& f) {  // f(begin, end, worker)
  unsigned threads = std::min<unsigned>(std::max(1u, std::thread::hardware_concurrency()), 8u);
  if (n < minPerThread * 2) threads = 1;
  if (threads == 1) {
    f(size_t(0), n, 0u);
    return;
  }
  std::vector<std::thread> pool;
  const size_t per = (n + threads - 1) / threads;
  for (unsigned t = 1; t < threads; ++t) {
    const size_t b = std::min(n, per * t), e = std::min(n, per * (t + 1));
    if (b < e) pool.emplace_back([&f, b, e, t] { f(b, e, t); });
  }
  f(size_t(0), std::min(n, per), 0u);
  for (std::thread& t : pool) t.join();
}

}  // namespace

SavePoints::SavePoints() = default;
SavePoints::~SavePoints() {
  for (Blob& b : blobs_) std::free(b.data);
}

size_t SavePoints::tableBytes() const {
  size_t n = 0;
  for (const auto& p : points_) n += p->ref.capacity() * 4 + p->hash.capacity() * 8;
  return n;
}

void SavePoints::ReleaseBlob(uint32_t i) {
  Blob& b = blobs_[i];
  if (--b.refs == 0) {
    storedBytes_ -= b.stored;
    std::free(b.data);
    b.data = nullptr;
    b.stored = 0;
    const uint32_t base = b.mode == 2 ? b.base : UINT32_MAX;
    b.mode = 0, b.base = UINT32_MAX;
    freeBlobs_.push_back(i);
    if (base != UINT32_MAX) ReleaseBlob(base);
  }
}

int SavePoints::Nearest(uint32_t tick) const {
  int best = -1;
  for (size_t i = 0; i < points_.size(); ++i)
    if (points_[i]->tick <= tick && (best < 0 || points_[i]->tick > points_[static_cast<size_t>(best)]->tick)) best = static_cast<int>(i);
  return best;
}

void SavePoints::Drop(size_t index) {
  if (index >= points_.size()) return;
  for (uint32_t r : points_[index]->ref) ReleaseBlob(r);
  points_.erase(points_.begin() + static_cast<std::ptrdiff_t>(index));
}

void SavePoints::HashAll(std::vector<uint64_t>* out) {
  const size_t pages = (simheap::UsedBytes() + kPage - 1) / kPage;
  const uint8_t* base = simheap::Base();
  out->assign(pages, 0);
  ParallelFor(pages, 4096, [&](size_t b, size_t e, unsigned) {
    for (size_t p = b; p < e; ++p) (*out)[p] = HashPage(base + p * kPage, kPage);
  });
}

std::string SavePoints::DiffReport(const std::vector<uint64_t>& a, const std::vector<uint64_t>& b, int maxLines) {
  std::string r;
  size_t n = std::min(a.size(), b.size()), diff = 0;
  char line[400];
  for (size_t p = 0; p < n; ++p) {
    if (a[p] == b[p]) continue;
    ++diff;
    if (static_cast<int>(diff) > maxLines) continue;
    size_t bs = 0, bz = 0;
    uint64_t first = 0;
    const uint8_t* at = simheap::Base() + p * kPage;
    const bool have = simheap::BlockOf(at, &bs, &bz);
    if (have) first = *reinterpret_cast<const uint64_t*>(simheap::Base() + bs);
    std::snprintf(line, sizeof line, "page %zu (block +%#zx) differs; in a block at +%#zx of %zu bytes, first word %#llx\n", p, p * kPage, have ? bs : 0, bz,
                  static_cast<unsigned long long>(first));
    r += line;
  }
  std::snprintf(line, sizeof line, "pages: %zu / %zu; differ: %zu\n", a.size(), b.size(), diff);
  return r + line;
}

size_t SavePoints::Thin(size_t budget) {
  size_t dropped = 0;
  while (points_.size() > 2 && storedBytes_ + tableBytes() > budget) {
    std::vector<size_t> order(points_.size());
    for (size_t i = 0; i < order.size(); ++i) order[i] = i;
    std::sort(order.begin(), order.end(), [&](size_t a, size_t b) { return points_[a]->tick < points_[b]->tick; });
    size_t best = 0;
    uint32_t bestGap = UINT32_MAX;
    for (size_t k = 1; k + 1 < order.size(); ++k) {
      const uint32_t gap = points_[order[k + 1]]->tick - points_[order[k - 1]]->tick;
      if (gap < bestGap) bestGap = gap, best = order[k];
    }
    if (bestGap == UINT32_MAX) break;
    Drop(best);
    ++dropped;
  }
  return dropped;
}

void SavePoints::Memory(size_t* total, size_t* available) {
  *total = *available = 0;
#if defined(_WIN32)
  MEMORYSTATUSEX m = {};
  m.dwLength = sizeof(m);
  if (GlobalMemoryStatusEx(&m)) *total = static_cast<size_t>(m.ullTotalPhys), *available = static_cast<size_t>(m.ullAvailPhys);
#endif
}

bool SavePoints::Capture(uint32_t tick, const CommandStream* stream, std::string* why) {
  simheap::Scope off(false);  // (nothing of ours goes into the simulation's block)
  if (!simheap::Active()) {
    *why = "no block";
    return false;
  }
  if (simheap::Tainted()) {
    *why = "the block was full once: memory of the simulation lies outside it";
    return false;
  }
  if (!simheap::AtRest()) {
    *why = "the block's allocator is not at rest";
    return false;
  }
  const double t0 = NowMs();
  const size_t used = simheap::UsedBytes();
  const size_t pages = (used + kPage - 1) / kPage;
  const uint8_t* base = simheap::Base();
  // the reference: the latest copy before this tick
  const Point* ref = nullptr;
  for (const auto& p : points_)
    if (p->tick < tick && (!ref || p->tick > ref->tick)) ref = p.get();
  auto pt = std::make_unique<Point>();
  pt->tick = tick;
  pt->usedBytes = used;
  pt->ref.assign(pages, UINT32_MAX);
  pt->hash.assign(pages, 0);
  ParallelFor(pages, 4096, [&](size_t b, size_t e, unsigned) {
    for (size_t p = b; p < e; ++p) pt->hash[p] = HashPage(base + p * kPage, kPage);
  });
  const double t1 = NowMs();
  // what changed: no reference page, or another hash
  std::vector<size_t> changed;
  changed.reserve(pages / 8);
  for (size_t p = 0; p < pages; ++p) {
    if (ref && p < ref->hash.size() && ref->hash[p] == pt->hash[p]) pt->ref[p] = ref->ref[p];
    else changed.push_back(p);
  }
  // compress the changed pages in parallel into per-thread buffers: each as it is (LZ4), or as the change from the same
  // page's stored copy of a few copies before (xor, then LZ4: a page the collector only marked differently is a few bytes)
  struct Packed {
    uint32_t page, stored;
    uint8_t mode;
    uint32_t base;
    size_t off;
  };
  const unsigned maxThreads = 8;
  std::vector<std::vector<uint8_t>> bufs(maxThreads);
  std::vector<std::vector<Packed>> lists(maxThreads);
  std::atomic<size_t> badPacks{0};
  const uint32_t seq = ++seq_;
  static const bool deltas = [] { const char* e = std::getenv("MOHO64UI_SPNODELTA"); return !(e && *e && *e != '0'); }();
  constexpr uint32_t kMaxAge = 3;
  ParallelFor(changed.size(), 512, [&](size_t b, size_t e, unsigned w) {
    std::vector<uint8_t>& buf = bufs[w];
    std::vector<Packed>& list = lists[w];
    list.reserve(e - b);
    uint8_t tmp[kPage], tmp2[kPage], back[kPage], bb[kPage], x[kPage];
    for (size_t k = b; k < e; ++k) {
      const size_t p = changed[k];
      const uint8_t* src = base + p * kPage;
      size_t n = Lz4Compress(src, kPage, tmp, kPage - 64);
      if (n) {  // (every packed page is unpacked again here and compared: a page that does not come back the same is stored whole)
        if (!Lz4Decompress(tmp, n, back, kPage) || std::memcmp(back, src, kPage) != 0) {
          n = 0;
          badPacks.fetch_add(1);
        }
      }
      uint8_t mode = n ? 1 : 0;
      uint32_t baseId = UINT32_MAX;
      size_t best = n ? n : kPage;
      const uint8_t* bestData = n ? tmp : src;
      if (deltas && ref && p < ref->ref.size()) {
        uint32_t cand = ref->ref[p];
        if (blobs_[cand].mode == 2) cand = blobs_[cand].base;
        const Blob& bl = blobs_[cand];
        if (seq - bl.gen <= kMaxAge) {
          bool ok = true;
          if (bl.mode == 1) ok = Lz4Decompress(bl.data, bl.stored, bb, kPage);
          else std::memcpy(bb, bl.data, kPage);
          if (ok) {
            for (size_t i = 0; i < kPage; i += 8) {
              uint64_t a, c;
              std::memcpy(&a, src + i, 8);
              std::memcpy(&c, bb + i, 8);
              a ^= c;
              std::memcpy(x + i, &a, 8);
            }
            const size_t nd = Lz4Compress(x, kPage, tmp2, kPage - 64);
            if (nd && nd < best) {
              size_t m = 0;  // (checked: unpacked, un-xored, and equal to the page)
              if (Lz4Decompress(tmp2, nd, back, kPage)) {
                for (size_t i = 0; i < kPage; ++i) back[i] ^= bb[i];
                m = std::memcmp(back, src, kPage) == 0 ? nd : 0;
              }
              if (m) mode = 2, baseId = cand, best = nd, bestData = tmp2;
              else badPacks.fetch_add(1);
            }
          }
        }
      }
      const size_t off = buf.size();
      buf.insert(buf.end(), bestData, bestData + best);
      list.push_back({static_cast<uint32_t>(p), static_cast<uint32_t>(best), mode, baseId, off});
    }
  });
  size_t newBytes = 0;
  for (unsigned w = 0; w < maxThreads; ++w) {
    for (const Packed& pk : lists[w]) {
      uint32_t id;
      if (!freeBlobs_.empty()) {
        id = freeBlobs_.back();
        freeBlobs_.pop_back();
      } else {
        id = static_cast<uint32_t>(blobs_.size());
        blobs_.emplace_back();
      }
      Blob& bl = blobs_[id];
      bl.data = static_cast<uint8_t*>(std::malloc(pk.stored));
      std::memcpy(bl.data, bufs[w].data() + pk.off, pk.stored);
      bl.stored = pk.stored;
      bl.mode = pk.mode;
      bl.base = pk.base;
      bl.gen = seq;
      bl.refs = 0;
      if (pk.mode == 2) ++blobs_[pk.base].refs;
      storedBytes_ += pk.stored;
      newBytes += pk.stored;
      pt->ref[pk.page] = id;
    }
  }
  for (uint32_t r : pt->ref) ++blobs_[r].refs;
  if (stream) pt->stream = std::make_unique<CommandStream>(*stream);
  pt->newPages = changed.size();
  pt->newBytes = newBytes;
  pt->captureMs = NowMs() - t0;
  last.hashMs = t1 - t0;
  last.storeMs = NowMs() - t1;
  last.pages = pages;
  last.changed = changed.size();
  last.badPacks = badPacks.load();
  StaticWords(&pt->statics);
  points_.push_back(std::move(pt));
  return true;
}

bool SavePoints::Restore(size_t index, std::string* why, bool verify) {
  simheap::Scope off(false);
  if (index >= points_.size()) {
    *why = "no such save point";
    return false;
  }
  if (!simheap::Active() || simheap::Tainted()) {
    *why = "the block is not usable";
    return false;
  }
  const Point& pt = *points_[index];
  {  // (before anything is written: a static that holds block memory that the copy has not is a restore that would leave it dangling)
    std::vector<std::pair<uintptr_t, uintptr_t>> now;
    StaticWords(&now);
    std::map<uintptr_t, uintptr_t> was(pt.statics.begin(), pt.statics.end());
    uintptr_t image = 0;  // (elsewhere than Windows the message gives the address itself)
#if defined(_WIN32)
    image = reinterpret_cast<uintptr_t>(GetModuleHandleW(nullptr));
#endif
    for (const auto& w : now) {
      const auto it = was.find(w.first);
      if (it == was.end() || it->second != w.second) {
        char b[160];
        std::snprintf(b, sizeof b, "a static of the program (image +%#zx) holds block memory it did not hold when the copy was taken",
                      static_cast<size_t>(w.first - image));
        *why = b;
        return false;
      }
    }
  }
  const double t0 = NowMs();
  const size_t pages = pt.ref.size();
  uint8_t* base = const_cast<uint8_t*>(simheap::Base());
  std::vector<size_t> differ;
  std::vector<std::vector<size_t>> per(8);
  ParallelFor(pages, 4096, [&](size_t b, size_t e, unsigned w) {
    std::vector<size_t>& out = per[w];
    for (size_t p = b; p < e; ++p)
      if (HashPage(base + p * kPage, kPage) != pt.hash[p]) out.push_back(p);
  });
  for (auto& v : per) differ.insert(differ.end(), v.begin(), v.end());
  const double t1 = NowMs();
  std::atomic<int> bad{0};
  ParallelFor(differ.size(), 512, [&](size_t b, size_t e, unsigned) {
    for (size_t k = b; k < e; ++k) {
      const size_t p = differ[k];
      const Blob& bl = blobs_[pt.ref[p]];
      uint8_t* dst = base + p * kPage;
      if (bl.mode == 2) {
        const Blob& bb = blobs_[bl.base];
        uint8_t basePage[kPage];
        bool ok = bb.mode == 1 ? Lz4Decompress(bb.data, bb.stored, basePage, kPage) : (std::memcpy(basePage, bb.data, kPage), true);
        ok = ok && Lz4Decompress(bl.data, bl.stored, dst, kPage);
        if (!ok) bad.fetch_add(1);
        else
          for (size_t i = 0; i < kPage; i += 8) {
            uint64_t a, c;
            std::memcpy(&a, dst + i, 8);
            std::memcpy(&c, basePage + i, 8);
            a ^= c;
            std::memcpy(dst + i, &a, 8);
          }
      } else if (bl.mode == 1) {
        if (!Lz4Decompress(bl.data, bl.stored, dst, kPage)) bad.fetch_add(1);
      } else {
        std::memcpy(dst, bl.data, kPage);
      }
    }
  });
  if (bad.load()) {
    *why = "a stored page did not unpack";
    return false;
  }
  simheap::ZeroBeyond(pt.usedBytes);
  simheap::AfterRestore();
  unsigned forgot = 0, skipped = 0;
  simheap::ForgetScratch(&forgot, &skipped);  // (what the threads kept in the block is not there as they had it)
  if (std::getenv("MOHO64UI_SPTEST")) Logf(LogLevel::Info, "moho64ui: SAVEPOINT: scratch forgotten %u, left alone %u", forgot, skipped);
  if (verify) {  // (a look at what is there now: every page the copy holds, hashed again)
    std::atomic<size_t> wrong{0};
    ParallelFor(pages, 4096, [&](size_t b, size_t e, unsigned) {
      for (size_t p = b; p < e; ++p)
        if (HashPage(base + p * kPage, kPage) != pt.hash[p]) wrong.fetch_add(1);
    });
    last.wrongAfter = wrong.load();
  }
  last.restoreHashMs = t1 - t0;
  last.restoreMs = NowMs() - t0;
  last.restored = differ.size();
  last.pages = pages;
  return true;
}

// ------------------------------------------------------------------------------------------------------------
// Validate
// ------------------------------------------------------------------------------------------------------------

#if defined(_WIN32)
namespace {
struct Range {
  uintptr_t b, e;
  const char* name;
};

void ImageRanges(std::vector<Range>* writable, std::vector<Range>* all, uintptr_t* tlsStart, size_t* tlsSize) {
  const uint8_t* base = reinterpret_cast<const uint8_t*>(GetModuleHandleW(nullptr));
  const IMAGE_DOS_HEADER* dos = reinterpret_cast<const IMAGE_DOS_HEADER*>(base);
  const IMAGE_NT_HEADERS64* nt = reinterpret_cast<const IMAGE_NT_HEADERS64*>(base + dos->e_lfanew);
  const IMAGE_SECTION_HEADER* sec = IMAGE_FIRST_SECTION(nt);
  static char names[32][9];
  for (unsigned i = 0; i < nt->FileHeader.NumberOfSections && i < 32; ++i) {
    std::memcpy(names[i], sec[i].Name, 8);
    names[i][8] = 0;
    Range r{reinterpret_cast<uintptr_t>(base) + sec[i].VirtualAddress,
            reinterpret_cast<uintptr_t>(base) + sec[i].VirtualAddress + std::max<DWORD>(sec[i].Misc.VirtualSize, sec[i].SizeOfRawData), names[i]};
    all->push_back(r);
    if (sec[i].Characteristics & IMAGE_SCN_MEM_WRITE) writable->push_back(r);
  }
  *tlsStart = 0;
  *tlsSize = 0;
  const IMAGE_DATA_DIRECTORY& td = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_TLS];
  if (td.VirtualAddress) {
    const IMAGE_TLS_DIRECTORY64* tls = reinterpret_cast<const IMAGE_TLS_DIRECTORY64*>(base + td.VirtualAddress);
    *tlsSize = static_cast<size_t>(tls->EndAddressOfRawData - tls->StartAddressOfRawData) + tls->SizeOfZeroFill;
    // (the index the loader gave the image: the directory's AddressOfIndex)
    const DWORD index = *reinterpret_cast<const DWORD*>(tls->AddressOfIndex);
    void** slots = *reinterpret_cast<void***>(reinterpret_cast<uint8_t*>(NtCurrentTeb()) + 0x58);
    *tlsStart = slots ? reinterpret_cast<uintptr_t>(slots[index]) : 0;
  }
}
}  // namespace

void SavePoints::StaticWords(std::vector<std::pair<uintptr_t, uintptr_t>>* out) {
  out->clear();
  if (!simheap::Active()) return;
  std::vector<Range> writable, all;
  uintptr_t tlsStart;
  size_t tlsSize;
  ImageRanges(&writable, &all, &tlsStart, &tlsSize);
  const uintptr_t self = reinterpret_cast<uintptr_t>(&simheap::g_base);
  for (const Range& r : writable)
    for (uintptr_t a = r.b; a + 8 <= r.e; a += 8) {
      const uintptr_t v = *reinterpret_cast<const uintptr_t*>(a);
      if (v < 0x10000 || v > 0x00007fffffffffffull || a == self) continue;
      if (simheap::Contains(reinterpret_cast<const void*>(v))) out->emplace_back(a, v);
    }
}

int SavePoints::Validate(std::string* report, int maxLines) {
  simheap::Scope off(false);
  report->clear();
  if (!simheap::Active()) return 0;
  std::vector<Range> writable, all;
  uintptr_t tlsStart;
  size_t tlsSize;
  ImageRanges(&writable, &all, &tlsStart, &tlsSize);
  const uintptr_t imgB = all.empty() ? 0 : all.front().b, imgE = all.empty() ? 0 : all.back().e;
  const uintptr_t modBase = reinterpret_cast<uintptr_t>(GetModuleHandleW(nullptr));
  const uintptr_t rb = reinterpret_cast<uintptr_t>(simheap::Base());
  const size_t used = simheap::UsedBytes();
  const size_t reservedBytes = simheap::GetStats().reserved;
  ULONG_PTR lo, hi;
  GetCurrentThreadStackLimits(&lo, &hi);
  char line[400];
  int findings = 0, lines = 0;
  std::string report2;
  int lines2 = 0;
  auto add = [&](const char* s) {
    ++findings;
    if (lines < maxLines) {
      *report += s;
      *report += '\n';
      ++lines;
    }
  };
  auto add2 = [&](const char* s) {
    ++findings;
    if (lines2 < maxLines) {
      report2 += s;
      report2 += '\n';
      ++lines2;
    }
  };
  auto where = [&](size_t off, char* out, size_t cap) {
    size_t bs = 0, bz = 0;
    if (simheap::BlockOf(reinterpret_cast<const void*>(rb + off), &bs, &bz)) {
      const uintptr_t first = *reinterpret_cast<const uintptr_t*>(rb + bs);
      std::snprintf(out, cap, "in the block at +%#zx of %zu bytes (word +%zu, first word image +%#zx)", bs, bz, off - bs, first >= modBase ? static_cast<size_t>(first - modBase) : size_t{0});
    }
    else std::snprintf(out, cap, "(no block)");
  };
  // 1. words in the block that point outside it
  uintptr_t cacheB = 0, cacheE = 0;
  bool cacheOk = false;
  std::set<uintptr_t> seenTargets;
  size_t strayHeap = 0, strayData = 0, strayStack = 0;
  const bool trackOn = ::SimHeapTrackOn();
  const uintptr_t* w = reinterpret_cast<const uintptr_t*>(rb);
  const size_t words = used / 8;
  for (size_t i = 0; i < words; ++i) {
    const uintptr_t v = w[i];
    if (v < 0x10000 || v > 0x00007fffffffffffull) continue;
    if (v >= rb && v < rb + reservedBytes) continue;
    if (v >= imgB && v < imgE) {
      for (const Range& r : writable)
        if (v >= r.b && v < r.e) {
          ++strayData;
          if (seenTargets.insert(v).second) {
            char wh[160];
            where(i * 8, wh, sizeof wh);
            std::snprintf(line, sizeof line, "block word at +%#zx %s -> image data %s +%#zx", i * 8, wh, r.name, static_cast<size_t>(v - r.b));
            add(line);
          }
          break;
        }
      continue;
    }
    if (v >= lo && v < hi) {
      ++strayStack;
      if (strayStack < 4) {
        std::snprintf(line, sizeof line, "block word at +%#zx -> this thread's stack %#zx", i * 8, static_cast<size_t>(v));
        add(line);
      }
      continue;
    }
    if (trackOn) {
      uint32_t fr[10];
      if (!::SimHeapTrackLookup(reinterpret_cast<const void*>(v), fr)) continue;
      ++strayHeap;
      if (lines < maxLines) {
        char wh[160];
        where(i * 8, wh, sizeof wh);
        std::snprintf(line, sizeof line, "block word at +%#zx %s -> memory made outside the block %#zx, made at image +%x +%x +%x +%x +%x +%x +%x +%x +%x +%x", i * 8, wh,
                      static_cast<size_t>(v), fr[0], fr[1], fr[2], fr[3], fr[4], fr[5], fr[6], fr[7], fr[8], fr[9]);
        add(line);
      }
      continue;
    }
    if (!(cacheOk && v >= cacheB && v < cacheE)) {
      MEMORY_BASIC_INFORMATION mbi;
      if (VirtualQuery(reinterpret_cast<void*>(v), &mbi, sizeof mbi) == 0) {
        cacheOk = false;
        continue;
      }
      cacheB = reinterpret_cast<uintptr_t>(mbi.BaseAddress);
      cacheE = cacheB + mbi.RegionSize;
      cacheOk = mbi.State == MEM_COMMIT && mbi.Type == MEM_PRIVATE && (mbi.Protect & (PAGE_READWRITE | PAGE_EXECUTE_READWRITE));
      if (!cacheOk) continue;
    }
    if (!HeapValidate(GetProcessHeap(), 0, reinterpret_cast<void*>(v))) continue;  // (only the start of a heap allocation: an owner's pointer, not a number)
    ++strayHeap;
    if (seenTargets.insert(v).second && lines < maxLines) {
      char wh[160];
      where(i * 8, wh, sizeof wh);
      std::snprintf(line, sizeof line, "block word at +%#zx %s -> memory outside the block %#zx", i * 8, wh, static_cast<size_t>(v));
      add(line);
    }
  }
  std::snprintf(line, sizeof line, "block scan: %zu words, strays: %zu to private memory, %zu to writable image data, %zu to this thread's stack",
                words, strayHeap, strayData, strayStack);
  *report += line;
  *report += '\n';
  // 2. the program's writable data and this thread's thread-locals that point into the block
  size_t holders = 0;
  auto scan = [&](uintptr_t b, uintptr_t e, const char* what) {
    for (uintptr_t a = b; a + 8 <= e; a += 8) {
      const uintptr_t v = *reinterpret_cast<const uintptr_t*>(a);
      if (v >= rb && v < rb + used) {
        if (a >= reinterpret_cast<uintptr_t>(&simheap::g_base) && a < reinterpret_cast<uintptr_t>(&simheap::g_base) + sizeof(uintptr_t)) continue;
        ++holders;
        char wh[160];
        where(v - rb, wh, sizeof wh);
        std::snprintf(line, sizeof line, "%s word at %#zx (section +%#zx, image +%#zx) -> block +%#zx %s", what, static_cast<size_t>(a),
                      static_cast<size_t>(a - b), static_cast<size_t>(b - modBase), static_cast<size_t>(v - rb), wh);
        add2(line);
      }
    }
  };
  for (const Range& r : writable) scan(r.b, r.e, r.name);
  if (tlsStart) scan(tlsStart, tlsStart + tlsSize, "this thread's thread-local");
  {
    const IMAGE_NT_HEADERS64* nt = reinterpret_cast<const IMAGE_NT_HEADERS64*>(modBase + reinterpret_cast<const IMAGE_DOS_HEADER*>(modBase)->e_lfanew);
    const IMAGE_DATA_DIRECTORY& td = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_TLS];
    if (td.VirtualAddress) {
      const IMAGE_TLS_DIRECTORY64* tls = reinterpret_cast<const IMAGE_TLS_DIRECTORY64*>(modBase + td.VirtualAddress);
      std::snprintf(line, sizeof line, "thread-local template at image +%#zx", static_cast<size_t>(tls->StartAddressOfRawData - modBase));
      report2 += line;
      report2 += '\n';
    }
  }
  if (::SimHeapTrackOn()) {  // (objects made outside the block that hold words into it)
    struct Ctx {
      std::string* out;
      int n = 0, objects = 0;
      int max;
    } c{&report2, 0, 0, maxLines};
    ::SimHeapTrackEach(
        [](void* ctx, uintptr_t p, const uint32_t* fr) {
          Ctx& c = *static_cast<Ctx*>(ctx);
          ++c.objects;
          if (!HeapValidate(GetProcessHeap(), 0, reinterpret_cast<void*>(p))) return;  // (an entry whose memory was let go of another way)
          const SIZE_T sz = HeapSize(GetProcessHeap(), 0, reinterpret_cast<void*>(p));
          if (sz == static_cast<SIZE_T>(-1) || sz < 8 || sz > (SIZE_T(64) << 20)) return;
          const uint64_t* w = reinterpret_cast<const uint64_t*>(p);
          for (size_t i = 0; i < sz / 8; ++i)
            if (simheap::Contains(reinterpret_cast<const void*>(w[i]))) {
              if (c.n++ < c.max) {
                char b[500];
                size_t bs = 0, bz = 0;
                uint64_t first = 0;
                if (simheap::BlockOf(reinterpret_cast<const void*>(w[i]), &bs, &bz)) first = *reinterpret_cast<const uint64_t*>(simheap::Base() + bs);
                std::snprintf(b, sizeof b, "outside object %#zx (%zu bytes) word +%zu -> block +%#zx (in a block of %zu, its first word %#llx); made at image +%x +%x +%x +%x +%x +%x\n",
                              static_cast<size_t>(p), static_cast<size_t>(sz), i * 8, static_cast<size_t>(w[i] - reinterpret_cast<uintptr_t>(simheap::Base())), bz,
                              static_cast<unsigned long long>(first), fr[0], fr[1], fr[2], fr[3], fr[4], fr[5]);
                *c.out += b;
              }
              break;
            }
        },
        &c);
    char b[120];
    std::snprintf(b, sizeof b, "outside objects scanned: %d, holding block words: %d\n", c.objects, c.n);
    report2 += b;
  }
  std::snprintf(line, sizeof line, "outside scan: %zu writable image bytes + %zu thread-local bytes, %zu words into the block",
                [&] { size_t n = 0; for (const Range& r : writable) n += r.e - r.b; return n; }(), tlsSize, holders);
  *report += report2;
  *report += line;
  *report += '\n';
  return findings;
}
#else
void SavePoints::StaticWords(std::vector<std::pair<uintptr_t, uintptr_t>>* out) { out->clear(); }
int SavePoints::Validate(std::string* report, int) {
  report->clear();
  return 0;
}
#endif

}  // namespace moho::ui
