// The game's virtual file system ("DISK" in the original): an ordered list of search paths,
// each a host directory or a zip archive mounted at a virtual directory. Virtual paths are
// lower case with forward slashes ("/lua/system/blueprints.lua"). When several search paths
// hold the same virtual file, the one mounted first wins.
// [supcom-fork] (2026-12-11, maps added while the game runs) Every call may come from any thread: the ones that
// change the search paths or their files (Mount, MountMemoryFile, SetMemoryFile, Rescan) hold the lock alone, the
// others share it. No call holds the lock while it calls anything that could come back into this class (the log
// and the host's file calls only), and none takes it twice: the public calls lock, the private ones below
// (AddFile, ListFolder) never do and are only called with the lock held.
#pragma once
#include <atomic>
#include <cstdint>
#include <map>
#include <memory>
#include <optional>
#include <set>
#include <shared_mutex>
#include <string>
#include <string_view>
#include <vector>

#include "core/zip.h"

namespace moho {

class Vfs {
 public:
  struct FileInfo {
    bool isFolder = false;
    bool isReadOnly = false;
    uint64_t size = 0;
    int64_t writeTime = 0;
  };

  // Normalize a virtual path: lower case, '/', "." and ".." collapsed, leading '/'.
  static std::string Normalize(std::string_view path);

  // Add a search path. hostPath is a directory or an archive; mountPoint is a virtual dir.
  // Returns false when the host path does not exist. [supcom-fork] quiet: without the log's line (a copy of mounts
  // the log has already named).
  bool Mount(const std::string& hostPath, const std::string& mountPoint, bool quiet = false);

  // [supcom-fork] The search paths as mounted, in order (host path, mount point), the files kept in memory left out:
  // to mount the same again in a copy of one's own (ui/user/identity.cpp reads that copy on a thread of its own).
  std::vector<std::pair<std::string, std::string>> MountList() const;

  // [supcom-fork] What the game reads under `dir`, as one number: for each file that is seen there (the first search
  // path's), in path order, its virtual path, its size and its bytes' identity: a zip entry's CRC-32 from its
  // archive's directory (nothing unpacked), a folder's file and a memory file hashed (HashBytes). Only the files
  // whose extension is one of `exts` (".lua"; empty: all), and none below a folder of `skip` ("/maps/"). Two PCs
  // that see the same files get the same number, wherever on their disks the files are. `stop` (when given) ends
  // the walk early, its result then incomplete.
  struct Identity {
    uint64_t id = 0;
    size_t files = 0;
    uint64_t bytesHashed = 0;  // (of folders' and memory files; zip entries cost nothing)
    size_t cached = 0;         // (folders' files whose hash the cache had)
    // [supcom-fork] (2026-12-18, PR-81) The same files again, split by the search path each one is seen from: one
    // entry per archive ("gamedata/lua.scd": its last two path parts) and per top folder of a folder search path
    // ("Forged Alliance/units"), in name order, each with the same kind of number over its own files. Two PCs whose
    // `id` differs can then be told which source differs, or is on one side only (ui/data/lua/identity_diff.lua).
    struct Source {
      std::string name;
      uint64_t id = 0;
      size_t files = 0;
    };
    std::vector<Source> sources;
  };
  // A folder file's hash kept from one run to the next, by its host path, while its size and write time stay.
  struct HashCache {
    struct Entry {
      uint64_t size = 0;
      int64_t writeTime = 0;
      uint64_t hash = 0;
    };
    std::map<std::string, Entry> entries;
  };
  // ([uifiles] `left`: a file it says yes to is left out, by its path)
  Identity Identify(std::string_view dir, const std::vector<std::string>& exts, const std::vector<std::string>& skip,
                    const std::atomic<bool>* stop = nullptr, HashCache* cache = nullptr, bool (*left)(std::string_view) = nullptr) const;
  // [supcom-fork] A 64-bit hash of bytes (not cryptographic: it tells copies apart, it does not guard against
  // someone making two files alike on purpose).
  static uint64_t HashBytes(std::string_view bytes, uint64_t seed = 0);

  // Add a search path that holds one file, `vpath`, whose bytes the host keeps in memory: nothing is written to
  // disk, so programs running side by side each see their own. It takes its place in the search order as Mount
  // does: mounted before the init file's paths, it wins over a file of the same path in them, and the other files
  // of their folder stay visible. Returns false when an earlier search path already provides `vpath`.
  bool MountMemoryFile(std::string_view vpath, std::string text);
  // Replace the bytes of a file MountMemoryFile mounted; false when `vpath` is no such file. ([supcom-fork]
  // 2026-12-11: another thread may now read it meanwhile: it reads the old bytes or the new.)
  bool SetMemoryFile(std::string_view vpath, std::string text);

  // [supcom-fork] (2026-12-26, TODO 113) The file `from` seen under the path `to` too, its bytes where they are (nothing is
  // read or copied). False when there is no `from`, or when `to` is a file already: that one stays.
  bool Share(std::string_view from, std::string_view to);

  // [supcom-fork] (2026-12-11, maps added while the game runs) Look at the files under the virtual folder `dir`
  // ("/maps/") again: what each search path has there now, in the search paths' order, as if they had all been
  // mounted again (a folder's files read from the disk again; an archive's and a memory file's as they were). A file
  // added to a mounted folder since is seen, one taken away is not, and nothing outside `dir` changes. Returns how
  // many virtual paths under `dir` came or went (0: the same files as before).
  size_t Rescan(std::string_view dir);

  bool Exists(std::string_view vpath) const;
  bool IsFolder(std::string_view vpath) const;
  std::optional<FileInfo> GetFileInfo(std::string_view vpath) const;
  std::optional<std::string> ReadFile(std::string_view vpath) const;

  // All files under `dir` (recursively) whose name matches `pattern`, sorted.
  std::vector<std::string> FindFiles(std::string_view dir, std::string_view pattern) const;

  // Host path -> virtual path ("DiskToLocal"). Virtual paths are returned normalized.
  std::string ToLocal(std::string_view sysOrLocalPath) const;

  // The chunk name the original gives a script: "@" + display host path of the file.
  std::string ChunkName(std::string_view vpath) const;

  size_t MountCount() const;
  size_t FileCount() const;

 private:
  struct MountPoint {
    std::string display;     // "c:\users\...\lua.nx2" (empty for a memory file)
    std::string hostPath;    // resolved host path
    std::string mountPoint;  // "/" or "/mods/x/"
    std::unique_ptr<ZipArchive> zip;
    bool memory = false;     // MountMemoryFile: the one file's bytes are `text`
    std::string text;
    std::string file;        // [supcom-fork] (a memory file's own virtual path: Rescan)
  };
  struct FileRef {
    uint32_t mount = 0;
    uint32_t entry = 0;   // zip entry index (archives)
    std::string relHost;  // relative host path (directories), original case
    uint64_t size = 0;
    int64_t writeTime = 0;
  };
  std::vector<MountPoint> mounts_;
  std::map<std::string, FileRef> files_;  // first mount wins
  std::set<std::string> dirs_;
  mutable std::shared_mutex mutex_;  // [supcom-fork] (the three above; see the top of this file)

  // (both only with mutex_ held alone, and neither takes it)
  // False: the path lies in a closed folder (vfs.cpp kClosedFolders) that is another search path's, so it is not added.
  bool AddFile(const std::string& vpath, FileRef ref);
  // The files of the folder mount `idx` (its host folder `root`, mounted at `mp`) below `start` (root or a folder in
  // it), each with its virtual path, sorted by it: Mount's walk, which Rescan makes again.
  static std::vector<std::pair<std::string, FileRef>> ListFolder(const std::string& root, const std::string& start,
                                                                 uint32_t idx, const std::string& mp);
};

}  // namespace moho
