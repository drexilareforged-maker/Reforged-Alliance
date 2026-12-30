#include "ribbons.h"

#include "effect_files.h"
#include "fx_mirror.h"

#include <algorithm>
#include <atomic>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <mutex>

#include "bp_reader.h"
#include "core/vfs.h"
#include "log_print.h"  // [logsink] (the last include: its printf / fprintf macros)

namespace render {

// [trails] (tests only: the interface's moho64ui_TrailsForTests, ui/user/keymap.cpp) What the last Draw laid of each
// trail, as the text of a Lua table, while a test has asked for it: its file and what it is on (TagTrailForTests,
// effects.cpp: the shell's blueprint and the unit that fired it), its Size and life, how long a band was drawn (the part
// younger than its life), its longest single step and where it lay, the sharpest turn between two steps drawn in a row,
// its widest half width (world units, pixels), how long since its emitter last moved, and its emitter's mean speed.
// Nothing of it is done until a test asks (MeasureTrailsForTests), and it changes nothing drawn.
namespace {
std::atomic<bool> gMeasureTrails{false};
bool gMeasuringNow = false;  // (Draw's Lay, not the mirror's)
std::mutex gMeasuredMutex;
std::string gMeasured, gMeasuring;
std::unordered_map<uint32_t, std::string> gTrailLabels;
std::unordered_map<const void*, std::string> gKindFiles;
struct TrailFrames {  // (each frame of the effects' update: moved, or why not)
  int moved = 0, notHere = 0, hidden = 0;
};
std::unordered_map<uint32_t, TrailFrames> gTrailFrames;
}  // namespace
void NoteTrailFrameForTests(uint32_t trail, bool here, bool hidden) {
  if (!gMeasureTrails.load(std::memory_order_relaxed) || !trail) return;
  std::lock_guard<std::mutex> lock(gMeasuredMutex);
  TrailFrames& f = gTrailFrames[trail];
  if (hidden) ++f.hidden;
  else if (!here) ++f.notHere;
  else ++f.moved;
}
void MeasureTrailsForTests(bool on) { gMeasureTrails = on; }
bool TrailsMeasuredForTests() { return gMeasureTrails.load(std::memory_order_relaxed); }
std::string TrailsForTests() {
  std::lock_guard<std::mutex> lock(gMeasuredMutex);
  return gMeasured;
}
void TagTrailForTests(uint32_t trail, const std::string& label) {
  if (!gMeasureTrails.load(std::memory_order_relaxed) || !trail) return;
  std::lock_guard<std::mutex> lock(gMeasuredMutex);
  gTrailLabels[trail] = label;
}

namespace {

constexpr float kTick = 0.1f;  // seconds: blueprint times are in simulation ticks
// [trails] (2026-12-09, a player's pictures of the live game) How long a tracer's heat lasts behind its shell, seconds. The
// tracer look coloured a trail white, orange and red along its whole life and swelled it toward the shell; on a trail
// that lasts long (default_polytrail_01: 0.7 s, the Cybran proton and electron shells, the Medusa's, the Seraphim
// artillery's) that drew a bright yellow line some 10-25 map units behind every shell, where the original draws the
// file's faint white (ramp_white_03, its alpha at most 0.17). Now the heat is over the first 0.12 s of a trail, about
// the gauss cannon's own core (0.039 s) and a shell's length or two; behind it the trail is the file's colour, at the
// file's own brightness. A trail that lasts no longer is drawn as before.
constexpr float kTracerHeat = 0.12f;
float HeatSpan(float life) { return std::max(1.0f, life / kTracerHeat); }  // (its life in heats: the age at which it cools)

// The band's texture (repeating) times a vertex colour times a ramp. A beam has no ramp (white); a
// trail's ramp is read along its age, and beyond its age it is not there.
const char kShader[] = R"hlsl(
cbuffer RibbonSet : register(b1) {
  float4 options;  // x: how the colour leaves (0 alpha, 1 darkening, 2 adding, 3 premultiplied),
                   // y: brightness of what glows in the modern look, z: 1 = a trail (it ends where its age does), 2 = a trail drawn as a tracer,
                   //    3 = [contrailvapour] a contrail drawn as vapour
                   // w: a beam's: 1 = adds its colour as it is, whatever its alpha (the original's beams);
                   //    [trails] a tracer's (z 2): its life, seconds
};
Texture2D bandTexture : register(t0);
Texture2D rampTexture : register(t1);

struct VIn {
  float3 position : POSITION;
  float2 uv : TEXCOORD0;
  float2 rampUv : TEXCOORD1;
  float4 color : COLOR;
};
struct VOut {
  float4 position : SV_Position;
  float2 uv : TEXCOORD0;
  float2 rampUv : TEXCOORD1;
  float4 color : COLOR;
  float3 world : TEXCOORD2;
};
VOut VS(VIn i) {
  VOut o;
  o.position = mul(viewProj, float4(i.position, 1));
  o.world = i.position;
  o.uv = i.uv;
  o.rampUv = i.rampUv;
  o.color = i.color;
  return o;
}
float4 PS(VOut i) : SV_Target {
  if (options.z > 0.5 && (i.rampUv.x <= 0 || i.rampUv.x >= 1)) discard;
#if FX_MIRROR
  // [fxmirror] its mirror image in the water (Ribbons::DrawMirror): what of it stands above the water and is not hidden
  // by something solid on the way from the water to it (fx_mirror.h); the card tests no depth for it
  float shows = MirrorShows(i.world);
  if (shows <= 0) discard;
#endif
  float4 c = bandTexture.Sample(samplerLinear, i.uv) * rampTexture.Sample(samplerLinearClamp, i.rampUv) * i.color;
  if (options.x > 0.5 && options.x < 1.5) return float4(saturate(c.rgb), 1);
  [branch] if (look > 0.5 && options.z > 2.5) {
    // [contrailvapour] vapour, not light: how much of it there is from what the files' adding white gave (its colour by
    // its alpha; the vertex's alpha: what a band widened to a pixel lacks in width); its colour a thin cloud's in the
    // hour's light: the sun's or the moon's where the clouds let it through, and the sky's from every side
    float vapour = saturate(max(c.r, max(c.g, c.b)) * c.a * 0.85);
    float3 sky = skyZenith.w > 0.5 ? SkyAmbient(float3(0, 1, 0)) : pow(max(shadowFill, 0), 2.2) * 1.3;
    float3 light = pow(max(sunColor, 0), 2.2) * (lightMultiplier * modern.x) * (0.75 * CloudShadow(i.world)) + sky * modern.y;
    c = float4(0.8 * light, vapour);
  } else
  if (look > 0.5) c.rgb = pow(max(c.rgb, 0), 2.2) * (options.x > 1.5 && options.x < 2.5 ? options.y * (falling.w > 0 ? falling.w : 1)
                                                           // [shotday] a trail that covers is smoke: lit by the day, dark at night, as the particles' (particles.cpp)
                                                           : options.x < 0.5 && options.z > 0.5 && options.z < 1.5 && skyZenith.w > 0.5 ? skyGlow.w : 1);
  if (look > 0.5 && options.z > 1.5 && options.z < 2.5) {
    // a tracer: its own brightness in the colours of something hot, by how old that part of the
    // trail is: white at the shell, yellow, orange, a dull red where it ends
    // ([trails] by how long ago, not how far through its life: over its first 0.12 s (kTracerHeat), the rest of a longer
    // one cooling into the file's own colour at the file's own brightness, the modern look's glow left out)
    float span = max(options.w / 0.12, 1.0);
    float age = saturate(saturate(i.rampUv.x) * span);
    float3 own = c.rgb / max(options.y * (falling.w > 0 ? falling.w : 1), 1e-3);
    float3 heat = lerp(lerp(float3(1.0, 0.93, 0.72) * 3.5, float3(1.0, 0.45, 0.10) * 1.8, smoothstep(0.0, 0.35, age)),
                       float3(0.7, 0.12, 0.03) * 0.7, smoothstep(0.35, 1.0, age));
    heat += float3(1.0, 0.95, 0.85) * (6.0 * exp(-age * 45.0));  // (the bead at the shell: white hot)
    c.rgb = dot(c.rgb, float3(0.3, 0.6, 0.1)) * heat;
    if (span > 1.0) c.rgb = lerp(c.rgb, own, smoothstep(0.35, 1.0, age));
  }
  // (TODO 276, a player's picture) A premultiplied band carries its alpha in its colour, so the air's light before it does too, as the
  // particles' (particles.cpp): added whole, it lay over the band's empty sides as well, and the widest such beam, the capture
  // beam's first (capture_beam_01, 0.3 to each side), was a flat pale box, plainest over dark water.
  float covers = options.x > 2.5 ? c.a : 1;
  [branch] if (look > 0.5 && air.x > 0.5) {  // light in the air (air.h)
    float4 a = AirAt(i.world);
    c.rgb = options.x > 1.5 && options.x < 2.5 ? c.rgb * a.a : c.rgb * a.a + a.rgb * covers;
  } else if (look > 0.5 && weather.z > 0) {  // thick air between it and the eye
    float lost = min(1 - exp(-i.position.w * weather.z), weather.w);
    c.rgb = options.x > 1.5 && options.x < 2.5 ? c.rgb * (1 - lost) : lerp(c.rgb, AirColor() * covers, lost);
  }
  if (look > 0.5 && mist.x > 0 && air.x < 0.5) {  // and the mist on low ground
    float lost = MistLost(i.world);
    c.rgb = options.x > 1.5 && options.x < 2.5 ? c.rgb * (1 - lost) : lerp(c.rgb, MistColor() * covers, lost);
  }
  // (a beam's own colour is added whole. [beamglow] In the original look its alpha is its glow for the bloom, as the original
  // writes it, TBeam_*_ADD: One, One, all four; most of the game's beams say 0 there, and a 1 made every exhaust shine)
#if FX_MIRROR
  if (options.z < 0.5 && options.w > 0.5) c.a = 1;  // (the mirrored picture's adding blend weighs by alpha)
#else
  if (options.z < 0.5 && options.w > 0.5 && look > 0.5) c.a = 1;
#endif
#if FX_MIRROR
  if (options.x > 1.5) c.rgb *= shows;  // (what adds its light, or carries its alpha in its colour)
  if (options.x < 0.5 || options.x > 2.5) c.a *= shows;
#endif
  return c;
}
)hlsl";

float Number(const BpValue& v, float fallback) { return static_cast<float>(v.NumberOr(fallback)); }

uint32_t Pack(const float c[4]) {
  auto byte = [](float v) { return static_cast<uint32_t>(Clamp(v, 0, 1) * 255.0f + 0.5f); };
  return byte(c[3]) << 24 | byte(c[2]) << 16 | byte(c[1]) << 8 | byte(c[0]);
}

// The game's blend mode numbers (0 alpha, 1 modulate inverse, 2 modulate 2x inverse, 3 add,
// 4 premultiplied) as this file's kinds.
int BlendKind(int mode) { return mode == 1 ? 1 : (mode == 2 || mode == 3) ? 2 : mode == 4 ? 3 : 0; }

}  // namespace

bool Ribbons::Init(std::string* error) {
  std::string source = std::string(kViewShaderBlock) + kShader;
  gfx::PipelineDesc pd;
  pd.vertexSource = pd.pixelSource = source;
  pd.attrs = {{"POSITION", 0, gfx::AttrType::Float3, 0},
              {"TEXCOORD", 0, gfx::AttrType::Float2, 12},
              {"TEXCOORD", 1, gfx::AttrType::Float2, 20},
              {"COLOR", 0, gfx::AttrType::UByte4N, 28}};
  pd.stride = sizeof(Vertex);
  pd.cull = gfx::Cull::None;
  pd.depthWrite = false;
  pd.colorFormat = kSceneFormat;
  pd.samples = gSceneSamples;
  const struct {
    const char* name;
    gfx::Blend blend;
  } kinds[4] = {{"bands, alpha", gfx::Blend::Alpha},
                {"bands, darkening", gfx::Blend::InverseModulate},
                {"bands, adding", gfx::Blend::Additive},
                {"bands, premultiplied", gfx::Blend::Premultiplied}};
  for (int i = 0; i < 4; ++i) {
    pd.name = kinds[i].name;
    pd.blend = i == 2 ? gfx::Blend::AdditiveWhole : kinds[i].blend;  // [beamglow] (pipelines_ are the beams')
    pipelines_[i] = device_->CreatePipeline(pd, error);
    if (!pipelines_[i]) return false;
    pd.blend = kinds[i].blend;
    pd.alphaWrite = false;  // (a trail's: the original's trails leave the glow as it is; its beams add theirs)
    trailPipelines_[i] = device_->CreatePipeline(pd, error);
    if (!trailPipelines_[i]) return false;
    pd.alphaWrite = true;
  }
  gfx::BufferDesc bd;
  bd.stride = sizeof(Vertex);
  bd.dynamic = true;
  buffer_ = device_->CreateBuffer(bd);
  mirrorTried_ = mirrorMade_ = false;  // [fxmirror] (the mirrored ones made again when wanted: the samples may differ)
  plain_.ok = true;
  plain_.texture = plain_.ramp = textures_->White();
  // a soft-edged band of the game's own, where there is one
  const char* soft = "/textures/particles/beam_white_01.dds";
  if (vfs_->Exists(soft)) plain_.texture = textures_->Get(soft, textures_->White());
  return true;
}

// The two kinds of blueprint, as the original reads them (docs/engine-answers.md, render 10):
// colours are x, y, z, w = red, green, blue, alpha; Thickness and Size push each side of the band
// out by their whole value (the game's shader), so they are half its width; a beam without
// Blendmode adds, without Length is 10 long; a trail's TrailLength is how long a place stays, in
// ticks; v runs along the band; a beam's RepeatRate and a trail's TextureRepeatRate are repeats of
// the texture per world unit; UShift and VShift slide a beam's texture, per tick.
bool Ribbons::Glows(const std::string& blueprint, std::string* rampPath, Vec3* color, const std::string& faction) {
  const Kind* kind = Blueprint(blueprint, faction);
  // (what adds its light glows; so does a premultiplied beam, which covers what is behind it and adds its own
  // light over it: a mod's beam made so that red over grass stays red keeps its light on the ground)
  if (!kind->ok || (kind->blend != 2 && !(kind->blend == 3 && !kind->trail))) return false;
  if (Vapour(*kind)) return false;  // [contrailvapour] (vapour lights nothing)
  rampPath->clear();
  if (kind->trail && Hot(*kind)) {  // (a tracer glows warm, whatever its white ramp says)
    *color = Vec3{1.0f, 0.62f, 0.28f};
    return true;
  }
  if (kind->trail) *rampPath = kind->rampPath;
  else *color = Vec3{kind->startColor[0], kind->startColor[1], kind->startColor[2]} * (kind->blend == 3 ? 1.0f : std::min(kind->startColor[3] * 4, 1.0f));  // (premultiplied: its colour is weighed already)
  return kind->trail ? !rampPath->empty() : true;
}

const Ribbons::Kind* Ribbons::Blueprint(const std::string& path, const std::string& faction) {
  // [zoomhitch] (asked again with the same path, faction and look: the answer kept, without making its key afresh)
  std::unordered_map<std::string, const Kind*>& quick = quick_[remastered ? 1 : 0][path];
  if (auto there = quick.find(faction); there != quick.end()) return there->second;
  const Kind* found = ReadKind(path, faction);
  quick.emplace(faction, found);
  return found;
}

const Ribbons::Kind* Ribbons::ReadKind(const std::string& path, const std::string& faction) {
  // (a faction's own blueprint where the visuals track has made one, as Particles::Blueprint)
  std::string key = moho::Vfs::Normalize(path) + (remastered ? "|remastered" : "");
  bool own = false;
  if (remastered && !faction.empty()) {
    const std::string asked = key + "|" + faction;
    auto there = factionFiles_.find(asked);
    if (there == factionFiles_.end()) there = factionFiles_.emplace(asked, vfs_->Exists(FactionEffectFile(path, faction))).first;
    if (there->second) {
      key = asked;
      own = true;
    }
  }
  auto known = kinds_.find(key);
  if (known != kinds_.end()) return known->second.get();
  Kind* kind = kinds_.emplace(key, std::make_unique<Kind>()).first->second.get();
  const std::string file = own ? FactionEffectFile(path, faction) : moho::Vfs::Normalize(EffectFile(*vfs_, path, remastered));
  auto text = vfs_->ReadFile(file);
  BpValue v;
  if (!text || !ReadBlueprintFile(*text, &v)) {
    fprintf(stderr, "render: beam or trail %s: %s\n", file.c_str(), text ? "the blueprint cannot be read" : "no such blueprint");
    return kind;
  }
  kind->ramp = textures_->White();
  if (gMeasureTrails.load(std::memory_order_relaxed)) {  // [trails] (tests)
    std::lock_guard<std::mutex> lock(gMeasuredMutex);
    gKindFiles[kind] = file;
  }
  if (v["RepeatTexture"].kind == BpValue::String) {  // a trail
    kind->trail = true;
    kind->texture = textures_->Get(EffectFile(*vfs_, v["RepeatTexture"].StringOr(std::string()), remastered), textures_->White());
    kind->ramp = textures_->Get(EffectFile(*vfs_, v["RampTexture"].StringOr(std::string()), remastered), textures_->White());
    kind->rampPath = v["RampTexture"].StringOr(std::string());
    kind->blend = BlendKind(static_cast<int>(Number(v["BlendMode"], 3)));
    {
      std::string ramp = kind->rampPath;
      for (char& c : ramp) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
      kind->hot = kind->blend == 2 && ramp.find("ramp_white") != std::string::npos;
      std::string name = file;  // [contrailvapour]
      for (char& c : name) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
      kind->vapour = name.find("contrail") != std::string::npos;
      kind->energy = name.find("seraphim_") != std::string::npos || name.find("aeon_") != std::string::npos ||
                     name.find("torpedo") != std::string::npos;  // [tracerkinds]
    }
    kind->halfWidth = Number(v["Size"], 0.1f);
    kind->life = std::max(0.05f, Number(v["TrailLength"], 1) * kTick);
    kind->repeatRate = Number(v["TextureRepeatRate"], 1);
    // [tracerhair] (2026-12-08, a player's report: "the UEF rounds for Tier 1 tanks look bugged", long yellow lines from
    // the Strikers to their target and past it) A hairline is not a tracer: the gauss cannon's shell (TDFGauss01: the
    // Striker, the Pillar, the UEF ships) carries two white adding trails, gauss_cannon_polytrail_02 (0.25 wide, 0.04 s:
    // the glowing shot one sees, a tracer still) and _01 (0.016 wide, 0.45 s: a faint streak behind it). The tracer look's
    // least width of a pixel and its heat made the streak a bright line some 11 map units long behind every shell, and
    // a row of tanks firing joined theirs into one beam. Under 0.03 the trail is drawn as its file says: its own width
    // and colours, faint; where that is under half a pixel it is drawn half a pixel wide and as much the fainter (Lay),
    // a smooth thin line, not dashes. (Of the original's eight trails the rule draws hot, only that one is so thin; the
    // next, default_polytrail_01/06, is 0.05.)
    if (kind->hot && kind->halfWidth < 0.03f) kind->hot = false, kind->hair = true;
  } else {
    kind->texture = textures_->Get(EffectFile(*vfs_, v["TextureName"].StringOr(std::string()), remastered), textures_->White());
    kind->blend = BlendKind(static_cast<int>(Number(v["Blendmode"], 3)));
    kind->halfWidth = Number(v["Thickness"], 0.05f);
    kind->length = Number(v["Length"], 10);
    kind->repeatRate = Number(v["RepeatRate"], 0);
    const struct {
      const char* name;
      float* to;
    } colors[2] = {{"StartColor", kind->startColor}, {"EndColor", kind->endColor}};
    for (const auto& c : colors) {
      const BpValue& color = v[c.name];
      if (!color.IsTable()) continue;
      c.to[0] = Number(color["x"], 1);
      c.to[1] = Number(color["y"], 1);
      c.to[2] = Number(color["z"], 1);
      c.to[3] = Number(color["w"], 1);
    }
  }
  kind->uShift = Number(v["UShift"], 0) / kTick;
  kind->vShift = Number(v["VShift"], 0) / kTick;
  kind->ok = true;
  return kind;
}

bool Ribbons::Beam(const std::string& blueprint, Vec3 start, Vec3 end, const std::string& faction) {
  const Kind* kind = Blueprint(blueprint, faction);
  if (!kind->ok || kind->trail) return false;
  beams_.push_back({kind, start, end, {1, 1, 1}, kind->halfWidth});
  return true;
}

bool Ribbons::BeamAlong(const std::string& blueprint, Vec3 start, Vec3 direction, const std::string& faction) {
  const Kind* kind = Blueprint(blueprint, faction);
  if (!kind->ok || kind->trail) return false;
  beams_.push_back({kind, start, start + direction * kind->length, {1, 1, 1}, kind->halfWidth});
  return true;
}

void Ribbons::TextureBeam(const std::string& texture, Vec3 start, Vec3 end, float halfWidth) {
  const std::string key = "texture:" + moho::Vfs::Normalize(texture);
  std::unique_ptr<Kind>& kind = kinds_[key];
  if (!kind) {
    kind = std::make_unique<Kind>();
    kind->ok = true;
    kind->texture = textures_->Get(texture, textures_->White());
    kind->ramp = textures_->White();
  }
  beams_.push_back({kind.get(), start, end, {1, 1, 1}, halfWidth});
}

void Ribbons::PlainBeam(Vec3 start, Vec3 end, Vec3 color, float width) { beams_.push_back({&plain_, start, end, color, width * 0.5f}); }

uint32_t Ribbons::StartTrail(const std::string& blueprint, Vec3 position, const std::string& faction) {
  const Kind* kind = Blueprint(blueprint, faction);
  if (!kind->ok || !kind->trail) return 0;
  Trail t;
  t.id = nextId_++;
  t.kind = kind;
  t.head = position;
  t.started = t.headAt = now_;
  t.points.push_back({position, now_, 0});
  trails_.push_back(std::move(t));
  return trails_.back().id;
}

// [zoomhitch] The trails are kept in the order of their numbers (each new one is given the next and goes on the end; Update
// takes the ended ones out keeping the order), so a trail is found by halving: each trail moved or stopped in a frame was
// looked for from the start of all of them (a late game's effects, the snapshot item 20).
Ribbons::Trail* Ribbons::Find(uint32_t id) {
  auto it = std::lower_bound(trails_.begin(), trails_.end(), id, [](const Trail& t, uint32_t want) { return t.id < want; });
  return it != trails_.end() && it->id == id ? &*it : nullptr;
}

void Ribbons::OnShot(uint32_t trail) {  // [shotday]
  if (Trail* found = Find(trail)) found->kind->shot = true;
}

void Ribbons::MoveTrail(uint32_t trail, Vec3 position) {
  if (Trail* found = Find(trail); found && !found->stopped) {
    Trail& t = *found;
    // a new place once the emitter has moved a little (a third of the band's width, at least a
    // fiftieth of a second apart; the original adds one a tick, which at a high frame rate shows corners)
    const TrailPoint& last = t.points.back();
    t.head = position;
    t.headAt = now_;  // (trails: when it was last moved there, StopTrail)
    t.travelled = last.travelled + Length(position - last.position);
    if (Length(position - last.position) > t.kind->halfWidth * 0.6f && now_ - last.born > 0.02) t.points.push_back({position, now_, t.travelled});
  }
}

void Ribbons::StopTrail(uint32_t trail) {
  if (Trail* found = Find(trail); found && !found->stopped) {
    Trail& t = *found;
    // (trails) where the emitter had got to stays as the trail's last place, as laid when it was last moved there: the
    // original stops a trail at the beat after its thing is gone, its last segment running to where the thing was then
    // (the engine's reading of CEfxTrailEmitter::ProcessLifetime, 0x6717e0); before, the stretch since the last place
    // laid (up to a fiftieth of a second of a shot's way) went at once. Every place then lives out the trail's own
    // TrailLength from when it was laid, as the original's segments do (Update).
    if (!t.points.empty() && Length(t.head - t.points.back().position) > 1e-4f) t.points.push_back({t.head, t.headAt, t.travelled});
    t.stopped = true;
  }
}

void Ribbons::Update(double now) {
  now_ = now;
  for (Trail& t : trails_) {
    const double oldest = now - static_cast<double>(t.kind->life);
    // keep one place older than the trail's life, so the band's far end runs out smoothly
    size_t drop = 0;
    while (drop + 1 < t.points.size() && t.points[drop + 1].born < oldest) ++drop;
    t.points.erase(t.points.begin(), t.points.begin() + static_cast<std::ptrdiff_t>(drop));
  }
  trails_.erase(std::remove_if(trails_.begin(), trails_.end(),
                               [&](const Trail& t) { return t.stopped && (t.points.empty() || now - t.points.back().born > static_cast<double>(t.kind->life)); }),
                trails_.end());
}

Ribbons::Batch* Ribbons::BatchFor(const Kind* kind) {
  for (Batch& b : batches_)
    if (b.kind == kind) return &b;
  batches_.push_back({kind, {}});
  return &batches_.back();
}

void Ribbons::Band(Batch* batch, const View& view, Vec3 a, Vec3 b, float halfA, float halfB, const float uvA[2], const float uvB[2],
                   const float rampA[2], const float rampB[2], uint32_t colorA, uint32_t colorB) {
  const Vec3 along = b - a;
  if (Dot(along, along) < 1e-10f) return;
  // sideways: square to the band and to the line of sight
  Vec3 sideA = Cross(along, view.eye - a), sideB = Cross(along, view.eye - b);
  if (Dot(sideA, sideA) < 1e-12f || Dot(sideB, sideB) < 1e-12f) return;  // seen end on
  sideA = Normalize(sideA) * halfA;
  sideB = Normalize(sideB) * halfB;
  auto vertex = [&](Vec3 p, float u, const float uv[2], const float ramp[2], uint32_t color) {
    // u runs across the band: the texture's u, and for a trail the ramp's v
    return Vertex{{p.x, p.y, p.z}, {u + uv[0], uv[1]}, {ramp[0], batch->kind->trail ? u : ramp[1]}, color};
  };
  // (a trail fades away close to the eye: a few of its widths off a wide one - a contrail - is haze one is in, not a band
  // across the picture (the unit check saw the game's contrails as a thick beige band in a low camera); a thin shot's trail
  // only right at the eye. By how it is laid over what is behind: its alpha, its added light, or both)
  if (batch->kind->trail && batch->kind->blend != 1) {
    auto fade = [&](uint32_t c, Vec3 p, float half) {
      const float d = Length(view.eye - p), lo = half * 6, hi = half * 24;
      float k = std::clamp((d - lo) / std::max(hi - lo, 1e-4f), 0.0f, 1.0f);
      k = k * k * (3 - 2 * k);
      if (k >= 1) return c;
      auto scale = [k](uint32_t v) { return static_cast<uint32_t>(static_cast<float>(v) * k + 0.5f); };
      uint32_t r = c & 0xff, g = (c >> 8) & 0xff, bl = (c >> 16) & 0xff, al = c >> 24;
      if (batch->kind->blend != 0) r = scale(r), g = scale(g), bl = scale(bl);  // (what adds its light, or is premultiplied)
      if (batch->kind->blend != 2) al = scale(al);
      return r | (g << 8) | (bl << 16) | (al << 24);
    };
    colorA = fade(colorA, a, std::fabs(halfA));
    colorB = fade(colorB, b, std::fabs(halfB));
  }
  const Vertex a0 = vertex(a - sideA, 0, uvA, rampA, colorA), a1 = vertex(a + sideA, 1, uvA, rampA, colorA);
  const Vertex b0 = vertex(b - sideB, 0, uvB, rampB, colorB), b1 = vertex(b + sideB, 1, uvB, rampB, colorB);
  for (const Vertex& v : {a0, a1, b1, a0, b1, b0}) batch->vertices.push_back(v);
}

// [fxmirror] The mirrored variants (DrawMirror; fx_mirror.h), the first time they are wanted: the same shader built
// with FX_MIRROR, into the mirrored picture (one sample a pixel, no depth: the shader asks what hides it). Alpha, adding,
// premultiplied (what darkens is not mirrored); what covers writes its alpha, what adds leaves it.
bool Ribbons::MirrorReady() {
  if (mirrorTried_) return mirrorMade_;
  mirrorTried_ = true;
  std::string error;
  const std::string source = "#define FX_MIRROR 1\n#define FX_MIRROR_SAMPLES " + std::to_string(gSceneSamples) + "\n" + kViewShaderBlock +
                             kFxMirrorShaderBlock + kShader;
  gfx::PipelineDesc pd;
  pd.vertexSource = pd.pixelSource = source;
  pd.attrs = {{"POSITION", 0, gfx::AttrType::Float3, 0},
              {"TEXCOORD", 0, gfx::AttrType::Float2, 12},
              {"TEXCOORD", 1, gfx::AttrType::Float2, 20},
              {"COLOR", 0, gfx::AttrType::UByte4N, 28}};
  pd.stride = sizeof(Vertex);
  pd.cull = gfx::Cull::None;
  pd.depthTest = pd.depthWrite = false;
  pd.depthTarget = false;
  pd.colorFormat = kFxMirrorFormat;
  pd.samples = 1;
  const struct {
    const char* name;
    gfx::Blend blend;
    bool alpha;
  } kinds[3] = {{"bands, mirrored in the water, alpha", gfx::Blend::Alpha, true},
                {"bands, mirrored in the water, adding", gfx::Blend::Additive, false},
                {"bands, mirrored in the water, premultiplied", gfx::Blend::Premultiplied, true}};
  mirrorMade_ = true;
  for (int i = 0; i < 3; ++i) {
    pd.name = kinds[i].name;
    pd.blend = kinds[i].blend;
    pd.alphaWrite = kinds[i].alpha;
    mirrorPipelines_[i] = device_->CreatePipeline(pd, &error);
    if (!mirrorPipelines_[i]) mirrorMade_ = false;
  }
  if (!mirrorBuffer_) {
    gfx::BufferDesc bd;
    bd.stride = sizeof(Vertex);
    bd.dynamic = true;
    mirrorBuffer_ = device_->CreateBuffer(bd);
  }
  if (!mirrorMade_) fprintf(stderr, "render: beams and trails cannot be mirrored in the water (%s)\n", error.c_str());
  return mirrorMade_;
}

// [fxmirror] This frame's beams and all trails as the water mirrors them, into the mirrored picture's pass, before Draw
// (which draws and forgets the beams): the bands laid again for the mirrored eye, which they face.
void Ribbons::DrawMirror(const View& mirrored, const FxMirror& mirror) {
  if ((beams_.empty() && trails_.empty()) || !MirrorReady()) return;
  const int bands = drawnBands;
  Lay(mirrored, cutBudget);  // [gpudrive3]
  drawnBands = bands;
  all_.clear();
  for (const Batch& b : batches_)
    if (b.kind->blend != 1) all_.insert(all_.end(), b.vertices.begin(), b.vertices.end());
  if (all_.empty()) return;
  device_->UpdateBuffer(mirrorBuffer_, all_.data(), static_cast<uint32_t>(all_.size() * sizeof(Vertex)));
  uint32_t first = 0;
  for (const Batch& b : batches_) {
    if (b.vertices.empty() || b.kind->blend == 1) continue;
    const bool vapour = Vapour(*b.kind);  // [contrailvapour] (it covers: the alpha pipeline)
    const int blend = vapour ? 0 : b.kind->blend;
    device_->SetPipeline(mirrorPipelines_[blend == 0 ? 0 : blend == 2 ? 1 : 2]);
    device_->SetConstants(0, &mirrored.constants, sizeof mirrored.constants);
    mirror.Bind();
    // ([trails] a hairline adds its file's light without the modern look's glow: ramp_white_19's alpha is up to 0.37, and
    // 2.5 times that over a pixel made gauss_cannon_polytrail_01, 0.032 wide, a bright white line from each barrel, the
    // pictures' doubled lines from the Pillars; the original's is a faint streak under a pixel wide)
    const float options[4] = {static_cast<float>(blend), b.kind->hair ? 1.0f : Shot(*b.kind) ? glow * shotCore : glow, vapour ? 3.0f : b.kind->trail ? (Hot(*b.kind) ? 2.0f : 1.0f) : 0.0f,
                              !b.kind->trail && b.kind->blend == 2 ? 1.0f : !vapour && b.kind->trail && Hot(*b.kind) ? b.kind->life : 0.0f};  // [trails]
    device_->SetConstants(1, options, sizeof options);
    device_->SetTexture(0, b.kind->texture);
    device_->SetTexture(1, b.kind->ramp);
    device_->SetVertexBuffer(mirrorBuffer_);
    device_->Draw(static_cast<uint32_t>(b.vertices.size()), first);
    first += static_cast<uint32_t>(b.vertices.size());
  }
}

void Ribbons::Draw(const View& view) {
  gMeasuringNow = gMeasureTrails.load(std::memory_order_relaxed);  // [trails] (tests)
  if (gMeasuringNow) gMeasuring.clear();
  Lay(view, cutBudget);
  if (gMeasuringNow) {
    std::lock_guard<std::mutex> lock(gMeasuredMutex);
    gMeasured = "{" + gMeasuring + "}";
    for (auto it = gTrailLabels.begin(); it != gTrailLabels.end();)  // (the ended ones' labels let go of)
      it = Find(it->first) ? std::next(it) : gTrailLabels.erase(it);
    for (auto it = gTrailFrames.begin(); it != gTrailFrames.end();)
      it = Find(it->first) ? std::next(it) : gTrailFrames.erase(it);
  }
  gMeasuringNow = false;
  beams_.clear();

  all_.clear();
  for (const Batch& b : batches_) all_.insert(all_.end(), b.vertices.begin(), b.vertices.end());
  if (all_.empty()) return;
  device_->UpdateBuffer(buffer_, all_.data(), static_cast<uint32_t>(all_.size() * sizeof(Vertex)));
  uint32_t first = 0;
  for (const Batch& b : batches_) {
    if (b.vertices.empty()) continue;
    const bool vapour = Vapour(*b.kind);  // [contrailvapour] (it covers: the alpha pipeline)
    const int blend = vapour ? 0 : b.kind->blend;
    device_->SetPipeline(b.kind->trail ? trailPipelines_[blend] : pipelines_[blend]);
    device_->SetConstants(0, &view.constants, sizeof view.constants);
    // ([trails] a hairline adds its file's light without the modern look's glow: ramp_white_19's alpha is up to 0.37, and
    // 2.5 times that over a pixel made gauss_cannon_polytrail_01, 0.032 wide, a bright white line from each barrel, the
    // pictures' doubled lines from the Pillars; the original's is a faint streak under a pixel wide)
    const float options[4] = {static_cast<float>(blend), b.kind->hair ? 1.0f : Shot(*b.kind) ? glow * shotCore : glow, vapour ? 3.0f : b.kind->trail ? (Hot(*b.kind) ? 2.0f : 1.0f) : 0.0f,
                              !b.kind->trail && b.kind->blend == 2 ? 1.0f : !vapour && b.kind->trail && Hot(*b.kind) ? b.kind->life : 0.0f};  // [trails]
    device_->SetConstants(1, options, sizeof options);
    device_->SetTexture(0, b.kind->texture);
    device_->SetTexture(1, b.kind->ramp);
    device_->SetVertexBuffer(buffer_);
    device_->Draw(static_cast<uint32_t>(b.vertices.size()), first);
    first += static_cast<uint32_t>(b.vertices.size());
  }
}

// [gpudrive3] Which beams and trails Lay leaves out for this view (cutOn): those outside the view's planes, always; and, only when
// the ones left are more than `budget`, the smallest on the screen, as many as are over. Size: a beam's radius (half its length and
// its width) or a trail's (half of the way its head has gone since its oldest place, and its width: what it can lie in is a
// sphere of that way's length round the head), over the distance, in pixels. By the numbers alone (no clock): the same views leave
// out the same.
void Ribbons::PrepareCut(const View& view, int budget) {
  Vec4 plane[5];
  for (int i = 0; i < 5; ++i) {
    const Vec4& p = view.planes[i];
    const float inverse = 1.0f / std::max(std::sqrt(p.x * p.x + p.y * p.y + p.z * p.z), 1e-12f);
    plane[i] = {p.x * inverse, p.y * inverse, p.z * inverse, p.w * inverse};
  }
  const float perUnit = static_cast<float>(view.height) / (2 * std::tan(view.fovY * 0.5f)) / std::max(pixelScale, 1e-3f);
  auto outside = [&](Vec3 at, float reach) {
    for (const Vec4& p : plane)
      if (p.x * at.x + p.y * at.y + p.z * at.z + p.w < -reach) return true;
    return false;
  };
  constexpr uint32_t kBeam = 0x80000000u;
  cutNear_.clear();
  beamCut_.assign(beams_.size(), 0);
  for (size_t i = 0; i < beams_.size(); ++i) {
    const PendingBeam& b = beams_[i];
    const Vec3 middle = (b.start + b.end) * 0.5f;
    const float radius = Length(b.end - b.start) * 0.5f + b.halfWidth;
    if (outside(middle, radius)) {
      beamCut_[i] = 1;
      continue;
    }
    cutNear_.push_back({radius * perUnit / std::max(Length(middle - view.eye), 1.0f), static_cast<uint32_t>(i) | kBeam});
  }
  trailCut_.assign(trails_.size(), 0);
  for (size_t i = 0; i < trails_.size(); ++i) {
    const Trail& t = trails_[i];
    if (t.points.empty()) continue;
    const Vec3 head = t.stopped ? t.points.back().position : t.head;
    const float way = std::max((t.stopped ? t.points.back().travelled : t.travelled) - t.points.front().travelled, 0.0f);
    const float width = 2 * t.kind->halfWidth + 0.5f;
    const float distance = std::max(Length(head - view.eye), 1.0f);
    if (outside(head, way + width)) {
      trailCut_[i] = 1;
      continue;
    }
    cutNear_.push_back({(0.5f * way + width) * perUnit / distance, static_cast<uint32_t>(i)});
  }
  if (budget > 0 && cutNear_.size() > static_cast<size_t>(budget)) {
    std::nth_element(cutNear_.begin(), cutNear_.begin() + budget, cutNear_.end(),
                     [](const std::pair<float, uint32_t>& a, const std::pair<float, uint32_t>& b) { return a.first > b.first; });
    for (size_t k = static_cast<size_t>(budget); k < cutNear_.size(); ++k) {
      const uint32_t at = cutNear_[k].second;
      if (at & kBeam) beamCut_[at & ~kBeam] = 1;
      else trailCut_[at] = 1;
    }
  }
  laidTrails = 0;
  for (uint8_t c : trailCut_) laidTrails += c ? 0 : 1;
  cutTrails = static_cast<int>(trails_.size()) - laidTrails;
  laidBeams = 0;
  for (uint8_t c : beamCut_) laidBeams += c ? 0 : 1;
  cutBeams = static_cast<int>(beams_.size()) - laidBeams;
}

// This frame's beams and all trails laid as bands facing `view`'s eye, batch by batch (Draw; [fxmirror] and DrawMirror,
// for the mirrored eye: the beams stay until Draw forgets them).
void Ribbons::Lay(const View& view, int budget) {
  for (Batch& b : batches_) b.vertices.clear();
  drawnBands = 0;
  const float now = static_cast<float>(now_);
  const float noRamp[2] = {0.5f, 0.5f};
  if (cutOn) PrepareCut(view, budget);  // [gpudrive3]
  for (size_t beamAt = 0; beamAt < beams_.size(); ++beamAt) {
    if (cutOn && beamCut_[beamAt]) continue;  // [gpudrive3]
    const PendingBeam& beam = beams_[beamAt];
    const Kind& k = *beam.kind;
    const float length = Length(beam.end - beam.start);
    // v runs along the beam and slides with time
    const float v0 = k.vShift * now, v1 = v0 + (k.repeatRate > 0 ? length * k.repeatRate : 1.0f);
    const float uvA[2] = {k.uShift * now, v0}, uvB[2] = {k.uShift * now, v1};
    uint32_t colorA, colorB;
    if (&k == &plain_) {
      const float c[4] = {beam.color.x, beam.color.y, beam.color.z, 1};
      colorA = colorB = Pack(c);
    } else {
      // (many beams give alpha 0: they add their colour as it is. (TODO 276) A premultiplied one covers what is behind it by its file's
      // alpha, as the original's: held at 1 the capture beam's core, 0.3 there, was a dark line under water)
      const uint32_t whole = k.blend == 3 ? 0u : 0xff000000u;
      colorA = Pack(k.startColor) | whole;
      colorB = Pack(k.endColor) | whole;
    }
    Band(BatchFor(&k), view, beam.start, beam.end, beam.halfWidth, beam.halfWidth, uvA, uvB, noRamp, noRamp, colorA, colorB);
    ++drawnBands;
  }
  for (size_t trailAt = 0; trailAt < trails_.size(); ++trailAt) {
    if (cutOn && trailCut_[trailAt]) continue;  // [gpudrive3]
    const Trail& t = trails_[trailAt];
    const Kind& k = *t.kind;
    Batch* batch = BatchFor(&k);
    struct {  // [trails] (tests: what is measured of it while gMeasuringNow)
      bool drawn = false;
      float shown = 0, longest = 0, turn = 0, widest = 0, widestPixels = 0;
      float hot = 0;  // (of `shown`: the part drawn in the tracer's heat, under kTracerHeat old)
      float longestAges[2] = {0, 0};
      Vec3 tail, longestFrom, longestTo, lastAlong;
    } m;
    // from the oldest place to the newest, then on to where the emitter is now
    auto place = [&](size_t i, Vec3* p, float* age, float* v) {
      const bool head = i == t.points.size();
      const double born = head ? now_ : t.points[i].born;
      *p = head ? t.head : t.points[i].position;
      *age = static_cast<float>((now_ - born) / static_cast<double>(k.life));
      *v = (head ? t.travelled : t.points[i].travelled) * k.repeatRate;  // the texture is laid down along the way gone
    };
    const size_t count = t.points.size() + (t.stopped ? 0 : 1);
    for (size_t i = 0; i + 1 < count; ++i) {
      Vec3 a, b;
      float ageA, ageB, vA, vB;
      place(i, &a, &ageA, &vA);
      place(i + 1, &b, &ageB, &vB);
      const float uvA[2] = {0, vA}, uvB[2] = {0, vB};
      const float rampA[2] = {ageA, 0}, rampB[2] = {ageB, 0};
      // (a tracer: wider at the shell, thinner toward its end, and nowhere under a pixel's width,
      // or from far up it is a line that flickers in and out)
      auto half = [&](Vec3 p, float age) {
        if (Vapour(k)) {  // [contrailvapour] it spreads as it ages; never thinner than a pixel and a half
          const float pixel = 2 * std::tan(view.fovY * 0.5f) / static_cast<float>(std::max(view.height, 1)) * Length(p - view.eye) * pixelScale;
          return std::max(k.halfWidth * (1 + std::clamp(age, 0.0f, 1.0f)), 0.75f * pixel);
        }
        if (k.hair) {  // [tracerhair] never under half a pixel: what it lacks in width it lacks in how much shows (thin)
          const float pixel = 2 * std::tan(view.fovY * 0.5f) / static_cast<float>(std::max(view.height, 1)) * Length(p - view.eye) * pixelScale;
          return std::max(k.halfWidth, 0.5f * pixel);
        }
        if (!Hot(k) && !Shot(k)) return k.halfWidth;
        const float pixel = 2 * std::tan(view.fovY * 0.5f) / static_cast<float>(std::max(view.height, 1)) * Length(p - view.eye) * pixelScale;  // (photofix)
        if (!Hot(k)) return std::max(k.halfWidth, 0.75f * pixel);  // [shotday]
        // (and a head: over the first twentieth of its length it swells to a bright bead at the shell)
        // [trails] (a player's pictures) The swell is the pixel floor's, not the file's width: a trail drawn wider than a
        // pixel is drawn as wide as its file says. It multiplied the file's width too, up to 4.3 times at the shell:
        // gauss_cannon_polytrail_02 (0.25, the core of the UEF's gauss shell) was drawn up to 1.075 each side, a white
        // bar 2.15 units wide, three Strikers' width, 30-78 pixels at the pictures' heights. And as the colours, by how
        // long ago (HeatSpan): behind a long trail's hot part, its own width.
        const float t = std::clamp(age * HeatSpan(k.life), 0.0f, 1.0f);
        return std::max(k.halfWidth, 0.6f * pixel * (1.7f - 1.2f * t + 2.6f * std::exp(-t * 45.0f)));
      };
      // ([contrailvapour] what the band is wider than the vapour is, it shows the less: the same vapour over more pixels)
      auto thin = [&](float drawn, float age) {
        if (k.hair) {  // [tracerhair] (its alpha weighs the light it adds: the same light as at its own width)
          const float share = std::clamp(k.halfWidth / std::max(drawn, 1e-6f), 0.0f, 1.0f);
          return static_cast<uint32_t>(share * 255.0f + 0.5f) << 24 | 0x00ffffffu;
        }
        if (!Vapour(k)) return 0xffffffffu;
        const float share = std::clamp(k.halfWidth * (1 + std::clamp(age, 0.0f, 1.0f)) / std::max(drawn, 1e-6f), 0.0f, 1.0f);
        return static_cast<uint32_t>(share * 255.0f + 0.5f) << 24 | 0x00ffffffu;
      };
      const float halfA = half(a, ageA), halfB = half(b, ageB);
      Band(batch, view, a, b, halfA, halfB, uvA, uvB, rampA, rampB, thin(halfA, ageA), thin(halfB, ageB));
      if (gMeasuringNow) {  // [trails] (tests) the part of this step the shader draws: where its age is under 1
        const float older = std::max(ageA, ageB), younger = std::min(ageA, ageB);
        const float share = older < 1 ? 1.0f : younger >= 1 ? 0.0f : (1 - younger) / std::max(older - younger, 1e-6f);
        const float step = Length(b - a) * share;
        if (share > 0) {
          const Vec3 from = ageA >= 1 ? b + (a - b) * share : a;  // (the drawn part's older end)
          if (!m.drawn) m.tail = from, m.drawn = true;
          m.shown += step;
          if (Hot(k)) {  // (the heat's part: under the age at which it has cooled, HeatSpan)
            const float cool = 1.0f / HeatSpan(k.life);
            const float hotShare = older < cool ? 1.0f : younger >= cool ? 0.0f : (cool - younger) / std::max(older - younger, 1e-6f);
            m.hot += Length(b - a) * std::min(hotShare, share);
          }
          if (step > m.longest) m.longest = step, m.longestFrom = from, m.longestTo = b, m.longestAges[0] = ageA, m.longestAges[1] = ageB;
          if (step > 0.05f) {
            const Vec3 along = (b - a) * (1.0f / std::max(Length(b - a), 1e-6f));
            if (m.lastAlong.x != 0 || m.lastAlong.y != 0 || m.lastAlong.z != 0)
              m.turn = std::max(m.turn, std::acos(std::clamp(Dot(along, m.lastAlong), -1.0f, 1.0f)) * 57.29578f);
            m.lastAlong = along;
          }
          const float pixel = 2 * std::tan(view.fovY * 0.5f) / static_cast<float>(std::max(view.height, 1)) * pixelScale;
          for (int end = 0; end < 2; ++end) {
            const float h = std::fabs(end ? halfB : halfA), age = end ? ageB : ageA;
            if (age >= 1) continue;
            m.widest = std::max(m.widest, h);
            m.widestPixels = std::max(m.widestPixels, h / std::max(pixel * Length((end ? b : a) - view.eye), 1e-6f));
          }
        }
      }
    }
    if (count > 1) ++drawnBands;
    if (gMeasuringNow) {  // [trails] (tests) this trail as a row of the Lua table moho64ui_TrailsForTests gives
      std::string file, label;
      TrailFrames frames;
      {
        std::lock_guard<std::mutex> lock(gMeasuredMutex);
        if (auto f = gKindFiles.find(&k); f != gKindFiles.end()) file = f->second;
        if (auto l = gTrailLabels.find(t.id); l != gTrailLabels.end()) label = l->second;
        if (auto n = gTrailFrames.find(t.id); n != gTrailFrames.end()) frames = n->second;
      }
      const double moved = t.headAt - t.started;
      char row[1024];
      std::snprintf(row, sizeof row,
                    "{id=%u,file=@F@,label=@L@,size=%.4f,life=%.3f,hot=%s,hair=%s,vapour=%s,stopped=%s,points=%d,shown=%.3f,longest=%.3f,"
                    "turn=%.1f,widest=%.4f,widestPx=%.2f,sinceMoved=%.3f,age=%.3f,speed=%.2f,travelled=%.2f,head={%.2f,%.2f,%.2f},"
                    "tail={%.2f,%.2f,%.2f},longestFrom={%.2f,%.2f,%.2f},longestTo={%.2f,%.2f,%.2f},longestAges={%.3f,%.3f},moved=%d,notHere=%d,"
                    "hiddenFrames=%d,now=%.3f,hotShown=%.3f},",
                    t.id, k.halfWidth, k.life, Hot(k) ? "true" : "false", k.hair ? "true" : "false", Vapour(k) ? "true" : "false",
                    t.stopped ? "true" : "false", static_cast<int>(t.points.size()), m.shown, m.longest, m.turn, m.widest, m.widestPixels,
                    now_ - t.headAt, now_ - t.started, moved > 1e-3 ? t.travelled / moved : 0.0, t.travelled, t.head.x, t.head.y, t.head.z,
                    m.tail.x, m.tail.y, m.tail.z, m.longestFrom.x, m.longestFrom.y, m.longestFrom.z, m.longestTo.x, m.longestTo.y,
                    m.longestTo.z, m.longestAges[0], m.longestAges[1], frames.moved, frames.notHere, frames.hidden, now_, m.hot);
      std::string text = row;  // (the two names put in as Lua strings)
      auto quoted = [](const std::string& s) {
        std::string q = "\"";
        for (char c : s) q += (c == '"' || c == '\\') ? std::string("\\") + c : std::string(1, c);
        return q + "\"";
      };
      const size_t l = text.find("@L@");
      if (l != std::string::npos) text.replace(l, 3, quoted(label));
      const size_t f = text.find("@F@");
      if (f != std::string::npos) text.replace(f, 3, quoted(file));
      {  // (its places, the oldest first, at most the first 8, and the head: x, y, z, age in lives)
        std::string places = "places={";
        char one[96];
        for (size_t i = 0; i < t.points.size() && i < 8; ++i) {
          std::snprintf(one, sizeof one, "{%.2f,%.2f,%.2f,%.3f},", t.points[i].position.x, t.points[i].position.y, t.points[i].position.z,
                        (now_ - t.points[i].born) / static_cast<double>(k.life));
          places += one;
        }
        std::snprintf(one, sizeof one, "},headAt={%.2f,%.2f,%.2f}", t.head.x, t.head.y, t.head.z);
        places += one;
        text.insert(text.size() - 2, "," + places);  // (before the row's closing "},")
      }
      gMeasuring += text;
    }
  }
}

}  // namespace render
