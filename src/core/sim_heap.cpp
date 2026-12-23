// The simulation's own heap: see sim_heap.h.
#include "core/sim_heap.h"

#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <new>
#include <vector>

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#endif

#if defined(__x86_64__) || defined(_M_X64)
#include <immintrin.h>
#endif

namespace moho::simheap {

uintptr_t g_base = 0;
size_t g_span = 0;

namespace {

constexpr int kClasses = 36;
constexpr size_t kMaxSmall = 16384;
constexpr int kBins = 65;  // free page runs of 1..63 pages each, 64: the rest
constexpr size_t kCommitStep = 64u << 20;

// Page kinds (kind[p]); 16 + class: a page of a slab of that class.
enum : uint8_t { kNone = 0, kLargeFirst = 1, kFreeFirst = 3, kFreeLast = 4, kSlab = 16 };

struct FreeRun {  // at the first page of a free run (the run's pages hold nothing else)
  FreeRun* next;
  FreeRun* prev;
};

// The allocator's whole state, at the block's start (so a copy of the block holds it).
struct Header {
  uint64_t magic;
  std::atomic<uint32_t> lock;
  uint32_t tainted;
  size_t metaBytes;      // header + kind[] + aux[]: the data pages start here
  size_t maxPages;       // data pages that fit in the reservation
  size_t top;            // data pages handed out by the bump (pages [0, top) have been used)
  size_t committedBytes; // from the block's start
  void* freeHead[kClasses];
  char* bump[kClasses];
  char* bumpEnd[kClasses];
  FreeRun* bins[kBins];
  uint64_t allocs, frees;
  size_t liveBytes, freePages;
  uint8_t* kind;  // [maxPages]
  uint32_t* aux;  // [maxPages]: a large block's page count; a free run's page count
  char* data;     // the first data page
};

Header* H = nullptr;
size_t g_reserve = 0;
size_t g_committedActual = 0;  // (outside the block: the commit is never given back, a copy's header may say less)
uint32_t g_classSize[kClasses];
bool g_tables = false;

void InitTables() {
  if (g_tables) return;
  for (int c = 0; c < 8; ++c) g_classSize[c] = 16u * (c + 1);
  for (int g = 0; g < 7; ++g)
    for (int s = 0; s < 4; ++s) g_classSize[8 + g * 4 + s] = static_cast<uint32_t>((5 + s) << (5 + g));
  g_tables = true;
}

inline int ClassOf(size_t n) {
  if (n <= 128) return n == 0 ? 0 : static_cast<int>((n + 15) / 16) - 1;
  const size_t m = n - 1;
  const int lg = 63 - __builtin_clzll(m);
  const int sub = static_cast<int>((m >> (lg - 2)) & 3);
  return 8 + (lg - 7) * 4 + sub;
}

inline void Lock(Header* h) {
  uint32_t spins = 0;
  while (h->lock.exchange(1, std::memory_order_acquire) != 0) {
    while (h->lock.load(std::memory_order_relaxed) != 0) {
#if defined(__x86_64__) || defined(_M_X64)
      _mm_pause();
#endif
      if (++spins > 2000) {
#if defined(_WIN32)
        SwitchToThread();
#endif
        spins = 0;
      }
    }
  }
}
inline void Unlock(Header* h) { h->lock.store(0, std::memory_order_release); }

struct Guard {
  Header* h;
  explicit Guard(Header* hh) : h(hh) { Lock(h); }
  ~Guard() { Unlock(h); }
};

bool Commit(Header* h, size_t upTo) {  // lock held
  if (upTo <= h->committedBytes) return true;
  size_t want = (upTo + kCommitStep - 1) / kCommitStep * kCommitStep;
  if (want > g_reserve) want = g_reserve;
  if (want < upTo) return false;
#if defined(_WIN32)
  if (!VirtualAlloc(reinterpret_cast<char*>(g_base) + h->committedBytes, want - h->committedBytes, MEM_COMMIT, PAGE_READWRITE))
    return false;
#endif
  h->committedBytes = want;
  g_committedActual = want;
  return true;
}

inline size_t PageOf(const Header* h, const void* p) { return static_cast<size_t>(static_cast<const char*>(p) - h->data) / kPage; }

void Unlink(Header* h, FreeRun* r, size_t pages) {
  const size_t bin = pages < 64 ? pages : 64;
  if (r->prev) r->prev->next = r->next;
  else h->bins[bin] = r->next;
  if (r->next) r->next->prev = r->prev;
}

void LinkRun(Header* h, size_t page, size_t pages) {
  h->kind[page] = kFreeFirst;
  h->aux[page] = static_cast<uint32_t>(pages);
  h->kind[page + pages - 1] = pages == 1 ? kFreeFirst : kFreeLast;
  h->aux[page + pages - 1] = static_cast<uint32_t>(pages);
  FreeRun* r = reinterpret_cast<FreeRun*>(h->data + page * kPage);
  const size_t bin = pages < 64 ? pages : 64;
  r->prev = nullptr;
  r->next = h->bins[bin];
  if (r->next) r->next->prev = r;
  h->bins[bin] = r;
}

// n pages from a free run or the bump. Lock held. Returns the first page index, or SIZE_MAX.
size_t TakePages(Header* h, size_t n) {
  // exact bins first, then bigger small bins, then the big ones' first fit
  for (size_t b = n < 64 ? n : 64; b <= 64; ++b) {
    for (FreeRun* r = h->bins[b]; r; r = r->next) {
      const size_t page = PageOf(h, r);
      const size_t have = h->aux[page];
      if (have < n) continue;
      Unlink(h, r, have);
      h->freePages -= have;
      if (have > n) {  // the rest stays a free run
        LinkRun(h, page + n, have - n);
        h->freePages += have - n;
      }
      h->kind[page] = kNone;
      h->kind[page + n - 1] = kNone;
      return page;
    }
  }
  if (h->top + n > h->maxPages) return SIZE_MAX;
  const size_t page = h->top;
  if (!Commit(h, h->metaBytes + (page + n) * kPage)) return SIZE_MAX;
  h->top += n;
  h->kind[page] = kNone;
  h->kind[page + n - 1] = kNone;
  return page;
}

void ReleasePages(Header* h, size_t page, size_t n) {  // lock held
  // join the run after it, and the run before it
  if (page + n < h->top && h->kind[page + n] == kFreeFirst) {
    const size_t len = h->aux[page + n];
    Unlink(h, reinterpret_cast<FreeRun*>(h->data + (page + n) * kPage), len);
    h->freePages -= len;
    n += len;
  }
  if (page > 0 && (h->kind[page - 1] == kFreeLast || h->kind[page - 1] == kFreeFirst)) {
    const size_t len = h->aux[page - 1];
    const size_t start = page - len;
    if (h->kind[start] == kFreeFirst && h->aux[start] == len) {
      Unlink(h, reinterpret_cast<FreeRun*>(h->data + start * kPage), len);
      h->freePages -= len;
      page = start;
      n += len;
    }
  }
  if (page + n == h->top) {  // the end of what was ever used: back to the bump
    h->top = page;
    return;
  }
  LinkRun(h, page, n);
  h->freePages += n;
}

void* AllocSmall(Header* h, int c) {  // lock held
  if (void* p = h->freeHead[c]) {
    h->freeHead[c] = *static_cast<void**>(p);
    h->liveBytes += g_classSize[c];
    return p;
  }
  const size_t sz = g_classSize[c];
  if (h->bump[c] + sz > h->bumpEnd[c]) {
    size_t slabPages = (sz * 32 + kPage - 1) / kPage;
    if (slabPages < 4) slabPages = 4;
    if (slabPages > 64) slabPages = 64;
    const size_t page = TakePages(h, slabPages);
    if (page == SIZE_MAX) return nullptr;
    for (size_t i = 0; i < slabPages; ++i) {
      h->kind[page + i] = static_cast<uint8_t>(kSlab + c);
      h->aux[page + i] = static_cast<uint32_t>(page);  // (the slab's first page: BlockOf)
    }
    h->bump[c] = h->data + page * kPage;
    h->bumpEnd[c] = h->bump[c] + slabPages * kPage;
  }
  void* p = h->bump[c];
  h->bump[c] += sz;
  h->liveBytes += sz;
  return p;
}

void* AllocLarge(Header* h, size_t n, size_t align) {  // lock held
  const size_t pages = (n + kPage - 1) / kPage;
  (void)align;  // (pages are 4096-aligned: every alignment up to a page)
  const size_t page = TakePages(h, pages);
  if (page == SIZE_MAX) return nullptr;
  h->kind[page] = kLargeFirst;
  h->aux[page] = static_cast<uint32_t>(pages);
  h->liveBytes += pages * kPage;
  return h->data + page * kPage;
}

}  // namespace

bool Create(size_t reserve) {
#if defined(_WIN32)
  if (H) return false;
  InitTables();
  reserve = (reserve + kCommitStep - 1) / kCommitStep * kCommitStep;
  void* mem = VirtualAlloc(nullptr, reserve, MEM_RESERVE, PAGE_READWRITE);
  if (!mem) return false;
  const size_t maxPages = reserve / kPage;
  size_t meta = sizeof(Header) + maxPages * (1 + 4);
  meta = (meta + kPage - 1) / kPage * kPage;
  if (!VirtualAlloc(mem, meta + kCommitStep, MEM_COMMIT, PAGE_READWRITE)) {
    VirtualFree(mem, 0, MEM_RELEASE);
    return false;
  }
  g_base = reinterpret_cast<uintptr_t>(mem);
  g_reserve = reserve;
  Header* h = static_cast<Header*>(mem);
  std::memset(h, 0, sizeof(Header));
  h->magic = 0x53494d4845415031ull;
  h->metaBytes = meta;
  h->maxPages = (reserve - meta) / kPage;
  h->committedBytes = meta + kCommitStep;
  g_committedActual = h->committedBytes;
  h->kind = reinterpret_cast<uint8_t*>(h + 1);
  h->aux = reinterpret_cast<uint32_t*>(h->kind + h->maxPages);
  h->aux = reinterpret_cast<uint32_t*>((reinterpret_cast<uintptr_t>(h->aux) + 3) & ~uintptr_t(3));
  h->data = static_cast<char*>(mem) + meta;
  H = h;
  g_span = reserve;
  return true;
#else
  (void)reserve;
  return false;
#endif
}

namespace {
struct ScratchEntry {
  void* self;
  void (*forget)(void*);
  unsigned long tid;  // (the thread it belongs to)
};
std::mutex& ScratchMutex() {
  static std::mutex* m = new (std::malloc(sizeof(std::mutex))) std::mutex;  // (never freed: threads end after main)
  return *m;
}
std::vector<ScratchEntry, OutAlloc<ScratchEntry>>& ScratchList() {
  static auto* l = new (std::malloc(sizeof(std::vector<ScratchEntry, OutAlloc<ScratchEntry>>))) std::vector<ScratchEntry, OutAlloc<ScratchEntry>>;
  return *l;
}
struct SimThread {
  unsigned long tid;
  unsigned long long created;
};
std::vector<SimThread, OutAlloc<SimThread>>& SimThreads() {
  static auto* l = new (std::malloc(sizeof(std::vector<SimThread, OutAlloc<SimThread>>))) std::vector<SimThread, OutAlloc<SimThread>>;
  return *l;
}
#if defined(_WIN32)
unsigned long long CreatedOf(unsigned long tid) {  // (0: the thread is gone)
  HANDLE h = OpenThread(THREAD_QUERY_LIMITED_INFORMATION, FALSE, tid);
  if (!h) return 0;
  FILETIME c, e, k, u;
  unsigned long long t = 0;
  DWORD code = 0;
  if (GetExitCodeThread(h, &code) && code == STILL_ACTIVE && GetThreadTimes(h, &c, &e, &k, &u))
    t = (static_cast<unsigned long long>(c.dwHighDateTime) << 32) | c.dwLowDateTime;
  CloseHandle(h);
  return t;
}
#else
unsigned long long CreatedOf(unsigned long) { return 0; }  // (no save points elsewhere: Create makes no block)
#endif
}  // namespace
void NoteSimThread() {
  tl_simThread = true;
#if defined(_WIN32)
  std::lock_guard<std::mutex> g(ScratchMutex());
  const unsigned long tid = GetCurrentThreadId();
  SimThreads().push_back({tid, CreatedOf(tid)});
#endif
}
namespace {
bool IsLiveSimThread(unsigned long tid) {
#if defined(_WIN32)
  const unsigned long long now = CreatedOf(tid);
  if (!now) return false;
  for (const SimThread& t : SimThreads())
    if (t.tid == tid && t.created == now) return true;
  return false;
#else
  (void)tid;
  return false;
#endif
}
}  // namespace
void RegisterScratch(void* self, void (*forget)(void*)) {
  std::lock_guard<std::mutex> g(ScratchMutex());
#if defined(_WIN32)
  ScratchList().push_back({self, forget, GetCurrentThreadId()});
#else
  ScratchList().push_back({self, forget, 0});
#endif
}
void UnregisterScratch(void* self) {
  std::lock_guard<std::mutex> g(ScratchMutex());
  auto& l = ScratchList();
  for (size_t i = l.size(); i-- > 0;)
    if (l[i].self == self) {
      l[i] = l.back();
      l.pop_back();
      return;
    }
}
void ForgetScratch(unsigned* forgot, unsigned* skipped) {
  std::lock_guard<std::mutex> g(ScratchMutex());
  if (forgot) *forgot = 0;
  if (skipped) *skipped = 0;
  // (only the sim's own threads', the live ones: the scan's sim runs its own threads meanwhile, and a thread that has
  // ended left no object to touch)
  if (const char* dbg = std::getenv("MOHO64UI_SPDEBUG")) {
    if (std::FILE* f = std::fopen(dbg, "a")) {
      std::fprintf(f, "ForgetScratch: %zu sim threads noted, %zu scratch objects\n", SimThreads().size(), ScratchList().size());
      for (const SimThread& t : SimThreads()) std::fprintf(f, "  sim thread %lu created %llu now %llu\n", t.tid, t.created, CreatedOf(t.tid));
      size_t k = 0;
      for (const ScratchEntry& e : ScratchList())
        if (k++ < 8) std::fprintf(f, "  scratch tid %lu created %llu\n", e.tid, CreatedOf(e.tid));
      std::fclose(f);
    }
  }
  for (const ScratchEntry& e : ScratchList())
    if (IsLiveSimThread(e.tid)) {
      e.forget(e.self);
      if (forgot) ++*forgot;
    } else if (skipped) {
      ++*skipped;
    }
}

void Destroy() {
#if defined(_WIN32)
  if (!H) return;
  ForgetScratch();
  g_base = 0;
  g_span = 0;
  VirtualFree(reinterpret_cast<void*>(H), 0, MEM_RELEASE);
  H = nullptr;
#endif
}

bool Active() { return H != nullptr; }
bool Tainted() { return H && H->tainted != 0; }

void* Alloc(size_t n) {
  Header* h = H;
  if (!h) return nullptr;
  if (n == 0) n = 1;
  Guard g(h);
  void* p;
  if (n <= kMaxSmall) {
    p = AllocSmall(h, ClassOf(n));
  } else {
    p = AllocLarge(h, n, 16);
  }
  if (!p) {
    h->tainted = 1;
    return nullptr;
  }
  ++h->allocs;
  return p;
}

void* AllocAligned(size_t n, size_t align) {
  Header* h = H;
  if (!h) return nullptr;
  if (align <= 16) return Alloc(n);
  if (align > kPage) {
    h->tainted = 1;
    return nullptr;
  }
  Guard g(h);
  void* p = AllocLarge(h, n < kPage ? kPage : n, align);
  if (!p) {
    h->tainted = 1;
    return nullptr;
  }
  ++h->allocs;
  return p;
}

size_t UsableSize(const void* p) {
  Header* h = H;
  const size_t page = PageOf(h, p);
  const uint8_t k = h->kind[page];
  if (k >= kSlab) return g_classSize[k - kSlab];
  if (k == kLargeFirst) return static_cast<size_t>(h->aux[page]) * kPage;
  return 0;
}

void Free(void* p) {
  Header* h = H;
  if (!h || !p) return;
  Guard g(h);
  const size_t page = PageOf(h, p);
  const uint8_t k = h->kind[page];
  if (k >= kSlab) {
    const int c = k - kSlab;
    *static_cast<void**>(p) = h->freeHead[c];
    h->freeHead[c] = p;
    h->liveBytes -= g_classSize[c];
  } else if (k == kLargeFirst) {
    const size_t n = h->aux[page];
    h->kind[page] = kNone;
    h->liveBytes -= n * kPage;
    ReleasePages(h, page, n);
  } else {
    std::fprintf(stderr, "moho64: simheap: Free of a pointer that is not a block (%p, page kind %u)\n", p, k);
    std::abort();
  }
  ++h->frees;
}

void* Realloc(void* p, size_t n) {
  if (!p) return Alloc(n);
  const size_t have = UsableSize(p);
  if (n <= have && (n > have / 2 || have <= 64)) return p;
  void* q = Alloc(n);
  if (!q) return nullptr;
  std::memcpy(q, p, n < have ? n : have);
  Free(p);
  return q;
}

bool BlockOf(const void* p, size_t* start, size_t* size) {  // (diagnostics: offsets from the block's base)
  Header* h = H;
  if (!h || !Contains(p)) return false;
  const char* c = static_cast<const char*>(p);
  if (c < h->data) {
    *start = 0;
    *size = h->metaBytes;
    return true;
  }
  size_t page = PageOf(h, c);
  if (page >= h->top) return false;
  const uint8_t k = h->kind[page];
  if (k >= kSlab) {
    const size_t sp = h->aux[page];
    const char* slab = h->data + sp * kPage;
    const size_t sz = g_classSize[k - kSlab];
    const size_t idx = static_cast<size_t>(c - slab) / sz;
    *start = static_cast<size_t>(slab + idx * sz - static_cast<const char*>(static_cast<const void*>(reinterpret_cast<const char*>(g_base))));
    *size = sz;
    return true;
  }
  for (size_t back = 0; back < 200000 && page + 1 > 0; ++back, --page) {
    if (h->kind[page] == kLargeFirst && page + h->aux[page] > PageOf(h, c)) {
      *start = static_cast<size_t>(h->data + page * kPage - reinterpret_cast<const char*>(g_base));
      *size = static_cast<size_t>(h->aux[page]) * kPage;
      return true;
    }
    if (page == 0) break;
  }
  return false;
}

Stats GetStats() {
  Stats s;
  if (!H) return s;
  Guard g(H);
  s.reserved = g_reserve;
  s.committed = H->committedBytes;
  s.usedBytes = H->metaBytes + H->top * kPage;
  s.allocs = H->allocs;
  s.frees = H->frees;
  s.liveBytes = H->liveBytes;
  s.pagesTop = H->top;
  s.freePages = H->freePages;
  return s;
}

const uint8_t* Base() { return reinterpret_cast<const uint8_t*>(g_base); }

size_t UsedBytes() {
  if (!H) return 0;
  return H->metaBytes + H->top * kPage;
}

void ZeroBeyond(size_t from) {
  if (!H) return;
  from = (from + kPage - 1) / kPage * kPage;
  if (from < g_committedActual) std::memset(reinterpret_cast<char*>(g_base) + from, 0, g_committedActual - from);
}

void AfterRestore() {
  if (!H) return;
  H->lock.store(0, std::memory_order_relaxed);
  H->committedBytes = g_committedActual;
}

bool AtRest() { return H && H->lock.load(std::memory_order_acquire) == 0; }

}  // namespace moho::simheap

extern "C" {
int moho_simheap_tl_on(void) { return moho::simheap::tl_on ? 1 : 0; }
int moho_simheap_contains(const void* p) { return moho::simheap::Contains(p) ? 1 : 0; }
void* moho_simheap_realloc(void* p, size_t n) { return moho::simheap::Realloc(p, n); }
void moho_simheap_free(void* p) { moho::simheap::Free(p); }
}
