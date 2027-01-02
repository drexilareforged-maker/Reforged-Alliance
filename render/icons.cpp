#include "icons.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <sstream>

#include "bp_reader.h"
#include "core/vfs.h"
#include "dds.h"
#include "log_print.h"  // [logsink] (the last include: its printf / fprintf macros)

namespace render {
namespace {

// Positions arrive in screen pixels. The colouring is the original's (its technique TStrategicIcon):
// a pixel whose colour is within half the colour cube's edge of middle grey takes the army's colour;
// black outlines and white markings stay as they are.
const char kShader[] = R"hlsl(
Texture2D symbols : register(t0);
Texture2D glass : register(t1);  // [glassicons] (GlassSheet)

struct VIn {
  float2 position : POSITION;
  float2 uv : TEXCOORD0;
  float4 color : COLOR;
};
struct VOut {
  float4 position : SV_Position;
  float2 uv : TEXCOORD0;
  float4 color : COLOR;
};
VOut VS(VIn i) {
  VOut o;
  o.position = float4(i.position.x * viewport.z * 2 - 1, 1 - i.position.y * viewport.w * 2, 0, 1);
  o.uv = i.uv;
  o.color = i.color;
  return o;
}
float4 Tinted(float4 c, float3 army, bool plain) {
  float3 d = c.rgb - 0.5;
  if (plain) c.rgb *= army;  // [shotglow] (the texture times the colour)
  else if (dot(d, d) < 0.25) c.rgb = army;
  return c;
}
// [glassicons] (TODO 363; StrategicIcons::GlassColour is the same on the CPU, for the minimap) `mask` a cell's four masks, `down` 0..1 the
// place from the cell's top, `lit` a selected unit's, `band` where the light band stands (below 0: none)
float3 Bright(float3 army) {
  const float light = dot(army, float3(0.30, 0.59, 0.11)), more = saturate((0.42 - light) / 0.42) * 0.16;
  const float top = max(max(army.r, army.g), max(army.b, 1e-3)), grow = 1 + (max(top, 0.85) / top - 1) * saturate(more * 8);
  return min(army * grow, 1) * (1 - more) + more;
}
// (`gold`: the edge gold in place of the army's colour, white for an army that is yellow itself)
float4 Glass(float4 mask, float down, float3 said, bool lit, float band, bool gold) {
  const float3 army = Bright(said);
  const float3 rim = !gold ? army : army.r > 0.7 && army.g > 0.45 && army.b < 0.45 ? float3(1, 1, 1) : float3(1, 0.76, 0.18);
  const float t = saturate((down - 0.22) / 0.56);
  float3 edge = lerp(lerp(float3(1, 1, 1), rim, lit ? 0.08 : 0.6), lerp(float3(1, 1, 1), rim, lit ? 0.3 : 0.95), t);
  if (band >= 0) edge = lerp(edge, float3(1, 1, 1), saturate(1 - abs(down - band) / 0.1) * 0.8);
  const float3 dark = float3(0.028, 0.047, 0.085) + army * 0.13;
  const float3 sign = min(edge * 0.35 + float3(0.66, 0.68, 0.70), 1);
  float4 o = float4(army, 1) * mask.a * (lit ? 1.0 : 0.75);
  o = float4(dark, 1) * mask.b + o * (1 - mask.b);
  o = float4(edge, 1) * mask.r + o * (1 - mask.r);
  o = float4(sign, 1) * mask.g + o * (1 - mask.g);
  return float4(o.a > 0 ? o.rgb / o.a : float3(0, 0, 0), o.a);
}
float4 PS(VOut i) : SV_Target {
  // [shotglow] (PR-19) a projectile's picture comes with its texture place moved 2 along u: drawn in its own colours, as
  // the original draws it (primbatcher.fx PrimBatcherPS: the texture times white), not by the grey rule below
  const bool plain = i.uv.x >= 1.5;
  const float2 uv = plain ? i.uv - float2(2, 0) : i.uv;
  const float3 army = i.color.rgb;
  // [iconsize] (2026-12-10) How many screen pixels a symbol pixel takes here, each way (the quads lie on whole pixels).
  // A whole number (100% on 1080 or 2160 lines, 200%, ...), or a bar (one texel: no change across it): the symbol's
  // pixel under the screen pixel's middle, as before, bit for bit. Otherwise sharp scaling: each symbol pixel a flat
  // square, the screen pixel on the seam between two of them a blend of both by how much of it each covers (their
  // colours tinted first, by their alpha), so no symbol pixel is a screen pixel wider than its neighbour.
  float2 t = uv * ATLAS_SIZE;
  float2 span = fwidth(t);
  float2 k = 1.0 / max(span, 1e-6);
  float4 c;
  if (i.uv.x >= 3.5) {  // [glassicons] the set's symbols: their texture place moved 4 along u, 6 a selected unit's; 4 more a gold edge
    const bool gold = i.uv.x >= 7.5;
    const float2 from = i.uv - float2(gold ? 4 : 0, 0);
    const bool lit = from.x >= 5.5;
    const float2 at = from - float2(lit ? 6 : 4, 0);
    const bool moves = i.uv.y < 1.5;  // (v moved 2 down: it stands still)
    const float2 place = float2(at.x, moves ? at.y : at.y - 2);
    // (the symbols of units that are not selected: each kind at its own time, so that a whole army never blinks at once)
    const float2 which = floor(place * 16);
    const float own = lit ? 0 : frac(which.x * 0.381 + which.y * 0.237);
    const float band = moves ? frac(time / 2.6 + own) * 1.3 - 0.15 : -1;
    c = Glass(glass.SampleLevel(samplerLinearClamp, place, 0), frac(place.y * 16), army, lit, band, gold);
    if (moves) c.rgb += (0.5 - 0.5 * cos(frac(time / 2.6 + own) * 6.2831853)) * 0.16 * c.rgb;  // (its glow)
    if (moves) {  // (the launcher's fac-flicker)
      const float p = frac(time / 5 + own);
      c.a *= p < 0.93 ? 1 : p < 0.94 ? 0.7 : p < 0.96 ? 1 : p < 0.97 ? 0.82 : 1;
    }
    c.a *= i.color.a;
    if (c.a <= 0) discard;
    return c;
  }
  if (any(span <= 1e-6) || all(abs(k - round(k)) < 0.01)) {
    c = Tinted(symbols.SampleLevel(samplerPointClamp, uv, 0), army, plain);
  } else {
    float2 seam = floor(t + 0.5);
    float2 s = seam + clamp((t - seam) * k, -0.5, 0.5) - 0.5;  // (texel middles at whole numbers)
    float2 a = floor(s);
    float2 f = s - a;
    int2 n = int2(a);
    float4 c00 = Tinted(symbols.Load(int3(n, 0)), army, plain), c10 = Tinted(symbols.Load(int3(n + int2(1, 0), 0)), army, plain);
    float4 c01 = Tinted(symbols.Load(int3(n + int2(0, 1), 0)), army, plain), c11 = Tinted(symbols.Load(int3(n + int2(1, 1), 0)), army, plain);
    float4 sum = float4(c00.rgb * c00.a, c00.a) * (1 - f.x) * (1 - f.y) + float4(c10.rgb * c10.a, c10.a) * f.x * (1 - f.y) +
                 float4(c01.rgb * c01.a, c01.a) * (1 - f.x) * f.y + float4(c11.rgb * c11.a, c11.a) * f.x * f.y;
    c = float4(sum.a > 0 ? sum.rgb / sum.a : float3(0, 0, 0), sum.a);
  }
  c.a *= i.color.a;
  if (c.a <= 0) discard;
  return c;
}
)hlsl";

const char kIconFolder[] = "/textures/ui/common/game/strategicicons/";

}  // namespace

bool StrategicIcons::Init(std::string* error) {
  // ([iconsize] the shared texture's size, for the shader's sharp scaling)
  std::string source = std::string(kViewShaderBlock) + "static const float ATLAS_SIZE = " + std::to_string(kAtlasSize) + ".0;\n" + kShader;
  gfx::PipelineDesc pd;
  pd.name = "strategic icons";
  pd.vertexSource = pd.pixelSource = source;
  pd.attrs = {{"POSITION", 0, gfx::AttrType::Float2, 0}, {"TEXCOORD", 0, gfx::AttrType::Float2, 8}, {"COLOR", 0, gfx::AttrType::UByte4N, 16}};
  pd.stride = sizeof(Vertex);
  pd.cull = gfx::Cull::None;
  pd.depthTest = pd.depthWrite = false;
  pd.blend = gfx::Blend::Alpha;
  pipeline_ = device_->CreatePipeline(pd, error);
  if (!pipeline_) return false;
  gfx::BufferDesc bd;
  bd.stride = sizeof(Vertex);
  bd.dynamic = true;
  buffer_ = device_->CreateBuffer(bd);
  atlasPixels_.assign(static_cast<size_t>(kAtlasSize) * kAtlasSize * 4, 0);
  // the last pixel: plain mid-grey, which the shader draws in whatever colour is asked (the bars)
  for (int c = 0; c < 4; ++c) atlasPixels_[atlasPixels_.size() - 4 + static_cast<size_t>(c)] = c < 3 ? 128 : 255;
  {  // [cmdring] (ours, 2026-12-11) the commanders' highlight ring, drawn here: a gold band with a dark edge on either side
     // around the 12-pixel commander symbol (16 when selected), soft only at its inner and outer rim and by alpha alone:
     // no pixel lies between gold and dark, which the shader's grey rule would take for the army's colour
    const int size = 22;
    const float middle = static_cast<float>(size) * 0.5f;
    std::vector<uint8_t> ring(static_cast<size_t>(size) * size * 4, 0);
    for (int y = 0; y < size; ++y)
      for (int x = 0; x < size; ++x) {
        const float dx = static_cast<float>(x) + 0.5f - middle, dy = static_cast<float>(y) + 0.5f - middle;
        const float r = std::sqrt(dx * dx + dy * dy);
        const float a = std::clamp(std::min((r - 6.9f) / 0.8f, (11.0f - r) / 0.8f), 0.0f, 1.0f);
        if (a <= 0) continue;
        const bool gold = r >= 7.9f && r < 9.9f;
        uint8_t* q = &ring[(static_cast<size_t>(y) * size + static_cast<size_t>(x)) * 4];
        q[0] = gold ? 255 : 24, q[1] = gold ? 200 : 16, q[2] = gold ? 40 : 0;
        q[3] = static_cast<uint8_t>(a * 255.0f + 0.5f);
      }
    ringIcon_ = Place("the commanders' ring", ring.data(), size, size);
  }
  return true;
}

// The symbol of that name, put into the shared texture when it is first asked for. -1: no such file.
int StrategicIcons::Icon(const std::string& name, const char* suffix) { return Load(name, kIconFolder + name + suffix + ".dds"); }

int StrategicIcons::Load(const std::string& name, const std::string& path, int size, bool clear) {
  auto known = iconByName_.find(name);
  if (known != iconByName_.end()) return known->second;
  int index = -1;
  auto file = vfs_->ReadFile(path);
  DdsImage image;
  std::vector<uint8_t> pixels;
  std::string error;
  if (!file) {
    fprintf(stderr, "render: strategic icon %s: file not found\n", path.c_str());
  } else if (!ParseDds(*file, &image, &error) || !DecodeRgba(image, 0, &pixels)) {
    fprintf(stderr, "render: strategic icon %s: %s\n", path.c_str(), error.empty() ? "a format symbols are not read from" : error.c_str());
  } else {
    if (size > 0 && size < image.width && size < image.height) {
      // made smaller: each new pixel the average of the old ones it covers (colours weighed by
      // their alpha, so see-through pixels do not darken the edge)
      std::vector<uint8_t> small(static_cast<size_t>(size) * static_cast<size_t>(size) * 4);
      for (int y = 0; y < size; ++y)
        for (int x = 0; x < size; ++x) {
          const int x0 = x * image.width / size, x1 = std::max((x + 1) * image.width / size, x0 + 1);
          const int y0 = y * image.height / size, y1 = std::max((y + 1) * image.height / size, y0 + 1);
          float sum[4] = {0, 0, 0, 0};
          for (int v = y0; v < y1; ++v)
            for (int u = x0; u < x1; ++u) {
              const uint8_t* p = &pixels[(static_cast<size_t>(v) * static_cast<size_t>(image.width) + static_cast<size_t>(u)) * 4];
              const float a = static_cast<float>(p[3]);
              sum[0] += static_cast<float>(p[0]) * a;
              sum[1] += static_cast<float>(p[1]) * a;
              sum[2] += static_cast<float>(p[2]) * a;
              sum[3] += a;
            }
          uint8_t* q = &small[(static_cast<size_t>(y) * static_cast<size_t>(size) + static_cast<size_t>(x)) * 4];
          const float count = static_cast<float>((x1 - x0) * (y1 - y0));
          for (int c = 0; c < 3; ++c) q[c] = static_cast<uint8_t>(sum[3] > 0 ? std::min(sum[c] / sum[3] + 0.5f, 255.0f) : 0.0f);
          q[3] = static_cast<uint8_t>(std::min(sum[3] / count + 0.5f, 255.0f));
        }
      pixels.swap(small);
      image.width = image.height = size;
    }
    if (clear) {
      // [depositmarks] (fix-ui2) a clear mark: the colours brightened (x1.35 and a lift, so that the dim green of the original's
      // mark reads), a dark outline of `r` pixels laid round whatever the picture shows (a black, mostly opaque ring where the
      // picture is empty and a shown pixel lies within r), the picture that much larger each way
      const int r = std::max(image.width, image.height) <= 8 ? 1 : 2;
      const int w = image.width + 2 * r, h = image.height + 2 * r;
      std::vector<uint8_t> out(static_cast<size_t>(w) * static_cast<size_t>(h) * 4, 0);
      auto shown = [&](int x, int y) {
        if (x < 0 || y < 0 || x >= image.width || y >= image.height) return 0;
        return static_cast<int>(pixels[(static_cast<size_t>(y) * static_cast<size_t>(image.width) + static_cast<size_t>(x)) * 4 + 3]);
      };
      for (int y = 0; y < h; ++y)
        for (int x = 0; x < w; ++x) {
          uint8_t* q = &out[(static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)) * 4];
          const int sx = x - r, sy = y - r;
          const int own = shown(sx, sy);
          if (own > 0) {
            const uint8_t* p = &pixels[(static_cast<size_t>(sy) * static_cast<size_t>(image.width) + static_cast<size_t>(sx)) * 4];
            for (int c = 0; c < 3; ++c) q[c] = static_cast<uint8_t>(std::min(255.0f, static_cast<float>(p[c]) * 1.35f + 28.0f));
            q[3] = static_cast<uint8_t>(std::min(255, own * 2));
            continue;
          }
          int near = 0;
          for (int dy = -r; dy <= r; ++dy)
            for (int dx = -r; dx <= r; ++dx)
              if (dx * dx + dy * dy <= r * r + (r > 1 ? 1 : 0)) near = std::max(near, shown(sx + dx, sy + dy));
          if (near > 0) {
            q[0] = q[1] = q[2] = 0;
            q[3] = static_cast<uint8_t>(std::min(230, near * 2));
          }
        }
      pixels.swap(out);
      image.width = w, image.height = h;
    }
    index = Place(path, pixels.data(), image.width, image.height);
  }
  iconByName_.emplace(name, index);
  return index;
}

int StrategicIcons::Place(const std::string& what, const uint8_t* pixels, int width, int height) {
  if (rowX_ + width + 1 > kAtlasSize) {  // the row is full: start the next
    rowX_ = 1;
    rowY_ += rowHeight_ + 1;
    rowHeight_ = 0;
  }
  if (width + 2 > kAtlasSize || rowY_ + height + 1 > kAtlasSize) {
    fprintf(stderr, "render: strategic icon %s: no room left in the symbols' texture\n", what.c_str());
    return -1;
  }
  for (int y = 0; y < height; ++y)
    std::memcpy(&atlasPixels_[(static_cast<size_t>(rowY_ + y) * kAtlasSize + static_cast<size_t>(rowX_)) * 4],
                &pixels[static_cast<size_t>(y) * static_cast<size_t>(width) * 4], static_cast<size_t>(width) * 4);
  const int index = static_cast<int>(rects_.size());
  rects_.push_back({rowX_, rowY_, width, height});
  rowX_ += width + 1;
  rowHeight_ = std::max(rowHeight_, height);
  atlasChanged_ = true;
  return index;
}

int StrategicIcons::BlipIcon(const std::string& name, const std::string& motion) {
  // [pick] (ui request 43) the original's blips: one of strategicIcons.lua's four GenericIcons, by what the unit is (its
  // blueprint's Physics.MotionType; CWldSession::RenderStrategicIcons 0x85b6e0, EGenericIconType): no tech level shown.
  // Without a motion type, by its own icon's name; and where the game's files have none of the four, as before (the
  // icon's own shape's generic)
  std::string plain;
  if (motion == "RULEUMT_Air") plain = "icon_fighter_generic";
  else if (motion == "RULEUMT_Water" || motion == "RULEUMT_SurfacingSub") plain = "icon_ship_generic";
  else if (motion.empty() || motion == "RULEUMT_None") {
    const bool mobile = name.find("land") != std::string::npos || name.find("ship") != std::string::npos || name.find("sub") != std::string::npos ||
                        name.find("fighter") != std::string::npos || name.find("bomber") != std::string::npos || name.find("gunship") != std::string::npos ||
                        name.find("commander") != std::string::npos || name.find("experimental") != std::string::npos;
    if (!motion.empty() || !mobile) plain = "icon_structure_generic";
    else if (name.find("ship") != std::string::npos || name.find("sub") != std::string::npos) plain = "icon_ship_generic";
    else if (name.find("fighter") != std::string::npos || name.find("bomber") != std::string::npos || name.find("gunship") != std::string::npos) plain = "icon_fighter_generic";
    else plain = "icon_land_generic";
  } else {
    plain = "icon_land_generic";  // (land, amphibious, hover)
  }
  if (vfs_->Exists(kIconFolder + plain + "_rest.dds")) return Icon(plain);
  const size_t under = name.rfind('_');
  if (under == std::string::npos) return -1;
  const std::string own = name.substr(0, under) + "_generic";
  return vfs_->Exists(kIconFolder + own + "_rest.dds") ? Icon(own) : -1;
}

const StrategicIcons::Kind* StrategicIcons::ForBlueprint(const std::string& blueprintPath) {
  auto known = kinds_.find(blueprintPath);
  if (known != kinds_.end()) return known->second.get();
  Kind* kind = kinds_.emplace(blueprintPath, std::make_unique<Kind>()).first->second.get();
  // (read from the file in either case: the simulation does not say it)
  auto text = vfs_->ReadFile(blueprintPath);
  BpValue bp;
  const bool readable = text && ReadBlueprintFile(*text, &bp);
  if (readable)
    for (const BpValue& weapon : bp["Weapon"].items)
      if (weapon["RenderFireClock"].kind == BpValue::Bool && weapon["RenderFireClock"].boolean) {
        kind->fireClock = true;
        const double rate = weapon["RateOfFire"].NumberOr(0);
        if (rate > 0 && rate * 3 <= 1 && weapon["RangeCategory"].StringOr(std::string()) == "UWRC_IndirectFire") kind->reload = std::max(kind->reload, static_cast<float>(1 / rate));  // [reloadbars]
      }
  if (readable) {  // [cmdring] a commander: COMMAND among its categories, and not SUBCOMMANDER (icons.h Kind::commander)
    bool command = false, support = false;
    for (const BpValue& category : bp["Categories"].items) {
      std::string c = category.StringOr(std::string());
      for (char& ch : c) ch = static_cast<char>(std::toupper(static_cast<unsigned char>(ch)));
      if (c == "COMMAND") command = true;
      if (c == "SUBCOMMANDER") support = true;
    }
    kind->commander = command && !support;
  }
  {  // [ui8] the kinds that share a symbol with another of their class (icons.h Kind::variant)
    static const char* const twins[] = {"/xrl0305/", "/xes0102/"};
    for (const char* d : twins)
      if (blueprintPath.find(d) != std::string::npos) kind->variant = 1;
  }
  {  // [ui8] the small build drones (icons.h Kind::drone), by their blueprint's file
    static const char* const drones[] = {"/ura0001/", "/ura0002/", "/uea0001/", "/uea0003/", "/xea3204/"};
    for (const char* d : drones)
      if (blueprintPath.find(d) != std::string::npos) kind->drone = true;
  }
  {  // [glassicons] the unit's id: its file's name without "_unit.bp"
    const size_t slash = blueprintPath.rfind('/'), end = blueprintPath.rfind("_unit.bp");
    if (slash != std::string::npos && end != std::string::npos && end > slash) kind->unit = blueprintPath.substr(slash + 1, end - slash - 1);
    for (char& c : kind->unit) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  }
  auto said = said_.find(blueprintPath);
  if (said != said_.end()) {  // the simulation's word for it, in place of the file's
    const Said& s = said->second;
    std::string name = s.icon;
    for (char& c : name) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    if (!name.empty()) {
      if (name.find("_reforged_") != std::string::npos) kind->variant = 0;  // [mapicons] a symbol of its own: no bar needed
      kind->icon = Icon(name);
      if (vfs_->Exists(kIconFolder + name + "_selected.dds")) kind->iconSelected = Icon(name + "_selected", "");
      kind->iconBlip = BlipIcon(name, readable ? bp["Physics"]["MotionType"].StringOr(std::string()) : std::string());
      kind->symbol = name, kind->symbolBlip = NameOf(kind->iconBlip), GlassFor(kind);
    }
    kind->priority = std::clamp(s.priority, 0, 255);
    if (s.fadeIn > 0) kind->fadeIn = s.fadeIn;
    if (s.selectionX > 0) kind->selectionX = s.selectionX;
    if (s.selectionZ > 0) kind->selectionZ = s.selectionZ;
    kind->selectionGiven = s.selectionX > 0 && s.selectionZ > 0;
    kind->selectionThickness = s.selectionThickness;
    for (int i = 0; i < 3; ++i) kind->selectionOffset[i] = s.selectionOffset[i];
    // (its life bar as the simulation's blueprint says it; where that says none, by the selection's size)
    kind->lifeBarSize = s.lifeBarSize > 0 ? s.lifeBarSize : kind->selectionX * 2;
    if (s.lifeBarHeight > 0) kind->lifeBarHeight = s.lifeBarHeight;
    kind->lifeBarOffset = s.lifeBarOffset > 0 ? s.lifeBarOffset : kind->selectionZ;
    kind->lifeBarNone = s.lifeBarNone;
    return kind;
  }
  if (!readable) return kind;  // the models report a blueprint that cannot be read
  kind->fadeIn = static_cast<float>(bp["Display"]["Mesh"]["IconFadeInZoom"].NumberOr(130));
  kind->priority = std::clamp(static_cast<int>(bp["StrategicIconSortPriority"].NumberOr(128)), 0, 255);
  std::string name = bp["StrategicIconName"].StringOr(std::string());
  for (char& c : name) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  if (!name.empty()) {
    kind->icon = Icon(name);
    if (vfs_->Exists(kIconFolder + name + "_selected.dds")) kind->iconSelected = Icon(name + "_selected", "");
    kind->iconBlip = BlipIcon(name, bp["Physics"]["MotionType"].StringOr("RULEUMT_None"));
    kind->symbol = name, kind->symbolBlip = NameOf(kind->iconBlip), GlassFor(kind);
  }
  kind->selectionX = static_cast<float>(bp["SelectionSizeX"].NumberOr(0.5));
  kind->selectionZ = static_cast<float>(bp["SelectionSizeZ"].NumberOr(0.5));
  kind->selectionGiven = bp["SelectionSizeX"].NumberOr(0) > 0 && bp["SelectionSizeZ"].NumberOr(0) > 0;
  kind->selectionThickness = static_cast<float>(bp["SelectionThickness"].NumberOr(0));
  kind->selectionOffset[0] = static_cast<float>(bp["SelectionCenterOffsetX"].NumberOr(0));
  kind->selectionOffset[1] = static_cast<float>(bp["SelectionCenterOffsetY"].NumberOr(0));
  kind->selectionOffset[2] = static_cast<float>(bp["SelectionCenterOffsetZ"].NumberOr(0));
  kind->lifeBarSize = static_cast<float>(bp["LifeBarSize"].NumberOr(kind->selectionX * 2));
  kind->lifeBarHeight = static_cast<float>(bp["LifeBarHeight"].NumberOr(0.075));
  kind->lifeBarOffset = static_cast<float>(bp["LifeBarOffset"].NumberOr(kind->selectionZ));
  kind->lifeBarNone = bp["LifeBarRender"].kind == BpValue::Bool && !bp["LifeBarRender"].boolean;
  return kind;
}

void StrategicIcons::Define(const std::string& blueprintPath, const std::string& icon, int priority, float fadeIn, float selectionX, float selectionZ,
                            float lifeBarSize, float lifeBarHeight, float lifeBarOffset, float selectionThickness,
                            const float* selectionOffset, bool lifeBarNone) {
  Said& s = said_[blueprintPath];
  s = {icon, priority, fadeIn, selectionX, selectionZ, lifeBarSize, lifeBarHeight, lifeBarOffset};
  s.selectionThickness = selectionThickness;
  s.lifeBarNone = lifeBarNone;
  for (int i = 0; selectionOffset && i < 3; ++i) s.selectionOffset[i] = selectionOffset[i];
  kinds_.erase(blueprintPath);  // read anew the next time a unit of that kind is shown
}

void StrategicIcons::Begin(const View& view) {
  view_ = view;
  listed_.clear();
  marks_.clear();
  under_.clear();
  bars_.clear();
  shots_.clear();  // [shoticons]
  // [iconsize] the screen's size times the player's (before 2026-12-10 the larger of the two: icons.h playerScale); the
  // bars by the screen's, as thick as before up to a player's 200%
  const float screen = ScreenScale(view.height), player = std::clamp(playerScale, 1.0f, 4.0f);
  pixel_ = scale > 0 ? scale : screen * player;
  barPixel_ = scale > 0 ? scale : std::max(screen, std::min(player, 2.0f));
  // [glassicons] the set's symbols made for this size (4 pixels a unit at the most: larger ones are drawn out from that)
  if (setOn_) {
    const int cell = std::clamp(static_cast<int>(std::lround(static_cast<float>(kGlassUnits) * pixel_)), 16, 128);
    if (cell != glassScreen_.cell) SizeGlass(&glassScreen_, cell), glassChanged_ = true;
  }
}

// [glassicons] (TODO 363; icons.h)
std::string StrategicIcons::NameOf(int icon) const {
  if (icon >= 0)
    for (const auto& [name, index] : iconByName_)
      if (index == icon) return name;
  return std::string();
}

void StrategicIcons::UseSet(const std::string& folder, int effects) {
  setEffects_ = effects;
  if (folder == setFolder_) return;
  setFolder_ = folder;
  setOn_ = false;
  setIcons_.clear(), setUnits_.clear(), glassByMasks_.clear(), glass_.clear(), setPixels_.clear(), glassLast_.clear(), glassSince_.clear();
  glassScreen_ = GlassSheet(), glassMap_ = GlassSheet();
  if (!folder.empty()) {
    auto sheet = vfs_->ReadFile(folder + "/sheet.dds"), list = vfs_->ReadFile(folder + "/icons.txt");
    DdsImage image;
    std::string error;
    if (!sheet || !list) fprintf(stderr, "render: icon set %s: sheet.dds or icons.txt not found, the game's own symbols stay\n", folder.c_str());
    else if (!ParseDds(*sheet, &image, &error) || !DecodeRgba(image, 0, &setPixels_) || image.width % 128 || image.height % 128 || image.width <= 0 || image.height <= 0)
      fprintf(stderr, "render: icon set %s: %s, the game's own symbols stay\n", folder.c_str(), error.empty() ? "a sheet of another form" : error.c_str());
    else {
      setWidth_ = image.width, setHeight_ = image.height, setRow_ = setWidth_ / 128;
      const int masks = setRow_ * (setHeight_ / 128) * 4;
      std::istringstream in(std::string(reinterpret_cast<const char*>(list->data()), list->size()));
      std::string line, what, name;
      while (std::getline(in, line)) {
        std::istringstream words(line);
        Masks m;
        if (!(words >> what >> name >> m.body >> m.rim >> m.sign >> m.marks >> m.brackets) || (what != "icon" && what != "unit")) continue;
        bool good = true;
        std::string more;
        m.gold = (words >> more) && more == "gold";
        for (const int v : {m.body, m.rim, m.sign, m.marks, m.brackets}) good = good && v >= -1 && v < masks;
        if (good) (what == "icon" ? setIcons_ : setUnits_)[name] = m;
      }
      SizeGlass(&glassMap_, kGlassUnits);
      setOn_ = !setIcons_.empty();
    }
  }
  for (auto& [path, kind] : kinds_) GlassFor(kind.get());
}

int StrategicIcons::GlassOf(const std::string& symbol, const std::string& unit) {
  if (!setOn_) return -1;
  auto found = unit.empty() ? setUnits_.end() : setUnits_.find(unit);
  if (found == setUnits_.end()) {
    found = setIcons_.find(symbol);
    if (found == setIcons_.end()) return -1;
  }
  const Masks& m = found->second;
  const std::string key = std::to_string(m.body) + " " + std::to_string(m.rim) + " " + std::to_string(m.sign) + " " + std::to_string(m.marks) + " " + std::to_string(m.brackets) + (m.gold ? " gold" : "");
  auto known = glassByMasks_.find(key);
  if (known != glassByMasks_.end()) return known->second;
  if (glass_.size() >= static_cast<size_t>(kGlassRow) * kGlassRow) return -1;  // (full: the game's own symbol)
  const int index = static_cast<int>(glass_.size());
  glass_.push_back(m), glassLast_.push_back(-1e9f), glassSince_.push_back(-1e9f);
  glassByMasks_.emplace(key, index);
  if (glassScreen_.cell > 0) MakeGlass(static_cast<size_t>(index), &glassScreen_), glassChanged_ = true;
  MakeGlass(static_cast<size_t>(index), &glassMap_);
  return index;
}

bool StrategicIcons::SetPicture(const std::string& name, const std::string& unit, const float color[3], int cell, std::vector<uint32_t>* pixels) {
  cell = std::clamp(cell, 16, 128);
  if (setOn_ && glassScreen_.cell != cell) SizeGlass(&glassScreen_, cell);
  const int glass = GlassOf(name, unit);
  if (glass < 0) return false;
  const size_t n = static_cast<size_t>(cell), side = n * kGlassRow, left = static_cast<size_t>(glass % kGlassRow) * n, top = static_cast<size_t>(glass / kGlassRow) * n;
  pixels->assign(n * n, 0);
  for (size_t y = 0; y < n; ++y)
    for (size_t x = 0; x < n; ++x) {
      float c[4];
      GlassColour(&glassScreen_.pixels[((top + y) * side + left + x) * 4], (static_cast<float>(y) + 0.5f) / static_cast<float>(n), color, false, -1, glass_[static_cast<size_t>(glass)].gold, c);
      auto byte = [](float v) { return static_cast<uint32_t>(std::clamp(v, 0.0f, 1.0f) * 255.0f + 0.5f); };
      (*pixels)[y * n + x] = byte(c[3]) << 24 | byte(c[0]) << 16 | byte(c[1]) << 8 | byte(c[2]);
    }
  return true;
}

void StrategicIcons::GlassFor(Kind* kind) {
  kind->glass = kind->icon >= 0 && !kind->symbol.empty() ? GlassOf(kind->symbol, kind->unit) : -1;
  kind->glassBlip = kind->iconBlip >= 0 && !kind->symbolBlip.empty() ? GlassOf(kind->symbolBlip, std::string()) : -1;
}

void StrategicIcons::SizeGlass(GlassSheet* sheet, int cell) const {
  sheet->cell = cell;
  const size_t side = static_cast<size_t>(cell) * kGlassRow;
  sheet->pixels.assign(side * side * 4, 0);
  sheet->bounds.clear(), sheet->low.clear();
  for (size_t i = 0; i < glass_.size(); ++i) MakeGlass(i, sheet);
}

// One symbol put into its cell: its masks made that small (each pixel the average of what it covers), the glow and the dark line round
// it blurred from its outline.
void StrategicIcons::MakeGlass(size_t which, GlassSheet* sheet) const {
  const int n = sheet->cell;
  const size_t count = static_cast<size_t>(n) * static_cast<size_t>(n);
  auto small = [&](int mask) {
    std::vector<float> out(count, 0.0f);
    if (mask < 0) return out;
    const int left = mask / 4 % setRow_ * 128, top = mask / 4 / setRow_ * 128, channel = mask % 4;
    const float step = 128.0f / static_cast<float>(n);
    std::vector<float> across(static_cast<size_t>(n) * 128, 0.0f);  // first across, then down
    auto share = [&](int i, auto&& add) {
      const float a = static_cast<float>(i) * step, b = a + step;
      for (int s = static_cast<int>(a); s < 128 && static_cast<float>(s) < b; ++s) add(s, (std::min(b, static_cast<float>(s + 1)) - std::max(a, static_cast<float>(s))) / step);
    };
    for (int y = 0; y < 128; ++y)
      for (int x = 0; x < n; ++x)
        share(x, [&](int s, float w) { across[static_cast<size_t>(y * n + x)] += w * static_cast<float>(setPixels_[(static_cast<size_t>(top + y) * static_cast<size_t>(setWidth_) + static_cast<size_t>(left + s)) * 4 + static_cast<size_t>(channel)]) / 255.0f; });
    for (int y = 0; y < n; ++y)
      share(y, [&](int s, float w) { for (int x = 0; x < n; ++x) out[static_cast<size_t>(y * n + x)] += w * across[static_cast<size_t>(s * n + x)]; });
    return out;
  };
  auto blurred = [&](const std::vector<float>& from, float sigma) {
    const int reach = std::max(1, static_cast<int>(std::ceil(sigma * 3)));
    std::vector<float> weight(static_cast<size_t>(reach) + 1), one(count, 0.0f), out(count, 0.0f);
    float sum = 0;
    for (int i = 0; i <= reach; ++i) weight[static_cast<size_t>(i)] = std::exp(-0.5f * static_cast<float>(i * i) / (sigma * sigma)), sum += weight[static_cast<size_t>(i)] * (i ? 2.0f : 1.0f);
    for (int pass = 0; pass < 2; ++pass) {
      const std::vector<float>& a = pass ? one : from;
      std::vector<float>& b = pass ? out : one;
      for (int y = 0; y < n; ++y)
        for (int x = 0; x < n; ++x) {
          float v = 0;
          for (int i = -reach; i <= reach; ++i) {
            const int qx = pass ? x : x + i, qy = pass ? y + i : y;
            if (qx >= 0 && qy >= 0 && qx < n && qy < n) v += a[static_cast<size_t>(qy * n + qx)] * weight[static_cast<size_t>(std::abs(i))];
          }
          b[static_cast<size_t>(y * n + x)] = v / sum;
        }
    }
    return out;
  };
  const Masks& m = glass_[which];
  const std::vector<float> body = small(m.body), rim = small(m.rim), sign = small(m.sign), marks = small(m.marks), brackets = small(m.brackets);
  std::vector<float> whole(count);
  for (size_t i = 0; i < count; ++i) whole[i] = std::min(1.0f, body[i] + marks[i] + brackets[i]);
  const float unit = static_cast<float>(n) / static_cast<float>(kGlassUnits);
  const std::vector<float> glow = blurred(whole, 1.5f * unit), line = blurred(whole, 0.45f * unit);
  const size_t side = static_cast<size_t>(n) * kGlassRow, left = which % kGlassRow * static_cast<size_t>(n), top = which / kGlassRow * static_cast<size_t>(n);
  auto byte = [](float v) { return static_cast<uint8_t>(std::clamp(v, 0.0f, 1.0f) * 255.0f + 0.5f); };
  int x0 = n, y0 = n, x1 = 0, y1 = 0, low = 0;
  for (int y = 0; y < n; ++y)
    for (int x = 0; x < n; ++x) {
      const size_t i = static_cast<size_t>(y * n + x);
      uint8_t* q = &sheet->pixels[((top + static_cast<size_t>(y)) * side + left + static_cast<size_t>(x)) * 4];
      q[0] = byte(std::max(rim[i], brackets[i])), q[1] = byte(std::max(sign[i], marks[i]));
      q[2] = byte(std::max(body[i], std::min(1.0f, line[i] * 2) * 0.85f)), q[3] = byte(glow[i]);
      if (q[0] > 64 || q[1] > 64) low = y + 1;
      if (q[0] > 4 || q[1] > 4 || q[2] > 4 || q[3] > 4) x0 = std::min(x0, x), y0 = std::min(y0, y), x1 = std::max(x1, x + 1), y1 = std::max(y1, y + 1);
    }
  if (sheet->bounds.size() <= which) sheet->bounds.resize(which + 1), sheet->low.resize(which + 1);
  sheet->low[which] = low;
  sheet->bounds[which] = x1 > x0 ? Rect{x0, y0, x1 - x0, y1 - y0} : Rect{0, 0, 1, 1};
}

float StrategicIcons::BarDrop(const Kind* kind, Vec3 position, Vec3 barAt) const {
  if (!setOn_ || !showSymbols || kind->glass < 0 || glassScreen_.cell <= 0 || (!always && ComeIn(kind, position) <= 0)) return 0;
  float x, y, bx, by;
  if (!OnScreen(position, &x, &y) || !OnScreen(barAt, &bx, &by)) return 0;
  const float whole = std::round(static_cast<float>(kGlassUnits) * pixel_);
  const float under = std::floor(y - whole * 0.5f + 0.5f) + static_cast<float>(glassScreen_.low[static_cast<size_t>(kind->glass)]) * whole / static_cast<float>(glassScreen_.cell) + 1;
  return std::max(0.0f, std::ceil(under - by));
}

// (a player's dark colour made lighter, so that the edge and the glow of a dark blue or green show on dark ground; the shader's Bright)
static void Bright(const float army[3], float out[3]) {
  const float light = army[0] * 0.30f + army[1] * 0.59f + army[2] * 0.11f, more = std::clamp((0.42f - light) / 0.42f, 0.0f, 1.0f) * 0.16f;
  const float top = std::max({army[0], army[1], army[2], 1e-3f}), grow = 1 + (std::max(top, 0.85f) / top - 1) * std::clamp(more * 8, 0.0f, 1.0f);
  for (int c = 0; c < 3; ++c) out[c] = std::min(army[c] * grow, 1.0f) * (1 - more) + more;
}

// (the shader's Glass, its values)
void StrategicIcons::GlassColour(const uint8_t* mask, float down, const float said[3], bool lit, float band, bool gold, float out[4]) const {
  float army[3];
  Bright(said, army);
  static const float white[3] = {1, 1, 1}, yellow[3] = {1, 0.76f, 0.18f};
  const float* rim = !gold ? army : army[0] > 0.7f && army[1] > 0.45f && army[2] < 0.45f ? white : yellow;
  const float t = std::clamp((down - 0.22f) / 0.56f, 0.0f, 1.0f), m[4] = {static_cast<float>(mask[0]) / 255.0f, static_cast<float>(mask[1]) / 255.0f, static_cast<float>(mask[2]) / 255.0f, static_cast<float>(mask[3]) / 255.0f};
  const float shine = band >= 0 ? std::clamp(1 - std::abs(down - band) / 0.1f, 0.0f, 1.0f) * 0.8f : 0.0f;
  static const float deep[3] = {0.028f, 0.047f, 0.085f}, pale[3] = {0.66f, 0.68f, 0.70f};
  const float glow = m[3] * (lit ? 1.0f : 0.75f);
  out[3] = glow;
  for (const int layer : {2, 0, 1}) out[3] = m[layer] + out[3] * (1 - m[layer]);
  for (int c = 0; c < 3; ++c) {
    const float hi = 1 + (rim[c] - 1) * (lit ? 0.08f : 0.6f), lo = 1 + (rim[c] - 1) * (lit ? 0.3f : 0.95f);
    float edge = hi + (lo - hi) * t;
    edge += (1 - edge) * shine;
    float v = army[c] * glow;
    v = (deep[c] + army[c] * 0.13f) * m[2] + v * (1 - m[2]);
    v = edge * m[0] + v * (1 - m[0]);
    v = std::min(edge * 0.35f + pale[c], 1.0f) * m[1] + v * (1 - m[1]);
    out[c] = out[3] > 0 ? v / out[3] : 0.0f;
  }
}

float StrategicIcons::ScreenScale(int height) {
  const float lines = static_cast<float>(height) / 1080.0f;
  return std::max({1.0f, lines, std::floor(lines + 0.25f)});
}

void StrategicIcons::Blit(const Kind* kind, Vec3 color, bool selected, int cx, int cy, uint32_t* pixels, int width, int height, bool blip, bool known, float dim) const {
  const bool generic = blip && !known && kind->iconBlip >= 0;
  const int icon = generic ? kind->iconBlip : selected && kind->iconSelected >= 0 ? kind->iconSelected : kind->icon;
  if (icon < 0) return;
  auto byte = [](float v) { return static_cast<uint32_t>(std::clamp(v, 0.0f, 1.0f) * 255.0f + 0.5f); };
  const uint32_t army[3] = {byte(color.x), byte(color.y), byte(color.z)};
  // [cmdring] a commander's ring under its symbol (not on a blip that shows only the generic symbol)
  const bool ring = commanderHighlight >= 1 && kind->commander && !generic && ringIcon_ >= 0;
  const int glass = setOn_ ? generic ? kind->glassBlip : kind->glass : -1;  // [glassicons]
  for (const int which : {ring ? ringIcon_ : -1, glass < 0 ? icon : -1}) {
    if (which < 0) continue;
    const Rect& r = rects_[static_cast<size_t>(which)];
    for (int y = 0; y < r.height; ++y) {
      const int py = cy - r.height / 2 + y;
      if (py < 0 || py >= height) continue;
      for (int x = 0; x < r.width; ++x) {
        const int px = cx - r.width / 2 + x;
        if (px < 0 || px >= width) continue;
        const uint8_t* s = &atlasPixels_[(static_cast<size_t>(r.y + y) * kAtlasSize + static_cast<size_t>(r.x + x)) * 4];
        if (s[3] == 0) continue;
        // the shader's rule: within half the colour cube's edge of middle grey, the army's colour
        const float d0 = static_cast<float>(s[0]) / 255.0f - 0.5f, d1 = static_cast<float>(s[1]) / 255.0f - 0.5f, d2 = static_cast<float>(s[2]) / 255.0f - 0.5f;
        const bool tinted = d0 * d0 + d1 * d1 + d2 * d2 < 0.25f;
        const uint32_t c[3] = {tinted ? army[0] : s[0], tinted ? army[1] : s[1], tinted ? army[2] : s[2]};
        uint32_t& to = pixels[static_cast<size_t>(py) * static_cast<size_t>(width) + static_cast<size_t>(px)];
        // [unfinishedmap] (fix-ui2, sheet No. 33 / PR-142: the minimap's symbol of a unit still being built, dimmed as the world view's: ui8's Unfinished Icons; 1: as the original)
        const uint32_t a = dim >= 1.0f ? s[3] : static_cast<uint32_t>(static_cast<float>(s[3]) * dim + 0.5f), ia = 255 - a;
        const uint32_t red = (c[0] * a + ((to >> 16) & 0xff) * ia) / 255, green = (c[1] * a + ((to >> 8) & 0xff) * ia) / 255,
                       blue = (c[2] * a + (to & 0xff) * ia) / 255;
        to = 0xff000000u | red << 16 | green << 8 | blue;
      }
    }
  }
  if (glass >= 0) BlitGlass(glass, color, selected, cx, cy, pixels, width, height, dim);  // [glassicons]
}

// [glassicons] the set's symbol into plain pixels, its cell's middle at (cx, cy) (Blit's)
void StrategicIcons::BlitGlass(int glass, Vec3 color, bool selected, int cx, int cy, uint32_t* pixels, int width, int height, float dim) const {
  const int n = glassMap_.cell;
  const Rect& r = glassMap_.bounds[static_cast<size_t>(glass)];
  const size_t side = static_cast<size_t>(n) * kGlassRow, left = static_cast<size_t>(glass % kGlassRow * n), top = static_cast<size_t>(glass / kGlassRow * n);
  const float army[3] = {std::clamp(color.x, 0.0f, 1.0f), std::clamp(color.y, 0.0f, 1.0f), std::clamp(color.z, 0.0f, 1.0f)};
  for (int y = r.y; y < r.y + r.height; ++y) {
    const int py = cy - n / 2 + y;
    if (py < 0 || py >= height) continue;
    for (int x = r.x; x < r.x + r.width; ++x) {
      const int px = cx - n / 2 + x;
      if (px < 0 || px >= width) continue;
      float c[4];
      GlassColour(&glassMap_.pixels[((top + static_cast<size_t>(y)) * side + left + static_cast<size_t>(x)) * 4], (static_cast<float>(y) + 0.5f) / static_cast<float>(n), army, selected, -1, glass_[static_cast<size_t>(glass)].gold, c);
      const float a = c[3] * std::min(dim, 1.0f);
      uint32_t& to = pixels[static_cast<size_t>(py) * static_cast<size_t>(width) + static_cast<size_t>(px)];
      uint32_t made = 0xff000000u;
      for (int k = 0; k < 3; ++k) {
        const int shift = 16 - 8 * k;
        made |= static_cast<uint32_t>(std::clamp(c[k] * 255.0f * a + static_cast<float>((to >> shift) & 0xff) * (1 - a) + 0.5f, 0.0f, 255.0f)) << shift;
      }
      to = made;
    }
  }
}

// Where a place in the world is in the picture, in pixels; false: behind the camera.
bool StrategicIcons::OnScreen(Vec3 position, float* x, float* y) const {
  const Mat4& m = view_.constants.viewProj;
  const float w = m.m[3][0] * position.x + m.m[3][1] * position.y + m.m[3][2] * position.z + m.m[3][3];
  if (w <= 1e-4f) return false;
  const float nx = (m.m[0][0] * position.x + m.m[0][1] * position.y + m.m[0][2] * position.z + m.m[0][3]) / w;
  const float ny = (m.m[1][0] * position.x + m.m[1][1] * position.y + m.m[1][2] * position.z + m.m[1][3]) / w;
  *x = (nx * 0.5f + 0.5f) * static_cast<float>(view_.width);
  *y = (0.5f - ny * 0.5f) * static_cast<float>(view_.height);
  return true;
}

// [supcom-fork] (AddBar's body as it was: what it lists made in `out`, for AddBar and AddBarTo, icons.h)
bool StrategicIcons::MakeBar(Bar* out, Vec3 position, float fraction, float widthPixels, int kind, float drop, float thick) const {
  float x, y;
  if (!OnScreen(position, &x, &y)) return false;
  if (x < -100 || y < -100 || x > static_cast<float>(view_.width) + 100 || y > static_cast<float>(view_.height) + 100) return false;
  *out = {x, y + drop, widthPixels, std::clamp(fraction, 0.0f, 1.0f), kind, thick};
  return true;
}

void StrategicIcons::AddBar(Vec3 position, float fraction, float widthPixels, int kind, float drop, float thick) {
  Bar bar;
  if (MakeBar(&bar, position, fraction, widthPixels, kind, drop, thick)) bars_.push_back(bar);
}

void StrategicIcons::AddBarTo(Apart* to, Vec3 position, float fraction, float widthPixels, int kind, float drop, float thick) const {
  Bar bar;
  if (MakeBar(&bar, position, fraction, widthPixels, kind, drop, thick)) to->bars.push_back(bar);
}

bool StrategicIcons::AnchorOf(const std::vector<Bar>& bars, size_t from, float pixel, float* x, float* y) {
  bool any = false;
  for (size_t i = from; i < bars.size(); ++i) {
    const Bar& bar = bars[i];
    // (as Draw: the bar from floor(y), max(thick, 2) pixels high at this frame's scale)
    const float bottom = std::floor(bar.y) + std::max(bar.thick, 2.0f) * pixel;
    *x = std::floor(bar.x);
    *y = any ? std::max(*y, bottom) : bottom;
    any = true;
  }
  return any;
}

bool StrategicIcons::BarsAnchor(size_t from, float* x, float* y) const { return AnchorOf(bars_, from, barPixel_, x, y); }

// [supcom-fork] (AddMark's body as it was)
bool StrategicIcons::MakeMark(Listed* out, int icon, Vec3 position, float lift) const {
  if (icon < 0) return false;
  float x, y;
  if (!OnScreen(position, &x, &y)) return false;
  y -= lift;
  if (x < -100 || y < -100 || x > static_cast<float>(view_.width) + 100 || y > static_cast<float>(view_.height) + 100) return false;
  *out = {x, y, icon, 0xffffffffu, 0};
  return true;
}

void StrategicIcons::AddMark(int icon, Vec3 position, float lift) {
  Listed mark;
  if (MakeMark(&mark, icon, position, lift)) marks_.push_back(mark);
}

void StrategicIcons::AddMarkTo(Apart* to, int icon, Vec3 position, float lift) const {
  Listed mark;
  if (MakeMark(&mark, icon, position, lift)) to->marks.push_back(mark);
}

// [supcom-fork] (G3: 50,000 units; icons.h, Apart)
void StrategicIcons::Take(const Apart& from, size_t listed0, size_t listed1, size_t bars0, size_t bars1, size_t marks0, size_t marks1) {
  if (listed1 > listed0) listed_.insert(listed_.end(), from.listed.begin() + static_cast<std::ptrdiff_t>(listed0), from.listed.begin() + static_cast<std::ptrdiff_t>(listed1));
  if (bars1 > bars0) bars_.insert(bars_.end(), from.bars.begin() + static_cast<std::ptrdiff_t>(bars0), from.bars.begin() + static_cast<std::ptrdiff_t>(bars1));
  if (marks1 > marks0) marks_.insert(marks_.end(), from.marks.begin() + static_cast<std::ptrdiff_t>(marks0), from.marks.begin() + static_cast<std::ptrdiff_t>(marks1));
}

void StrategicIcons::CopyApart(size_t listedFrom, size_t barsFrom, size_t marksFrom, Apart* to) const {
  to->Clear();
  if (listedFrom < listed_.size()) to->listed.assign(listed_.begin() + static_cast<std::ptrdiff_t>(listedFrom), listed_.end());
  if (barsFrom < bars_.size()) to->bars.assign(bars_.begin() + static_cast<std::ptrdiff_t>(barsFrom), bars_.end());
  if (marksFrom < marks_.size()) to->marks.assign(marks_.begin() + static_cast<std::ptrdiff_t>(marksFrom), marks_.end());
}

void StrategicIcons::Cut(size_t listed, size_t bars, size_t marks) {
  if (listed < listed_.size()) listed_.resize(listed);
  if (bars < bars_.size()) bars_.resize(bars);
  if (marks < marks_.size()) marks_.resize(marks);
}

bool StrategicIcons::SameAs(size_t listedAt, size_t barsAt, size_t marksAt, const Apart& from, size_t listed0, size_t listed1, size_t bars0,
                            size_t bars1, size_t marks0, size_t marks1) const {
  if (listed_.size() != listedAt + (listed1 - listed0) || bars_.size() != barsAt + (bars1 - bars0) || marks_.size() != marksAt + (marks1 - marks0)) return false;
  auto bits = [](const auto& a, const auto& b) { return std::memcmp(&a, &b, sizeof a) == 0; };  // (floats: bit for bit)
  auto listed = [&](const Listed& a, const Listed& b) { return bits(a.x, b.x) && bits(a.y, b.y) && a.icon == b.icon && a.color == b.color && a.priority == b.priority && a.ring == b.ring && a.tag == b.tag && a.glass == b.glass && a.lit == b.lit; };
  for (size_t i = listed0; i < listed1; ++i)
    if (!listed(listed_[listedAt + (i - listed0)], from.listed[i])) return false;
  for (size_t i = marks0; i < marks1; ++i)
    if (!listed(marks_[marksAt + (i - marks0)], from.marks[i])) return false;
  for (size_t i = bars0; i < bars1; ++i) {
    const Bar& a = bars_[barsAt + (i - bars0)];
    const Bar& b = from.bars[i];
    if (!bits(a.x, b.x) || !bits(a.y, b.y) || !bits(a.width, b.width) || !bits(a.fraction, b.fraction) || a.kind != b.kind || !bits(a.thick, b.thick)) return false;
  }
  return true;
}

void StrategicIcons::AddUnder(int icon, Vec3 position, float alpha, int glass, uint32_t color, float big) {
  if ((icon < 0 && glass < 0) || alpha <= 0.004f) return;
  float x, y;
  if (!OnScreen(position, &x, &y)) return;
  if (x < -40 || y < -40 || x > static_cast<float>(view_.width) + 40 || y > static_cast<float>(view_.height) + 40) return;
  Listed l{x, y, icon, (static_cast<uint32_t>(std::min(alpha, 1.0f) * 255.0f + 0.5f) << 24) | (glass >= 0 ? color & 0xffffffu : 0xffffffu), 0};
  l.glass = glass, l.big = big;
  under_.push_back(l);
}

// [shoticons] (icons.h) Kept at the screen's place of the projectile, rounded down to a whole pixel as the original does
// (0x8682dd: its projected x and y floored, the quad round them).
void StrategicIcons::AddShot(Vec3 position, int icon, float size, uint32_t color, float glow) {
  float x, y;
  if (!OnScreen(position, &x, &y)) return;
  if (x < -40 || y < -40 || x > static_cast<float>(view_.width) + 40 || y > static_cast<float>(view_.height) + 40) return;
  // ([shotglow] the halo made here, before Draw lays the symbols' texture on the card)
  const int halo = icon >= 0 && glow > 0 ? GlowOf(icon) : -1;
  shots_.push_back({std::floor(x), std::floor(y), icon, size, color, halo >= 0 ? glow : 0.0f, halo});
}

// [shotglow] (icons.h) A picture's halo, made once: the picture with a border of a third of its size (3 pixels at least)
// each side, blurred (four box passes, colours weighed by their alpha), its alpha doubled so the glow reads round the
// picture's edge, in the picture's own colours. OURS, INFERRED: the original writes its pulsing alpha into the frame's
// alpha (primbatcher.fx TCommandGlow, AlphaBlend_Disable_Write_A), where its bloom pass makes the glow; this stands in.
int StrategicIcons::GlowOf(int icon) {
  if (icon < 0 || static_cast<size_t>(icon) >= rects_.size()) return -1;
  auto known = glowOf_.find(icon);
  if (known != glowOf_.end()) return known->second;
  const Rect r = rects_[static_cast<size_t>(icon)];
  const int pad = std::max(3, std::max(r.width, r.height) / 3);
  const int w = r.width + 2 * pad, h = r.height + 2 * pad;
  std::vector<float> premul(static_cast<size_t>(w) * static_cast<size_t>(h) * 4, 0.0f), next(premul.size());
  for (int y = 0; y < r.height; ++y)
    for (int x = 0; x < r.width; ++x) {
      const uint8_t* s = &atlasPixels_[(static_cast<size_t>(r.y + y) * kAtlasSize + static_cast<size_t>(r.x + x)) * 4];
      float* d = &premul[(static_cast<size_t>(y + pad) * static_cast<size_t>(w) + static_cast<size_t>(x + pad)) * 4];
      const float a = static_cast<float>(s[3]) / 255.0f;
      for (int c = 0; c < 3; ++c) d[c] = static_cast<float>(s[c]) / 255.0f * a;
      d[3] = a;
    }
  const int radius = std::max(1, pad / 2);
  for (int pass = 0; pass < 4; ++pass) {  // (across, down, across, down)
    const bool across = (pass & 1) == 0;
    for (int y = 0; y < h; ++y)
      for (int x = 0; x < w; ++x) {
        float sum[4] = {0, 0, 0, 0};
        for (int k = -radius; k <= radius; ++k) {
          const int qx = across ? x + k : x, qy = across ? y : y + k;
          if (qx < 0 || qy < 0 || qx >= w || qy >= h) continue;
          const float* s = &premul[(static_cast<size_t>(qy) * static_cast<size_t>(w) + static_cast<size_t>(qx)) * 4];
          for (int c = 0; c < 4; ++c) sum[c] += s[c];
        }
        float* d = &next[(static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)) * 4];
        for (int c = 0; c < 4; ++c) d[c] = sum[c] / static_cast<float>(2 * radius + 1);
      }
    premul.swap(next);
  }
  std::vector<uint8_t> out(static_cast<size_t>(w) * static_cast<size_t>(h) * 4, 0);
  for (size_t i = 0; i < out.size(); i += 4) {
    const float a = premul[i + 3];
    if (a <= 1e-4f) continue;
    for (size_t c = 0; c < 3; ++c) out[i + c] = static_cast<uint8_t>(std::clamp(premul[i + c] / a, 0.0f, 1.0f) * 255.0f + 0.5f);
    out[i + 3] = static_cast<uint8_t>(std::clamp(a * 2.0f, 0.0f, 1.0f) * 255.0f + 0.5f);
  }
  const int index = Place("projectile glow " + std::to_string(icon), out.data(), w, h);
  glowOf_.emplace(icon, index);
  return index;
}

void StrategicIcons::BlitShot(int icon, float size, uint32_t color, int cx, int cy, uint32_t* pixels, int width, int height) const {
  auto put = [&](int px, int py, uint32_t r, uint32_t g, uint32_t b, uint32_t a) {
    if (px < 0 || py < 0 || px >= width || py >= height || a == 0) return;
    uint32_t& to = pixels[static_cast<size_t>(py) * static_cast<size_t>(width) + static_cast<size_t>(px)];
    const uint32_t ia = 255 - a;
    to = 0xff000000u | ((r * a + ((to >> 16) & 0xff) * ia) / 255) << 16 | ((g * a + ((to >> 8) & 0xff) * ia) / 255) << 8 | ((b * a + (to & 0xff) * ia) / 255);
  };
  if (icon < 0) {  // (a square `size` pixels across round the pixel, as AddShot's; at least one pixel)
    const int wide = std::max(1, static_cast<int>(std::lround(size)));
    const int x0 = cx - wide / 2, y0 = cy - wide / 2;
    for (int y = y0; y < y0 + wide; ++y)
      for (int x = x0; x < x0 + wide; ++x) put(x, y, color & 0xff, (color >> 8) & 0xff, (color >> 16) & 0xff, color >> 24);
    return;
  }
  if (static_cast<size_t>(icon) >= rects_.size()) return;
  const Rect& r = rects_[static_cast<size_t>(icon)];
  for (int y = 0; y < r.height; ++y)
    for (int x = 0; x < r.width; ++x) {
      const uint8_t* s = &atlasPixels_[(static_cast<size_t>(r.y + y) * kAtlasSize + static_cast<size_t>(r.x + x)) * 4];
      put(cx - r.width / 2 + x, cy - r.height / 2 + y, s[0], s[1], s[2], s[3]);
    }
}

// [supcom-fork] (Add's body as it was: what it lists made in `out`, for Add and AddTo, icons.h)
bool StrategicIcons::MakeListed(Listed* out, const Kind* kind, Vec3 position, Vec3 color, bool selected, bool blip, bool known, float dim) const {
  if (kind->icon < 0) return false;
  const int icon = blip && !known && kind->iconBlip >= 0 ? kind->iconBlip : selected && kind->iconSelected >= 0 ? kind->iconSelected : kind->icon;
  // how far it has come in ([iconzoom] ComeIn: by the zoom, as the original measures it)
  float alpha = ComeIn(kind, position);
  if (blip || always) alpha = 1;  // (a blip is all there is to see of the unit; or the player wants them at every distance)
  alpha *= dim;  // [ui8] (an unfinished unit's symbol, or a drone's: dimmed; 1: as the original)
  if (alpha <= 0) return false;
  float x, y;
  if (!OnScreen(position, &x, &y)) return false;
  const Rect& r = rects_[static_cast<size_t>(icon)];
  const int glass = setOn_ ? blip && !known && kind->iconBlip >= 0 ? kind->glassBlip : kind->glass : -1;  // [glassicons]
  const float halfW = static_cast<float>(glass >= 0 ? kGlassUnits : r.width) * pixel_ * 0.5f, halfH = static_cast<float>(glass >= 0 ? kGlassUnits : r.height) * pixel_ * 0.5f;
  if (x + halfW < 0 || y + halfH < 0 || x - halfW > static_cast<float>(view_.width) || y - halfH > static_cast<float>(view_.height)) return false;
  auto byte = [](float v) { return static_cast<uint32_t>(std::clamp(v, 0.0f, 1.0f) * 255.0f + 0.5f); };
  *out = {x, y, icon, byte(alpha) << 24 | byte(color.z) << 16 | byte(color.y) << 8 | byte(color.x), kind->priority};
  // [cmdring] a commander's ring under its symbol (not on a blip that shows only the generic symbol: it would tell)
  out->tag = blip ? 0 : kind->variant;  // [ui8]
  out->glass = glass, out->lit = selected;  // [glassicons]
  out->ring = commanderHighlight >= 1 && kind->commander && ringIcon_ >= 0 && !(blip && !known && kind->iconBlip >= 0);
  return true;
}

void StrategicIcons::Add(const Kind* kind, Vec3 position, Vec3 color, bool selected, bool blip, bool known, float dim) {
  Listed l;
  if (MakeListed(&l, kind, position, color, selected, blip, known, dim)) listed_.push_back(l);
}

void StrategicIcons::AddTo(Apart* to, const Kind* kind, Vec3 position, Vec3 color, bool selected, bool blip, bool known, float dim) const {
  Listed l;
  if (MakeListed(&l, kind, position, color, selected, blip, known, dim)) to->listed.push_back(l);
}

// [iconzoom] The original (CWldSession::RenderStrategicIcons): the unit's x and z, the map's elevation there
// (STIMap::GetElevation 0x44fb90; the water's where that is higher), plus two small heights read from the unit (+0xb0 of
// one of its objects and +0x2dc of another: not identified, taken as 0 here), dotted with the camera's scaled view row
// (+0x294..+0x2a0, the one 0x85ba52 reads too) and compared with the mesh blueprint's IconFadeInZoom (+0x70): below it,
// no symbol. Here the view's depth is the projection's w row (Mat4::Perspective: the distance along the view), scaled
// as the original's row by the camera's LOD scale ([lodscale]).
float StrategicIcons::Measure(Vec3 position) const {
  if (groundHeight) position.y = groundHeight(position.x, position.z);
  const Mat4& m = view_.constants.viewProj;
  return (m.m[3][0] * position.x + m.m[3][1] * position.y + m.m[3][2] * position.z + m.m[3][3]) * view_.lodScale;
}

float StrategicIcons::ComeIn(const Kind* kind, Vec3 position) const {
  // nothing below (1 - fadeShare) of its zoom, all of it from the zoom on (fadeShare 0: all or nothing at the zoom)
  const float zoom = Measure(position);
  const float from = kind->fadeIn * (1 - fadeShare);
  const float alpha = kind->fadeIn > from ? (zoom - from) / (kind->fadeIn - from) : (zoom >= kind->fadeIn ? 1.0f : 0.0f);
  return std::clamp(alpha, 0.0f, 1.0f);
}

void StrategicIcons::Draw() {
  if (!showSymbols) listed_.clear();
  drawn = static_cast<int>(listed_.size());
  ringsDrawn = 0;
  glassDrawn = 0;  // [glassicons]
  shotsDrawn = static_cast<int>(shots_.size());  // [shoticons]
  shotPictures = shotGlows = 0;  // [shotglow]
  if (listed_.empty() && bars_.empty() && marks_.empty() && under_.empty() && shots_.empty()) return;
  if (atlasChanged_) {  // symbols were added: the texture is made anew (a game uses a few dozen, early on)
    if (atlas_) device_->Destroy(atlas_);
    gfx::TextureDesc td;
    td.width = td.height = kAtlasSize;
    td.format = gfx::Format::RGBA8;
    td.data = atlasPixels_.data();
    td.dataSize = atlasPixels_.size();
    atlas_ = device_->CreateTexture(td);
    atlasChanged_ = false;
  }
  if (setOn_ && glassChanged_ && glassScreen_.cell > 0) {  // [glassicons] (made anew when a kind of unit is first seen, or the size changed)
    if (glassTexture_) device_->Destroy(glassTexture_);
    gfx::TextureDesc td;
    td.width = td.height = glassScreen_.cell * kGlassRow;
    td.format = gfx::Format::RGBA8;
    td.data = glassScreen_.pixels.data();
    td.dataSize = glassScreen_.pixels.size();
    glassTexture_ = device_->CreateTexture(td);
    glassChanged_ = false;
  }
  const float now = view_.constants.time;
  // bottom first: the highest priority numbers, then down to 0; within one number in the list's order
  uint32_t starts[256] = {};  // by 255 - priority: first how many there are, then where each group begins
  for (const Listed& l : listed_) ++starts[255 - l.priority];
  uint32_t total = 0;
  for (uint32_t& s : starts) {
    const uint32_t count = s;
    s = total;
    total += count;
  }
  order_.resize(listed_.size());
  for (uint32_t i = 0; i < listed_.size(); ++i) order_[starts[255 - listed_[i].priority]++] = i;

  vertices_.clear();
  vertices_.reserve((under_.size() + listed_.size() + marks_.size()) * 6 + 6 * 16);
  const float texel = 1.0f / static_cast<float>(kAtlasSize);
  // (what lies under the symbols first, then the symbols; the marks come after them, over them)
  const size_t first = under_.size(), last = first + order_.size();
  for (size_t n = 0; n < last + marks_.size(); ++n) {
    const Listed& l = n < first ? under_[n] : n < last ? listed_[order_[n - first]] : marks_[n - last];
    // [cmdring] a commander's ring first, under its symbol, as far come in as it (white: its own colours)
    const bool ring = n >= first && n < last && l.ring;
    ringsDrawn += ring ? 1 : 0;
    for (int pass = ring ? 0 : 1; pass < 2; ++pass) {
      if (pass == 1 && l.glass >= 0) {  // [glassicons]
        const size_t g = static_cast<size_t>(l.glass);
        // (a symbol that was nowhere in the picture for half a second comes in with a short flicker)
        if (now < glassLast_[g] || now - glassLast_[g] > 0.5f) glassSince_[g] = now;
        glassLast_[g] = now;
        uint32_t color = l.color;
        const float since = now - glassSince_[g];
        if (setEffects_ && since < 0.4f) {
          const float share = since < 0.06f ? 0.35f : since < 0.12f ? 0.9f : since < 0.18f ? 0.3f : since < 0.28f ? 1.0f : since < 0.33f ? 0.6f : 1.0f;
          color = (color & 0xffffffu) | static_cast<uint32_t>(static_cast<float>(color >> 24) * share + 0.5f) << 24;
        }
        const Rect& b = glassScreen_.bounds[g];
        const float whole = std::round(static_cast<float>(kGlassUnits) * pixel_ * l.big), grow = whole / static_cast<float>(glassScreen_.cell);
        const float left = std::floor(l.x - whole * 0.5f + 0.5f), top = std::floor(l.y - whole * 0.5f + 0.5f);
        const float x0 = left + static_cast<float>(b.x) * grow, y0 = top + static_cast<float>(b.y) * grow;
        const float x1 = x0 + static_cast<float>(b.width) * grow, y1 = y0 + static_cast<float>(b.height) * grow;
        const float part = 1.0f / static_cast<float>(glassScreen_.cell * kGlassRow), du = (l.lit ? 6.0f : 4.0f) + (glass_[g].gold ? 4.0f : 0.0f), dv = setEffects_ >= (l.lit ? 1 : 2) ? 0.0f : 2.0f;
        const float u0 = static_cast<float>(l.glass % kGlassRow * glassScreen_.cell + b.x) * part + du, v0 = static_cast<float>(l.glass / kGlassRow * glassScreen_.cell + b.y) * part + dv;
        const float u1 = u0 + static_cast<float>(b.width) * part, v1 = v0 + static_cast<float>(b.height) * part;
        const Vertex va{x0, y0, u0, v0, color}, vb{x1, y0, u1, v0, color}, vc{x1, y1, u1, v1, color}, vd{x0, y1, u0, v1, color};
        for (const Vertex& v : {va, vb, vc, va, vc, vd}) vertices_.push_back(v);
        if (n >= first) ++glassDrawn;  // (the units' alone)
        continue;
      }
      const Rect& r = rects_[static_cast<size_t>(pass == 0 ? ringIcon_ : l.icon)];
      const uint32_t color = pass == 0 ? (l.color & 0xff000000u) | 0xffffffu : l.color;
      const float big = n < last ? (pass == 0 && l.glass >= 0 ? 1.3f : 1.0f) : 2.0f * markScale;  // (a mark at twice its picture's size: it must be seen; [ui8] markScale 1 as the original)
      // on whole pixels, so every pixel of the symbol covers the same number of the screen's ([iconsize] and a whole
      // number of them across at any scale: the symbol looks the same wherever it is, and does not shimmer as it moves)
      const float wide = std::max(1.0f, std::round(static_cast<float>(r.width) * pixel_ * big)), high = std::max(1.0f, std::round(static_cast<float>(r.height) * pixel_ * big));
      const float x0 = std::floor(l.x - wide * 0.5f + 0.5f), y0 = std::floor(l.y - high * 0.5f + 0.5f);
      const float x1 = x0 + wide, y1 = y0 + high;
      const float u0 = static_cast<float>(r.x) * texel, v0 = static_cast<float>(r.y) * texel;
      const float u1 = static_cast<float>(r.x + r.width) * texel, v1 = static_cast<float>(r.y + r.height) * texel;
      const Vertex a{x0, y0, u0, v0, color}, b{x1, y0, u1, v0, color}, c{x1, y1, u1, v1, color}, d{x0, y1, u0, v1, color};
      for (const Vertex& v : {a, b, c, a, c, d}) vertices_.push_back(v);
    }
  }
  // the life bars, over the symbols: a dark frame and the filled part in it
  const float grey = (static_cast<float>(kAtlasSize) - 0.5f) * texel;
  auto rect = [&](float x0, float y0, float x1, float y1, uint32_t color) {
    const Vertex a{x0, y0, grey, grey, color}, b{x1, y0, grey, grey, color}, c{x1, y1, grey, grey, color}, d{x0, y1, grey, grey, color};
    for (const Vertex& v : {a, b, c, a, c, d}) vertices_.push_back(v);
  };
  for (const Bar& bar : bars_) {
    const float half = std::floor(bar.width * 0.5f), x0 = std::floor(bar.x) - half, y0 = std::floor(bar.y), high = std::max(bar.thick, 2.0f) * barPixel_;
    if (fineBars) {  // [field] (ours, TODO 367, the mod "Reforged Battlefield"): the same places, sizes and limits; dark glass with a faint edge, up to ten cells
      const float edge = std::max(1.0f, std::round(barPixel_)), x1 = x0 + 2 * half;
      rect(x0 - edge, y0 - edge, x1 + edge, y0 + high + edge, 0x50ffd8b4u);
      rect(x0, y0, x1, y0 + high, 0xe0281408u);
      const uint32_t light = bar.kind == 1 ? 0xff38a8ffu : bar.kind == 2 ? 0xffffc878u : bar.fraction > 0.5f ? 0xff8cf078u : bar.fraction > 0.25f ? 0xff50d2ffu : 0xff4850ffu;
      const float reach = bar.kind == 1 ? std::floor(2 * half * bar.fraction + 0.5f) : std::max(2 * barPixel_, 2 * half * bar.fraction);
      if (bar.fraction > 0 && reach > 0) rect(x0, y0, x0 + reach, y0 + high, light);
      const int cells = std::clamp(static_cast<int>(2 * half / (5 * edge)), 1, 10);
      for (int k = 1; k < cells; ++k) {
        const float at = std::floor(x0 + 2 * half * static_cast<float>(k) / static_cast<float>(cells));
        if (at < x0 + reach) rect(at, y0, at + edge, y0 + high, 0xd0281408u);
      }
      continue;
    }
    rect(x0, y0, x0 + 2 * half, y0 + high, 0xff000000u);
    // 0xAABBGGRR: green, yellow at middling health, red when low; a unit's work in orange, its shield in pale blue
    const uint32_t color = bar.kind == 1 ? 0xff0098ffu : bar.kind == 2 ? 0xffffc040u : bar.fraction > 0.5f ? 0xff20ff20u : bar.fraction > 0.25f ? 0xff10e8ffu : 0xff2020ffu;
    // ([workbar] a unit's work filled as far as it has come, from empty: the big test of 2026-11-01, a mex's upgrade
    // "starts with too much orange it should be empty then fill" - the least filling of two pixels, a tenth of a small
    // building's bar on his 4K screen, showed at once. Life and shield keep it: a unit near death still shows its red.)
    const float filled = bar.kind == 1 ? std::floor(2 * half * bar.fraction + 0.5f) : std::max(2 * barPixel_, 2 * half * bar.fraction);
    if (bar.fraction > 0 && filled > 0) rect(x0, y0, x0 + filled, y0 + high, color);
  }
  // [ui8] the variant bar under a symbol that shares its picture with another kind (Kind::variant): gold, as far come in as the symbol
  for (const Listed& l : listed_) {
    if (!l.tag || l.icon < 0) continue;
    const Rect& r = rects_[static_cast<size_t>(l.icon)];
    const float wide = std::max(1.0f, std::round(static_cast<float>(r.width) * pixel_)), high = std::max(1.0f, std::round(static_cast<float>(r.height) * pixel_));
    const float barWide = std::max(2.0f, std::floor(wide * 0.6f * 0.5f) * 2.0f), barHigh = std::max(2.0f, std::round(pixel_ * 1.5f));
    const float x0 = std::floor(l.x - barWide * 0.5f + 0.5f), y0 = std::floor(l.y - high * 0.5f + 0.5f) + high + std::max(1.0f, pixel_);
    rect(x0, y0, x0 + barWide, y0 + barHigh, (l.color & 0xff000000u) | 0x004ad2ffu);
  }
  // [shoticons] the projectiles' marks, over everything: the original's square of StrategicIconSize pixels (half of it
  // each side of the projectile's pixel) or its StrategicIconName picture at the picture's size; here both at the
  // symbols' scale (pixel_: the screen's size times the player's icon size), as every symbol is, whole pixels across
  // [shotglow] (PR-19) a picture in its own colours (its texture place 2 along u: the shader's plain path), its halo under it
  auto picture = [&](int icon, float x, float y, uint32_t color) {
    const Rect& r = rects_[static_cast<size_t>(icon)];
    const float wide = std::max(1.0f, std::round(static_cast<float>(r.width) * pixel_ * shotScale)), high = std::max(1.0f, std::round(static_cast<float>(r.height) * pixel_ * shotScale));  // [ui8] shotScale 1 as the original
    const float x0 = std::floor(x - wide * 0.5f + 0.5f), y0 = std::floor(y - high * 0.5f + 0.5f);
    const float u0 = static_cast<float>(r.x) * texel + 2, v0 = static_cast<float>(r.y) * texel;
    const float u1 = static_cast<float>(r.x + r.width) * texel + 2, v1 = static_cast<float>(r.y + r.height) * texel;
    const Vertex a{x0, y0, u0, v0, color}, b{x0 + wide, y0, u1, v0, color}, c{x0 + wide, y0 + high, u1, v1, color}, d{x0, y0 + high, u0, v1, color};
    for (const Vertex& v : {a, b, c, a, c, d}) vertices_.push_back(v);
  };
  for (const Shot& s : shots_) {
    if (s.icon < 0 && shotScale > 1.01f) {
      // (TODO 256: the original's 1 to 3 pixels are lost on pale ground, at 1.5 times too) the larger marks a pixel more
      // across, on a dark edge: two bars crossed, so that its corners are off and the mark looks round
      const float wide = std::round((s.size + 1) * pixel_ * shotScale), edge = std::max(1.0f, std::round(pixel_));
      const float x0 = std::floor(s.x - wide * 0.5f + 0.5f), y0 = std::floor(s.y - wide * 0.5f + 0.5f);
      rect(x0 - edge, y0, x0 + wide + edge, y0 + wide, 0xc0000000u);
      rect(x0, y0 - edge, x0 + wide, y0 + wide + edge, 0xc0000000u);
      rect(x0, y0, x0 + wide, y0 + wide, s.color);
      continue;
    }
    if (s.icon < 0) {
      const float wide = std::max(1.0f, std::round(s.size * pixel_ * shotScale));
      const float x0 = std::floor(s.x - wide * 0.5f + 0.5f), y0 = std::floor(s.y - wide * 0.5f + 0.5f);
      rect(x0, y0, x0 + wide, y0 + wide, s.color);
      continue;
    }
    if (s.glow > 0 && s.halo >= 0) {
      picture(s.halo, s.x, s.y, (static_cast<uint32_t>(std::clamp(s.glow, 0.0f, 1.0f) * 255.0f + 0.5f) << 24) | 0xffffffu);
      ++shotGlows;
    }
    picture(s.icon, s.x, s.y, s.color);
    ++shotPictures;
  }
  device_->SetPipeline(pipeline_);
  device_->SetConstants(0, &view_.constants, sizeof view_.constants);
  device_->SetTexture(0, atlas_);
  device_->SetTexture(1, setOn_ && glassTexture_ ? glassTexture_ : atlas_);  // [glassicons]
  device_->UpdateBuffer(buffer_, vertices_.data(), static_cast<uint32_t>(vertices_.size() * sizeof(Vertex)));
  device_->SetVertexBuffer(buffer_);
  device_->Draw(static_cast<uint32_t>(vertices_.size()));
}

}  // namespace render
