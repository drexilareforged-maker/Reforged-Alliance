// The fog of war's look: what the army the picture is for does not see now is darkened. What it
// sees comes as a square grid over the map (seen now, seen at some time, never; SimFrames makes it
// from the vision circles of the army's and its allies' units, [fogwar] as the original does); the picture is multiplied, pixel by pixel, by how much of the place
// under the pixel is seen, found from the scene's depth. So everything there darkens alike: ground,
// water, wrecks. A place never seen can be darker still (`neverSeen`).
#pragma once
#include <cstdint>
#include <string>
#include <vector>

#include "camera.h"
#include "frame.h"
#include "gfx.h"
#include "view.h"

namespace render {

class SightShade {
 public:
  explicit SightShade(gfx::Device* device) : device_(device) {}
  bool Init(std::string* error);
  // What is seen: `cells` x `cells` values over the whole map, row by row from z = 0, each the
  // bits of SightBits (frame.h). An empty grid: nothing is darkened.
  // [fogglide] `fine` (SimFrames::TakeSight's): how much of each place is seen now, 0..255, in place of the grid's
  // sixteen steps; `beat`: the beat the grid is of; `army`: the army whose sight it is (any number that differs from
  // army to army).
  void Set(const std::vector<uint8_t>& grid, int cells, const std::vector<uint8_t>* fine = nullptr, uint32_t beat = 0, int army = 0);
  bool On() const { return static_cast<bool>(texture_[now_]); }
  // [fogglide] (2026-12-24, a player's wish: the seen area round a moving unit "moves in a jerky, stepped fashion", where
  // the original's glides) The grid is laid once a beat from where the units stand at that beat, and the picture took
  // the newest as it came: the lit area stood still for a beat and then jumped, a beat ahead of the units, which are
  // drawn on their way between the last two beats. Now the grid before is kept beside the newest (two pictures, the
  // older one written each beat), and the fog drawn is the two mixed by the moment the picture shows (`shown`, in
  // beats: what the units are drawn by), so the lit area moves in every frame, with the units: the fog of the moment
  // shown, between the grids of the beats around it. Only the shading: what is shown or hidden goes by the
  // simulation's word for each unit and by the newest grid (SeenAt), as before, and no place is lit by a grid older
  // than the beat before the moment shown. Two grids are mixed only when they are the same army's and of two beats
  // that follow each other (the review, 2026-12-24: a new focus army's grid was faded in from the old army's over a
  // beat, and with beats left out between two grids, at a high game speed or with slow frames, the older one was mixed
  // in over the whole gap); every other grid is shown alone and at once, as before the glide. Off (`glide`, before the
  // first Set; the ui's MOHO64UI_FOG_GLIDE=0): one picture, the newest grid as it comes, as before.
  bool glide = true;
  double shown = -1;  // the moment the picture shows, in beats (below 0: not told, the newest grid alone)
  // How far the fog drawn is from the grid before (0) to the newest (1).
  float Blend() const;
  // How much of each place is seen now, 0..255, by the newest grid and by the one before (the minimap's shading mixes
  // them as the picture does); empty with no grid.
  const std::vector<uint8_t>& Shares() const { return fine_[now_]; }
  const std::vector<uint8_t>& SharesBefore() const { return fine_[1 - now_]; }
  // The last grid's pixels into the picture: once a frame, within it (after the device's BeginFrame) and outside any
  // pass, before Draw. (Set is called between frames, where a texture cannot be written.)
  void Upload();
  // Of a place of the map (x and z as shares of its width and height, 0..1): is it seen now, and
  // has it been seen at some time. With no grid, and outside the map: yes.
  bool SeenAt(float u, float v) const { return (At(u, v) & kSightNow) != 0; }
  bool ExploredAt(float u, float v) const { return (At(u, v) & kSightEver) != 0; }
  // Into a pass that has the scene's colour only (the depth is read): darkens what is not seen.
  void Draw(const View& view, const Camera& camera, gfx::Texture sceneDepth, float mapWidth, float mapHeight);
  // The same kind of pass for what lies outside `rect` (x0, z0, x1, z1 in world units: the part of the
  // map that can be played now): black, as the original's boundary pass makes everything there (on the
  // map; its frame beyond the edge is left); `dimmed`: a little of its light kept instead, a shade
  // toward blue, behind a dark line along the edge that keeps its width in the picture at any zoom,
  // and the world beyond the map's edge with it (the modern look's); [groundfix] with World::beyondLand on (the view's
  // beyondLand set), the softer edge of the map's own instead: dimmed little by little, a soft shadow for the line.
  void DrawBoundary(const View& view, const Camera& camera, gfx::Texture sceneDepth, const float rect[4], float mapWidth, float mapHeight, bool dimmed);
  float outsideKeeps = 0.45f;  // `dimmed`: how much of its light what lies outside keeps
  // [fogframe] (the test of 2026-11-13: "the high-up view still pulses ... look at bottom right corner and just the
  // edges") The world beyond the map's edge stays dimmed as unseen ground as far out as the game's farthest zoom shows
  // it, and comes back to its full light over as far again. Off (the viewer's --fog-frame-old): let go from the edge
  // on, as before: at the farthest zoom a paler frame of land lay round the dimmed map.
  bool holdOutside = true;

  // [rsurv1] (ours, 2026-12-20, Reforged Survival) The dark world: with `radius` above 0 the picture outside the circle (x, z, radius,
  // world units) is black except where a unit sees right now (no memory: a place seen earlier goes black again, not grey), and
  // what is seen there keeps only `outsideLight` of its light; inside the circle all is lit. `ring`: 0 no ring on the ground, 1 a
  // glowing ring at the circle's edge, 2 the same red and pulsing (the dome is closing); `next` > 0: a dashed outline of a bigger
  // circle (the next dome). Set each frame from the console (remaster_dome: WorldLooks); radius 0: the original's fog.
  struct Dome {
    float x = 0, z = 0, radius = 0, outsideLight = 0.55f, next = 0, height = 0;  // height: the bubble's equator
    int ring = 0;
    bool On() const { return radius > 0; }
  } dome;
  // The ring and the outline: added to the picture (after the fog pass), once a frame, as the other passes of sight.
  void DrawDomeRing(const View& view, const Camera& camera, gfx::Texture sceneDepth, float mapWidth, float mapHeight, gfx::Texture heights, float heightUnit);

  float darkness = 0.5f;  // how much of the light an unseen place keeps
  // How much a place never seen keeps: the same, when the game's map is known from the start
  // (the game's option FogOfWar "explored", the usual); next to nothing when it is not ("unexplored").
  float neverSeen = 0.5f;
  // How much an unseen place keeps while radar or omni covers it (on water, sonar too): a little
  // more, so that the cover shows on the ground. `waterLevel`: below it a place is water.
  // ([fogwar] the original's fog knows nothing of radar or omni, and SimFrames' grid no longer says where they cover:
  // this is for a grid that does)
  float covered = 0.7f;
  float waterLevel = -1e9f;
  // (TODO 154) How far this frame's picture is shifted for the temporal upscaler, in the picture's -1..1 (0, 0 without it):
  // the depth read here is the shifted picture's. Set each frame by the world.
  float shift[2] = {0, 0};

 private:
  uint8_t At(float u, float v) const {
    if (grid_.empty() || u < 0 || v < 0 || u >= 1 || v >= 1) return 255;
    return grid_[static_cast<size_t>(v * static_cast<float>(cells_)) * static_cast<size_t>(cells_) + static_cast<size_t>(u * static_cast<float>(cells_))];
  }
  gfx::Device* device_;
  gfx::Pipeline pipeline_, boundary_, ring_;
  gfx::Texture texture_[2];  // [fogglide] the newest grid's picture (now_) and the one before's (with `glide` off: the first alone)
  std::vector<uint8_t> pixels_, grid_;
  std::vector<uint8_t> fine_[2];  // [fogglide] (Shares, SharesBefore: as the pictures' red)
  uint32_t beat_[2] = {0, 0};     // [fogglide] the beat each picture's grid is of
  int now_ = 0;
  // [fogglide] the grid in pixels_ while it waits for its moment (fresh_): its shares, its beat, and whether it is shown
  // at once with no way from the grid before (Set)
  std::vector<uint8_t> next_;
  uint32_t nextBeat_ = 0;
  bool abrupt_ = false;
  int army_ = 0;  // (the army the last grid given is of: Set)
  int cells_ = 0;
  int made_ = 0;        // the pictures' size a side (0: none)
  bool fresh_ = false;  // pixels_ newer than the pictures: Upload
};

}  // namespace render
