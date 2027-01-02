// The painted ground: one picture over the whole map, worked out on the card from the map's own heights as it is loaded,
// in place of the repeated ground tiles (the modern look; World::paintedGround). Flat ground calm and light in one family of
// colours, steep ground dark and carved, hollows darker and rises lighter, runoff drawn down off the slopes, thin cracks.
// The colours start from the averages of the map's own layers, so that every map keeps its own; nothing of their pictures'
// details is used. The fine grain close by (sand, dirt, rock, grass) is worked out here too: no files.
#pragma once
#include <string>
#include <vector>

#include "gfx.h"

namespace render {

struct GroundPaintInput {
  int width = 0, height = 0;  // the map's size in world units
  float heightScale = 1;      // the height of the largest height value
  bool secondMask = false;    // the second layer mask is used (the XP look)
  float water = -1e6f;        // the water's level (none: far below)
  float sunYellow = 1;        // the sun's red over its green: under a yellow sun green grass is painted greener
  float lightBlue = 1;  // the map's whole light: its blue over its green (snow is painted against it, so it comes out white)
  gfx::Texture heights, maskLow, maskHigh, albedo[10];
  float kinds[10][6] = {};    // per layer, shares: snow, mud, sand, grass, dirt, hard ground (GroundKindOf)
};

class GroundPaint {
 public:
  static constexpr int kDetails = 4;  // sand (snow too), dirt, rock, grass
  // Makes the pictures (within a frame, outside a pass). `across`: the longer side in texels. False: they cannot be made
  // (why is printed once); then the ground stays as it is.
  bool Make(gfx::Device* device, const GroundPaintInput& in, int across);
  // Lets go of what making them needed, a frame later (within its own frame a new texture could take a handle that the
  // frame's descriptor tables still know).
  void Tidy(gfx::Device* device);
  void Clear(gfx::Device* device);  // the map's pictures let go (the grain and the shaders are kept)
  bool Made() const { return static_cast<bool>(colour); }

  gfx::Texture colour;  // rgb the ground's colour as a picture's, a how much runoff
  gfx::Texture relief;  // rg its small shapes' slope (0.5 none), b how open to the sky, a how rough
  gfx::Texture kinds;   // which grain lies where: sand, dirt, rock, grass
  gfx::Texture detail[kDetails];  // rg slope, b light and dark, a height; they repeat
  double seconds = 0;   // how long making them took to hand over (the card's own time is not in it)

 private:
  bool Ready(gfx::Device* device);
  void Levels(gfx::Device* device, gfx::Texture of, int width, int height, int mips, gfx::Format format, bool single);
  gfx::Pipeline hills_, shape_, paint_, kindsPass_, detailPass_, down_, downOne_, copy_, copyOne_;
  std::vector<gfx::Texture> spent_;
  bool tried_ = false, ready_ = false, detailsMade_ = false;
};

}  // namespace render
