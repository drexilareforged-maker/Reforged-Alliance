// The map's own light, carried into the modern look (the Reforged looks, Low to Ultra).
//
// The original look lights the ground, the props and the units by the map's numbers: the sun's colour, the
// lighting multiplier, the ambience that is added to every surface, and the fill that lights what the sun does
// not reach (render/lighting.h, OriginalLight). The modern look lights by a sun, a sky and a small fill of its own,
// and with a time of day (the game's default: Morning) the sun and the sky are computed from the hour, so the
// map's sun colour and its ambience were never read, and a map that leans on its ambience (most maps made with the
// map editor give 0.2 and more; the stock maps give 0) or whose ground is dark (the lava tileset) came out darker
// than its maker set it, and in another colour (blue light on a warm map).
//
// What this does, once a frame, from what the frame has just been given (the view's constants). Only by day (it fades
// out with the daylight: night stays night); with World::mapLight false, or with no map, nothing is changed:
//  - the colour (a computed sky only: the map's own sun is already the light when there is no time of day): the map's
//    sun colour tints the sun the modern look uses (its chroma to the power `sunTint`), and the colour of the map's shade
//    (its ambience and fill as the original look adds them) tints the sky's light on the shaded side (`ambientTint`),
//    with the brightness of each kept as it was.
//  - the level: the ambience the original look adds to every surface (`mult*amb + (1-amb)*fill`; the stock maps have
//    none, so they keep their level exactly) is carried into the modern look as extra linear light, scaled by
//    `ambientLevel`, and turned into one gain on the sky's light and the fill (at most `maxGain`), by brightness.
// The result is the sun's colour (the constants' sunColor) and, in the constants' sunAmbience (which the modern look
// never reads as the map's ambience), the factor minus one that the shaders multiply the sky's light and the fill
// by (view.h, MapAmbient). The original look never reaches this.
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <string>

#include "linalg.h"
#include "scmap.h"

namespace render {

struct MapLightTune {
  float sunTint = 0.8f;     // how much of the map's sun colour (its difference from white) the sun takes
  float ambientTint = 0.6f; // how much of the map's shade colour the sky's light on the shaded side takes
  float maxGain = 4.0f;     // the most the ambience may lift the sky's light by
  float ambientLevel = 1.5f;  // how much of the ambience's linear light is added
  float occlusion = 0.8f;   // what the sky's light keeps of the creases and the ground's own shade
};

// (checks: MOHO64_MAPLIGHT=sunTint,ambientTint,maxGain,ambientLevel overrides the numbers; MOHO64_MAPLIGHT_LOG=1 says what it did)
inline const MapLightTune& MapLightTuning() {
  static const MapLightTune tune = [] {
    MapLightTune t;
    if (const char* e = std::getenv("MOHO64_MAPLIGHT")) std::sscanf(e, "%f,%f,%f,%f", &t.sunTint, &t.ambientTint, &t.maxGain, &t.ambientLevel);
    return t;
  }();
  return tune;
}

// What the frame has: all of it as the shaders get it (screen values where the shaders take screen values).
struct MapLightFrame {
  Vec3 sunScreen;         // the sun's colour now (the constants' sunColor)
  float sunUp = 0.5f;     // the sun's height over level ground now (its direction's y, normalised)
  Vec3 skyUp;            // the sky's light on a surface that faces up now, linear (SkyAmbient(up))
  Vec3 fillScreen;        // the fill now (the constants' shadowFill: the map's, times the daylight with a computed sky)
  float sunStrength = 1.4f, skyStrength = 1.1f;  // modern.x, modern.y
  float exposure = 0.55f;  // modern.z, with the eye's opening
  float multiplier = 1;   // the lighting multiplier now
  bool computed = false;  // a computed sky (a time of day)
  float daylight = 1;     // 0..1: how much of this applies
};

// [darkground] (TODO 343, 2027-01-01) A generated map whose ground is nearly black by its own textures (the map generator's style of
// lava and crystal: 22 of 255) is drawn with a brighter ground in the modern look, its colours times this: units, props and the
// light are as they were. Maps made by hand keep their maker's ground (the game's own darkest, The Great Void and The Scar, are lit
// for it). `brightness`: the ground's mean (Terrain::GroundBrightness). A ground at `dark` and over is drawn as it is.
struct GroundLiftTune {
  float dark = 0.035f;  // under this it is brought up
  float share = 1.9f;   // how steeply (the picture is part haze and sheen, which are not lifted: 1 was a third of the way)
  float most = 10.0f;
};
inline const GroundLiftTune& GroundLiftTuning() {  // (checks: MOHO64_GROUNDLIFT=dark,share,most)
  static const GroundLiftTune tune = [] {
    GroundLiftTune t;
    if (const char* e = std::getenv("MOHO64_GROUNDLIFT")) std::sscanf(e, "%f,%f,%f", &t.dark, &t.share, &t.most);
    return t;
  }();
  return tune;
}
inline bool GeneratedMap(const std::string& path) { return path.find("neroxis_map_generator") != std::string::npos; }
inline float GroundLiftFor(float brightness, const GroundLiftTune& t) {
  if (brightness < 0 || brightness >= t.dark) return 1;
  return Clamp(std::pow(t.dark / std::max(brightness, 1e-4f), t.share), 1.0f, t.most);
}

struct MapLightResult {
  Vec3 sunScreen;       // the sun's colour to put into the constants
  Vec3 ambient = {1, 1, 1};  // what the sky's light and the fill are multiplied by
  float skyGain = 1, sunGain = 1;  // (for the log; the sun is not lifted)
};

namespace maplight_detail {
inline float ToLin(float v) { return std::pow(std::max(v, 0.0f), 2.2f); }
inline Vec3 ToLin(Vec3 v) { return {ToLin(v.x), ToLin(v.y), ToLin(v.z)}; }
inline float Luma(Vec3 v) { return 0.3f * v.x + 0.6f * v.y + 0.1f * v.z; }
inline Vec3 Pow(Vec3 v, float p) { return {std::pow(std::max(v.x, 1e-4f), p), std::pow(std::max(v.y, 1e-4f), p), std::pow(std::max(v.z, 1e-4f), p)}; }
inline Vec3 Mul(Vec3 a, Vec3 b) { return {a.x * b.x, a.y * b.y, a.z * b.z}; }
// The share of a colour that is its own brightness, as colours: colour / luma.
inline Vec3 Chroma(Vec3 v) { return v * (1 / std::max(Luma(v), 1e-4f)); }
}  // namespace maplight_detail

inline MapLightResult MapLightFor(const MapLighting& map, const MapLightFrame& f, const MapLightTune& t) {
  using namespace maplight_detail;
  MapLightResult r;
  r.sunScreen = f.sunScreen;
  const float share = Clamp(f.daylight * 4.0f, 0.0f, 1.0f);  // (dusk and night: the map's light does not follow)
  if (share <= 0) return r;
  const float sunY = std::max(Normalize(map.sunDirection).y, 0.1f);
  const Vec3 amb = map.sunAmbience, sc = map.sunColor;
  const Vec3 sunLin = ToLin(f.sunScreen);
  const Vec3 fillLin = ToLin(f.fillScreen) * 0.5f;
  const Vec3 skyAll = f.skyUp + fillLin;  // the sky's light and the fill on a surface that faces up, as the shaders have them
  Vec3 tintSun{1, 1, 1}, tintAmb{1, 1, 1};
  if (f.computed) {  // the colour (a computed sky only: the map's own sun is already the light when there is none)
    tintSun = Pow(Chroma(ToLin(sc)), t.sunTint);
    tintSun = tintSun * (1 / std::max(Luma(Mul(tintSun, sunLin)) / std::max(Luma(sunLin), 1e-4f), 1e-4f));  // (its brightness as it was)
    // the colour of the map's shade in the original look: its ambience and its fill
    const Vec3 shade{map.multiplier * amb.x + (1 - amb.x) * map.shadowFill.x, map.multiplier * amb.y + (1 - amb.y) * map.shadowFill.y,
                     map.multiplier * amb.z + (1 - amb.z) * map.shadowFill.z};
    const Vec3 want = Chroma(ToLin(shade)), have = Chroma(skyAll);
    tintAmb = Pow(Vec3{want.x / std::max(have.x, 1e-3f), want.y / std::max(have.y, 1e-3f), want.z / std::max(have.z, 1e-3f)}, t.ambientTint);
    tintAmb = tintAmb * (1 / std::max(Luma(Mul(tintAmb, skyAll)) / std::max(Luma(skyAll), 1e-4f), 1e-4f));
  }
  // the level: the ambience the original look adds to every surface (the stock maps have none; it is what the map editor's
  // maps lean on), as the light it adds in linear terms (the original adds it to the light before the screen's gamma: a surface
  // in the sun gains more of it than one in the shade, so the mean of the two), carried into the sky's light as an addition
  const float exposureBase = std::max(f.exposure, 1e-3f);
  const float m = map.multiplier;
  auto one = [&](float am, float s) {
    const float sun = m * s * sunY * 0.5f;  // (a level surface in the sun, a little under: the ground's slopes)
    return 0.5f * (std::pow(m * am, 2.2f) + std::pow(m * am + sun, 2.2f) - std::pow(sun, 2.2f)) * t.ambientLevel;
  };
  const Vec3 extra{one(amb.x, sc.x), one(amb.y, sc.y), one(amb.z, sc.z)};
  // (by its brightness: the colour is the tint's; adding each channel's own would paint the sky's light the ambience's colour)
  const float add = Luma(extra) / exposureBase / std::max(f.skyStrength * t.occlusion, 1e-3f);
  const float lift = Clamp(1 + add / std::max(Luma(skyAll), 1e-3f), 1.0f, t.maxGain);
  Vec3 gain{lift, lift, lift};
  tintSun = Lerp(Vec3{1, 1, 1}, tintSun, share);
  tintAmb = Lerp(Vec3{1, 1, 1}, tintAmb, share);
  gain = Lerp(Vec3{1, 1, 1}, gain, share);
  r.sunScreen = {std::pow(std::max(sunLin.x * tintSun.x, 0.0f), 1 / 2.2f), std::pow(std::max(sunLin.y * tintSun.y, 0.0f), 1 / 2.2f),
                 std::pow(std::max(sunLin.z * tintSun.z, 0.0f), 1 / 2.2f)};
  r.ambient = Mul(tintAmb, gain);
  r.skyGain = lift;
  r.sunGain = 1;
  return r;
}

}  // namespace render
