// [fsrmarks] What the interface lays into the scene before the temporal upscaler (FSR 3) enlarges it - the brackets round a
// selected unit, the see-through building at the cursor, the lines of a building's site - moves over ground that stands
// still, so it has no motion vectors of its own, and the upscaler's locks on thin bright pixels kept dots of it where it
// had been (Discord, 2027-01-01; the range rings had the same fault: Ranges::Mark). Here each thing's place is noted
// every frame; those that moved, came or went since the frame before go into the upscaler's transparency and composition
// mask (Post::Composition's pass, R8), where they are and where they were. What stands still is not marked, wherever the
// camera goes: marked, its edge flickered with the jitter.
#pragma once
#include <array>
#include <cstdint>
#include <vector>

#include "gfx.h"
#include "linalg.h"
#include "view.h"

namespace render {

class OverlayMarks {
 public:
  explicit OverlayMarks(gfx::Device* device) : device_(device) {}

  // Once a frame, before anything is noted; `on` while the upscaler runs. Off: nothing is kept and nothing is drawn.
  void Begin(bool on);
  // Not for this drawing (a side picture, a photo): nothing noted, what is kept of the frame before stays.
  void Pause() { on_ = false; }
  bool On() const { return on_; }
  // A thing's box in the world, by its middle and its half sides. `look`: whatever else tells it from another (its
  // colour): a box whose look changed counts as moved. Its size does not (a bracket's grows with the camera's distance).
  void Box(Vec3 centre, Vec3 halfX, Vec3 halfY, Vec3 halfZ, uint32_t look);
  // A line between two places of the world, `pixels` wide on the screen.
  void Line(Vec3 a, Vec3 b, float pixels, uint32_t look);

  // After the last of them: whether any moved, came or went (the first call in a frame reckons it).
  bool Moved();
  // Into Post::Composition's pass.
  void Draw(const View& view);

  int drawn = 0;  // (boxes and lines in the last Draw, as they are and as they were)

  // [views] What it keeps of one view's frame before, swapped with another's (views.h, ViewSide).
  void SwapView(OverlayMarks& o) {
    now_.swap(o.now_), before_.swap(o.before_), moved_.swap(o.moved_);
    std::swap(on_, o.on_), std::swap(reckoned_, o.reckoned_);
  }

 private:
  struct Shape {  // (as the shader reads it)
    float centre[4];  // w: a line's half width in pixels; 0: a box
    float halfX[4], halfY[4], halfZ[4];
  };
  struct Item {
    std::array<float, 8> key;  // (the place, the turn, the look: two halves, each exact in a float)
    Shape shape;
  };
  bool Ready();
  gfx::Device* device_;
  gfx::Pipeline pipeline_;
  bool tried_ = false, on_ = false, reckoned_ = false;
  std::vector<Item> now_, before_;
  std::vector<Shape> moved_;
};

}  // namespace render
