// [supcom-fork] OURS (2026-12-06): the interface drawn `scale` times bigger (draw/scaled_target.h).
#include "draw/scaled_target.h"

#include <algorithm>
#include <cmath>

namespace moho::ui {

void ScaledPixelStore::NextFrame() {
  before_ = std::move(now_);
  now_.clear();
}

Image& ScaledPixelStore::New(int width, int height) {
  now_.push_back(std::make_unique<Image>());
  Image& img = *now_.back();
  img.width = width, img.height = height;
  return img;
}

int ScaledTarget::Width() const { return static_cast<int>(std::lround(static_cast<float>(to_.Width()) / scale_)); }
int ScaledTarget::Height() const { return static_cast<int>(std::lround(static_cast<float>(to_.Height()) / scale_)); }

// The tiles at the scaled size: each tile (the last of a row or a column only the part of it inside `dst`, from the
// same part of the source) stretched by the scale, as SoftwareTarget::DrawImageTiled lays them at their own size.
void ScaledTarget::DrawImageTiled(const Image& img, const Rect& s, const Rect& d, uint32_t color) {
  const float tw = s.x1 - s.x0, th = s.y1 - s.y0;
  if (!img.valid() || tw <= 0 || th <= 0) return;
  for (float y = d.y0; y < d.y1; y += th) {
    const float yb = std::min(y + th, d.y1);
    for (float x = d.x0; x < d.x1; x += tw) {
      const float xb = std::min(x + tw, d.x1);
      to_.DrawImage(img, Rect{s.x0, s.y0, s.x0 + (xb - x), s.y0 + (yb - y)}, Up(Rect{x, y, xb, yb}), color);
    }
  }
}

// A block of pixels (the minimap, a film's picture, the world's picture without the renderer's window) made a picture
// and stretched by the scale; opaque, as DrawPixels takes them. A new picture each frame: it counts as changed, as a
// block of pixels does (draw/recorder.h).
void ScaledTarget::DrawPixels(const uint32_t* pixels, int width, int height, int x, int y) {
  if (!pixels || width <= 0 || height <= 0) return;
  if (!store_) {
    to_.DrawPixels(pixels, width, height, static_cast<int>(std::lround(x * scale_)), static_cast<int>(std::lround(y * scale_)));
    return;
  }
  Image& img = store_->New(width, height);
  img.pixels.assign(pixels, pixels + static_cast<size_t>(width) * static_cast<size_t>(height));
  for (uint32_t& p : img.pixels) p |= 0xff000000u;
  const float fx = static_cast<float>(x), fy = static_cast<float>(y);
  to_.DrawImage(img, Rect{0, 0, static_cast<float>(width), static_cast<float>(height)},
                Up(Rect{fx, fy, fx + static_cast<float>(width), fy + static_cast<float>(height)}), 0xffffffffu);
}

void ScaledTarget::DrawPixelsBelow(const uint32_t* pixels, int width, int height, float x, float y) {
  to_.DrawPixels(pixels, width, height, static_cast<int>(std::lround(x * scale_)), static_cast<int>(std::lround(y * scale_)));
}

void ScaleImageCopy(const Image& in, float scale, Image* out) {
  out->width = std::max(1, static_cast<int>(std::lround(in.width * scale)));
  out->height = std::max(1, static_cast<int>(std::lround(in.height * scale)));
  out->pixels.assign(static_cast<size_t>(out->width) * static_cast<size_t>(out->height), 0u);
  out->serial = NewImageSerial();
  if (!in.valid()) return;
  auto at = [&](int x, int y) { return in.pixels[static_cast<size_t>(std::clamp(y, 0, in.height - 1)) * in.width + std::clamp(x, 0, in.width - 1)]; };
  for (int y = 0; y < out->height; ++y) {
    const float v = (y + 0.5f) / scale - 0.5f;
    const int y0 = static_cast<int>(std::floor(v));
    const float fy = v - y0;
    for (int x = 0; x < out->width; ++x) {
      const float u = (x + 0.5f) / scale - 0.5f;
      const int x0 = static_cast<int>(std::floor(u));
      const float fx = u - x0;
      const uint32_t t[4] = {at(x0, y0), at(x0 + 1, y0), at(x0, y0 + 1), at(x0 + 1, y0 + 1)};
      const float w[4] = {(1 - fx) * (1 - fy), fx * (1 - fy), (1 - fx) * fy, fx * fy};
      float a = 0, r = 0, g = 0, b = 0;
      for (int i = 0; i < 4; ++i) {
        const float ta = static_cast<float>(t[i] >> 24) * w[i];
        a += ta, r += ta * ((t[i] >> 16) & 255), g += ta * ((t[i] >> 8) & 255), b += ta * (t[i] & 255);
      }
      if (a <= 0) continue;
      auto byte = [](float c) { return static_cast<uint32_t>(std::clamp(c + 0.5f, 0.0f, 255.0f)); };
      out->pixels[static_cast<size_t>(y) * out->width + x] = byte(a) << 24 | byte(r / a) << 16 | byte(g / a) << 8 | byte(b / a);
    }
  }
}

}  // namespace moho::ui
