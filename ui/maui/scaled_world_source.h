// [supcom-fork] OURS (2026-12-06, the interface's scale: maui/interface_scale.h): the world view's questions to the
// renderer in the window's own pixels.
//
// With a scale s the world view (maui/worldview.cpp) lives in the interface's coordinates, s times smaller than the
// window's pixels, while the renderer draws the world into the window itself (DrawsToWindow) in its own pixels. This
// source stands between them: the places and sizes the view gives (its views' rectangles, the window's size, a point
// to look under) are multiplied by s on the way in, and the places the renderer answers with (a world point on the
// screen, the life bars' anchors) divided by s on the way out, on both heads' windows. The minimap is not converted
// here (maui/worldview.cpp asks for it at the target's scale and converts its own points), nor is a photo's size. Without
// the renderer's window (the picture handed over as pixels) the scale is 1 here: the view's picture is then drawn by
// the interface, which scales it as any other block of pixels (draw/scaled_target.h).
#pragma once
#include <cmath>
#include <vector>

#include "maui/interface_scale.h"
#include "maui/world_source.h"

namespace moho::ui {

class ScaledWorldSource final : public WorldSource {
 public:
  explicit ScaledWorldSource(WorldSource* in) : in_(in) {}
  WorldSource* inner() const { return in_; }

  bool SetViews(const std::vector<WorldViewSpec>& views, int windowW, int windowH) override {
    viewWindow_.clear();
    for (const WorldViewSpec& v : views) viewWindow_.push_back(v.window);
    const float s = S();
    if (s == 1.0f) return in_->SetViews(views, windowW, windowH);
    std::vector<WorldViewSpec> up = views;
    int ww = 0, wh = 0;
    WindowSize(&ww, &wh);
    for (WorldViewSpec& v : up) {
      // (TODO 267: a view that ends at the window's right or lower edge ends at the window's last pixel: the product of the cut-off
      // place, 1706 at 150%, is 2559 of 2560, and that column stayed dark. The first head's window: the one whose size is known)
      const bool first = v.window == 0;
      const int right = v.x + v.width, low = v.y + v.height;
      const int x1 = first && Whole(right, ww) ? ww : Up(right), y1 = first && Whole(low, wh) ? wh : Up(low);
      v.x = Up(v.x), v.y = Up(v.y);
      v.width = x1 - v.x, v.height = y1 - v.y;
    }
    UpSize(&windowW, &windowH);
    return in_->SetViews(up, windowW, windowH);
  }
  bool SecondWindowOn() const override { return in_->SecondWindowOn(); }
  int ViewAt(float x, float y) override {
    const float s = S();
    return in_->ViewAt(x * s, y * s);
  }
  bool ViewProject(int view, const float world[3], float* x, float* y) override {
    if (!in_->ViewProject(view, world, x, y)) return false;
    Down(view, x, y);
    return true;
  }
  bool ViewGroundAt(int view, float x, float y, float world[3]) override {
    const float s = SV(view);
    return in_->ViewGroundAt(view, x * s, y * s, world);
  }
  uint32_t ViewUnitAt(int view, float x, float y) override {
    const float s = SV(view);
    return in_->ViewUnitAt(view, x * s, y * s);
  }
  void ViewUnitsIn(int view, float x0, float y0, float x1, float y1, std::vector<uint32_t>* out) override {
    const float s = SV(view);
    in_->ViewUnitsIn(view, x0 * s, y0 * s, x1 * s, y1 * s, out);
  }
  void SetScene(const WorldScene& scene) override { in_->SetScene(scene); }
  bool DrawsToWindow() const override { return in_->DrawsToWindow(); }
  const uint32_t* DrawMinimap(int width, int height, bool resourceIcons) override { return in_->DrawMinimap(width, height, resourceIcons); }
  bool MapSize(float* width, float* height) override { return in_->MapSize(width, height); }
  bool MinimapProject(const float world[3], float* x, float* y) override { return in_->MinimapProject(world, x, y); }
  bool MinimapGroundAt(float x, float y, float world[3]) override { return in_->MinimapGroundAt(x, y, world); }
  const uint32_t* Draw(const WorldCamera& camera, int width, int height) override {
    if (S() != 1.0f) UpSize(&width, &height);
    return in_->Draw(camera, width, height);
  }
  bool Project(const float world[3], float* x, float* y) override {
    if (!in_->Project(world, x, y)) return false;
    Down(0, x, y);
    return true;
  }
  bool GroundAt(float x, float y, float world[3]) override {
    const float s = S();
    return in_->GroundAt(x * s, y * s, world);
  }
  uint32_t UnitAt(float x, float y) override {
    const float s = S();
    return in_->UnitAt(x * s, y * s);
  }
  void UnitsAt(float x, float y, float tolerance, std::vector<uint32_t>* out) override {
    const float s = S();
    in_->UnitsAt(x * s, y * s, tolerance * s, out);
  }
  void UnitsIn(float x0, float y0, float x1, float y1, std::vector<uint32_t>* out) override {
    const float s = S();
    in_->UnitsIn(x0 * s, y0 * s, x1 * s, y1 * s, out);
  }
  bool PropAt(float x, float y, float tolerance, float place[3]) override {  // [reclaimhover]
    const float s = S();
    return in_->PropAt(x * s, y * s, tolerance * s, place);
  }
  void LifeBarAnchors(std::vector<BarAnchor>* out) override {
    in_->LifeBarAnchors(out);
    for (BarAnchor& a : *out) Down(0, &a.x, &a.y);
  }
  void ViewLifeBarAnchors(int view, std::vector<BarAnchor>* out) override {
    in_->ViewLifeBarAnchors(view, out);
    for (BarAnchor& a : *out) Down(view, &a.x, &a.y);
  }
  bool UnitTransform(uint32_t id, float position[3], float orientation[4]) override { return in_->UnitTransform(id, position, orientation); }
  bool CineStart(const WorldCamera& camera, uint32_t unit) override { return in_->CineStart(camera, unit); }
  bool CineStop(WorldCamera* camera) override { return in_->CineStop(camera); }
  void CineFrame(float seconds) override { in_->CineFrame(seconds); }
  CineState Cine() const override { return in_->Cine(); }
  bool ShownCamera(WorldCamera* camera) const override { return in_->ShownCamera(camera); }
  bool TakePhoto(const WorldCamera& camera, int width, int height, std::vector<uint32_t>* pixels, int* w, int* h) override {
    return in_->TakePhoto(camera, width, height, pixels, w, h);
  }
  bool PhotoStart(const WorldCamera& camera) override { return in_->PhotoStart(camera); }
  void PhotoFly(float seconds, const float move[3], const float turn[2], float roll) override { in_->PhotoFly(seconds, move, turn, roll); }
  void PhotoStop() override { in_->PhotoStop(); }
  PhotoPose PhotoCamera() const override { return in_->PhotoCamera(); }
  void SetPhotoMoment(float hour, int weather, float strength) override { in_->SetPhotoMoment(hour, weather, strength); }
  void ClearPhotoMoment() override { in_->ClearPhotoMoment(); }
  PhotoMoment GetPhotoMoment() const override { return in_->GetPhotoMoment(); }
  std::vector<std::string> WeatherKinds() const override { return in_->WeatherKinds(); }
  void SetPhotoLens(const PhotoLens& lens) override { in_->SetPhotoLens(lens); }
  float FocusAt(float x, float y) override {
    const float s = S();
    return in_->FocusAt(x * s, y * s);
  }
  bool StartPhoto(int width, int height) override { return in_->StartPhoto(width, height); }
  bool StartPhotoFrom(const WorldCamera& camera, int width, int height, int supersample, int settleFrames) override {
    return in_->StartPhotoFrom(camera, width, height, supersample, settleFrames);
  }
  float PhotoProgress() const override { return in_->PhotoProgress(); }
  bool TakeDonePhoto(std::vector<uint32_t>* pixels, int* width, int* height) override { return in_->TakeDonePhoto(pixels, width, height); }
  PhotoCost LastPhotoCost() const override { return in_->LastPhotoCost(); }

 private:
  // The scale between the view and the renderer: the interface's while the renderer draws into the window, else 1.
  float S() const { return in_->DrawsToWindow() ? InterfaceScale(0) : 1.0f; }
  // A view's (2026-12-06: the second head's views too, both heads being scaled).
  float SV(int view) const {
    (void)view;
    return S();
  }
  int Up(int v) const { return static_cast<int>(std::lround(static_cast<float>(v) * S())); }
  // Whether a size or an edge in the interface's pixels is the window's own, rounded or cut off (TODO 262).
  bool Whole(int size, int window) const {
    const float exact = static_cast<float>(window) / S();
    return window > 0 && (size == static_cast<int>(std::lround(exact)) || size == static_cast<int>(exact));
  }
  // A size given as the interface's size of the window is the window's own (not its rounded product), else scaled.
  void UpSize(int* width, int* height) const {
    int ww = 0, wh = 0;
    // (TODO 262: rounded or cut off, as the view gives it: 2560 at 150% is 1706.67, given as 1706; its product, 2559, made the
    // whole picture, the interface with it, a pixel narrower than the window: its last column lost, and Windows stretches the rest)
    if (WindowSize(&ww, &wh) && Whole(*width, ww) && Whole(*height, wh)) {
      *width = ww, *height = wh;
      return;
    }
    *width = Up(*width), *height = Up(*height);
  }
  void Down(int view, float* x, float* y) const {
    const float s = SV(view);
    if (s != 1.0f) *x /= s, *y /= s;
  }

  WorldSource* in_;
  std::vector<int> viewWindow_;  // each view's window (WorldViewSpec::window), as SetViews last gave them
};

}  // namespace moho::ui
