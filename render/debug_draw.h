// Immediate drawing of lines and plain lit boxes: markers, placeholders, things under development.
// Add shapes during the frame, then Flush once in the scene's pass; the lists are emptied by it.
#pragma once
#include <cstdint>
#include <string>
#include <vector>

#include "gfx.h"
#include "linalg.h"
#include "view.h"

namespace render {

class DebugDraw {
 public:
  explicit DebugDraw(gfx::Device* device) : device_(device) {}
  bool Init(std::string* error);

  // Colours are 0xAABBGGRR.
  void Line(Vec3 a, Vec3 b, uint32_t color);
  // A line of a width in pixels on the screen, the same from near and from far (a flat ribbon
  // turned to the eye; made at Flush, when the view is known).
  // [glitches] `pull`: its ends moved this many world units toward the eye (where they show on the screen is the same), so that
  // what lies on the ground (a building's guide) shows over the ground cover round it.
  void WideLine(Vec3 a, Vec3 b, uint32_t color, float pixels, float pull = 0);
  // [field] (ours, TODO 367) the same, blended over the picture as strong as its colour's alpha says; a line less than full stops at its ends, so that
  // pieces of one do not cover one another.
  void FineLine(Vec3 a, Vec3 b, uint32_t color, float pixels, float pull);
  void Box(Vec3 center, Vec3 halfSize, uint32_t color);
  void Flush(const View& view);

 private:
  struct Vertex {
    Vec3 position;
    Vec3 normal;  // zero for lines: drawn unlit
    uint32_t color;
  };
  gfx::Device* device_;
  struct Wide {
    Vec3 a, b;
    uint32_t color;
    float pixels;
    float pull;  // [glitches]
    bool fine = false;  // [field] (FineLine)
  };
  gfx::Pipeline solid_, lines_, wide_, fine_;
  gfx::Buffer solidBuffer_, lineBuffer_, wideBuffer_;
  std::vector<Vertex> solidVertices_, lineVertices_, wideVertices_, fineVertices_;
  std::vector<Wide> wide_lines_;
};

}  // namespace render
