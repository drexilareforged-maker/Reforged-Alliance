#include "core/vfs.h"

#include <algorithm>
#include <filesystem>

#include "core/hostfs.h"
#include "core/log.h"

namespace fs = std::filesystem;

namespace moho {

std::string Vfs::Normalize(std::string_view path) {
  std::string clean = hostfs::CleanPath(path);
  clean = hostfs::ToLower(clean);
  if (clean.empty() || clean[0] != '/') clean.insert(clean.begin(), '/');
  return clean;
}

void Vfs::AddFile(const std::string& vpath, FileRef ref) {
  if (files_.count(vpath)) return;  // an earlier search path already provides it
  files_.emplace(vpath, std::move(ref));
  // Register parent directories.
  size_t p = vpath.rfind('/');
  while (p != std::string::npos && p > 0) {
    std::string dir = vpath.substr(0, p);
    if (!dirs_.insert(dir).second) break;
    p = dir.rfind('/');
  }
}

bool Vfs::Mount(const std::string& hostPath, const std::string& mountPoint, bool quiet) {
  std::string resolved = hostfs::Resolve(hostPath);
  std::string mp = Normalize(mountPoint);
  if (mp.back() != '/') mp += '/';
  std::string display = hostfs::DisplayPath(hostPath);
  if (resolved.empty()) return false;
  if (!quiet) Logf(LogLevel::Info, "DISK: AddSearchPath: '%s', mounted as '%s'", display.c_str(), mp.c_str());
  MountPoint m;
  m.display = display;
  m.hostPath = resolved;
  m.mountPoint = mp;
  uint32_t idx = static_cast<uint32_t>(mounts_.size());
  std::error_code ec;
  if (fs::is_directory(fs::u8path(resolved), ec)) {
    mounts_.push_back(std::move(m));
    std::vector<std::pair<std::string, FileRef>> found;
    // A file's path below the folder: the walk hands out every path as the folder's own path plus the names below
    // it, so the part after the folder is the answer. fs::relative gives the same names but looks both paths up on
    // the disk first (it opened the file and the folder once per file: most of the time of mounting the mod
    // folders). It stays as the fallback for a path that does not start with the folder's.
    const fs::path root = fs::u8path(resolved);
    for (auto it = fs::recursive_directory_iterator(root, fs::directory_options::skip_permission_denied, ec);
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
    for (auto& f : found) AddFile(f.first, std::move(f.second));
    if (mp != "/") dirs_.insert(mp.substr(0, mp.size() - 1));
    return true;
  }
  m.zip = ZipArchive::Open(resolved);
  if (!m.zip) {
    if (!quiet) Logf(LogLevel::Warning, "DISK: unable to open archive '%s'", display.c_str());
    return false;
  }
  mounts_.push_back(std::move(m));
  const auto& entries = mounts_.back().zip->Entries();
  for (uint32_t i = 0; i < entries.size(); ++i) {
    if (entries[i].isDirectory) continue;
    FileRef ref;
    ref.mount = idx;
    ref.entry = i;
    ref.size = entries[i].size;
    AddFile(Normalize(mp + entries[i].name), std::move(ref));
  }
  if (mp != "/") dirs_.insert(mp.substr(0, mp.size() - 1));
  return true;
}

bool Vfs::MountMemoryFile(std::string_view vpath, std::string text) {
  const std::string p = Normalize(vpath);
  if (files_.count(p)) return false;  // an earlier search path provides it: this one would not be seen
  Logf(LogLevel::Info, "DISK: AddSearchPath: a file in memory, mounted as '%s'", p.c_str());
  MountPoint m;
  m.mountPoint = p.substr(0, p.rfind('/') + 1);
  m.memory = true;
  m.text = std::move(text);
  FileRef ref;
  ref.mount = static_cast<uint32_t>(mounts_.size());
  ref.size = m.text.size();
  mounts_.push_back(std::move(m));
  AddFile(p, std::move(ref));
  return true;
}

bool Vfs::SetMemoryFile(std::string_view vpath, std::string text) {
  auto it = files_.find(Normalize(vpath));
  if (it == files_.end() || !mounts_[it->second.mount].memory) return false;
  it->second.size = text.size();
  mounts_[it->second.mount].text = std::move(text);
  return true;
}

namespace {
// The original resolves only rooted virtual paths: "mods/x/y.sca" is not found.
bool IsRooted(std::string_view p) { return !p.empty() && (p[0] == '/' || p[0] == '\\'); }
}  // namespace

bool Vfs::Exists(std::string_view vpath) const {
  if (!IsRooted(vpath)) return false;
  std::string p = Normalize(vpath);
  return files_.count(p) || dirs_.count(p);
}

bool Vfs::IsFolder(std::string_view vpath) const { return dirs_.count(Normalize(vpath)) > 0; }

std::optional<Vfs::FileInfo> Vfs::GetFileInfo(std::string_view vpath) const {
  if (!IsRooted(vpath)) return std::nullopt;
  std::string p = Normalize(vpath);
  FileInfo info;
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
  auto it = files_.find(Normalize(vpath));
  if (it == files_.end()) return std::nullopt;
  const MountPoint& m = mounts_[it->second.mount];
  if (m.memory) return m.text;
  if (m.zip) return m.zip->Read(m.zip->Entries()[it->second.entry]);
  return hostfs::ReadFile(m.hostPath + "/" + it->second.relHost);
}

std::vector<std::string> Vfs::FindFiles(std::string_view dir, std::string_view pattern) const {
  std::vector<std::string> out;
  std::string d = Normalize(dir);
  if (d.back() != '/') d += '/';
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

Vfs::Identity Vfs::Identify(std::string_view dir, const std::vector<std::string>& exts,
                            const std::vector<std::string>& skip, const std::atomic<bool>* stop,
                            HashCache* cache) const {
  Identity out;
  std::string d = Normalize(dir);
  if (d.back() != '/') d += '/';
  uint64_t h = kH2;
  for (auto it = files_.lower_bound(d); it != files_.end(); ++it) {
    if (stop && stop->load(std::memory_order_relaxed)) break;
    const std::string& p = it->first;
    if (p.compare(0, d.size(), d) != 0) break;
    bool skipped = false;
    for (const std::string& s : skip) skipped = skipped || p.compare(0, s.size(), s) == 0;
    if (skipped) continue;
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
    uint64_t content = 0;
    if (m.memory) {
      content = HashBytes(m.text, 1), out.bytesHashed += m.text.size();
    } else if (m.zip) {
      content = Fold(static_cast<uint64_t>(m.zip->Entries()[f.entry].crc32) ^ kH0, 2);
    } else {
      const std::string host = m.hostPath + "/" + f.relHost;
      int64_t when = 0;
      const HashCache::Entry* kept = nullptr;
      if (cache) {  // (the file's write time: a look at its directory entry, not an open)
        std::error_code ec;
        const auto t = fs::last_write_time(fs::u8path(host), ec);
        when = ec ? 0 : static_cast<int64_t>(t.time_since_epoch().count());
        auto hit = cache->entries.find(host);
        if (when != 0 && hit != cache->entries.end() && hit->second.size == f.size && hit->second.writeTime == when)
          kept = &hit->second;
      }
      if (kept) {
        content = kept->hash, ++out.cached;
      } else if (auto bytes = hostfs::ReadFile(host)) {
        content = HashBytes(*bytes, 1), out.bytesHashed += bytes->size();
        if (cache && when != 0) cache->entries[host] = {f.size, when, content};
      }
    }
    h = Fold(h ^ HashBytes(p), kH1 ^ f.size);
    h = Fold(h ^ content, kH2);
    ++out.files;
  }
  out.id = h;
  return out;
}

std::string Vfs::ChunkName(std::string_view vpath) const {
  std::string p = Normalize(vpath);
  auto it = files_.find(p);
  if (it == files_.end()) return "@" + p;
  const MountPoint& m = mounts_[it->second.mount];
  if (m.memory) return "@" + p;  // (no host path to show)
  std::string rel = p.substr(m.mountPoint.size());
  std::replace(rel.begin(), rel.end(), '/', '\\');
  return "@" + m.display + "\\" + rel;
}

}  // namespace moho
