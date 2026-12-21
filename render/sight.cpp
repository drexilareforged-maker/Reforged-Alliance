#include "sight.h"

#include <algorithm>
#include <cmath>

namespace render {
namespace {

// One triangle over the picture: the place under each pixel from the scene's depth (as decals.cpp
// finds it), and from the grid how much of it is seen.
const char kShader[] = R"hlsl(
cbuffer SightCamera : register(b1) {
  float4 cameraRight;  // w: tan(half the field of view)
  float4 cameraUp;     // w: aspect
  float4 cameraBack;   // w: near distance
  float4 mapInfo;      // x, y: 1 / the map's size; z: what an unseen place keeps of its light; w: a place never seen
  float4 cover;        // x: what an unseen place under radar keeps; y: the water's level; z: [fogframe] how far outside the map the dimming is held (0: let go from the edge on)
  float4 playable;     // BoundaryPS: the part of the map that can be played now, x0, z0, x1, z1. PS and DomeRingPS: [rsurv1] the dome's x, z, radius, and the light kept by what is seen outside it
  float4 boundary;     // BoundaryPS: x what lies outside keeps of its light (0: black); y 1: only on the map. PS and DomeRingPS: [rsurv1] x the ring (0 none, 1 glow, 2 closing), y the next dome's radius (0 none), z 1: the dome's dark is on, w the dome's equator height
};
Texture2D sight : register(t0);
#ifdef MSAA
Texture2DMS<float> sceneDepth : register(t1);
float DepthAt(int2 p) { return sceneDepth.Load(p, 0); }
#else
Texture2D<float> sceneDepth : register(t1);
float DepthAt(int2 p) { return sceneDepth.Load(int3(p, 0)); }
#endif
Texture2D<float> heightMap : register(t2);  // [rsurv1] DomeRingPS: the ground's heights, one per grid point (Terrain::HeightTexture)
// [rsurv1] The ground's height at a place of the map (DomeRingPS: cover.x the heights' unit, cover.y 1 = there is a ground; the map's size 1 / mapInfo.xy).
float DomeGroundAt(float2 xz) {
  float2 size = 1 / mapInfo.xy;
  float2 p = clamp(xz, 0, size);
  float2 f = floor(p);
  float2 t = p - f;
  int2 c = int2(f), most = int2(size);
  float a = heightMap.Load(int3(min(c, most), 0)), b = heightMap.Load(int3(min(c + int2(1, 0), most), 0));
  float d = heightMap.Load(int3(min(c + int2(0, 1), most), 0)), e = heightMap.Load(int3(min(c + int2(1, 1), most), 0));
  return lerp(lerp(a, b, t.x), lerp(d, e, t.x), t.y) * cover.x;
}

float4 VS(uint id : SV_VertexID) : SV_Position {
  float2 uv = float2((id << 1) & 2, id & 2);
  return float4(uv * float2(2, -2) + float2(-1, 1), 0, 1);
}

// What a place of the map (uv: x and z as shares of the map's size) keeps of its light by what is seen there.
float3 SightKeeps(float2 uv, float3 world) {
  // [rsurv1] The dark world of Reforged Survival: inside the dome all is lit; outside it black except where a unit sees now
  // (the fog keeps no memory: `known` and radar are not read), and what is seen there keeps `playable.w` of its light.
  [branch] if (boundary.z > 0.5) {
    float inDome = saturate((playable.z - length(world.xz - playable.xy)) / 1.5 + 0.5);
    float seenNow = smoothstep(0.2, 0.8, sight.SampleLevel(samplerLinearClamp, uv, 0).r);
    float lit = max(inDome, seenNow * playable.w);
    return lerp(float3(0.8, 0.9, 1.15), 1, inDome) * lit;
  }
  float4 grid = sight.SampleLevel(samplerLinearClamp, uv, 0);  // seen now; seen at some time; radar; sonar
  float seen = smoothstep(0.2, 0.8, grid.r);
  float known = smoothstep(0.2, 0.8, grid.g);
  // (sonar tells of water only; with the modern water the depth here is the bed's, which lies under the level)
  float radar = smoothstep(0.2, 0.8, max(grid.b, world.y < cover.y + 0.3 ? grid.a : 0));
  // unseen: darker, and a little toward blue; never seen: as dark as the game's option says; under
  // radar it keeps a little more, where the ground is known at all
  float keeps = lerp(mapInfo.w, lerp(mapInfo.z, cover.x, radar), known);
  return lerp(float3(0.85, 0.95, 1.2) * keeps, 1, seen);
}

float4 PS(float4 position : SV_Position) : SV_Target {
  float depth = DepthAt(int2(position.xy));
  if (depth <= 0) return 1;  // the sky
  float away = cameraBack.w / depth;
  float2 ndc = float2(position.x * viewport.z * 2 - 1, 1 - position.y * viewport.w * 2);
  float3 world = cameraPosition + (cameraRight.xyz * (ndc.x * cameraRight.w * cameraUp.w) + cameraUp.xyz * (ndc.y * cameraRight.w) - cameraBack.xyz) * away;
  float2 uv = world.xz * mapInfo.xy;
  if (any(uv < 0) || any(uv > 1)) {
    if (boundary.z > 0.5) return float4(0, 0, 0, 1);  // [rsurv1] (the dark world: nothing is seen out there)
    // what the map lies in: left as it is; the world that goes on beyond the edge: dimmed as
    // ground the army knows and does not see, less and less the farther out
    float outside = OutsideMap(world);
    if (outside <= 0) return 1;
    // [fogframe] held as far out as the game's farthest zoom shows (cover.z), let go over as far again: let go from
    // the edge on, the land outside was at its full light some 700 units out, and at the farthest zoom a paler frame
    // lay round the dimmed map (and the clouds under the eye there undimmed), coming and going with the wheel
    float let = cover.z > 0 ? saturate((outside - cover.z) / cover.z) : saturate(outside * beyond.z * 1.5);
    float3 far = lerp(float3(0.85, 0.95, 1.2) * mapInfo.z, 1, let);
    // (beyondland) the soft edge: going on from what the fog of war is at the edge over twice the soft edge's
    // width, not dimmed all at once there
    [branch] if (beyondLand.x > 0.5) far = lerp(SightKeeps(saturate(uv), world), far, smoothstep(0, beyondLand.y * 2, outside));
    return float4(far, 1);
  }
  return float4(SightKeeps(uv, world), 1);
}

// [rsurv1] The dome's ring on the ground and the next dome's dashed outline: light added over the picture, at a width that keeps
// to the screen at any zoom.
float4 DomeRingPS(float4 position : SV_Position) : SV_Target {
  float depth = DepthAt(int2(position.xy));
  float2 ndc = float2(position.x * viewport.z * 2 - 1, 1 - position.y * viewport.w * 2);
  float3 ray = cameraRight.xyz * (ndc.x * cameraRight.w * cameraUp.w) + cameraUp.xyz * (ndc.y * cameraRight.w) - cameraBack.xyz;
  float3 add = 0;
  float dbg = floor(boundary.x / 10 + 0.01);   // [rsurv1] a test switch: 1 no bubble, 2 no ring on the ground (the pictures of the stage-2 checks)
  float rm = boundary.x - 10 * dbg;
  float closing = rm > 1.5 ? 1 : 0;
  float3 shellColour = lerp(float3(0.15, 0.6, 1.0), float3(1.0, 0.12, 0.06), closing);
  // the bubble: a sphere (the dome's circle, its equator at boundary.w) seen as a glassy rim, from outside and from inside, over
  // the sky and the ground alike (the scene's depth hides what is behind the ground or a building in front of it)
  [branch] if (rm > 0.5 && dbg != 1) {
    float3 rd = normalize(ray);
    float3 centre = float3(playable.x, boundary.w, playable.y);
    float3 oc = cameraPosition - centre;
    float b = dot(oc, rd);
    float c = dot(oc, oc) - playable.z * playable.z;
    float disc = b * b - c;
    if (disc > 0) {
      float sq = sqrt(disc);
      bool inside = c < 0;
      float t = inside ? -b + sq : -b - sq;
      float sceneT = depth > 0 ? length(ray * (cameraBack.w / depth)) : 1e9;
      if (t > 0 && t < sceneT) {
        // [rsdark1] The rim keeps the width on the screen it has at the first dome (radius 40) at every radius: seen from the ray's
        // closest approach to the centre (dmin), the glass is glowing within `rr` of the sphere's edge as seen, where it was within
        // the radius itself (a bigger dome had a rim of 2 times the width at radius 75, the brightness of a wide white band).
        // At a radius up to 40 this is the same number as before: 1 - |n.rd| = 1 - sqrt(1 - (dmin / radius)^2).
        float dmin = sqrt(max(playable.z * playable.z - disc, 0));
        float rr = min(playable.z, 40.0);
        float xr = saturate(1 - (playable.z - dmin) / rr);
        float f = pow(1 - sqrt(max(1 - xr * xr, 0)), 3.0);
        float pulse = closing > 0 ? 0.7 + 0.3 * sin(time * 8.0) : 1.0;
        add += shellColour * (1.1 * f) * (inside ? 0.45 : 1.0) * pulse;
      }
    }
  }
  if (depth <= 0) return float4(add, 1);  // the sky: the bubble only
  float away = cameraBack.w / depth;
  float3 world = cameraPosition + ray * away;
  // only the ground and what lies in it glows (not the trees, units and buildings standing at the edge)
  float onGround = 1;
  if (cover.y > 0.5) onGround = 1 - smoothstep(0.2, 0.8 + 0.002 * away, world.y - DomeGroundAt(world.xz));
  if (onGround <= 0.001) return float4(add, 1);
  float2 off = world.xz - playable.xy;
  float d = length(off);
  float pixel = away * 2 * cameraRight.w * viewport.w;
  float width = max(0.9, pixel * 2.2);
  if (rm > 0.5 && dbg != 2) {
    float pulse = closing > 0 ? 0.55 + 0.45 * sin(time * 8.0) : 0.8 + 0.2 * sin(time * 1.7);
    float g = exp(-abs(d - playable.z) / width);
    add += shellColour * g * pulse * 2.4 * onGround;
  }
  if (boundary.y > 0) {
    float dashes = max(16.0, boundary.y * 0.4);
    float dash = step(0.5, frac(atan2(off.y, off.x) * (0.15915494 * dashes)));
    add += float3(1.0, 0.8, 0.35) * exp(-abs(d - boundary.y) / (width * 0.6)) * dash * 1.9 * onGround;
  }
  return float4(add, 1);
}

// What lies outside the part of the map that can be played now.
float4 BoundaryPS(float4 position : SV_Position) : SV_Target {
  float depth = DepthAt(int2(position.xy));
  if (depth <= 0) return 1;  // the sky
  float away = cameraBack.w / depth;
  float2 ndc = float2(position.x * viewport.z * 2 - 1, 1 - position.y * viewport.w * 2);
  float3 world = cameraPosition + (cameraRight.xyz * (ndc.x * cameraRight.w * cameraUp.w) + cameraUp.xyz * (ndc.y * cameraRight.w) - cameraBack.xyz) * away;
  float outside = length(max(max(playable.xy - world.xz, world.xz - playable.zw), 0));
  if (outside <= 0) return 1;
  float2 uv = world.xz * mapInfo.xy;
  if (boundary.y > 0.5 && (any(uv < 0) || any(uv > 1))) return 1;  // (the original's: on the map only)
  if (boundary.x <= 0) return float4(0, 0, 0, 1);
  // (one pixel's width on the ground there, square to the line of sight: the line keeps its width
  // in the picture however far the camera is)
  float pixel = away * 2 * cameraRight.w * viewport.w;
  // [groundfix] (beyondland: World::beyondLand) the soft edge the map's own edge has (lighting.h, BeyondFar): dimmed and
  // turned toward blue little by little over beyondLand.y world units past the line, with a soft shadow along it fading
  // out over beyondLand.x pixels at any zoom, in place of the dark line
  [branch] if (beyondLand.x > 0.5) {
    float grow = smoothstep(0, beyondLand.y, outside);
    float3 keeps = lerp(1, float3(0.9, 0.95, 1.08) * boundary.x, grow);
    return float4(keeps * (1 - beyondLand.z * exp(-outside / max(pixel * beyondLand.x, 1e-4))), 1);
  }
  float edge = saturate(1 - outside / max(pixel * 1.6, 1e-4));
  return float4(float3(0.9, 0.95, 1.08) * boundary.x * (1 - 0.8 * edge), 1);
}
)hlsl";

}  // namespace

bool SightShade::Init(std::string* error) {
  std::string source = std::string(gSceneSamples > 1 ? "#define MSAA 1\n" : "") + kViewShaderBlock + kShader;
  gfx::PipelineDesc pd;
  pd.name = "sight";
  pd.vertexSource = pd.pixelSource = source;
  pd.cull = gfx::Cull::None;
  pd.depthTest = pd.depthWrite = false;
  pd.depthTarget = false;
  pd.blend = gfx::Blend::Multiply;
  pd.colorFormat = kSceneFormat;
  pd.samples = gSceneSamples;
  pd.alphaWrite = false;
  pipeline_ = device_->CreatePipeline(pd, error);
  if (!pipeline_) return false;
  pd.name = "playable boundary";
  pd.pixelEntry = "BoundaryPS";
  boundary_ = device_->CreatePipeline(pd, error);
  if (!boundary_) return false;
  pd.name = "dome ring";  // [rsurv1]
  pd.pixelEntry = "DomeRingPS";
  pd.blend = gfx::Blend::Additive;
  ring_ = device_->CreatePipeline(pd, error);
  return static_cast<bool>(ring_);
}

void SightShade::Set(const std::vector<uint8_t>& grid, int cells) {
  grid_.clear();
  cells_ = 0;
  if (cells <= 0 || grid.size() < static_cast<size_t>(cells) * static_cast<size_t>(cells)) {
    if (texture_) device_->Destroy(texture_);
    texture_ = {};
    made_ = 0;
    fresh_ = false;
    return;
  }
  grid_ = grid;
  cells_ = cells;
  pixels_.resize(static_cast<size_t>(cells) * static_cast<size_t>(cells) * 4);
  for (size_t i = 0; i < static_cast<size_t>(cells) * static_cast<size_t>(cells); ++i) {
    // ([fogwar] how much of it a vision circle clears, where the grid says: the fog's soft round edge)
    const int share = (grid[i] & kSightShare) >> kSightShareShift;
    pixels_[i * 4] = static_cast<uint8_t>(share ? share * 17 : (grid[i] & kSightNow) ? 255 : 0);
    pixels_[i * 4 + 1] = (grid[i] & kSightEver) ? 255 : 0;
    pixels_[i * 4 + 2] = (grid[i] & kSightRadar) ? 255 : 0;
    pixels_[i * 4 + 3] = (grid[i] & kSightSonar) ? 255 : 0;
  }
  // (the same picture kept from grid to grid, its pixels sent in the frame, Upload: it was destroyed and made anew each
  // beat, ten a second: an upload buffer, a copy and a retired texture every time)
  if (texture_ && made_ == cells) {
    fresh_ = true;
    return;
  }
  if (texture_) device_->Destroy(texture_);
  gfx::TextureDesc td;
  td.width = td.height = cells;
  td.format = gfx::Format::RGBA8;
  td.data = pixels_.data();
  td.dataSize = pixels_.size();
  texture_ = device_->CreateTexture(td);
  made_ = texture_ ? cells : 0;
  fresh_ = false;
}

void SightShade::Upload() {
  if (!fresh_ || !texture_) return;
  device_->UpdateTexture(texture_, 0, 0, made_, made_, pixels_.data(), static_cast<uint32_t>(made_) * 4);
  fresh_ = false;
}

void SightShade::Draw(const View& view, const Camera& camera, gfx::Texture sceneDepth, float mapWidth, float mapHeight) {
  if (!texture_ || mapWidth <= 0 || mapHeight <= 0 || view.height <= 0) return;
  Vec3 right, up, back;
  camera.Axes(&right, &up, &back);
  // [fogframe] how far outside the map the game's farthest zoom shows in a view of this shape (the map takes 1 / 1.4 of
  // the view: cloud_zoom.h, ZoomPath; the interface's camera), to its corner, and a third more for a camera one notch
  // nearer moved to the map's edge
  const float aspect = static_cast<float>(view.width) / static_cast<float>(view.height);
  const float across = std::max(mapWidth * 1.4f, mapHeight * 1.4f * aspect);
  const float reachX = std::max((across - mapWidth) * 0.5f, 0.0f), reachZ = std::max((across / aspect - mapHeight) * 0.5f, 0.0f);
  const float held = holdOutside ? std::sqrt(reachX * reachX + reachZ * reachZ) * 1.3f : 0.0f;
  const float constants[28] = {right.x, right.y, right.z, std::tan(camera.fovY * 0.5f),
                               up.x, up.y, up.z, aspect,
                               back.x, back.y, back.z, camera.zNear,
                               1 / mapWidth, 1 / mapHeight, darkness, neverSeen,
                               std::max(covered, darkness), waterLevel, held, 0,
                               dome.x, dome.z, dome.radius, dome.outsideLight,
                               0, 0, dome.On() ? 1.0f : 0.0f, 0};
  device_->SetPipeline(pipeline_);
  device_->SetConstants(0, &view.constants, sizeof view.constants);
  device_->SetConstants(1, constants, sizeof constants);
  device_->SetTexture(0, texture_);
  device_->SetTexture(1, sceneDepth);
  device_->Draw(3);
}

void SightShade::DrawDomeRing(const View& view, const Camera& camera, gfx::Texture sceneDepth, float mapWidth, float mapHeight, gfx::Texture heights, float heightUnit) {
  if (!ring_ || !dome.On() || (dome.ring <= 0 && dome.next <= 0) || mapWidth <= 0 || mapHeight <= 0 || view.height <= 0) return;
  Vec3 right, up, back;
  camera.Axes(&right, &up, &back);
  const float constants[28] = {right.x, right.y, right.z, std::tan(camera.fovY * 0.5f),
                               up.x, up.y, up.z, static_cast<float>(view.width) / static_cast<float>(view.height),
                               back.x, back.y, back.z, camera.zNear,
                               1 / mapWidth, 1 / mapHeight, 0, 0,
                               heightUnit, heights ? 1.0f : 0.0f, 0, 0,
                               dome.x, dome.z, dome.radius, dome.outsideLight,
                               static_cast<float>(dome.ring), dome.next, 1.0f, dome.height};
  device_->SetPipeline(ring_);
  device_->SetConstants(0, &view.constants, sizeof view.constants);
  device_->SetConstants(1, constants, sizeof constants);
  device_->SetTexture(1, sceneDepth);
  if (heights) device_->SetTexture(2, heights);
  device_->Draw(3);
}

void SightShade::DrawBoundary(const View& view, const Camera& camera, gfx::Texture sceneDepth, const float rect[4], float mapWidth, float mapHeight, bool dimmed) {
  if (!boundary_ || mapWidth <= 0 || mapHeight <= 0 || view.height <= 0 || rect[2] <= rect[0] || rect[3] <= rect[1]) return;
  Vec3 right, up, back;
  camera.Axes(&right, &up, &back);
  const float constants[28] = {right.x, right.y, right.z, std::tan(camera.fovY * 0.5f),
                               up.x, up.y, up.z, static_cast<float>(view.width) / static_cast<float>(view.height),
                               back.x, back.y, back.z, camera.zNear,
                               1 / mapWidth, 1 / mapHeight, 0, 0,
                               0, 0, 0, 0,
                               rect[0], rect[1], rect[2], rect[3],
                               dimmed ? outsideKeeps : 0.0f, dimmed ? 0.0f : 1.0f, 0, 0};
  device_->SetPipeline(boundary_);
  device_->SetConstants(0, &view.constants, sizeof view.constants);
  device_->SetConstants(1, constants, sizeof constants);
  device_->SetTexture(1, sceneDepth);
  device_->Draw(3);
}

}  // namespace render
