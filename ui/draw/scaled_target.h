// [supcom-fork] OURS (2026-12-06, the user: "let's work on the ui scaling"): the interface drawn `scale` times bigger
// (maui/interface_scale.h). The controls draw in the interface's coordinates; this target multiplies every rectangle
// and clip by the scale on the way to the target below (the recorder, or the window's picture), tiles pictures at
// the scaled size, and stretches the blocks of pixels it is given (a copy of them, made a picture). Glyphs alone
// arrive in the pixels below: text is drawn from a font `scale` times bigger (maui/font.cpp DrawString, by Scale()).
#pragma once
#include <memory>
#include <vector>

#include "draw/draw.h"

namespace moho::ui {

// The pictures a ScaledTarget makes of the blocks of pixels it is given, kept for two frames: the drawing's list keeps
// their addresses until the next frame's list has been compared with it (draw/recorder.h IncrementalPainter).
class ScaledPixelStore {
 public:
  // A new frame: the pictures of the frame before last are let go.
  void NextFrame();
  Image& New(int width, int height);

 private:
  std::vector<std::unique_ptr<Image>> now_, before_;
};

class ScaledTarget : public DrawTarget {
 public:
  // `store` keeps the pictures of the pixel blocks (null: a block is drawn unscaled at its scaled place).
  ScaledTarget(DrawTarget& to, float scale, ScaledPixelStore* store) : to_(to), scale_(scale), store_(store) {}
  int Width() const override;  // the interface's: the target's / scale
  int Height() const override;
  void SetClip(const Rect& r) override { to_.SetClip(Up(r)); }
  void ClearClip() override { to_.ClearClip(); }
  void FillRect(const Rect& dst, uint32_t color) override { to_.FillRect(Up(dst), color); }
  void DrawImage(const Image& image, const Rect& src, const Rect& dst, uint32_t color) override {
    to_.DrawImage(image, src, Up(dst), color);
  }
  void DrawImageTiled(const Image& image, const Rect& src, const Rect& dst, uint32_t color) override;
  // (x and y are the pixels below: maui/font.cpp DrawString draws the scaled font's glyphs there)
  void DrawGlyph(const GlyphMask& glyph, int x, int y, uint32_t color) override { to_.DrawGlyph(glyph, x, y, color); }
  void DrawPixels(const uint32_t* pixels, int width, int height, int x, int y) override;
  void DrawPixelsBelow(const uint32_t* pixels, int width, int height, float x, float y) override;
  bool Blank() const override { return to_.Blank(); }
  void DropBelow() override { to_.DropBelow(); }
  float Scale() const override { return scale_; }

 private:
  Rect Up(const Rect& r) const { return Rect{r.x0 * scale_, r.y0 * scale_, r.x1 * scale_, r.y1 * scale_}; }
  DrawTarget& to_;
  float scale_;
  ScaledPixelStore* store_;
};

// The image `scale` times bigger (filtered, its alpha premultiplied while filtering): the mouse pointer's picture.
void ScaleImageCopy(const Image& in, float scale, Image* out);

}  // namespace moho::ui
