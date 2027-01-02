#include "core/vfs.h"

#include <zlib.h>

#include <algorithm>
#include <cctype>
#include <chrono>
#include <filesystem>
#include <mutex>

#include "core/hostfs.h"
#include "core/log.h"

namespace fs = std::filesystem;

#include "core/sim_heap.h"

namespace moho {

std::string Vfs::Normalize(std::string_view path) {
  std::string clean = hostfs::CleanPath(path);
  clean = hostfs::ToLower(clean);
  if (clean.empty() || clean[0] != '/') clean.insert(clean.begin(), '/');
  return clean;
}

// [m28] (2026-12-29) Folders that hold one search path's files only, the first one mounted at that very place. "The first one mounted
// wins" goes file by file: a folder of the same name in the player's own mods could not replace a file of the built-in M28, but it could
// add some, and an added hook is run. Here, not at the callers, so that every file system made from the same mounts (a replay's quick
// scan, the identity copy, the headless program) does the same, whatever the order of the mounts. (session.h kM28Location, lower case)
static const std::string kClosedFolders[] = {"/mods/m28ai-reforged/"};

bool Vfs::AddFile(const std::string& vpath, FileRef ref) {
  for (const std::string& closed : kClosedFolders) {
    if (vpath.compare(0, closed.size(), closed) != 0) continue;
    const auto owner = std::find_if(mounts_.begin(), mounts_.end(), [&](const MountPoint& m) { return !m.memory && m.mountPoint == closed; });
    if (owner == mounts_.end() || static_cast<size_t>(owner - mounts_.begin()) != ref.mount) return false;
  }
  if (files_.count(vpath)) {  // an earlier search path already provides it
    if (vpath.size() > 4 && vpath.compare(vpath.size() - 4, 4, ".scm") == 0) hidden_[vpath].push_back(std::move(ref));  // [remade units]
    return true;
  }
  files_.emplace(vpath, std::move(ref));
  // Register parent directories.
  size_t p = vpath.rfind('/');
  while (p != std::string::npos && p > 0) {
    std::string dir = vpath.substr(0, p);
    if (!dirs_.insert(dir).second) break;
    p = dir.rfind('/');
  }
  return true;
}

std::vector<std::pair<std::string, Vfs::FileRef>> Vfs::ListFolder(const std::string& resolved, const std::string& start,
                                                                   uint32_t idx, const std::string& mp) {
  std::vector<std::pair<std::string, FileRef>> found;
  std::error_code ec;
  // A file's path below the folder: the walk hands out every path as the folder's own path plus the names below
  // it, so the part after the folder is the answer. fs::relative gives the same names but looks both paths up on
  // the disk first (it opened the file and the folder once per file: most of the time of mounting the mod
  // folders). It stays as the fallback for a path that does not start with the folder's.
  const fs::path root = fs::u8path(resolved);
  for (auto it = fs::recursive_directory_iterator(fs::u8path(start), fs::directory_options::skip_permission_denied, ec);
       it != fs::recursive_directory_iterator(); it.increment(ec)) {
    if (ec) break;
    if (!it->is_regular_file(ec)) continue;
    fs::path below = it->path().lexically_relative(root);
    if (below.empty() || *below.begin() == ".." || *below.begin() == ".") below = fs::relative(it->path(), root, ec);
    auto relu = below.generic_u8string();
    std::string rel(relu.begin(), relu.end());
    FileRef ref;
    ref.mount = idx;
    ref.relHost = rel;
    ref.size = it->file_size(ec);
    found.emplace_back(Normalize(mp + rel), std::move(ref));
  }
  std::sort(found.begin(), found.end(), [](auto& a, auto& b) { return a.first < b.first; });
  return found;
}

bool Vfs::Mount(const std::string& hostPath, const std::string& mountPoint, bool quiet) {
  std::string resolved = hostfs::Resolve(hostPath);
  std::string mp = Normalize(mountPoint);
  if (mp.back() != '/') mp += '/';
  std::string display = hostfs::DisplayPath(hostPath);
  if (resolved.empty()) return false;
  size_t out = 0;  // (files for a closed folder of another search path)
  const auto sayOut = [&] {
    if (out && !quiet) Logf(LogLevel::Warning, "DISK: %zu files of '%s' are left out: their folder is this program's own", out, display.c_str());
  };
  if (!quiet) Logf(LogLevel::Info, "DISK: AddSearchPath: '%s', mounted as '%s'", display.c_str(), mp.c_str());
  MountPoint m;
  m.display = display;
  m.hostPath = resolved;
  m.mountPoint = mp;
  std::error_code ec;
  if (fs::is_directory(fs::u8path(resolved), ec)) {
    // [supcom-fork] (2026-12-11) The folder's walk before the lock (the disk only): readers on other threads wait only
    // while its files are added. The search path's number is known once the lock is held.
    std::vector<std::pair<std::string, FileRef>> found = ListFolder(resolved, resolved, 0, mp);
    std::unique_lock<std::shared_mutex> lock(mutex_);
    const uint32_t idx = static_cast<uint32_t>(mounts_.size());
    mounts_.push_back(std::move(m));
    for (auto& f : found) {
      f.second.mount = idx;
      if (!AddFile(f.first, std::move(f.second))) ++out;
    }
    if (mp != "/") dirs_.insert(mp.substr(0, mp.size() - 1));
    lock.unlock();
    sayOut();
    return true;
  }
  m.zip = ZipArchive::Open(resolved);
  if (!m.zip) {
    if (!quiet) Logf(LogLevel::Warning, "DISK: unable to open archive '%s'", display.c_str());
    return false;
  }
  std::unique_lock<std::shared_mutex> lock(mutex_);
  const uint32_t idx = static_cast<uint32_t>(mounts_.size());
  mounts_.push_back(std::move(m));
  const auto& entries = mounts_.back().zip->Entries();
  for (uint32_t i = 0; i < entries.size(); ++i) {
    if (entries[i].isDirectory) continue;
    FileRef ref;
    ref.mount = idx;
    ref.entry = i;
    ref.size = entries[i].size;
    if (!AddFile(Normalize(mp + entries[i].name), std::move(ref))) ++out;
  }
  if (mp != "/") dirs_.insert(mp.substr(0, mp.size() - 1));
  lock.unlock();
  sayOut();
  return true;
}

bool Vfs::MountMemoryFile(std::string_view vpath, std::string text) {
  const std::string p = Normalize(vpath);
  {
    std::unique_lock<std::shared_mutex> lock(mutex_);
    if (files_.count(p)) return false;  // an earlier search path provides it: this one would not be seen
    MountPoint m;
    m.mountPoint = p.substr(0, p.rfind('/') + 1);
    m.memory = true;
    m.text = std::move(text);
    m.file = p;
    FileRef ref;
    ref.mount = static_cast<uint32_t>(mounts_.size());
    ref.size = m.text.size();
    mounts_.push_back(std::move(m));
    AddFile(p, std::move(ref));
  }
  Logf(LogLevel::Info, "DISK: AddSearchPath: a file in memory, mounted as '%s'", p.c_str());
  return true;
}

bool Vfs::Share(std::string_view from, std::string_view to) {
  const std::string f = Normalize(from), t = Normalize(to);
  std::unique_lock<std::shared_mutex> lock(mutex_);
  auto it = files_.find(f);
  if (it == files_.end() || files_.count(t)) return false;
  FileRef ref = it->second;
  AddFile(t, std::move(ref));
  return true;
}

bool Vfs::SetMemoryFile(std::string_view vpath, std::string text) {
  const std::string p = Normalize(vpath);
  std::unique_lock<std::shared_mutex> lock(mutex_);
  auto it = files_.find(p);
  if (it == files_.end() || !mounts_[it->second.mount].memory) return false;
  it->second.size = text.size();
  mounts_[it->second.mount].text = std::move(text);
  return true;
}

// [supcom-fork] (2026-12-11, maps added while the game runs; vfs.h) In three parts, so that readers on other threads
// wait only for the last: what each search path is (the lock shared), the folders' walks and the archives' lists (no
// lock: a folder's files are the disk's, an archive's list is fixed when it is opened and the archive lives as long as
// this object), then the files under `dir` made again from them, in the search paths' order (the lock alone). A
// search path mounted between the first part and the last is walked in the last.
size_t Vfs::Rescan(std::string_view dir) {
  std::string d = Normalize(dir);
  if (d.back() != '/') d += '/';
  const auto t0 = std::chrono::steady_clock::now();
  // a search path that can hold files under d: mounted at d, above it or below it
  const auto concerns = [&d](const std::string& mp) {
    return d.compare(0, mp.size(), mp) == 0 || mp.compare(0, d.size(), d) == 0;
  };
  // its files under d, in the order Mount adds them (a folder's sorted, an archive's in its own order)
  const auto gather = [&d](uint32_t idx, const std::string& hostPath, const std::string& mp, const ZipArchive* zip) {
    std::vector<std::pair<std::string, FileRef>> found;
    if (zip) {
      const auto& entries = zip->Entries();
      for (uint32_t i = 0; i < entries.size(); ++i) {
        if (entries[i].isDirectory) continue;
        std::string p = Normalize(mp + entries[i].name);
        if (p.compare(0, d.size(), d) != 0) continue;
        FileRef ref;
        ref.mount = idx;
        ref.entry = i;
        ref.size = entries[i].size;
        found.emplace_back(std::move(p), std::move(ref));
      }
      return found;
    }
    // A folder: only the part of it under d (its folder there found whatever the case of its name: the host's own
    // names in the paths kept, as Mount's walk keeps them).
    std::string start = hostPath;
    if (d.size() > mp.size()) {
      const std::string below = d.substr(mp.size(), d.size() - mp.size() - 1);  // ("maps" for "/" and "/maps/")
      size_t i = 0;
      while (i <= below.size()) {
        size_t j = below.find('/', i);
        if (j == std::string::npos) j = below.size();
        const std::string part = below.substr(i, j - i);
        i = j + 1;
        if (part.empty()) continue;
        std::error_code ec;
        std::string next;
        for (fs::directory_iterator it(fs::u8path(start), ec), end; !ec && it != end; it.increment(ec)) {
          auto nameu = it->path().filename().u8string();
          std::string name(nameu.begin(), nameu.end());
          if (hostfs::ToLower(name) == part && it->is_directory(ec)) {
            next = start + "/" + name;
            break;
          }
        }
        if (next.empty()) return found;  // (no such folder there: nothing under d)
        start = next;
      }
    }
    found = ListFolder(hostPath, start, idx, mp);
    found.erase(std::remove_if(found.begin(), found.end(), [&d](const auto& f) { return f.first.compare(0, d.size(), d) != 0; }),
                found.end());
    return found;
  };
  struct Seen {
    bool concerned = false;
    std::string hostPath, mp;
    const ZipArchive* zip = nullptr;
    bool memory = false;
  };
  std::vector<Seen> seen;
  {
    std::shared_lock<std::shared_mutex> lock(mutex_);
    seen.resize(mounts_.size());
    for (size_t i = 0; i < mounts_.size(); ++i) {
      const MountPoint& m = mounts_[i];
      seen[i].concerned = concerns(m.mountPoint);
      seen[i].hostPath = m.hostPath, seen[i].mp = m.mountPoint, seen[i].zip = m.zip.get(), seen[i].memory = m.memory;
    }
  }
  std::vector<std::vector<std::pair<std::string, FileRef>>> lists(seen.size());
  for (size_t i = 0; i < seen.size(); ++i)
    if (seen[i].concerned && !seen[i].memory) lists[i] = gather(static_cast<uint32_t>(i), seen[i].hostPath, seen[i].mp, seen[i].zip);
  std::vector<std::string> before, after;
  {
    std::unique_lock<std::shared_mutex> lock(mutex_);
    auto first = files_.lower_bound(d), last = first;
    for (; last != files_.end() && last->first.compare(0, d.size(), d) == 0; ++last) before.push_back(last->first);
    files_.erase(first, last);
    for (auto it = dirs_.lower_bound(d); it != dirs_.end() && it->compare(0, d.size(), d) == 0;) it = dirs_.erase(it);
    for (size_t i = 0; i < mounts_.size(); ++i) {
      const MountPoint& m = mounts_[i];
      if (!concerns(m.mountPoint)) continue;
      const uint32_t idx = static_cast<uint32_t>(i);
      if (m.memory) {
        if (m.file.compare(0, d.size(), d) == 0) {
          FileRef ref;
          ref.mount = idx;
          ref.size = m.text.size();
          AddFile(m.file, std::move(ref));
        }
        continue;
      }
      auto found = i < seen.size() ? std::move(lists[i]) : gather(idx, m.hostPath, m.mountPoint, m.zip.get());
      for (auto& f : found) AddFile(f.first, std::move(f.second));
      if (m.mountPoint != "/" && m.mountPoint.compare(0, d.size(), d) == 0) dirs_.insert(m.mountPoint.substr(0, m.mountPoint.size() - 1));
    }
    for (auto it = files_.lower_bound(d); it != files_.end() && it->first.compare(0, d.size(), d) == 0; ++it)
      after.push_back(it->first);
  }
  // (both sorted: the map's order)
  size_t came = 0, went = 0;
  for (size_t a = 0, b = 0; a < before.size() || b < after.size();) {
    if (b == after.size() || (a < before.size() && before[a] < after[b])) ++went, ++a;
    else if (a == before.size() || after[b] < before[a]) ++came, ++b;
    else ++a, ++b;
  }
  const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
  Logf(LogLevel::Info, "DISK: %s looked at again: %zu files, %zu new, %zu gone (%.1f ms)", d.c_str(), after.size(), came,
       went, ms);
  return came + went;
}

namespace {
// The original resolves only rooted virtual paths: "mods/x/y.sca" is not found.
bool IsRooted(std::string_view p) { return !p.empty() && (p[0] == '/' || p[0] == '\\'); }
}  // namespace

bool Vfs::Exists(std::string_view vpath) const {
  if (!IsRooted(vpath)) return false;
  std::string p = Normalize(vpath);
  std::shared_lock<std::shared_mutex> lock(mutex_);
  return files_.count(p) || dirs_.count(p);
}

bool Vfs::IsFolder(std::string_view vpath) const {
  const std::string p = Normalize(vpath);
  std::shared_lock<std::shared_mutex> lock(mutex_);
  return dirs_.count(p) > 0;
}

size_t Vfs::MountCount() const {
  std::shared_lock<std::shared_mutex> lock(mutex_);
  return mounts_.size();
}

size_t Vfs::FileCount() const {
  std::shared_lock<std::shared_mutex> lock(mutex_);
  return files_.size();
}

std::optional<Vfs::FileInfo> Vfs::GetFileInfo(std::string_view vpath) const {
  if (!IsRooted(vpath)) return std::nullopt;
  std::string p = Normalize(vpath);
  FileInfo info;
  std::shared_lock<std::shared_mutex> lock(mutex_);
  if (dirs_.count(p) || p == "/") {
    info.isFolder = true;
    return info;
  }
  auto it = files_.find(p);
  if (it == files_.end()) return std::nullopt;
  info.size = it->second.size;
  info.isReadOnly = mounts_[it->second.mount].zip != nullptr;
  info.writeTime = it->second.writeTime;
  return info;
}

std::optional<std::string> Vfs::ReadFile(std::string_view vpath) const {
  // [supcom-fork] Where the bytes are is looked up under the lock; they are read after it (a zip's archive and its
  // entries never move or change once mounted, and no mount is ever taken away), so a read never holds the lock
  // through the disk.
  const std::string p = Normalize(vpath);
  Place place;
  {
    std::shared_lock<std::shared_mutex> lock(mutex_);
    auto it = files_.find(p);
    if (it == files_.end()) return std::nullopt;
    place = PlaceOf(it->second);
  }
  auto bytes = ReadPlace(place);
  if (!filler_ || !bytes || bytes->compare(0, kPartMark.size(), kPartMark) != 0) return bytes;
  // (a game may be reading, whose memory goes when it ends: what the filler makes and keeps lies outside it, and the answer
  // is the reader's own copy)
  std::optional<std::string> filled;
  {
    const simheap::Scope outside(-1);
    filled = filler_(p, std::string(std::string_view(*bytes)));
  }
  if (filled && simheap::tl_on) return std::string(std::string_view(*filled));
  return filled;
}

// [remade units] (vfs.h)
Vfs::Place Vfs::PlaceOf(const FileRef& ref) const {
  const MountPoint& m = mounts_[ref.mount];
  Place place;
  if (m.memory) {
    place.text = m.text;
    return place;
  }
  place.zip = m.zip.get();
  place.entry = ref.entry;
  if (!place.zip) place.host = m.hostPath + "/" + ref.relHost;
  return place;
}

std::optional<std::string> Vfs::ReadPlace(Place& place) {
  if (place.text) return std::move(place.text);
  if (place.zip) return place.zip->Read(place.zip->Entries()[place.entry]);
  return hostfs::ReadFile(place.host);
}

std::vector<Vfs::Place> Vfs::VersionsOf(std::string_view vpath, uint64_t size) const {
  std::vector<Place> places;
  const std::string p = Normalize(vpath);
  const std::shared_lock<std::shared_mutex> lock(mutex_);
  auto it = files_.find(p);
  if (it == files_.end()) return places;
  if (it->second.size == size) places.push_back(PlaceOf(it->second));
  if (auto more = hidden_.find(p); more != hidden_.end())
    for (const FileRef& ref : more->second)
      if (ref.size == size) places.push_back(PlaceOf(ref));
  return places;
}

static uint32_t Crc32Of(const std::string& bytes) {
  return static_cast<uint32_t>(crc32(crc32(0, nullptr, 0), reinterpret_cast<const Bytef*>(bytes.data()), static_cast<uInt>(bytes.size())));
}

bool Vfs::HasVersion(std::string_view vpath, uint64_t size, uint32_t crc) const {
  for (Place& place : VersionsOf(vpath, size)) {
    if (place.zip) {
      if (place.zip->Entries()[place.entry].crc32 == crc) return true;
      continue;
    }
    const auto bytes = ReadPlace(place);
    if (bytes && bytes->size() == size && Crc32Of(*bytes) == crc) return true;
  }
  return false;
}

std::optional<std::string> Vfs::ReadVersion(std::string_view vpath, uint64_t size, uint32_t crc) const {
  for (Place& place : VersionsOf(vpath, size)) {
    if (place.zip && place.zip->Entries()[place.entry].crc32 != crc) continue;
    auto bytes = ReadPlace(place);
    if (bytes && bytes->size() == size && Crc32Of(*bytes) == crc) return bytes;
  }
  return std::nullopt;
}

std::vector<std::string> Vfs::FindFiles(std::string_view dir, std::string_view pattern) const {
  std::vector<std::string> out;
  std::string d = Normalize(dir);
  if (d.back() != '/') d += '/';
  std::shared_lock<std::shared_mutex> lock(mutex_);
  for (auto it = files_.lower_bound(d); it != files_.end(); ++it) {
    if (it->first.compare(0, d.size(), d) != 0) break;
    size_t slash = it->first.rfind('/');
    std::string_view name(it->first.c_str() + slash + 1);
    if (hostfs::WildcardMatch(pattern, name)) out.push_back(it->first);
  }
  return out;
}

std::string Vfs::ToLocal(std::string_view path) const {
  std::string p(path);
  if (!p.empty() && p[0] == '@') p.erase(0, 1);
  std::string display = hostfs::DisplayPath(p);
  std::shared_lock<std::shared_mutex> lock(mutex_);
  for (const auto& m : mounts_) {
    if (m.memory) continue;  // (no host path)
    if (display.size() > m.display.size() && display.compare(0, m.display.size(), m.display) == 0 &&
        display[m.display.size()] == '\\') {
      std::string rel = display.substr(m.display.size() + 1);
      std::replace(rel.begin(), rel.end(), '\\', '/');
      return Normalize(m.mountPoint + rel);
    }
  }
  return Normalize(p);
}

// [supcom-fork] the version check's pieces (vfs.h)
std::vector<std::pair<std::string, std::string>> Vfs::MountList() const {
  std::vector<std::pair<std::string, std::string>> out;
  std::shared_lock<std::shared_mutex> lock(mutex_);
  for (const auto& m : mounts_)
    if (!m.memory) out.emplace_back(m.hostPath, m.mountPoint);
  return out;
}

namespace {
// 64 x 64 -> 128 bits, folded: the mixing step of HashBytes
inline uint64_t Fold(uint64_t a, uint64_t b) {
  const unsigned __int128 r = static_cast<unsigned __int128>(a) * b;
  return static_cast<uint64_t>(r) ^ static_cast<uint64_t>(r >> 64);
}
inline uint64_t Word(const unsigned char* p) {  // (little-endian, whatever the machine's own order)
  uint64_t w = 0;
  for (int i = 7; i >= 0; --i) w = (w << 8) | p[i];
  return w;
}
constexpr uint64_t kH0 = 0xa0761d6478bd642full, kH1 = 0xe7037ed1a0b428dbull, kH2 = 0x8ebc6af09c88c6e3ull;
}  // namespace

uint64_t Vfs::HashBytes(std::string_view bytes, uint64_t seed) {
  const auto* p = reinterpret_cast<const unsigned char*>(bytes.data());
  size_t n = bytes.size();
  uint64_t h = Fold(seed ^ kH0, static_cast<uint64_t>(n) ^ kH1);
  while (n >= 16) {
    h = Fold(Word(p) ^ kH1 ^ h, Word(p + 8) ^ kH2);
    p += 16, n -= 16;
  }
  unsigned char tail[16] = {};
  for (size_t i = 0; i < n; ++i) tail[i] = p[i];
  h = Fold(Word(tail) ^ kH1 ^ h, Word(tail + 8) ^ kH2 ^ static_cast<uint64_t>(n));
  return Fold(h ^ kH0, kH2);
}

namespace {
// [supcom-fork] (PR-81) The name a file's search path goes by in an identity's list of sources: an archive by the last two
// parts of its host path ("gamedata/lua.scd"); a folder by its own name and the first folder below its mount point
// the file is in ("forged alliance/units"), so a loose folder dropped into the game's own is named, not the whole game.
std::string SourceName(const std::string& hostPath, bool folder, const std::string& vpath, const std::string& mountPoint) {
  std::string host = hostPath;
  std::replace(host.begin(), host.end(), '\\', '/');
  while (host.size() > 1 && host.back() == '/') host.pop_back();
  size_t cut = std::string::npos;
  for (int parts = folder ? 1 : 2; parts > 0; --parts) {
    cut = cut == std::string::npos ? host.rfind('/') : (cut == 0 ? std::string::npos : host.rfind('/', cut - 1));
    if (cut == std::string::npos) break;
  }
  std::string name = cut == std::string::npos ? host : host.substr(cut + 1);
  if (folder && vpath.size() > mountPoint.size()) {
    const size_t slash = vpath.find('/', mountPoint.size());
    if (slash != std::string::npos) name += "/" + vpath.substr(mountPoint.size(), slash - mountPoint.size());
  }
  // [uifiles] (2026-12-27, TODO 1) the scripts' archive by its folders ("gamedata/lua.scd/sim", "/ai"; "/lua": the files of the
  // lua folder itself): it is the one most refusals name, and its name alone does not say what differs in it
  constexpr std::string_view kScripts = "/lua.scd", kLua = "/lua/";
  if (!folder && name.size() > kScripts.size() && vpath.compare(0, kLua.size(), kLua) == 0) {
    std::string end = name.substr(name.size() - kScripts.size());
    for (char& c : end) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    if (end == kScripts) {
      const size_t slash = vpath.find('/', kLua.size());
      name += "/" + (slash == std::string::npos ? std::string("lua") : vpath.substr(kLua.size(), slash - kLua.size()));
    }
  }
  return name;
}
}  // namespace

Vfs::Identity Vfs::Identify(std::string_view dir, const std::vector<std::string>& exts,
                            const std::vector<std::string>& skip, const std::atomic<bool>* stop,
                            HashCache* cache, bool (*left)(std::string_view)) const {
  Identity out;
  std::string d = Normalize(dir);
  if (d.back() != '/') d += '/';
  uint64_t h = kH2;
  // [supcom-fork] The files are listed under the lock (a memory file's and a zip entry's content known at once); a
  // folder's files are read and hashed after it, so the walk never holds the lock through the disk.
  struct Item {
    std::string path, host;  // (host: a folder's file, still to hash)
    uint64_t size = 0, content = 0;
    size_t source = 0;  // (which of `names`: the search path it is seen from)
  };
  std::vector<Item> items;
  std::vector<std::string> names;  // [supcom-fork] (PR-81) the sources' names, by first sight
  std::map<std::string, size_t> nameAt;
  {
    std::shared_lock<std::shared_mutex> lock(mutex_);
    for (auto it = files_.lower_bound(d); it != files_.end(); ++it) {
      if (stop && stop->load(std::memory_order_relaxed)) break;
      const std::string& p = it->first;
      if (p.compare(0, d.size(), d) != 0) break;
      bool skipped = false;
      for (const std::string& s : skip) skipped = skipped || p.compare(0, s.size(), s) == 0;
      if (skipped || (left && left(p))) continue;
      if (!exts.empty()) {
        const size_t dot = p.rfind('.'), slash = p.rfind('/');
        if (dot == std::string::npos || (slash != std::string::npos && dot < slash)) continue;
        const std::string_view ext(p.c_str() + dot);
        bool wanted = false;
        for (const std::string& e : exts) wanted = wanted || ext == e;
        if (!wanted) continue;
      }
      const FileRef& f = it->second;
      const MountPoint& m = mounts_[f.mount];
      Item item{p, std::string(), f.size, 0, 0};
      {
        const std::string name = m.memory ? std::string("(in memory)") : SourceName(m.hostPath, !m.zip, p, m.mountPoint);
        auto at = nameAt.emplace(name, names.size());
        if (at.second) names.push_back(name);
        item.source = at.first->second;
      }
      if (m.memory) {
        item.content = HashBytes(m.text, 1), out.bytesHashed += m.text.size();
      } else if (m.zip) {
        item.content = Fold(static_cast<uint64_t>(m.zip->Entries()[f.entry].crc32) ^ kH0, 2);
      } else {
        item.host = m.hostPath + "/" + f.relHost;
      }
      items.push_back(std::move(item));
    }
  }
  std::vector<std::pair<uint64_t, size_t>> per(names.size(), {kH2, 0});  // (each source's own fold, as `h` below)
  for (Item& item : items) {
    if (stop && stop->load(std::memory_order_relaxed)) break;
    const std::string& p = item.path;
    uint64_t content = item.content;
    if (!item.host.empty()) {
      const std::string& host = item.host;
      int64_t when = 0;
      const HashCache::Entry* kept = nullptr;
      if (cache) {  // (the file's write time: a look at its directory entry, not an open)
        std::error_code ec;
        const auto t = fs::last_write_time(fs::u8path(host), ec);
        when = ec ? 0 : static_cast<int64_t>(t.time_since_epoch().count());
        auto hit = cache->entries.find(host);
        if (when != 0 && hit != cache->entries.end() && hit->second.size == item.size && hit->second.writeTime == when)
          kept = &hit->second;
      }
      if (kept) {
        content = kept->hash, ++out.cached;
      } else if (auto bytes = hostfs::ReadFile(host)) {
        content = HashBytes(*bytes, 1), out.bytesHashed += bytes->size();
        if (cache && when != 0) cache->entries[host] = {item.size, when, content};
      }
    }
    h = Fold(h ^ HashBytes(p), kH1 ^ item.size);
    h = Fold(h ^ content, kH2);
    ++out.files;
    auto& own = per[item.source];
    own.first = Fold(own.first ^ HashBytes(p), kH1 ^ item.size);
    own.first = Fold(own.first ^ content, kH2);
    ++own.second;
  }
  for (const auto& [name, at] : nameAt)  // (name order: the same on every PC)
    if (per[at].second > 0) out.sources.push_back({name, per[at].first, per[at].second});
  out.id = h;
  return out;
}

std::string Vfs::ChunkName(std::string_view vpath) const {
  std::string p = Normalize(vpath);
  std::shared_lock<std::shared_mutex> lock(mutex_);
  auto it = files_.find(p);
  if (it == files_.end()) return "@" + p;
  const MountPoint& m = mounts_[it->second.mount];
  if (m.memory) return "@" + p;  // (no host path to show)
  std::string rel = p.substr(m.mountPoint.size());
  std::replace(rel.begin(), rel.end(), '/', '\\');
  return "@" + m.display + "\\" + rel;
}

}  // namespace moho
