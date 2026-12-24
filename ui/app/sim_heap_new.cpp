// The interface program's global operator new and delete (replayseek2): the C runtime's malloc for everything, as the
// standard library's default does, except that a thread inside simheap::Scope(true) takes its memory from the
// simulation's block (core/sim_heap.h) while one exists, and a delete of a pointer inside the block goes back there.
// Without a block (live play, every game but a replay's viewing) the only extra cost is one test of a thread-local flag
// per new and one range test per delete.
#include <cstdlib>
#include <malloc.h>
#include <new>

#include "core/sim_heap.h"

#if defined(_WIN32)
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstdio>
#endif

// MOHO64UI_SPTRACK=1 (a test): every allocation made outside the block while a block exists is noted with its callers,
// until it is freed, so that Validate can say who made the memory a block object owns. Windows only, as the save points are.
#if defined(_WIN32)
namespace {
struct TrackEntry {
  uintptr_t p;
  uint32_t fr[10];
  uint32_t pad[2];
};
constexpr size_t kTrackSlots = size_t{1} << 23;
TrackEntry* g_track = nullptr;
bool g_trackOn = false;
SRWLOCK g_trackLock = SRWLOCK_INIT;
thread_local bool tl_tracking = false;
bool TrackWanted() {
  static const bool on = [] {
    if (!std::getenv("MOHO64UI_SPTRACK")) return false;
    g_track = static_cast<TrackEntry*>(VirtualAlloc(nullptr, kTrackSlots * sizeof(TrackEntry), MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE));
    g_trackOn = g_track != nullptr;
    return g_trackOn;
  }();
  return on;
}
const bool g_trackInit = TrackWanted();
inline size_t Slot(uintptr_t p) { return static_cast<size_t>((p >> 4) * 0x9E3779B97F4A7C15ull >> 41) & (kTrackSlots - 1); }
void TrackAdd(void* p) {
  if (!p || tl_tracking || !moho::simheap::Active()) return;
  tl_tracking = true;
  void* fr[10];
  const USHORT n = CaptureStackBackTrace(2, 10, fr, nullptr);
  const uintptr_t base = reinterpret_cast<uintptr_t>(GetModuleHandleW(nullptr));
  AcquireSRWLockExclusive(&g_trackLock);
  size_t i = Slot(reinterpret_cast<uintptr_t>(p));
  for (size_t k = 0; k < 4096; ++k, i = (i + 1) & (kTrackSlots - 1)) {
    TrackEntry& e = g_track[i];
    if (e.p == 0 || e.p == 1 || e.p == reinterpret_cast<uintptr_t>(p)) {
      e.p = reinterpret_cast<uintptr_t>(p);
      for (int j = 0; j < 10; ++j) e.fr[j] = j < n ? static_cast<uint32_t>(reinterpret_cast<uintptr_t>(fr[j]) - base) : 0;
      break;
    }
  }
  ReleaseSRWLockExclusive(&g_trackLock);
  tl_tracking = false;
}
void TrackRemove(void* p) {
  AcquireSRWLockExclusive(&g_trackLock);
  size_t i = Slot(reinterpret_cast<uintptr_t>(p));
  for (size_t k = 0; k < 4096; ++k, i = (i + 1) & (kTrackSlots - 1)) {
    TrackEntry& e = g_track[i];
    if (e.p == 0) break;
    if (e.p == reinterpret_cast<uintptr_t>(p)) {
      e.p = 1;  // (a tombstone)
      break;
    }
  }
  ReleaseSRWLockExclusive(&g_trackLock);
}
}  // namespace
bool SimHeapTrackOn() { return g_trackOn; }
// Every live object made outside the block (MOHO64UI_SPTRACK): fn(pointer, callers).
void SimHeapTrackEach(void (*fn)(void* ctx, uintptr_t p, const uint32_t* frames), void* ctx) {
  if (!g_trackOn) return;
  struct Copy {
    uintptr_t p;
    uint32_t fr[10];
  };
  size_t n = 0;
  AcquireSRWLockShared(&g_trackLock);
  for (size_t i = 0; i < kTrackSlots; ++i)
    if (g_track[i].p > 1) ++n;
  Copy* all = static_cast<Copy*>(VirtualAlloc(nullptr, (n + 1) * sizeof(Copy), MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE));
  size_t k = 0;
  if (all)
    for (size_t i = 0; i < kTrackSlots && k < n; ++i)
      if (g_track[i].p > 1) {
        all[k].p = g_track[i].p;
        for (int j = 0; j < 10; ++j) all[k].fr[j] = g_track[i].fr[j];
        ++k;
      }
  ReleaseSRWLockShared(&g_trackLock);
  tl_tracking = true;  // (what the walk makes is not tracked)
  for (size_t i = 0; i < k; ++i) fn(ctx, all[i].p, all[i].fr);
  tl_tracking = false;
  if (all) VirtualFree(all, 0, MEM_RELEASE);
}
bool SimHeapTrackLookup(const void* p, uint32_t* frames) {
  if (!g_trackOn) return false;
  AcquireSRWLockShared(&g_trackLock);
  bool found = false;
  size_t i = Slot(reinterpret_cast<uintptr_t>(p));
  for (size_t k = 0; k < 4096; ++k, i = (i + 1) & (kTrackSlots - 1)) {
    const TrackEntry& e = g_track[i];
    if (e.p == 0) break;
    if (e.p == reinterpret_cast<uintptr_t>(p)) {
      for (int j = 0; j < 10; ++j) frames[j] = e.fr[j];
      found = true;
      break;
    }
  }
  ReleaseSRWLockShared(&g_trackLock);
  return found;
}
#else
bool SimHeapTrackOn() { return false; }
void SimHeapTrackEach(void (*)(void*, uintptr_t, const uint32_t*), void*) {}
bool SimHeapTrackLookup(const void*, uint32_t*) { return false; }
#endif

namespace {
// MOHO64UI_SPDEL=<file>: a test's check of every delete that is not the block's: the pointer must be one the process
// heap knows; the first that is not is written (with the callers) and the program stops there.
#if defined(_WIN32)
const char* DelCheckFile() {
  static const char* f = std::getenv("MOHO64UI_SPDEL");
  return f;
}
void CheckForeign(void* p) {
  if (HeapValidate(GetProcessHeap(), 0, p)) return;
  void* fr[24];
  const USHORT n = CaptureStackBackTrace(1, 24, fr, nullptr);
  if (FILE* f = std::fopen(DelCheckFile(), "ab")) {
    std::fprintf(f, "delete of %p: not a process heap block (block %p..+%zu); callers (image +):", p, reinterpret_cast<void*>(moho::simheap::g_base), moho::simheap::g_span);
    const uintptr_t base = reinterpret_cast<uintptr_t>(GetModuleHandleW(nullptr));
    for (USHORT i = 0; i < n; ++i) std::fprintf(f, " %zx", reinterpret_cast<uintptr_t>(fr[i]) - base);
    std::fprintf(f, "\n");
    std::fclose(f);
  }
  TerminateProcess(GetCurrentProcess(), 99);
}
#endif
inline void* Take(size_t n) {
  if (moho::simheap::tl_on) {
    if (void* p = moho::simheap::Alloc(n)) return p;
  }
  void* p = std::malloc(n ? n : 1);
#if defined(_WIN32)
  if (g_trackOn) TrackAdd(p);
#endif
  return p;
}
inline void* TakeAligned(size_t n, size_t align) {
  if (moho::simheap::tl_on) {
    if (void* p = moho::simheap::AllocAligned(n, align)) return p;
  }
  return moho::simheap::OutAligned(n ? n : 1, align);
}
inline void Give(void* p) {
  if (!p) return;
  if (moho::simheap::Contains(p)) moho::simheap::Free(p);
  else {
#if defined(_WIN32)
    if (DelCheckFile()) CheckForeign(p);
    if (g_trackOn) TrackRemove(p);
#endif
    std::free(p);
  }
}
inline void GiveAligned(void* p) {
  if (!p) return;
  if (moho::simheap::Contains(p)) moho::simheap::Free(p);
  else moho::simheap::OutAlignedFree(p);
}
}  // namespace

void* operator new(size_t n) {
  for (;;) {
    if (void* p = Take(n)) return p;
    std::new_handler h = std::get_new_handler();
    if (!h) throw std::bad_alloc();
    h();
  }
}
void* operator new[](size_t n) { return operator new(n); }
void* operator new(size_t n, const std::nothrow_t&) noexcept { return Take(n); }
void* operator new[](size_t n, const std::nothrow_t&) noexcept { return Take(n); }
void* operator new(size_t n, std::align_val_t a) {
  for (;;) {
    if (void* p = TakeAligned(n, static_cast<size_t>(a))) return p;
    std::new_handler h = std::get_new_handler();
    if (!h) throw std::bad_alloc();
    h();
  }
}
void* operator new[](size_t n, std::align_val_t a) { return operator new(n, a); }
void* operator new(size_t n, std::align_val_t a, const std::nothrow_t&) noexcept { return TakeAligned(n, static_cast<size_t>(a)); }
void* operator new[](size_t n, std::align_val_t a, const std::nothrow_t&) noexcept { return TakeAligned(n, static_cast<size_t>(a)); }

void operator delete(void* p) noexcept { Give(p); }
void operator delete[](void* p) noexcept { Give(p); }
void operator delete(void* p, size_t) noexcept { Give(p); }
void operator delete[](void* p, size_t) noexcept { Give(p); }
void operator delete(void* p, const std::nothrow_t&) noexcept { Give(p); }
void operator delete[](void* p, const std::nothrow_t&) noexcept { Give(p); }
void operator delete(void* p, std::align_val_t) noexcept { GiveAligned(p); }
void operator delete[](void* p, std::align_val_t) noexcept { GiveAligned(p); }
void operator delete(void* p, size_t, std::align_val_t) noexcept { GiveAligned(p); }
void operator delete[](void* p, size_t, std::align_val_t) noexcept { GiveAligned(p); }
void operator delete(void* p, std::align_val_t, const std::nothrow_t&) noexcept { GiveAligned(p); }
void operator delete[](void* p, std::align_val_t, const std::nothrow_t&) noexcept { GiveAligned(p); }
