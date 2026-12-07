// The processor's time in named parts of a frame, for the viewer's --timings: a part runs from
// CpuTimes::Part(name) to the next Part call (or Part(nullptr)), and each part's time is added up
// over the frame. The viewer takes the list once a frame. Off (the default): nothing is measured.
// The main thread's alone. ([tracy] In the profiler build every part is also a zone "render: <part>", render_trace.h.)
#pragma once

#include <chrono>
#include <cstdint>
#include <cstring>
#include <utility>
#include <vector>

#include "render_trace.h"

namespace render {

struct CpuTimes {
  inline static bool on = false;
  inline static std::vector<std::pair<const char*, double>> parts;  // name (a string literal), ms
  // [warmtarget] A thread other than the main one that runs a frame's code (a warm frame recorded on a world's loading
  // thread, WorldPicture::BeginMap) sets this on itself: its parts are not measured (the lists are the main thread's).
  inline static thread_local bool elsewhere = false;

  // [supcom-fork] (G3, measuring only: the host's MOHO64UI_RENDER_MEMORY) With `memoryNow` set, what the program's
  // committed memory grew or shrank by while each part ran, in MB, summed until the host takes the list
  // (`memoryParts`); "(between the parts)": from the last part of a frame to the first of the next (the simulation's
  // thread, the interface, the side passes meanwhile). The whole program's memory: other threads' too, by the time.
  inline static uint64_t (*memoryNow)() = nullptr;
  inline static std::vector<std::pair<const char*, double>> memoryParts;

  static const char* Current() { return current_; }  // (to go back to it after parts of one's own)
  static void Part(const char* name) {
    trace::Stage(name);  // [tracy] (each part a zone in the profiler, on any thread, --timings or not)
    if (!on || elsewhere) return;
    const auto now = std::chrono::steady_clock::now();
    if (current_) Add(parts, current_, std::chrono::duration<double, std::milli>(now - since_).count());
    if (memoryNow) {
      const uint64_t m = memoryNow();
      if (memorySince_) Add(memoryParts, current_ ? current_ : "(between the parts)", (static_cast<double>(m) - static_cast<double>(memorySince_)) / 1048576.0);
      memorySince_ = m;
    }
    current_ = name;
    since_ = now;
  }

 private:
  static void Add(std::vector<std::pair<const char*, double>>& list, const char* name, double ms) {
    for (auto& p : list)
      if (p.first == name || std::strcmp(p.first, name) == 0) {
        p.second += ms;
        return;
      }
    list.emplace_back(name, ms);
  }
  inline static uint64_t memorySince_ = 0;
  inline static const char* current_ = nullptr;
  inline static std::chrono::steady_clock::time_point since_;
};

}  // namespace render
