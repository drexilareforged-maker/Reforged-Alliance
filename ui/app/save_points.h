// Save points of a replay's simulation (replayseek2, 2026-12-21): copies of the simulation's own block
// (core/sim_heap.h) taken while the replay plays, and put back at a jump back, so that the replay need not be played
// again from its first beat. A copy is kept as a table of pages (4096 bytes): a page that did not change since the
// copy before it is the same stored page; a changed one is stored compressed (LZ4's block format, written here).
//
// Everything runs on the thread that calls it, at a beat's end (no beat running: the simulation at rest), using a few
// helper threads of its own meanwhile.
#pragma once
#include <cstdint>
#include <memory>
#include <string>
#include <utility>
#include <vector>

namespace moho {
class CommandStream;
}

namespace moho::ui {

class SavePoints {
 public:
  struct Point {
    uint32_t tick = 0;
    size_t usedBytes = 0;
    std::vector<uint32_t> ref;   // per page: the stored page (index into blobs)
    std::vector<uint64_t> hash;  // per page
    std::unique_ptr<CommandStream> stream;  // the replay's stream where it was (its copy, for the host to put back)
    size_t newPages = 0, newBytes = 0;      // stored by this point alone
    // the words of the program's writable data that pointed into the block when the copy was taken (address, value): what
    // Restore checks, so that no static is left holding block memory the copy does not have (a container a beat made
    // after it, a lazily made cache): such a restore is refused, and the replay is played from the start instead
    std::vector<std::pair<uintptr_t, uintptr_t>> statics;
    double captureMs = 0;
  };

  SavePoints();
  ~SavePoints();

  // Take a copy of the block now. Returns false (and says why) when it cannot be taken exactly: the block's allocator
  // has been full, or a Validate problem was asked to stop it.
  bool Capture(uint32_t tick, const CommandStream* stream, std::string* why);
  // Put the copy `index` back: the block is as it was then (in place: every pointer into it is valid again).
  bool Restore(size_t index, std::string* why, bool verify = false);
  // The latest copy at or before `tick`; -1 when none.
  int Nearest(uint32_t tick) const;
  const Point& point(size_t i) const { return *points_[i]; }
  size_t count() const { return points_.size(); }
  // Drop a copy (its pages that no other copy uses are freed).
  void Drop(size_t index);
  // Drop copies (the ones with the smallest gap to their neighbours first; the first and the last stay) until the pages
  // and tables held are within `budget` bytes, or only two are left. Returns how many went.
  size_t Thin(size_t budget);
  // The machine's memory now (bytes; 0 when it cannot be read).
  static void Memory(size_t* total, size_t* available);

  size_t storedBytes() const { return storedBytes_; }  // compressed pages held now
  size_t tableBytes() const;                           // the copies' page tables
  struct Last {
    double hashMs = 0, storeMs = 0, restoreMs = 0, restoreHashMs = 0;
    size_t pages = 0, changed = 0, restored = 0, badPacks = 0, wrongAfter = 0;
  } last;

  // A look for what a copy would get wrong: words in the block that point outside it (to memory that a restore does not
  // put back) and words in the program's writable data and this thread's thread-locals that point into it (what a
  // restore leaves behind). Returns the number of findings; `report` gets their description.
  static int Validate(std::string* report, int maxLines = 60);
  // A test's look: the pages' hashes of the block now (one per page of its extent), and the pages two such lists differ in.
  static void HashAll(std::vector<uint64_t>* out);
  static std::string DiffReport(const std::vector<uint64_t>& a, const std::vector<uint64_t>& b, int maxLines = 40);

 private:
  struct Blob {
    uint8_t* data = nullptr;
    uint32_t stored = 0;  // bytes in data
    uint32_t refs = 0;
    uint8_t mode = 0;     // 0 the raw page; 1 an LZ4 block; 2 an LZ4 block of the xor with the page stored as `base`
    uint32_t base = UINT32_MAX;
    uint32_t gen = 0;     // the copy it was stored with (seq_)
  };
  static void StaticWords(std::vector<std::pair<uintptr_t, uintptr_t>>* out);
  uint32_t NewBlob(const uint8_t* page, std::vector<uint8_t>& scratch);
  void ReleaseBlob(uint32_t i);
  std::vector<std::unique_ptr<Point>> points_;
  std::vector<Blob> blobs_;
  std::vector<uint32_t> freeBlobs_;
  size_t storedBytes_ = 0;
  uint32_t seq_ = 0;
};

}  // namespace moho::ui
