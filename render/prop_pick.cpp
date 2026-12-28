// [reclaimhover] [supcom-fork] OURS (2026-12-09, a player's report: "it's still quite difficult to target wreckage in
// order to start reclaiming it. I mean having the reclaim icon automatically appear in place of the mouse cursor when I
// hover over a reclaimable object"): the game's prop (a tree, a rock, a wreck) drawn under a point of the screen.
//
// Before, the interface asked the simulation for a prop round the place on the GROUND under the pointer, within four
// pixels of its box there (maui/worldview.cpp, CanReclaimAtPlace). A wreck's box in the simulation is the game's
// default wreck blueprint's (0.3 x 0.5) times its unit's draw scale, a few hundredths of a world unit, so only the few
// pixels round the middle of the wreck's place on the ground counted; and over anything that stands up from the ground
// (a tree's trunk and crown, a wreck's hull) the ground under the pointer lies behind it. Here the pick goes by what is
// drawn: the line of sight through the point against each prop's model box as the picture places it (its pose's place
// for a wreck drawn in its unit's pose), grown by `tolerance` pixels, nearest the eye first, a box the line passes
// through before one it only comes within the tolerance of. Only the simulation's props: the map's own (not the
// render-only decor after them, nor the surround's scenery) and those made in the game; a wreck held back while the
// army has not seen it is not in the picture and not found. A prop smaller on the screen than the model renderer draws
// (MeshRenderer::minPixels) is not found either. What is found is said by the prop's own place, for the interface to
// ask the simulation which prop stands there (the simulation's choice is the game's: nothing here reaches it).
#include <algorithm>
#include <cmath>

#include "world.h"
#include "ground.h"

namespace render {

namespace {
// The line of sight against a box of a model's own units placed by `world` (columns: its axes, scaled; the last: its
// place), the box grown by `grow` world units on every side: where the line enters and leaves it (world units along
// the line, as the line's own parameter: the place is affine in it). False: it misses.
bool RayBox(const Ray& ray, const Mat4& world, Vec3 lo, Vec3 hi, float grow, float* enter, float* leave) {
  const Vec3 at{world.m[0][3], world.m[1][3], world.m[2][3]};
  const Vec3 rel = ray.origin - at;
  float t0 = -1e30f, t1 = 1e30f;
  const float los[3] = {lo.x, lo.y, lo.z}, his[3] = {hi.x, hi.y, hi.z};
  for (int k = 0; k < 3; ++k) {
    const Vec3 axis{world.m[0][k], world.m[1][k], world.m[2][k]};
    const float s2 = Dot(axis, axis);
    if (s2 <= 1e-20f) return false;
    const float o = Dot(rel, axis) / s2, d = Dot(ray.direction, axis) / s2;  // (model units, and model units a world unit)
    const float g = grow / std::sqrt(s2);
    const float a = los[k] - g, b = his[k] + g;
    if (std::fabs(d) < 1e-12f) {
      if (o < a || o > b) return false;
      continue;
    }
    float ta = (a - o) / d, tb = (b - o) / d;
    if (ta > tb) std::swap(ta, tb);
    t0 = std::max(t0, ta), t1 = std::min(t1, tb);
    if (t0 > t1) return false;
  }
  if (t1 < 0) return false;
  *enter = std::max(t0, 0.0f), *leave = t1;
  return true;
}
}  // namespace

bool World::PropAt(float x, float y, float tolerance, Vec3* place) const {
  if (screenHeight_ <= 0 || propCells_.empty()) return false;
  const Ray ray = camera.PixelRay(x, y, static_cast<float>(screenWidth_), static_cast<float>(screenHeight_));
  // (world units a pixel is wide at a distance of one along the line of sight)
  const float perPixel = 2 * std::tan(camera.fovY * 0.5f) / static_cast<float>(screenHeight_);
  // The line's stretch that can meet a prop: from the eye to the ground under the point (nothing is drawn behind it),
  // its props listed in the squares of the map within their reach of it, seen from above.
  Vec3 ground;
  float far = 0;
  // [sunkpick113] (2026-12-26, a player: units under water cannot be reclaimed) down to the sea's bottom, not to the water's
  // surface: a sunken wreck was taken for hidden behind the ground
  if (haveMap_ && HitGround(map, ray, false, &ground)) far = Length(ground - ray.origin);
  else if (HitPlaneY(ray, camera.target.y, &ground)) far = Length(ground - ray.origin);
  else return false;
  const float reach = propReach_ + tolerance * perPixel * far;
  const float ax = ray.origin.x, az = ray.origin.z, bx = ground.x, bz = ground.z;
  const auto cellOf = [](float v, int n) { return std::clamp(static_cast<int>(std::floor(v / kPropCell)), 0, n - 1); };
  const int cx0 = cellOf(std::min(ax, bx) - reach, propCellsX_), cx1 = cellOf(std::max(ax, bx) + reach, propCellsX_);
  const int cz0 = cellOf(std::min(az, bz) - reach, propCellsZ_), cz1 = cellOf(std::max(az, bz) + reach, propCellsZ_);
  // (a square is gone through only if the stretch, seen from above, passes within the reach and half its diagonal of
  // its middle)
  const float sx = bx - ax, sz = bz - az, s2 = sx * sx + sz * sz;
  const float cellReach = reach + kPropCell * 0.7072f;
  const auto near = [&](int cx, int cz) {
    const float mx = (static_cast<float>(cx) + 0.5f) * kPropCell, mz = (static_cast<float>(cz) + 0.5f) * kPropCell;
    float u = s2 > 0 ? ((mx - ax) * sx + (mz - az) * sz) / s2 : 0;
    u = std::clamp(u, 0.0f, 1.0f);
    const float dx = ax + sx * u - mx, dz = az + sz * u - mz;
    return dx * dx + dz * dz <= cellReach * cellReach;
  };
  bool found = false, foundInside = false, foundWreck = false;
  float bestAlong = 1e30f;
  Vec3 best;
  const auto consider = [&](const PlacedProp& p, const Mat4& drawn) {
    const Model* m = p.model;
    if (!m || !m->ok) return;
    // (its bounding sphere first: cheap, and it says how large it shows)
    const Vec3 mid = (m->boundsMin + m->boundsMax) * 0.5f;
    const Vec4 c4 = drawn * Vec4{mid.x, mid.y, mid.z, 1};
    const Vec3 centre{c4.x, c4.y, c4.z};
    float scale = 0;
    for (int k = 0; k < 3; ++k) scale = std::max(scale, Length(Vec3{drawn.m[0][k], drawn.m[1][k], drawn.m[2][k]}));
    const float radius = Length(m->boundsMax - m->boundsMin) * 0.5f * scale;
    const Vec3 to = centre - ray.origin;
    const float along = Dot(to, ray.direction);
    if (along <= camera.zNear) return;
    if (radius < meshes.minPixels * 0.5f * perPixel * along) return;  // (too small on the screen to be drawn)
    const float grow = tolerance * perPixel * along;
    const Vec3 off = to - ray.direction * along;
    if (Dot(off, off) > (radius + grow) * (radius + grow)) return;
    float enter, leave;
    if (!RayBox(ray, drawn, m->boundsMin, m->boundsMax, grow, &enter, &leave)) return;
    if (enter > far + 0.5f) return;  // (behind the ground there: not seen)
    float e2, l2;
    const bool inside = RayBox(ray, drawn, m->boundsMin, m->boundsMax, 0, &e2, &l2) && e2 <= far + 0.5f;
    if (inside) enter = e2;
    // [wreckfirst] (TODO 173, 2026-12-27, a player: a tank's wreck between trees could not be clicked, "it takes the group of
    // trees") a group of trees is one prop whose box is mostly air: a wreck under the pointer comes before any tree or rock,
    // however near the eye their boxes begin.
    const bool wreck = p.pickFirst;
    if (found && foundWreck && !wreck) return;
    if (!found || wreck == foundWreck) {
      // (a box the line passes through before one it only comes near; of the same kind the nearer)
      if (found && (foundInside && !inside)) return;
      if (found && foundInside == inside && enter >= bestAlong) return;
    }
    found = true, foundInside = inside, foundWreck = wreck, bestAlong = enter;
    best = {p.world.m[0][3], p.world.m[1][3], p.world.m[2][3]};  // (its own place, also when drawn in its pose elsewhere)
  };
  for (int cz = cz0; cz <= cz1; ++cz)
    for (int cx = cx0; cx <= cx1; ++cx) {
      if (!near(cx, cz)) continue;
      const PropCell& cell = propCells_[static_cast<size_t>(cz) * static_cast<size_t>(propCellsX_) + static_cast<size_t>(cx)];
      for (uint32_t i : cell.ofMap) {
        if (i >= decorFrom_ || i >= props_.size()) continue;  // (the render-only decor: none of the game's)
        consider(props_[i], props_[i].world);
      }
      for (uint32_t id : cell.made) {
        auto it = madeProps_.find(id);
        if (it == madeProps_.end()) continue;
        Mat4 drawn = it->second.world;
        const WreckPose* pose = nullptr;
        WreckPosed(id, it->second, &pose, &drawn);  // (drawn in its unit's pose where its unit died: that place)
        consider(it->second, drawn);
      }
    }
  if (found) *place = best;
  return found;
}

}  // namespace render
