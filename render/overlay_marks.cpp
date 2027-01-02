// [fsrmarks] overlay_marks.h
#include "overlay_marks.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <string>

namespace render {
namespace {

constexpr size_t kMostShapes = 1000;  // per draw (the size of the shader's array: under 64 KB)

// Each box's six sides, each line a strip along it, two pixels wider on every side: the upscaler reads its mask between
// pixels and makes a lock beside an edge too. No depth: a thing behind a hill marks a few pixels for nothing.
const char kOverlayMarkShader[] = R"hlsl(
struct Shape { float4 centre, halfX, halfY, halfZ; };
cbuffer Shapes : register(b2) { Shape shapes[1000]; };
static const float kMargin = 2;
static const uint kCorner[36] = {0,1,2, 2,1,3, 4,6,5, 5,6,7, 0,4,1, 1,4,5, 2,3,6, 6,3,7, 0,2,4, 4,2,6, 1,5,3, 3,5,7};
float4 VS(uint id : SV_VertexID, uint instance : SV_InstanceID) : SV_Position {
  Shape s = shapes[instance];
  float4 none = float4(2, 2, 0, 1);  // (off the picture: nothing of it is drawn)
  if (s.centre.w > 0) {
    if (id >= 6) return none;
    float4 a = mul(viewProj, float4(s.centre.xyz - s.halfX.xyz, 1)), b = mul(viewProj, float4(s.centre.xyz + s.halfX.xyz, 1));
    float least = 0.01;  // (an end behind the eye: the line from where it comes before it)
    if (a.w < least && b.w < least) return none;
    if (a.w < least) a = lerp(a, b, (least - a.w) / (b.w - a.w));
    else if (b.w < least) b = lerp(b, a, (least - b.w) / (a.w - b.w));
    float2 along = (b.xy / b.w - a.xy / a.w) * viewport.xy;
    along = dot(along, along) > 1e-6 ? normalize(along) : float2(1, 0);
    float2 corner = float2(id == 1 || id == 4 || id == 5 ? 1 : -1, id == 2 || id == 3 || id == 5 ? 1 : -1);
    float4 p = corner.x > 0 ? b : a;
    float reach = s.centre.w + kMargin;
    p.xy += (along * corner.x + float2(-along.y, along.x) * corner.y) * reach * 2 * viewport.zw * p.w;
    return float4(p.xy, 0, p.w);
  }
  uint c = kCorner[id];
  float3 at = s.centre.xyz + s.halfX.xyz * (c & 1 ? 1 : -1) + s.halfY.xyz * (c & 2 ? 1 : -1) + s.halfZ.xyz * (c & 4 ? 1 : -1);
  float4 p = mul(viewProj, float4(at, 1)), middle = mul(viewProj, float4(s.centre.xyz, 1));
  if (middle.w <= 0.01 || p.w <= 0.01) return none;
  p.xy += sign(p.xy / p.w - middle.xy / middle.w) * kMargin * 2 * viewport.zw * p.w;
  return float4(p.xy, 0, p.w);
}
float4 PS(float4 position : SV_Position) : SV_Target { return 1; }
)hlsl";

}  // namespace

void OverlayMarks::Begin(bool on) {
  if (!reckoned_) std::sort(now_.begin(), now_.end(), [](const Item& a, const Item& b) { return a.key < b.key; });  // (a frame that drew none)
  on_ = on;
  reckoned_ = false;
  moved_.clear();
  if (on) {
    before_.swap(now_);
  } else {
    before_.clear();
  }
  now_.clear();
}

void OverlayMarks::Box(Vec3 c, Vec3 x, Vec3 y, Vec3 z, uint32_t look) {
  if (!on_ || !std::isfinite(c.x + c.y + c.z + z.x + z.z)) return;
  const float turn = std::atan2(z.x, z.z);
  now_.push_back({{c.x, c.y, c.z, turn, 0, 0, static_cast<float>(look >> 16), static_cast<float>(look & 0xffffu)},
                  {{c.x, c.y, c.z, 0}, {x.x, x.y, x.z, 0}, {y.x, y.y, y.z, 0}, {z.x, z.y, z.z, 0}}});
}

void OverlayMarks::Line(Vec3 a, Vec3 b, float pixels, uint32_t look) {
  if (!on_ || !std::isfinite(a.x + a.y + a.z + b.x + b.y + b.z)) return;
  const Vec3 c = (a + b) * 0.5f, h = (b - a) * 0.5f;
  now_.push_back({{c.x, c.y, c.z, h.x, h.y, h.z, static_cast<float>(look >> 16), static_cast<float>(look & 0xffffu)},
                  {{c.x, c.y, c.z, std::max(pixels * 0.5f, 0.5f)}, {h.x, h.y, h.z, 0}, {0, 0, 0, 0}, {0, 0, 0, 0}}});
}

bool OverlayMarks::Moved() {
  if (!on_) return false;
  if (!reckoned_) {
    reckoned_ = true;
    auto less = [](const Item& a, const Item& b) { return a.key < b.key; };
    std::sort(now_.begin(), now_.end(), less);  // (before_ was sorted when it was now_)
    size_t i = 0, k = 0;
    while (i < now_.size() || k < before_.size()) {
      if (k == before_.size() || (i < now_.size() && now_[i].key < before_[k].key)) moved_.push_back(now_[i++].shape);
      else if (i == now_.size() || before_[k].key < now_[i].key) moved_.push_back(before_[k++].shape);
      else ++i, ++k;
    }
  }
  return !moved_.empty() && Ready();
}

bool OverlayMarks::Ready() {  // (made the first time something moves under the upscaler)
  if (!tried_) {
    tried_ = true;
    const std::string source = std::string(kViewShaderBlock) + kOverlayMarkShader;
    std::string why;
    gfx::PipelineDesc pd;
    pd.name = "moving brackets and holograms, for the upscaler";
    pd.vertexSource = pd.pixelSource = source;
    pd.cull = gfx::Cull::None;
    pd.depthTest = pd.depthWrite = false;
    pd.depthTarget = false;
    pd.blend = gfx::Blend::Additive;  // (over the snow's and the rings')
    pd.colorFormat = gfx::Format::R8;
    pipeline_ = device_->CreatePipeline(pd, &why);
    if (!pipeline_) fprintf(stderr, "render: moving brackets and holograms cannot mark the upscaler's composition mask (%s)\n", why.c_str());
  }
  return static_cast<bool>(pipeline_);
}

void OverlayMarks::Draw(const View& view) {
  drawn = 0;
  if (!Moved()) return;
  device_->SetPipeline(pipeline_);
  device_->SetConstants(0, &view.constants, sizeof view.constants);
  for (size_t at = 0; at < moved_.size(); at += kMostShapes) {
    const size_t n = std::min(kMostShapes, moved_.size() - at);
    device_->SetConstants(2, &moved_[at], static_cast<uint32_t>(n * sizeof(Shape)));
    device_->Draw(36, 0, static_cast<uint32_t>(n));
    drawn += static_cast<int>(n);
  }
}

}  // namespace render
