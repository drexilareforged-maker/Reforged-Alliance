// The simulation's own heap (replayseek2, 2026-12-21): one block of address space, an allocator whose whole state lies
// inside it, so that "the simulation as it was at beat N" is a copy of that block and nothing else, and a jump back of a
// replay can put it back (ui/app/save_points.h).
//
// Only a replay's viewing uses it: a Sim made while a Region exists, on a thread with Scope(true), takes all its memory
// from it (the program's operator new, ui/app/sim_heap_new.cpp, and the Lua state's allocator, third_party/lua/lmem.c).
// Live play, the scan's sim and every other program (the engine's headless one, the viewer) never make a Region: every
// function here is then not called, and Contains() is false.
//
// Rules the simulation's memory must keep for a copy of it to be a copy: everything the sim's state points to is inside
// the block, or never changes (the file system, the code, the blueprints' static tables); nothing outside points to
// the inside that must outlive a restore. save_points.cpp's Validate looks for both kinds of strays.
#pragma once
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <malloc.h>
#include <new>
#include <string>
#include <vector>

namespace moho::simheap {

constexpr size_t kPage = 4096;

// The block in use (0 / 0 without one): the inline test every operator delete makes.
extern uintptr_t g_base;
extern size_t g_span;
inline bool Contains(const void* p) { return reinterpret_cast<uintptr_t>(p) - g_base < g_span; }

// This thread's allocations (new, a Lua state made now) go to the block. Set by Scope.
inline thread_local bool tl_on = false;
// This thread has run with tl_on set: it is one of the block's sim's threads (the scratch it keeps is the block's concern
// at a restore; another sim's threads, the scan's, are not: ForgetScratch).
inline thread_local bool tl_simThread = false;
void NoteSimThread();
class Scope {
 public:
  explicit Scope(bool on) : was_(tl_on) {
    tl_on = on;
    if (on && !tl_simThread) NoteSimThread();
  }
  ~Scope() { tl_on = was_; }
  Scope(const Scope&) = delete;
  Scope& operator=(const Scope&) = delete;

 private:
  bool was_;
};

// Scratch that a thread keeps from beat to beat (a static or thread_local container, its buffer kept for the next use)
// lives outside the block's state: a restore puts the block back to a time when the buffer was not what it is now.
// Such a container is declared as Scratch<std::vector<T>> (a std::vector in every other way). Every one is on a list;
// ForgetScratch() (called at a restore, and before the block is given back, with every sim thread at rest) makes each
// empty again WITHOUT freeing its buffer (the block's own record of that memory is what the restore puts back). Its
// contents are scratch, cleared before use, so nothing is lost; a buffer it had outside the block is left (small, once
// per restore). Not for a container that holds anything between beats that the sim needs.
void RegisterScratch(void* self, void (*forget)(void*));
void UnregisterScratch(void* self);
void ForgetScratch(unsigned* forgot = nullptr, unsigned* skipped = nullptr);
template <class V>
class Scratch : public V {
 public:
  Scratch() { RegisterScratch(this, &Forget); }
  ~Scratch() { UnregisterScratch(this); }
  Scratch(const Scratch&) = delete;
  using V::operator=;

 private:
  static void Forget(void* self) { new (static_cast<V*>(static_cast<Scratch*>(self))) V(); }
};

// A container that is an allocator-aware std one but must take its memory from the C runtime (a thread's cache of
// something, as an unordered_map): the block never has it.
// (aligned memory from the C runtime: Windows has its own pair; elsewhere aligned_alloc, whose size must be a multiple of the alignment, and free)
inline void* OutAligned(size_t n, size_t align) {
#if defined(_WIN32)
  return _aligned_malloc(n, align);
#else
  return std::aligned_alloc(align, (n + align - 1) / align * align);
#endif
}
inline void OutAlignedFree(void* p) {
#if defined(_WIN32)
  _aligned_free(p);
#else
  std::free(p);
#endif
}
template <class T>
struct OutAlloc {
  using value_type = T;
  OutAlloc() noexcept = default;
  template <class U>
  OutAlloc(const OutAlloc<U>&) noexcept {}
  T* allocate(size_t n) {
    void* p = alignof(T) > 16 ? OutAligned(n * sizeof(T), alignof(T)) : std::malloc(n * sizeof(T));
    if (!p) throw std::bad_alloc();
    return static_cast<T*>(p);
  }
  void deallocate(T* p, size_t) noexcept {
    if constexpr (alignof(T) > 16) OutAlignedFree(p);
    else std::free(p);
  }
  template <class U>
  bool operator==(const OutAlloc<U>&) const noexcept { return true; }
  template <class U>
  bool operator!=(const OutAlloc<U>&) const noexcept { return false; }
};

// Make the block: `reserve` bytes of address space (committed as it is used). False: none (not Windows, no room).
// One at a time; Destroy gives it back (everything made in it must be gone, or never used again).
bool Create(size_t reserve);
void Destroy();
bool Active();

// nullptr when the block is full (the caller then takes memory from elsewhere and the block is marked tainted).
void* Alloc(size_t n);
void* AllocAligned(size_t n, size_t align);
void Free(void* p);
void* Realloc(void* p, size_t n);  // p null: Alloc. Copies and frees in the block.
size_t UsableSize(const void* p);
bool Tainted();  // something that should have been in the block was not: no save point may be taken or used

struct Stats {
  size_t reserved = 0, committed = 0, usedBytes = 0;  // usedBytes: the extent a copy must hold (meta + pages in use)
  uint64_t allocs = 0, frees = 0;
  size_t liveBytes = 0;  // block bytes handed out (size classes' sizes)
  size_t pagesTop = 0, freePages = 0;
};
Stats GetStats();
// The block (offset from Base() and size) that holds p, for a report; false for a free or unknown place.
bool BlockOf(const void* p, size_t* start, size_t* size);

// The extent a copy of the block must hold: [0, UsedBytes()) from Base(). Rounded up to whole pages.
const uint8_t* Base();
size_t UsedBytes();
// A copy brought back: the committed size is raised if the copy is longer than what is committed now. The lock word is
// cleared. Call with no thread inside the block's allocator.
void AfterRestore();
// The allocator at rest: no thread may be in Alloc / Free (the caller's rule); returns false if the lock is held.
bool AtRest();
// After a copy is put back: what the block had committed beyond the copy's extent (untouched when the copy was taken, so
// zero as the system gave it) is made zero again; the run from the copy then finds it as the first run did.
void ZeroBeyond(size_t from);

// What a host takes out of the simulation (an event list the host then holds for as long as it likes) must not hold
// the block's memory: a restore would take it from under the host. A simulation outside the block: the lists are
// swapped as ever. In the block: copied into the host's own memory, the simulation's list emptied (its room kept).
template <class V>
void HandOut(V& from, V* out) {
  if (!Contains(&from)) {
    out->clear();
    out->swap(from);
    return;
  }
  Scope off(false);
  out->assign(from.begin(), from.end());
  from.clear();
}

}  // namespace moho::simheap

extern "C" {
// For the Lua library (third_party/lua/lmem.c, C): weak there, so builds without this file still link.
int moho_simheap_tl_on(void);
int moho_simheap_contains(const void* p);
void* moho_simheap_realloc(void* p, size_t n);
void moho_simheap_free(void* p);
}
