#include "sim_frames.h"

#include <algorithm>
#include <cmath>  // [fogwar]
#include <cstdio>  // [fogwar]
#include <cstdlib>
#include <cstring>
#include <unordered_map>
#include <unordered_set>
#include <iterator>  // [session]
#include <chrono>  // [spikes]

#include "beat_digest.h"  // [par2 S0] (MOHO64UI_SCREEN_DIGEST: the proof tool for what a beat hands to the screen)
#include "cpu_times.h"  // [supcom-fork] (measuring only: FrameAt's parts)
#include "hitch_log.h"  // [spikes]
#include "linalg.h"
#include "unit_wear.h"  // [supcom-fork] (the renderer's worker threads, WearPool: the frame's units blended on them)

#include "core/fpenv.h"    // [supcom-fork]
#include "core/sim_heap.h"  // [par2] (P4a: the lines' pool tasks are the host's, not the simulation's)
#include "core/vfs.h"
#include "core/workers.h"  // [supcom-fork]
#include "sim/sim.h"
#include "sim/sim_view.h"
#include "sim/units.h"  // [byunit] (a shell's launcher)
#include "sim/terrain.h"
#include "log_print.h"  // [logsink] (the last include: its printf / fprintf macros)

namespace render {
namespace {

constexpr size_t kBeatsKept = 6;

// [supcom-fork] (G3, measuring only: MOHO64UI_BEAT_PARTS=1) SimFrames::Beat in parts, on the beats' thread: each part's
// mean over 100 beats in the log
struct BeatClock {
  static constexpr int kParts = 16;
  bool on = false;
  int at = -1;
  std::chrono::steady_clock::time_point since;
  double ms[kParts] = {};
  const char* names[kParts] = {};
  int beats = 0;
  void Begin() {
    static const bool wanted = std::getenv("MOHO64UI_BEAT_PARTS") != nullptr;
    on = wanted;
    at = -1;
  }
  void Mark(int part, const char* name) {
    if (!on) return;
    const auto now = std::chrono::steady_clock::now();
    if (at >= 0) ms[at] += std::chrono::duration<double, std::milli>(now - since).count();
    at = part, since = now, names[part] = name;
  }
  void End(size_t units) {
    if (!on) return;
    Mark(0, names[0]);
    at = -1;
    if (++beats < 100) return;
    std::string said;
    char part[96];
    double all = 0;
    for (int i = 0; i < kParts; ++i) all += ms[i];
    for (int i = 0; i < kParts; ++i)
      if (names[i] && ms[i] > 0) {
        std::snprintf(part, sizeof part, "%s %s %.2f", said.empty() ? "" : " |", names[i], ms[i] / beats);
        said += part;
      }
    printf("render: the beat's copy for the picture, the mean of %d beats (%zu units): %.2f ms in all:%s\n", beats, units, all / beats, said.c_str());
    for (double& m : ms) m = 0;
    beats = 0;
  }
};
BeatClock beatClock;

// [par2] (step 9, job 2) A piece's switch, read once: unset or "1" the piece is on, "0" it is off (the program does what
// it did before the piece), "check" the old result is made beside the new one and the program stops at the first
// difference.
enum PieceMode { kPieceOff = 0, kPieceOn = 1, kPieceCheck = 2 };
PieceMode PieceSwitch(const char* name) {
  const char* v = std::getenv(name);
  if (!v || !*v) return kPieceOn;
  if (std::strcmp(v, "0") == 0) return kPieceOff;
  if (std::strcmp(v, "check") == 0) return kPieceCheck;
  return kPieceOn;
}

// [par2 P4a] (MOHO64UI_PAR_LINES) A unit's bones that are away from rest and those its script has hidden, as one list in
// rising bone order, a hidden bone said once, as hidden: the walk of Beat's serial loop, each bone handed to `put` with
// its place in the unit's list (`pose` null: a hidden one). Returns how many there are. The count's stage and the fill's
// stage both walk with this, so the fill writes exactly the places the count gave the unit.
template <class Put>
uint32_t MergedBones(const std::vector<moho::BonePose>* moved, const std::vector<int>* hidden, Put&& put) {
  const size_t movedCount = moved ? moved->size() : 0, hiddenCount = hidden ? hidden->size() : 0;
  size_t im = 0, ih = 0;
  uint32_t count = 0;
  for (;;) {
    while (im < movedCount && (*moved)[im].bone < 0) ++im;
    while (ih < hiddenCount && (*hidden)[ih] < 0) ++ih;
    const bool haveMoved = im < movedCount, haveHidden = ih < hiddenCount;
    if (!haveMoved && !haveHidden) break;
    if (haveHidden && (!haveMoved || (*hidden)[ih] <= (*moved)[im].bone)) {
      const int bone = (*hidden)[ih];
      if (haveMoved && (*moved)[im].bone == bone) ++im;
      ++ih;
      put(count, bone, static_cast<const moho::BonePose*>(nullptr));
    } else {
      const moho::BonePose& b = (*moved)[im++];
      put(count, b.bone, &b);
    }
    ++count;
  }
  return count;
}

// [par2 P4a] (the check) The first field in which two lines, or two bones, differ, bit for bit (floats too: a NaN equals
// itself, 0 differs from -0); nullptr: none. Field by field and not the structs' bytes: the gaps between the fields hold
// whatever the stack held. The two functions below them stop compiling when a struct gets a field: add it here, and to
// both ways of making the lines (Beat's serial loop and Scratch::PoolLines).
template <class T>
bool SameBits(const T& a, const T& b) { return std::memcmp(&a, &b, sizeof(T)) == 0; }
const char* LineDifference(const FrameUnit& a, const FrameUnit& b) {
#define PAR2_FIELD(f) if (!SameBits(a.f, b.f)) return #f;
  PAR2_FIELD(id) PAR2_FIELD(blueprint) PAR2_FIELD(position) PAR2_FIELD(orientation) PAR2_FIELD(health) PAR2_FIELD(maxHealth)
  PAR2_FIELD(fractionComplete) PAR2_FIELD(layer) PAR2_FIELD(dead) PAR2_FIELD(beingBuilt) PAR2_FIELD(carried) PAR2_FIELD(workProgress)
  PAR2_FIELD(hasShield) PAR2_FIELD(shieldRatio) PAR2_FIELD(paused) PAR2_FIELD(toggleCaps) PAR2_FIELD(scriptBits)
  PAR2_FIELD(intelOn) PAR2_FIELD(stealthField) PAR2_FIELD(scrollPrev) PAR2_FIELD(scroll) PAR2_FIELD(treads) PAR2_FIELD(recon)
  PAR2_FIELD(mesh) PAR2_FIELD(firstBone) PAR2_FIELD(boneCount) PAR2_FIELD(nextFirstBone) PAR2_FIELD(nextBoneCount)
  return nullptr;
}
const char* BoneDifference(const FrameBone& a, const FrameBone& b) {
  PAR2_FIELD(bone) PAR2_FIELD(position) PAR2_FIELD(orientation) PAR2_FIELD(hidden)
#undef PAR2_FIELD
  return nullptr;
}
[[maybe_unused]] void LineFieldsCounted(const FrameUnit& u, const FrameBone& b) {  // (28 and 4 fields: see above)
  [[maybe_unused]] const auto& [u1, u2, u3, u4, u5, u6, u7, u8, u9, u10, u11, u12, u13, u14, u15, u16, u17, u18, u19, u20, u21, u22, u23, u24, u25, u26, u27, u28] = u;
  [[maybe_unused]] const auto& [b1, b2, b3, b4] = b;
}

// [par2 S1] (MOHO64UI_VIEWS_ONCE) The unit views SimFrames::Beat made of a beat, offered to whoever copies the same beat
// for the interface on the same thread (TakeBeatViewsOffer below, GameSession::RunOneBeat): the list is the scratch's
// own, not needed again before the next Beat fills it, and UnitViews fills whatever list it is given in place, so the
// taker may swap it for its own.
struct ViewsOffer {
  const moho::Sim* sim = nullptr;
  uint32_t tick = 0;
  std::vector<moho::UnitView>* views = nullptr;
};
thread_local ViewsOffer viewsOffer;

// A colour of the game's list: "ffRRGGBB".
bool HexColor(const std::string& s, Vec3* out) {
  if (s.size() != 8) return false;
  char* end = nullptr;
  unsigned long v = std::strtoul(s.c_str(), &end, 16);
  if (!end || *end) return false;
  *out = {static_cast<float>((v >> 16) & 0xff) / 255.0f, static_cast<float>((v >> 8) & 0xff) / 255.0f, static_cast<float>(v & 0xff) / 255.0f};
  return true;
}

// The quoted strings of the table `<name> = { ... }` in a Lua file, in order.
std::vector<std::string> QuotedList(const std::string& text, const std::string& name) {
  std::vector<std::string> list;
  size_t at = 0;
  for (;;) {  // the name as a field: followed by '=' and '{'
    at = text.find(name, at);
    if (at == std::string::npos) return list;
    size_t p = at + name.size();
    while (p < text.size() && (text[p] == ' ' || text[p] == '\t')) ++p;
    if (p < text.size() && text[p] == '=') {
      ++p;
      while (p < text.size() && (text[p] == ' ' || text[p] == '\t')) ++p;
      if (p < text.size() && text[p] == '{') {
        at = p + 1;
        break;
      }
    }
    at += name.size();
  }
  for (size_t p = at; p < text.size() && text[p] != '}';) {
    if (text[p] == '-' && p + 1 < text.size() && text[p + 1] == '-') {
      while (p < text.size() && text[p] != '\n') ++p;
    } else if (text[p] == '"' || text[p] == '\'') {
      const size_t e = text.find(text[p], p + 1);
      if (e == std::string::npos) break;
      list.push_back(text.substr(p + 1, e - p - 1));
      p = e + 1;
    } else {
      ++p;
    }
  }
  return list;
}

}  // namespace

struct SimFrames::Scratch {
  std::vector<moho::UnitView> views;
  std::vector<moho::UnitPose> poses;
  std::vector<moho::UnitHiddenBones> hidden;
  std::unordered_map<uint32_t, uint32_t> hiddenOf;  // unit id -> index in hidden, this beat
  std::vector<moho::ProjectileView> projectiles;
  std::vector<moho::BeamView> beams;
  std::vector<moho::EffectEvent> effects;
  std::vector<moho::EntityView> entities;
  std::vector<moho::PropEvent> props;
  std::vector<moho::PropEvent> heldProps;  // [session] (HoldPropEvents: the next beat's, ahead of its own)
  std::unordered_map<uint32_t, uint32_t> poseOf;  // unit id -> index in poses, this beat
  std::unordered_map<std::string, uint32_t> nameIndex;
  // [supcom-fork] (G3: 50,000 units; Beat) each view's pose and hidden bones by its place (-1 none), found by walking the
  // three lists together: they come from the same walk over the simulation's units, in its order (UnitViews, UnitPoses,
  // HiddenBones), so each list's entries come in the views' order. The maps above only where that does not hold (then
  // said once in the log) and for MOHO64UI_CHECK_BEAT_WALK.
  std::vector<int32_t> poseAt, hiddenAt;
  // [supcom-fork] (Beat) the names each view's place had last beat, with their numbers: a unit's blueprint and mesh are
  // looked up in nameIndex only when they are not the ones its place had (the same numbers: nameIndex never renumbers)
  struct SlotName {
    std::string blueprint, mesh;
    uint32_t blueprintIndex = 0, meshIndex = 0;
  };
  std::vector<SlotName> slotNames;
  // [par2 P4a] (MOHO64UI_PAR_LINES; PoolLines below) beside `views`, this beat: how many bones each unit's line has, where
  // its first one stands in the beat's bone list, and which of its two names its place does not know (1 its blueprint,
  // 2 its mesh). Sized on the beats' thread before the stages; a task writes only its own units' entries.
  std::vector<uint32_t> lineBones, lineFirst;
  std::vector<uint8_t> lineAsk;
  std::vector<uint32_t> airCarriers;  // [docked] the aircraft with something hanging on them, flying or landed, by id
  void ListAirCarriers() {
    airCarriers.clear();
    for (const moho::UnitView& v : views)
      if (v.attachedCount > 0 && v.aircraft) airCarriers.push_back(v.id);
    std::sort(airCarriers.begin(), airCarriers.end());
  }
  bool Carried(const moho::UnitView& v) const {
    return v.attached && !v.beingBuilt && !v.aircraft && std::binary_search(airCarriers.begin(), airCarriers.end(), v.parent);
  }
  // (the check: the lines made the new way from the same start, beside the old loop's)
  std::vector<SlotName> checkSlots;
  std::unordered_map<std::string, uint32_t> checkIndex;
  std::vector<std::string> checkFresh;
  std::vector<FrameUnit> checkUnits;
  std::vector<FrameBone> checkBones;
  uint64_t checkBeats = 0, checkedLines = 0, checkedBones = 0, checkedNames = 0;
  template <class NameOf>
  void PoolLines(const moho::Sim& sim, moho::WorkerPool& pool, int focus, std::vector<SlotName>& slots, NameOf&& nameOf,
                 std::vector<FrameUnit>& units, std::vector<FrameBone>& bones);
  ~Scratch() {  // (the check's last word: its lines every 500 beats do not reach the end)
    if (checkBeats)
      printf("render: MOHO64UI_PAR_LINES=check: at the end: %llu beats, %llu lines, %llu bones, %llu new names made both ways, all the same\n",
             static_cast<unsigned long long>(checkBeats), static_cast<unsigned long long>(checkedLines),
             static_cast<unsigned long long>(checkedBones), static_cast<unsigned long long>(checkedNames));
  }
  // [spikes] (AskBuildable, the simulation's thread only) every unit blueprint of the game; the kinds asked by a unit of
  // them, and by a finished one; the kinds named so far; the kinds that build something, in the order found, and the next
  // of them to ask again
  std::vector<std::string> unitIds;
  std::unordered_set<std::string> asked, askedFinished, named;
  std::vector<std::string> builders;
  size_t nextBuilder = 0;
  // [fogwar] (the sight grid, the simulation's thread only) the script entities that cast vision this beat, and how
  // much of each cell the vision circles clear (0..1)
  std::vector<moho::VisionCasterView> casters;
  std::vector<float> share;
};

// [par2 P4a] (MOHO64UI_PAR_LINES) Beat's part 7, the units' frame lines, on the simulation's pool, idle after its beat:
// the same lines, bones, names and numbers as the serial loop there makes (the check makes both and compares them).
// Two stages over the views, and the beats' thread between them:
// 1. each unit counts its bones (MergedBones) and compares its place's two names with its view's (read only);
// 2. on this thread, in the units' order: a name its place does not know gets its number (nameOf: a new name takes the
//    next free number, so the order of the asking is the order of the numbers) and is kept as the place's, with the very
//    statements of the serial loop; and each unit's first bone is the sum of the counts before it;
// 3. each unit writes its whole line at its own place of `units` and its bones at theirs of `bones`.
// What a task may do (core/workers.h; the plan's rules 3, 4 and 6): it reads the views, the poses, the hidden bones,
// the places' names and, with a focus army, the simulation's recon (moho::ReconOf: a look-up by id, the armies'
// alliance, the unit's recon byte; no Lua, no cache filled at first use), writes only its own units' entries, makes no
// memory (every list is sized before the stage, here) and starts no stage. The lists are the host's: a task says so as
// "views: units" does, should one ever grow something.
// The three traps of the serial loop: the places' list grows before the stages, never in them; a unit without a pose
// and without hidden bones keeps firstBone 0 as there (only the others get their sum); the places' name strings are
// assigned on this thread, in the host's memory, as there.
// `units` and `bones` come as they are (a beat's lists used again are NOT cleared first): they are sized here and every
// entry is written whole by exactly one task.
template <class NameOf>
void SimFrames::Scratch::PoolLines(const moho::Sim& sim, moho::WorkerPool& pool, int focus, std::vector<SlotName>& slots,
                                   NameOf&& nameOf, std::vector<FrameUnit>& units, std::vector<FrameBone>& bones) {
  const size_t n = views.size();
  if (slots.size() < n) slots.resize(n);
  lineBones.resize(n);
  lineFirst.resize(n);
  lineAsk.resize(n);
  auto bonesOf = [this](size_t i, const std::vector<moho::BonePose>** moved, const std::vector<int>** hidden) {
    const int32_t posed = poseAt[i], hides = hiddenAt[i];
    *moved = posed >= 0 ? &poses[static_cast<size_t>(posed)].bones : nullptr;
    *hidden = hides >= 0 ? &this->hidden[static_cast<size_t>(hides)].bones : nullptr;
    return posed >= 0 || hides >= 0;
  };
  pool.ParallelFor("picture: lines counted", n, 256, [&](size_t begin, size_t end, int) {
    moho::simheap::Scope host(false);
    for (size_t i = begin; i < end; ++i) {
      const moho::UnitView& v = views[i];
      const SlotName& s = slots[i];
      uint8_t ask = 0;
      if (s.blueprintIndex == 0 || s.blueprint != v.blueprint) ask |= 1;
      if (!v.mesh.empty() && (s.meshIndex == 0 || s.mesh != v.mesh)) ask |= 2;
      lineAsk[i] = ask;
      const std::vector<moho::BonePose>* moved;
      const std::vector<int>* hidden;
      lineBones[i] = bonesOf(i, &moved, &hidden) ? MergedBones(moved, hidden, [](uint32_t, int, const moho::BonePose*) {}) : 0;
    }
  });
  uint32_t boneCount = 0;
  for (size_t i = 0; i < n; ++i) {
    if (lineAsk[i]) {
      const moho::UnitView& v = views[i];
      SlotName& s = slots[i];
      if (s.blueprintIndex == 0 || s.blueprint != v.blueprint) s.blueprintIndex = nameOf(v.blueprint), s.blueprint = v.blueprint;
      if (!v.mesh.empty()) {
        if (s.meshIndex == 0 || s.mesh != v.mesh) s.meshIndex = nameOf(v.mesh), s.mesh = v.mesh;
      }
    }
    lineFirst[i] = boneCount;
    boneCount += lineBones[i];
  }
  units.resize(n);
  bones.resize(boneCount);
  pool.ParallelFor("picture: lines filled", n, 256, [&](size_t begin, size_t end, int) {
    moho::simheap::Scope host(false);
    for (size_t i = begin; i < end; ++i) {
      const moho::UnitView& v = views[i];
      FrameUnit u;
      u.id = v.id;
      if (focus > 0) u.recon = static_cast<uint8_t>(moho::ReconOf(sim, focus, v.id) & 0x7f);
      const SlotName& s = slots[i];
      u.blueprint = s.blueprintIndex;
      if (!v.mesh.empty()) u.mesh = s.meshIndex;
      std::memcpy(u.position, v.position, sizeof u.position);
      std::memcpy(u.orientation, v.orientation, sizeof u.orientation);
      u.health = v.health;
      u.maxHealth = v.maxHealth;
      u.fractionComplete = v.fractionComplete;
      u.dead = v.dead;
      u.layer = static_cast<uint32_t>(v.layer);
      u.beingBuilt = v.beingBuilt;
      u.carried = Carried(v);
      u.workProgress = v.workProgress;
      u.paused = v.paused;
      u.toggleCaps = v.toggleCaps, u.scriptBits = v.scriptBits;
      u.intelOn = v.stealthOn;
      u.stealthField = (v.intel[5] >> 31) ? static_cast<float>(v.intel[5] & 0x7fffffffu) : 0.0f;
      u.hasShield = v.hasShield;
      u.shieldRatio = v.shieldRatio;
      std::memcpy(u.scrollPrev, v.scrollPrev, sizeof u.scrollPrev);
      std::memcpy(u.scroll, v.scroll, sizeof u.scroll);
      const std::vector<moho::BonePose>* moved;
      const std::vector<int>* hidden;
      if (bonesOf(i, &moved, &hidden)) {
        u.firstBone = lineFirst[i];
        FrameBone* const to = bones.data() + lineFirst[i];
        u.boneCount = MergedBones(moved, hidden, [to](uint32_t at, int bone, const moho::BonePose* pose) {
          FrameBone f;
          f.bone = static_cast<uint32_t>(bone);
          if (pose) {
            std::memcpy(f.position, pose->position, sizeof f.position);
            std::memcpy(f.orientation, pose->orientation, sizeof f.orientation);
          } else {
            f.hidden = true;
          }
          to[at] = f;
        });
      }
      units[i] = u;
    }
  });
}

SimFrames::SimFrames() : scratch_(std::make_unique<Scratch>()) { names_.push_back(""); }
SimFrames::~SimFrames() = default;

// The armies' colours: a colour a script set, else the lobby's colour number in the game's list.
void SimFrames::ReadArmies(const moho::Sim& sim, const moho::Vfs& vfs) {
  std::vector<Vec3> palette;
  if (auto text = vfs.ReadFile("/lua/gamecolors.lua")) {
    for (const std::string& s : QuotedList(*text, "ArmyColors")) {
      Vec3 c;
      if (HexColor(s, &c)) palette.push_back(c);
    }
  }
  std::vector<Vec3> colors;
  for (const moho::ArmyView& a : moho::ArmyViews(sim)) {
    Vec3 c{0.6f, 0.6f, 0.6f};
    const int index = a.armyColor > 0 ? a.armyColor : a.playerColor;
    if (a.rgb[0] >= 0) c = {static_cast<float>(a.rgb[0]) / 255.0f, static_cast<float>(a.rgb[1]) / 255.0f, static_cast<float>(a.rgb[2]) / 255.0f};
    else if (index >= 1 && index <= static_cast<int>(palette.size())) c = palette[static_cast<size_t>(index) - 1];
    else if (a.civilian) c = {0.87f, 0.72f, 0.53f};  // the list's CivilianArmyColor, "BurlyWood"
    colors.push_back(c);
  }
  // how the blueprints look (src/sim/sim_view.h, BlueprintDisplays); [spikes] the unit blueprints AskBuildable asks about
  std::vector<BlueprintLook> looks = LooksOf(sim, &scratch_->unitIds);
  std::lock_guard<std::mutex> lock(mutex_);
  armyColors_ = std::move(colors);
  looks_ = std::move(looks);
  seed_ = moho::SessionSeed(sim);
}

// [session] (sim_frames.h) ReadArmies' looks, as a function of their own
std::vector<BlueprintLook> SimFrames::LooksOf(const moho::Sim& sim, std::vector<std::string>* unitIds) {
  std::vector<moho::BlueprintDisplay> displays;
  moho::BlueprintDisplays(sim, &displays);
  unitIds->clear();
  for (const moho::BlueprintDisplay& d : displays)
    if (d.kind == 0 && !d.id.empty()) unitIds->push_back(d.id);
  std::vector<BlueprintLook> looks;
  looks.reserve(displays.size());
  for (moho::BlueprintDisplay& d : displays) {
    BlueprintLook look;
    look.id = std::move(d.id);
    look.kind = d.kind;
    look.scale = d.uniformScale;
    for (moho::DisplayLod& l : d.lods) {
      BlueprintLook::Level level;
      level.mesh = std::move(l.mesh);
      level.albedo = std::move(l.albedo);
      level.normals = std::move(l.normals);
      level.specular = std::move(l.specular);
      level.secondary = std::move(l.secondary);
      level.shader = std::move(l.shader);
      level.cutoff = l.cutoff;
      level.scrolling = l.scrolling;
      look.levels.push_back(std::move(level));
    }
    look.icon = std::move(d.icon);
    look.iconPriority = d.iconSortPriority;
    look.iconFadeIn = d.iconFadeInZoom;
    look.selectionX = d.selectionSizeX;
    look.selectionZ = d.selectionSizeZ;
    look.selectionThickness = d.selectionThickness;
    for (int i = 0; i < 3; ++i) look.selectionOffset[i] = d.selectionCenterOffset[i];
    look.lifeBarSize = d.lifeBarSize;
    look.lifeBarHeight = d.lifeBarHeight;
    look.lifeBarOffset = d.lifeBarOffset;
    look.lifeBarNone = d.lifeBarNone;
    looks.push_back(std::move(look));
  }
  return looks;
}

void SimFrames::AdoptArmies(SimFrames& from) {  // [session]
  std::vector<Vec3> colors;
  std::vector<std::string> names;
  uint32_t seed = 0;
  {
    std::lock_guard<std::mutex> lock(from.mutex_);
    colors = std::move(from.armyColors_);
    seed = from.seed_;
    names = from.names_;
  }
  scratch_->unitIds = std::move(from.scratch_->unitIds);
  // ([session] the ui's request 47) the blueprints' numbering too, as the session's first reading made it: the world's lists
  // by those numbers (World's unitModels_, iconKinds_: filled by the warm frames, which drew that reading) stay right however
  // many beats ran in between (the start's run-ahead, beats 1-29, while the map opened). Only into a reading that has numbered
  // nothing yet.
  const bool fresh = scratch_->nameIndex.empty();
  if (fresh) scratch_->nameIndex = std::move(from.scratch_->nameIndex), scratch_->slotNames.clear();  // ([supcom-fork] their numbers anew)
  std::lock_guard<std::mutex> lock(mutex_);
  if (fresh && names_.size() <= 1) names_ = std::move(names);
  armyColors_ = std::move(colors);
  looks_.clear();
  seed_ = seed;
}

void SimFrames::HoldPropEvents(std::vector<moho::PropEvent>* events) {
  std::vector<moho::PropEvent>& held = scratch_->heldProps;
  if (held.empty()) held.swap(*events);  // ([session] the map's props, tens of thousands: taken whole)
  else held.insert(held.end(), std::make_move_iterator(events->begin()), std::make_move_iterator(events->end()));
  events->clear();
}

void SimFrames::HoldEffectEvents(std::vector<FrameEffectEvent>* events) {  // [deposits]
  std::lock_guard<std::mutex> lock(mutex_);
  effectEvents_.insert(effectEvents_.begin(), std::make_move_iterator(events->begin()), std::make_move_iterator(events->end()));
  events->clear();
}

void SimFrames::SetSightGrid(float mapWidth, float mapHeight, int cells) {
  std::lock_guard<std::mutex> lock(mutex_);
  sightWidth_ = mapWidth;
  sightHeight_ = mapHeight;
  sightCells_ = cells;
}

bool SimFrames::TakeSight(std::vector<uint8_t>* grid, int* cells, std::vector<uint8_t>* fine, uint32_t* beat, int* army) {
  // [sightoff] the newest beat's vision circles, laid into the grid here (the caller's thread: the render thread), not on the
  // simulation's
  int n = 0, focus = 0;
  float mapWidth = 0, mapHeight = 0;
  bool noFog = false;
  uint32_t tick = 0;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!sightJobNew_) {
      if (!sightNew_) return false;
      sightNew_ = false;  // (no focus army any more: the empty grid)
      *grid = sight_;
      *cells = sight_.empty() ? 0 : sightCells_;
      if (fine) fine->clear();
      if (beat) *beat = 0;
      if (army) *army = 0;
      return true;
    }
    sightJobNew_ = false;
    sightNew_ = false;
    sightJob_.swap(sightCircles_);
    n = sightCells_, focus = sightFocus_, noFog = sightNoFog_, tick = sightTick_;
    mapWidth = sightWidth_, mapHeight = sightHeight_;
  }
  const auto sightStart = std::chrono::steady_clock::now();
  const size_t count = static_cast<size_t>(n) * static_cast<size_t>(n);
  if (sightEver_.size() != count || sightEverOf_ != focus) {  // (what it has seen at some time: from when it became the focus army)
    sightEver_.assign(count, 0);
    sightEverOf_ = focus;
  }
  // each cell: how much of it the circles clear, from its centre's distance to each circle's rim, over a soft band one and a
  // half cells wide; seen now where the centre lies inside a circle
  sightShare_.assign(count, noFog ? 1.0f : 0.0f);
  const float cellW = mapWidth / static_cast<float>(n), cellH = mapHeight / static_cast<float>(n);
  const float band = 1.5f * std::max(cellW, cellH);
  if (!noFog)
    for (size_t c = 0; c + 2 < sightJob_.size(); c += 3) {
      const float x = sightJob_[c], z = sightJob_[c + 1], radius = sightJob_[c + 2];
      const float reach = radius + band * 0.5f;
      const int x0 = std::max(0, static_cast<int>(std::floor((x - reach) / cellW)));
      const int x1 = std::min(n - 1, static_cast<int>(std::floor((x + reach) / cellW)));
      const int z0 = std::max(0, static_cast<int>(std::floor((z - reach) / cellH)));
      const int z1 = std::min(n - 1, static_cast<int>(std::floor((z + reach) / cellH)));
      for (int cz = z0; cz <= z1; ++cz) {
        const float dz = (static_cast<float>(cz) + 0.5f) * cellH - z;
        float* row = sightShare_.data() + static_cast<size_t>(cz) * static_cast<size_t>(n);
        for (int cx = x0; cx <= x1; ++cx) {
          const float dx = (static_cast<float>(cx) + 0.5f) * cellW - x;
          const float s = std::clamp((radius - std::sqrt(dx * dx + dz * dz)) / band + 0.5f, 0.0f, 1.0f);
          if (s > row[cx]) row[cx] = s;
        }
      }
    }
  sightWork_.resize(count);
  size_t seenNow = 0;
  for (size_t i = 0; i < count; ++i) {
    const bool now = sightShare_[i] >= 0.5f;
    seenNow += now;
    const int part = static_cast<int>(sightShare_[i] * 15.0f + 0.5f);
    sightWork_[i] = static_cast<uint8_t>((now ? kSightNow : 0) | (part << kSightShareShift));
  }
  // A look in which EVERY place is seen does not count as having seen the map: that is a script's doing, not exploring (the
  // M28 AI gives its commanders sight of the whole map for a few beats at the start). It is shown as seen while it lasts.
  const bool counts = seenNow < count;
  for (size_t i = 0; i < count; ++i) {
    if (counts && (sightWork_[i] & kSightNow)) sightEver_[i] = 1;
    if (sightEver_[i]) sightWork_[i] |= kSightEver;
  }
  {  // (its cost, now the render thread's: over a millisecond in the hitch log; MOHO64_DEBUG_SIGHT=1 the mean of every 600)
    const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - sightStart).count();
    if (HitchLog::on && ms > 1) HitchLog::Add("the fog of war's vision circles", ms);
    static const bool tell = std::getenv("MOHO64_DEBUG_SIGHT") != nullptr;
    if (tell) {
      static double sum = 0, most = 0;
      static int takes = 0;
      sum += ms, most = std::max(most, ms);
      if (++takes == 600) {
        printf("render: sight: vision circles laid in %.3f ms (most %.3f) over 600 grids, %zu circles\n", sum / takes, most, sightJob_.size() / 3);
        sum = most = 0, takes = 0;
      }
    }
  }
  *grid = sightWork_;
  *cells = n;
  if (fine) {  // [fogglide] (the same shares, unrounded to the grid's sixteen steps)
    fine->resize(count);
    for (size_t i = 0; i < count; ++i) (*fine)[i] = static_cast<uint8_t>(sightShare_[i] * 255.0f + 0.5f);
  }
  if (beat) *beat = tick;
  if (army) *army = focus;
  return true;
}

uint32_t SimFrames::Seed() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return seed_;
}

// [spikes] (WatchBuildable) After a beat: the kinds there for the first time asked what they may build, then a finished one
// of each, and one that builds asked again every 10th beat.
void SimFrames::AskBuildable(const moho::Sim& sim) {
  Scratch& e = *scratch_;
  const auto start = std::chrono::steady_clock::now();
  int asked = 0;
  std::vector<std::string> found;
  auto ask = [&](const moho::UnitView& u) {
    ++asked;
    if (e.named.insert(u.blueprint).second) found.push_back(u.blueprint);
    bool builds = false;
    for (const std::string& id : e.unitIds) {
      if (!moho::UnitMayBuild(sim, u.id, id)) continue;
      builds = true;
      if (e.named.insert(id).second) found.push_back(id);
    }
    if (builds && std::find(e.builders.begin(), e.builders.end(), u.blueprint) == e.builders.end()) e.builders.push_back(u.blueprint);
  };
  for (const moho::UnitView& u : e.views) {
    if (u.blueprint.empty() || u.dead) continue;
    if (e.asked.insert(u.blueprint).second) ask(u);
    else if (!u.beingBuilt && e.askedFinished.insert(u.blueprint).second) ask(u);
  }
  if (!e.builders.empty() && sim.tick() % 10 == 0) {  // (one that builds, again, by a unit of it there now)
    const std::string kind = e.builders[e.nextBuilder++ % e.builders.size()];
    for (const moho::UnitView& u : e.views)
      if (u.blueprint == kind && !u.dead && !u.beingBuilt) {
        ask(u);
        break;
      }
  }
  if (HitchLog::on && asked) {  // (its cost on the simulation's thread, in the hitch log: elsewhere)
    const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - start).count();
    if (ms > 1) HitchLog::Add("what the armies may build asked: " + std::to_string(asked) + " kinds, " + std::to_string(found.size()) + " new", ms);
  }
  if (found.empty()) return;
  std::lock_guard<std::mutex> lock(mutex_);
  buildable_.insert(buildable_.end(), found.begin(), found.end());
}

void SimFrames::TakeBuildable(std::vector<std::string>* out) {
  std::lock_guard<std::mutex> lock(mutex_);
  out->clear();
  out->swap(buildable_);
}

void SimFrames::TakeLooks(std::vector<BlueprintLook>* out) {
  std::lock_guard<std::mutex> lock(mutex_);
  out->clear();
  out->swap(looks_);
}

// Copies what the renderer needs of the beat just computed.
void SimFrames::Beat(const moho::Sim& sim, bool light) {
  Scratch& e = *scratch_;
  BeatClock& bc = beatClock;  // [supcom-fork] (measuring only: MOHO64UI_BEAT_PARTS)
  bc.Begin();
  {  // (who is allied with whom: whom a stealth field covers, World::Veiled)
    std::vector<uint64_t> allies;
    for (const moho::ArmyView& a : moho::ArmyViews(sim)) {
      uint64_t with = 0;
      for (size_t i = 0; i < a.alliance.size() && i < 64; ++i)
        if (a.alliance[i] == 2) with |= uint64_t{1} << i;
      if (a.index >= 1) {
        if (allies.size() < static_cast<size_t>(a.index)) allies.resize(static_cast<size_t>(a.index), 0);
        allies[static_cast<size_t>(a.index - 1)] = with;
      }
    }
    std::lock_guard<std::mutex> lock(mutex_);
    armyAllies_ = std::move(allies);
  }
  bc.Mark(1, "unit views");
  // ([supcom-fork] G3: the views and the poses on the simulation's workers, idle right after its beat on this thread:
  // each unit's in its own place, the same lists)
  moho::WorkerPool& pool = const_cast<moho::Sim&>(sim).workers();
  if (light) {  // [saveload] (nothing to copy: every list below is made of these)
    e.views.clear(), e.poses.clear(), e.hidden.clear(), e.projectiles.clear(), e.beams.clear();
  } else {
    moho::UnitViews(sim, &e.views, &pool);
    if (watchBuildable_.load()) AskBuildable(sim);  // [spikes]
    bc.Mark(2, "poses");
    moho::UnitPoses(sim, &e.poses, &pool);
    bc.Mark(3, "hidden bones");
    moho::HiddenBones(sim, &e.hidden);
    bc.Mark(4, "shells, beams, effect events");
    moho::ProjectileViews(sim, &e.projectiles);
    moho::BeamViews(sim, &e.beams);
  }
  moho::EffectEvents(sim, &e.effects);
  std::vector<FrameEffectEvent> events;
  events.reserve(e.effects.size());
  const int focusNow = focus_.load();
  for (moho::EffectEvent& v : e.effects) {
    FrameEffectEvent f;
    if (focusNow > 0 && v.kind == moho::EffectEvent::Create) f.seen = (moho::ReconAt(sim, focusNow, v.position) & moho::kReconSeenNow) != 0;
    // (a mark on the ground laid for the army the picture is for is its own: shown where it does not see,
    // as the campaign's objective areas are, made for army 1 anywhere on the map)
    if (focusNow > 0 && v.army == focusNow && (v.name == "CreateDecal" || v.name == "CreateSplat")) f.seen = true;
    f.kind = v.kind == moho::EffectEvent::Create ? FrameEffectEvent::Create
             : v.kind == moho::EffectEvent::Call ? FrameEffectEvent::Call : FrameEffectEvent::Destroy;
    f.tick = sim.tick();
    f.id = v.id;
    f.name = std::move(v.name);
    f.blueprint = std::move(v.blueprint);
    f.army = v.army;
    f.entity = v.entity;
    f.entity2 = v.entity2;
    f.bone = v.bone;
    f.bone2 = v.bone2;
    std::memcpy(f.position, v.position, sizeof f.position);
    f.hasPosition2 = v.hasPosition2;
    f.hasOrientation = v.hasOrientation;  // [fxturn]
    std::memcpy(f.orientation, v.orientation, sizeof f.orientation);
    std::memcpy(f.position2, v.position2, sizeof f.position2);
    f.numbers = std::move(v.numbers);
    f.text = std::move(v.text);
    f.text2 = std::move(v.text2);
    events.push_back(std::move(f));
  }
  // hits, impacts and health changes (render REQUESTS 36), when the simulation keeps them
  FrameCombat combat;
  auto seenAt = [&](const float position[3]) {
    return focusNow <= 0 || (moho::ReconAt(sim, focusNow, position) & moho::kReconSeenNow) != 0;
  };
  if (sim.collectHits)
    for (moho::HitEvent& v : sim.TakeHits()) {
      FrameHit h;
      h.tick = sim.tick();
      h.target = v.target;
      h.targetKind = v.targetKind;
      h.shield = v.shield;
      h.shieldId = v.shieldId;
      h.instigator = v.instigator;
      h.army = v.army;
      h.weapon = std::move(v.weapon);
      h.projectile = std::move(v.projectile);
      h.beam = v.beam;
      h.damageType = std::move(v.damageType);
      h.amount = v.amount;
      std::memcpy(h.position, v.position, sizeof h.position);
      h.radius = v.radius;
      std::memcpy(h.direction, v.direction, sizeof h.direction);
      h.killing = v.killing;  // [debrisstyle]
      h.overkill = v.overkill;
      h.seen = seenAt(v.position);
      combat.hits.push_back(std::move(h));
    }
  if (sim.collectImpacts)
    for (moho::ImpactEvent& v : sim.TakeImpacts()) {
      FrameImpact m;
      m.kind = v.kind == moho::ImpactEvent::Beam ? FrameImpact::Beam : v.kind == moho::ImpactEvent::Crash ? FrameImpact::Crash : FrameImpact::Projectile;
      m.tick = sim.tick();
      m.type = std::move(v.type);
      m.source = v.source;
      m.army = v.army;
      m.projectile = std::move(v.projectile);
      m.weapon = std::move(v.weapon);
      m.entity = v.entity;
      std::memcpy(m.position, v.position, sizeof m.position);
      std::memcpy(m.direction, v.direction, sizeof m.direction);
      m.speed = v.speed;
      m.seen = seenAt(v.position);
      combat.impacts.push_back(std::move(m));
    }
  if (sim.collectHealth)
    for (const moho::HealthEvent& v : sim.TakeHealth()) {
      FrameHealth h;
      h.tick = sim.tick();
      h.entity = v.entity;
      h.kind = v.kind;
      h.fraction = v.fraction;
      h.before = v.before;
      combat.health.push_back(h);
    }
  bc.Mark(5, "the poses' and hidden bones' places");
  {  // [supcom-fork] (Scratch::poseAt: the three lists walked together; the maps where that does not hold)
    const size_t n = e.views.size();
    e.poseAt.assign(n, -1);
    e.hiddenAt.assign(n, -1);
    size_t pi = 0, hi = 0;
    for (size_t i = 0; i < n; ++i) {
      const uint32_t id = e.views[i].id;
      if (pi < e.poses.size() && e.poses[pi].id == id) e.poseAt[i] = static_cast<int32_t>(pi++);
      if (hi < e.hidden.size() && e.hidden[hi].id == id) e.hiddenAt[i] = static_cast<int32_t>(hi++);
    }
    static const bool check = std::getenv("MOHO64UI_CHECK_BEAT_WALK") != nullptr;
    const bool walked = pi == e.poses.size() && hi == e.hidden.size();
    if (!walked || check) {
      e.poseOf.clear();
      for (uint32_t i = 0; i < e.poses.size(); ++i) e.poseOf.emplace(e.poses[i].id, i);
      e.hiddenOf.clear();
      for (uint32_t i = 0; i < e.hidden.size(); ++i) e.hiddenOf.emplace(e.hidden[i].id, i);
      static uint64_t checked = 0, wrong = 0;
      static bool told = false;
      if (!walked && !told) told = true, printf("render: the beat's poses are not in its units' order (beat %u): looked up by their ids\n", sim.tick());
      for (size_t i = 0; i < n; ++i) {
        const auto posed = e.poseOf.find(e.views[i].id);
        const auto hides = e.hiddenOf.find(e.views[i].id);
        const int32_t p = posed != e.poseOf.end() ? static_cast<int32_t>(posed->second) : -1;
        const int32_t h = hides != e.hiddenOf.end() ? static_cast<int32_t>(hides->second) : -1;
        if (check && walked) {
          ++checked;
          if (p != e.poseAt[i] || h != e.hiddenAt[i]) ++wrong;
        }
        e.poseAt[i] = p, e.hiddenAt[i] = h;
      }
      if (check && walked && sim.tick() % 100 == 0)
        printf("render: the beat's walk checked: %llu units, %llu not the same\n", static_cast<unsigned long long>(checked), static_cast<unsigned long long>(wrong));
    }
  }
  Beat_ beat;
  {  // [supcom-fork] (G3: 50,000 units) the beat let go of last, its lists' room used again (sim_frames.h, spare_)
    std::lock_guard<std::mutex> lock(mutex_);
    if (haveSpare_) beat = std::move(spare_), haveSpare_ = false;
  }
  // [par2 P4a] (MOHO64UI_PAR_LINES: 0 the serial loop below, as before; unset or 1 the pool's lines; check both, compared)
  static const PieceMode linesMode = PieceSwitch("MOHO64UI_PAR_LINES");
  if (linesMode == kPieceOn) {  // (the units' and bones' lists: PoolLines sizes them and writes every entry whole)
    beat.projectiles.clear(), beat.beams.clear(), beat.entities.clear();
  } else {
    beat.units.clear(), beat.bones.clear(), beat.projectiles.clear(), beat.beams.clear(), beat.entities.clear();
  }
  beat.tick = sim.tick();
  if (linesMode != kPieceOn) beat.units.reserve(e.views.size());
  std::vector<std::string> fresh;
  auto nameOf = [&](const std::string& blueprint) {
    auto it = e.nameIndex.find(blueprint);
    if (it == e.nameIndex.end()) {
      it = e.nameIndex.emplace(blueprint, static_cast<uint32_t>(e.nameIndex.size() + 1)).first;
      fresh.push_back(blueprint);
    }
    return it->second;
  };
  const int focus = focus_.load();
  bc.Mark(6, "sight circles");
  // what the focus army sees over the map, every beat (and once more, empty, when there is no such army any more)
  if (!light) {
    int cells;
    bool wasOn;
    float mapWidth, mapHeight;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      cells = sightCells_;
      wasOn = sightWasOn_;
      mapWidth = sightWidth_;
      mapHeight = sightHeight_;
    }
    if (focus > 0 && cells > 0 && mapWidth > 0 && mapHeight > 0) {
      // [fogwar] The fog of war as the original draws it (the engine's reading of the exe, docs/engine-answers.md, render
      // 2026-11-03; sim_view.h VisionCasters): NOT from the intel grids but from one vision circle per entity, which the
      // user side keeps (VisionDB, drawn by vision.fx's CastVision): a unit's at its place with the radius of its Vision
      // word (UnitView::intel[0] & 0x7fffffff; the enabled bit is not read for a unit, UserUnit::Tick 0x8c0bd8), a dead
      // one none; every other entity's the same where its enabled bit is set (UserEntity::UpdateEntityData 0x8b9450:
      // FAF's VizMarkers, a scout's or a unit's death vision); a circle clears the fog only when the focus army's ally
      // set holds the entity's army (the army itself and its allies). Radar, sonar and omni play no part: ground under
      // radar or omni alone stays fogged (the big test, 2026-11-01: "omni seems to reveal map").
      // Each cell keeps how much of it the circles clear, from its centre's distance to each circle's rim, over a soft
      // band one and a half cells wide (the original's fog has a soft edge; a cell's yes or no drew a staircase on the
      // ground): seen now where the centre lies inside a circle.
      // ([sightoff] the engine, 2026-11-04: every ms on the simulation's thread is beat time in the late game. Here only the
      // circles are listed, and the five places asked whether the game has no fog; the grid is laid from them on the
      // render thread, in TakeSight)
      std::vector<int> stance;  // (how the focus army stands to each army: 2 ally)
      {
        const std::vector<moho::ArmyView> armies = moho::ArmyViews(sim);
        if (static_cast<size_t>(focus) <= armies.size()) stance = armies[static_cast<size_t>(focus - 1)].alliance;
      }
      auto ours = [&](int army) {
        return army > 0 && (army == focus || (static_cast<size_t>(army - 1) < stance.size() && stance[static_cast<size_t>(army - 1)] == 2));
      };
      std::vector<float>& circles = e.share;  // (x, z, radius each)
      circles.clear();
      for (const moho::UnitView& v : e.views)
        if (!v.dead && ours(v.army) && (v.intel[0] & 0x7fffffffu) > 0)
          circles.insert(circles.end(), {v.position[0], v.position[2], static_cast<float>(v.intel[0] & 0x7fffffffu)});
      moho::VisionCasters(sim, &e.casters);
      for (const moho::VisionCasterView& c : e.casters)
        if (c.enabled && ours(c.army) && c.radius > 0) circles.insert(circles.end(), {c.position[0], c.position[2], c.radius});
      // (a game without fog of war, the lobby's FogOfWar "none": the simulation's recon says seen now everywhere, and the
      // original draws no fog. Told by asking it of the map's four corners and its middle: all seen there, where no
      // circle covers them, is no army's sight)
      // [small3] (2026-12-18, PR-78) The army's own fog switched off (SallyShears, Ctrl-Alt-Z), or none for it: told by the
      // simulation (ArmyFogOff), not by the probes alone: a unit made on one of the five places (the cheat dialog's, or any
      // that walked there) covers it with its circle, and the fog came back on the screen while the army still saw it all.
      bool noFog = moho::ArmyFogOff(sim, focus - 1);
      if (!noFog) {
        noFog = true;
        const float cellW = mapWidth / static_cast<float>(cells), cellH = mapHeight / static_cast<float>(cells);
        for (int k = 0; k < 5 && noFog; ++k) {
          const int cx = k == 4 ? cells / 2 : (k & 1) * (cells - 1), cz = k == 4 ? cells / 2 : (k >> 1) * (cells - 1);
          const float at[3] = {(static_cast<float>(cx) + 0.5f) * cellW, 0, (static_cast<float>(cz) + 0.5f) * cellH};
          bool covered = false;
          for (size_t i = 0; i + 2 < circles.size() && !covered; i += 3) {
            const float dx = at[0] - circles[i], dz = at[2] - circles[i + 1];
            covered = dx * dx + dz * dz < circles[i + 2] * circles[i + 2];
          }
          noFog = !covered && (moho::ReconAt(sim, focus, at) & moho::kReconSeenNow) != 0;
        }
      }
      std::lock_guard<std::mutex> lock(mutex_);
      sightCircles_.swap(circles);
      sightNoFog_ = noFog;
      sightFocus_ = focus;
      sightTick_ = sim.tick();  // [fogglide]
      sightJobNew_ = sightWasOn_ = true;
    } else if (focus <= 0 && wasOn) {
      std::lock_guard<std::mutex> lock(mutex_);
      sight_.clear();
      sightNew_ = true;
      sightJobNew_ = false;  // [sightoff]
      sightWasOn_ = false;
    }
  }
  bc.Mark(7, "the units' frame lines");
  e.ListAirCarriers();  // [docked]
  if (linesMode == kPieceCheck) {  // [par2 P4a] (the check: the names as they stand before the lines are made)
    e.checkSlots = e.slotNames;
    e.checkIndex = e.nameIndex;
    e.checkFresh.clear();
  }
  if (linesMode == kPieceOn) {
    e.PoolLines(sim, pool, focus, e.slotNames, nameOf, beat.units, beat.bones);  // [par2 P4a]
  } else {
    for (const moho::UnitView& v : e.views) {
      FrameUnit u;
      u.id = v.id;
      if (focus > 0) u.recon = static_cast<uint8_t>(moho::ReconOf(sim, focus, v.id) & 0x7f);
      {  // ([supcom-fork] the names its place had last beat, else looked up: Scratch::slotNames)
        const size_t at = static_cast<size_t>(&v - e.views.data());
        if (at >= e.slotNames.size()) e.slotNames.resize(e.views.size());
        Scratch::SlotName& s = e.slotNames[at];
        if (s.blueprintIndex == 0 || s.blueprint != v.blueprint) s.blueprintIndex = nameOf(v.blueprint), s.blueprint = v.blueprint;
        u.blueprint = s.blueprintIndex;
        if (!v.mesh.empty()) {
          if (s.meshIndex == 0 || s.mesh != v.mesh) s.meshIndex = nameOf(v.mesh), s.mesh = v.mesh;
          u.mesh = s.meshIndex;
        }
      }
      std::memcpy(u.position, v.position, sizeof u.position);
      std::memcpy(u.orientation, v.orientation, sizeof u.orientation);
      u.health = v.health;
      u.maxHealth = v.maxHealth;
      u.fractionComplete = v.fractionComplete;
      u.dead = v.dead;
      u.layer = static_cast<uint32_t>(v.layer);  // (the same bits: a dying aircraft's or ship's debris, a submerged hull's wear)
      u.beingBuilt = v.beingBuilt;
      u.carried = e.Carried(v);
      u.workProgress = v.workProgress;
      u.paused = v.paused;
      u.toggleCaps = v.toggleCaps, u.scriptBits = v.scriptBits;  // [pausemark]
      // [stealthlook] (2026-12-08: from the unit's own stealth, UnitView::stealthOn; the words' top bits were set on every
      // unit by the original game's scripts, so every unit of the player's side wore the veil)
      u.intelOn = v.stealthOn;
      u.stealthField = (v.intel[5] >> 31) ? static_cast<float>(v.intel[5] & 0x7fffffffu) : 0.0f;
      u.hasShield = v.hasShield;
      u.shieldRatio = v.shieldRatio;
      std::memcpy(u.scrollPrev, v.scrollPrev, sizeof u.scrollPrev);
      std::memcpy(u.scroll, v.scroll, sizeof u.scroll);
      const size_t at = static_cast<size_t>(&v - e.views.data());  // ([supcom-fork] its place: Scratch::poseAt)
      const int32_t posed = e.poseAt[at], hides = e.hiddenAt[at];
      if (posed >= 0 || hides >= 0) {
        // its bones that are away from rest, and those its script has hidden (a commander's
        // upgrades not bought yet, a factory's folded arms): one list in rising bone order, a
        // hidden bone said once, as hidden
        u.firstBone = static_cast<uint32_t>(beat.bones.size());
        static const std::vector<moho::BonePose> noneMoved;
        static const std::vector<int> noneHidden;
        const std::vector<moho::BonePose>& moved = posed >= 0 ? e.poses[static_cast<size_t>(posed)].bones : noneMoved;
        const std::vector<int>& hidden = hides >= 0 ? e.hidden[static_cast<size_t>(hides)].bones : noneHidden;
        size_t im = 0, ih = 0;
        for (;;) {
          while (im < moved.size() && moved[im].bone < 0) ++im;
          while (ih < hidden.size() && hidden[ih] < 0) ++ih;
          const bool haveMoved = im < moved.size(), haveHidden = ih < hidden.size();
          if (!haveMoved && !haveHidden) break;
          FrameBone f;
          if (haveHidden && (!haveMoved || hidden[ih] <= moved[im].bone)) {
            f.bone = static_cast<uint32_t>(hidden[ih]);
            f.hidden = true;
            if (haveMoved && moved[im].bone == hidden[ih]) ++im;
            ++ih;
          } else {
            const moho::BonePose& b = moved[im++];
            f.bone = static_cast<uint32_t>(b.bone);
            std::memcpy(f.position, b.position, sizeof f.position);
            std::memcpy(f.orientation, b.orientation, sizeof f.orientation);
          }
          beat.bones.push_back(f);
        }
        u.boneCount = static_cast<uint32_t>(beat.bones.size()) - u.firstBone;
      }
      beat.units.push_back(u);
    }
  }
  if (linesMode == kPieceCheck) {
    // [par2 P4a] The same lines once more, the pool's way, from the same names into lists of the check's own, which
    // come as a beat's lists used again come to PoolLines when the piece is on: with the sizes of another beat, and
    // here with a pattern over all they held (an entry or a field a task leaves out shows). Then everything the two
    // ways made, compared: the lines and bones field by field, the places' names and numbers, the new names in order.
    auto checkName = [&](const std::string& name) {
      auto it = e.checkIndex.find(name);
      if (it == e.checkIndex.end()) {
        it = e.checkIndex.emplace(name, static_cast<uint32_t>(e.checkIndex.size() + 1)).first;
        e.checkFresh.push_back(name);
      }
      return it->second;
    };
    if (!e.checkUnits.empty()) std::memset(static_cast<void*>(e.checkUnits.data()), 0xa5, e.checkUnits.size() * sizeof(FrameUnit));
    if (!e.checkBones.empty()) std::memset(static_cast<void*>(e.checkBones.data()), 0xa5, e.checkBones.size() * sizeof(FrameBone));
    e.PoolLines(sim, pool, focus, e.checkSlots, checkName, e.checkUnits, e.checkBones);
    auto stop = [&](const char* what, size_t at, const char* field) {
      const uint32_t id = at < e.views.size() ? e.views[at].id : 0;
      printf("render: MOHO64UI_PAR_LINES=check: beat %u: %s %zu (unit %#x) differs in %s: the pool's lines are not the serial loop's (%zu / %zu lines, %zu / %zu bones)\n",
             sim.tick(), what, at, id, field, e.checkUnits.size(), beat.units.size(), e.checkBones.size(), beat.bones.size());
      fprintf(stderr, "moho64ui MOHO64UI_PAR_LINES=check: beat %u: %s %zu (unit %#x) differs in %s\n", sim.tick(), what, at, id, field);
      LogFlush();
      std::abort();
    };
    if (e.checkUnits.size() != beat.units.size()) stop("the lines' count", e.checkUnits.size(), "size");
    if (e.checkBones.size() != beat.bones.size()) stop("the bones' count", e.checkBones.size(), "size");
    for (size_t i = 0; i < beat.units.size(); ++i)
      if (const char* field = LineDifference(e.checkUnits[i], beat.units[i])) stop("line", i, field);
    for (size_t i = 0; i < beat.bones.size(); ++i)
      if (const char* field = BoneDifference(e.checkBones[i], beat.bones[i])) stop("bone", i, field);
    if (e.checkSlots.size() != e.slotNames.size()) stop("the places' count", e.checkSlots.size(), "size");
    for (size_t i = 0; i < e.slotNames.size(); ++i) {
      const Scratch::SlotName& a = e.checkSlots[i];
      const Scratch::SlotName& b = e.slotNames[i];
      if (a.blueprint != b.blueprint || a.blueprintIndex != b.blueprintIndex) stop("place", i, "its blueprint's name or number");
      if (a.mesh != b.mesh || a.meshIndex != b.meshIndex) stop("place", i, "its mesh's name or number");
    }
    if (e.checkIndex.size() != e.nameIndex.size()) stop("the names' count", e.checkIndex.size(), "size");
    if (e.checkFresh != fresh) stop("the new names", e.checkFresh.size(), "their order");
    ++e.checkBeats, e.checkedLines += beat.units.size(), e.checkedBones += beat.bones.size(), e.checkedNames += fresh.size();
    if (e.checkBeats % 500 == 0)
      printf("render: MOHO64UI_PAR_LINES=check: %llu beats to beat %u: %llu lines, %llu bones, %llu new names made both ways, all the same (focus army %d)\n",
             static_cast<unsigned long long>(e.checkBeats), sim.tick(), static_cast<unsigned long long>(e.checkedLines),
             static_cast<unsigned long long>(e.checkedBones), static_cast<unsigned long long>(e.checkedNames), focus);
  }
  // Whom a script has hidden a thing from (SetVizToFocusPlayer / Allies / Enemies / Neutrals, 2 = 'Never'):
  // is a thing of `army` (from 1; 0: none) hidden from the army the picture is for? With no such army
  // it is as its own army sees it.
  bc.Mark(8, "shells' and entities' lines");
  std::vector<int> towards;  // how the picture's army stands to each army: 0 enemy, 1 neutral, 2 ally
  if (focus > 0) {
    const std::vector<moho::ArmyView> armies = moho::ArmyViews(sim);
    if (static_cast<size_t>(focus) <= armies.size()) towards = armies[static_cast<size_t>(focus - 1)].alliance;
  }
  auto never = [&](int army, uint8_t own, uint8_t allies, uint8_t enemies, uint8_t neutrals) {
    if (focus <= 0 || army <= 0 || army == focus) return own == 2;
    const int stance = static_cast<size_t>(army - 1) < towards.size() ? towards[static_cast<size_t>(army - 1)] : 0;
    return (stance == 2 ? allies : stance == 1 ? neutrals : enemies) == 2;
  };
  // (and 'Always': seen whatever the army knows, as an objective's arrow over a unit in the fog of war)
  auto always = [&](int army, uint8_t own, uint8_t allies, uint8_t enemies, uint8_t neutrals) {
    if (focus <= 0 || army <= 0 || army == focus) return own == 1;
    const int stance = static_cast<size_t>(army - 1) < towards.size() ? towards[static_cast<size_t>(army - 1)] : 0;
    return (stance == 2 ? allies : stance == 1 ? neutrals : enemies) == 1;
  };
  beat.projectiles.reserve(e.projectiles.size());
  // [byunit] who fired the shells new this beat (read once, then kept by the shell's id; the simulation keeps a shell's
  // launcher allocated until it ends, sim/damage.cpp, and gives a shell a shell threw the first one's launcher)
  std::unordered_map<uint32_t, const moho::Entity*> firedBy;
  if (!light)
    for (const moho::Projectile* s : sim.projectiles)
      if (!s->destroyQueued && !shellBy_.count(s->id)) firedBy.emplace(s->id, s->launcher);
  for (const moho::ProjectileView& v : e.projectiles) {
    FrameProjectile p;
    p.id = v.id;
    p.blueprint = v.blueprint.empty() ? 0 : nameOf(v.blueprint);
    p.army = v.army > 0 ? static_cast<uint32_t>(v.army - 1) : 0xff;
    if (focus > 0) p.seen = (moho::ReconOf(sim, focus, v.id) & moho::kReconSeenNow) != 0;  // (a projectile: its place's answer)
    // (a shell its script hides: FAF's ShieldCollider, a box ten across hung on a crashing plane so that
    // the plane can hit a shield, hidden from everybody; drawn, it was a black square at shields under fire)
    if (never(v.army, v.vizFocus, v.vizAllies, v.vizEnemies, v.vizNeutrals)) p.seen = false;
    std::memcpy(p.position, v.position, sizeof p.position);
    std::memcpy(p.orientation, v.orientation, sizeof p.orientation);
    std::memcpy(p.velocity, v.velocity, sizeof p.velocity);
    std::memcpy(p.previous, v.previous, sizeof p.previous);  // [shellstart]
    p.hasPrevious = v.stepped;
    // its age: since it was first seen here
    auto since = shellSince_.find(v.id);
    const uint32_t first = since != shellSince_.end() ? since->second : sim.tick();
    shellSinceNext_[v.id] = first;
    p.age = static_cast<float>(sim.tick() - first) * 0.1f;
    if (since == shellSince_.end() && getenv("MOHO64_DEBUG_SHELLSTART")) {  // (checks: where a shell is when it is first listed)
      const auto f = firedBy.find(v.id);
      const float speed = std::sqrt(v.velocity[0] * v.velocity[0] + v.velocity[1] * v.velocity[1] + v.velocity[2] * v.velocity[2]);
      if (f != firedBy.end() && f->second) {
        const float dx = v.position[0] - f->second->position.x, dy = v.position[1] - f->second->position.y, dz = v.position[2] - f->second->position.z;
        printf("render: shell start: beat %u: %s first listed %.2f from its launcher's place (%.2f level), speed %.1f (%.2f a beat)\n", sim.tick(), v.blueprint.c_str(), std::sqrt(dx * dx + dy * dy + dz * dz), std::sqrt(dx * dx + dz * dz), speed, speed * 0.1f);
      }
    }
    {  // [byunit]
      uint32_t by = 0;
      if (auto known = shellBy_.find(v.id); known != shellBy_.end()) by = known->second;
      else if (auto f = firedBy.find(v.id); f != firedBy.end() && f->second && f->second->kind == moho::Entity::Kind::Unit && f->second->blueprint)
        by = nameOf(f->second->blueprint->id);
      shellByNext_[v.id] = by;
      p.launcher = by;
    }
    // its size: the simulation's own account of it
    p.sized = true;
    p.stopped = v.stopped;
    for (int k = 0; k < 3; ++k) {
      p.size[k] = v.size[k];
      p.growth[k] = v.scaleVelocity[k];
    }
    beat.projectiles.push_back(p);
  }
  if (!light) {
    shellSince_.swap(shellSinceNext_);  // (only those there this beat are kept)
    shellSinceNext_.clear();
    shellBy_.swap(shellByNext_);
    shellByNext_.clear();
  }
  // what scripts made that has a mesh: shields' bubbles and the like
  if (light) e.entities.clear();
  else moho::EntityViews(sim, &e.entities);
  beat.entities.reserve(e.entities.size());
  for (const moho::EntityView& v : e.entities) {
    if (v.mesh.empty()) continue;
    FrameEntity f;
    f.id = v.id;
    f.mesh = nameOf(v.mesh);
    f.army = v.army > 0 ? static_cast<uint32_t>(v.army - 1) : 0xff;
    std::memcpy(f.position, v.position, sizeof f.position);
    std::memcpy(f.orientation, v.orientation, sizeof f.orientation);
    for (int k = 0; k < 3; ++k) f.scale[k] = v.scale[k] * v.drawScale;
    f.shield = v.shield;
    // (for the army the picture is for: where it sees. The script's own say on who sees it,
    // SetVizTo..., is 'Intel' for whoever is not its owner's side, which comes to the same; 'Never' is kept)
    if (focus > 0)
      f.seen = always(v.army, v.vizFocus, v.vizAllies, v.vizEnemies, v.vizNeutrals) ||
               ((moho::ReconOf(sim, focus, v.id) & moho::kReconSeenNow) != 0 && !never(v.army, v.vizFocus, v.vizAllies, v.vizEnemies, v.vizNeutrals));
    beat.entities.push_back(f);
  }
  // how the scenery changed (the engine's list is emptied by taking it, which is why the simulation is not const here)
  bc.Mark(9, "props, beams, ground");
  moho::PropEvents(const_cast<moho::Sim&>(sim), &e.props);
  if (!e.heldProps.empty()) {  // [session] (taken before the first beat: ahead of this beat's own)
    e.props.insert(e.props.begin(), std::make_move_iterator(e.heldProps.begin()), std::make_move_iterator(e.heldProps.end()));
    e.heldProps.clear();
  }
  // [wrecksseen] which armies have seen each wreck, as the engine keeps it (moho::PropsSeen, render REQUESTS 77; empty
  // while Sim::collectPropsSeen is not set, and without fog of war): every wreck has an entry in the beat of its
  // making, with the armies that see it then (none: 0), and one more each beat its set grows, with its whole set. A
  // prop made with no entry is no wreck: seen by everyone, as FramePropEvent::seenBy is at first.
  std::vector<moho::PropSeenView> seenList;
  moho::PropsSeen(const_cast<moho::Sim&>(sim), &seenList);
  std::unordered_map<uint32_t, uint32_t> seenOf;
  seenOf.reserve(seenList.size());
  for (const moho::PropSeenView& v : seenList) seenOf[v.id] = v.armies;
  const bool wrecksTold = getenv("MOHO64_DEBUG_WRECKS") != nullptr;  // (checks)
  // [wreckpose] the poses TryCopyPose handed out in this beat (a unit's wreck, made in this beat: the pose its unit died
  // in; empty while Sim::collectCopiedPoses is not set), each to go with its prop's making below
  std::vector<moho::CopiedPose> copied;
  moho::CopiedPoses(const_cast<moho::Sim&>(sim), &copied);
  std::unordered_map<uint32_t, size_t> copiedOf;
  for (size_t i = 0; i < copied.size(); ++i) copiedOf[copied[i].entityId] = i;  // (the last one given, should there be two)
  auto givePose = [](FramePropEvent* f, const moho::CopiedPose& c) {
    f->posed = true;
    f->poseOwnPlace = c.withUnitTransform;
    std::memcpy(f->posePosition, c.position, sizeof f->posePosition);
    std::memcpy(f->poseOrientation, c.orientation, sizeof f->poseOrientation);
    f->pose.clear();
    f->pose.reserve(c.bones.size());
    for (const moho::BonePose& b : c.bones) {
      if (b.bone < 0) continue;
      FrameBone bone;
      bone.bone = static_cast<uint32_t>(b.bone);
      std::memcpy(bone.position, b.position, sizeof bone.position);
      std::memcpy(bone.orientation, b.orientation, sizeof bone.orientation);
      f->pose.push_back(bone);
    }
    std::sort(f->pose.begin(), f->pose.end(), [](const FrameBone& a, const FrameBone& b) { return a.bone < b.bone; });
  };
  std::vector<FramePropEvent> propEvents;
  propEvents.reserve(e.props.size() + seenList.size());
  for (moho::PropEvent& v : e.props) {
    FramePropEvent f;
    f.kind = v.kind == moho::PropEvent::Create ? FramePropEvent::Create : v.kind == moho::PropEvent::Change ? FramePropEvent::Change : FramePropEvent::Destroy;
    f.tick = sim.tick();
    f.id = v.id;
    f.mapIndex = v.mapIndex;
    f.blueprint = std::move(v.blueprint);
    f.mesh = std::move(v.mesh);
    std::memcpy(f.position, v.position, sizeof f.position);
    std::memcpy(f.orientation, v.orientation, sizeof f.orientation);
    for (int k = 0; k < 3; ++k) f.scale[k] = v.scale[k] * v.drawScale;
    // [wrecksseen] (a wreck's making: who sees it in this beat)
    if (f.mapIndex < 0 && f.kind == FramePropEvent::Create) {
      if (auto seen = seenOf.find(f.id); seen != seenOf.end()) {
        f.seenBy = seen->second;
        seenOf.erase(seen);
        if (wrecksTold) printf("render: wrecks: beat %u: %u made at %.0f, %.0f (%s), seen by armies %#x\n", sim.tick(), f.id, f.position[0], f.position[2], f.blueprint.c_str(), f.seenBy);
      }
    }
    // [wreckpose] (made in this beat and given its pose in it)
    if (f.mapIndex < 0 && f.kind == FramePropEvent::Create) {
      if (auto given = copiedOf.find(f.id); given != copiedOf.end()) {
        givePose(&f, copied[given->second]);
        if (wrecksTold) {
          const float dx = f.posePosition[0] - f.position[0], dy = f.posePosition[1] - f.position[1], dz = f.posePosition[2] - f.position[2];
          float dot = 0;
          for (int k = 0; k < 4; ++k) dot += f.poseOrientation[k] * f.orientation[k];
          printf("render: wrecks: beat %u: %u at %.0f, %.0f keeps its unit %u's pose, %zu bones away from rest%s (%.2f from the prop's own place, turned %.1f degrees from it)\n",
                 sim.tick(), f.id, f.position[0], f.position[2], copied[given->second].unitId, f.pose.size(), f.poseOwnPlace ? ", at the unit's place" : "", std::sqrt(dx * dx + dy * dy + dz * dz),
                 2 * std::acos(std::min(1.0f, std::fabs(dot))) * 57.29578f);
        }
        copiedOf.erase(given);
      }
    }
    propEvents.push_back(std::move(f));
  }
  // [wreckpose] (a pose given to something made in an earlier beat, or whose making is not in this beat's list: told on
  // its own, by its numbers: the same list in every run)
  if (!copiedOf.empty()) {
    const size_t before = propEvents.size();
    for (const auto& [id, at] : copiedOf) {
      FramePropEvent posed;
      posed.kind = FramePropEvent::Pose;
      posed.tick = sim.tick();
      posed.id = id;
      givePose(&posed, copied[at]);
      propEvents.push_back(std::move(posed));
    }
    std::sort(propEvents.begin() + static_cast<std::ptrdiff_t>(before), propEvents.end(),
              [](const FramePropEvent& a, const FramePropEvent& b) { return a.id < b.id; });
  }
  // [wrecksseen] the wrecks made earlier that more armies have seen in this beat (by their numbers: the same list in
  // every run)
  if (!seenOf.empty()) {
    const size_t before = propEvents.size();
    for (const auto& [id, armies] : seenOf) {
      FramePropEvent seen;
      seen.kind = FramePropEvent::Seen;
      seen.tick = sim.tick();
      seen.id = id;
      seen.seenBy = armies;
      if (wrecksTold) printf("render: wrecks: beat %u: %u now seen by armies %#x\n", sim.tick(), id, armies);
      propEvents.push_back(std::move(seen));
    }
    std::sort(propEvents.begin() + static_cast<std::ptrdiff_t>(before), propEvents.end(),
              [](const FramePropEvent& a, const FramePropEvent& b) { return a.id < b.id; });
  }
  beat.beams.reserve(e.beams.size());
  for (const moho::BeamView& v : e.beams) {
    FrameBeam b;
    b.id = v.id;
    b.army = v.army > 0 ? static_cast<uint32_t>(v.army - 1) : 0xff;
    std::memcpy(b.start, v.start, sizeof b.start);
    std::memcpy(b.end, v.end, sizeof b.end);
    // [fogbeam] seen while its unit is (Monkeylord's laser, a Colossus's beam: drawn in the fog with their units hidden)
    if (focus > 0)
      b.seen = v.unit != 0xffffffffu && v.unit != 0 ? (moho::ReconOf(sim, focus, v.unit) & moho::kReconSeenNow) != 0
                                                    : (moho::ReconAt(sim, focus, v.start) & moho::kReconSeenNow) != 0;
    beat.beams.push_back(b);
  }
  // how the simulation changed the ground since the last beat (FlattenMapRect under a structure):
  // each rectangle's heights as they are now
  std::vector<FrameGroundChange> ground;
  if (const moho::TerrainMap* map = sim.map()) {
    const std::vector<moho::TerrainMap::HeightChange>& changes = map->heightChanges();
    if (groundSeen_ > changes.size()) groundSeen_ = 0;  // (another game's map)
    for (; groundSeen_ < changes.size(); ++groundSeen_) {
      const moho::TerrainMap::HeightChange& c = changes[groundSeen_];
      if (c.x0 > c.x1 || c.z0 > c.z1) continue;
      FrameGroundChange g;
      g.x0 = c.x0, g.z0 = c.z0, g.x1 = c.x1, g.z1 = c.z1;
      g.heights.reserve(static_cast<size_t>(c.x1 - c.x0 + 1) * static_cast<size_t>(c.z1 - c.z0 + 1));
      for (int z = c.z0; z <= c.z1; ++z)
        for (int x = c.x0; x <= c.x1; ++x) g.heights.push_back(map->HeightAt(x, z));
      ground.push_back(std::move(g));
    }
  }
  bc.Mark(10, "handed over (the lock, the lists)");
  beat_digest::Picture(sim, focus, beat, e, fresh, events, combat, propEvents, ground, mutex_, sightCircles_, sightJobNew_, sightTick_, sightNoFog_, sightFocus_, sightCells_, sightWidth_, sightHeight_, watchBuildable_);  // [par2 S0] (nothing unless MOHO64UI_SCREEN_DIGEST is set)
  std::lock_guard<std::mutex> lock(mutex_);
  for (std::string& n : fresh) names_.push_back(std::move(n));
  for (FrameEffectEvent& f : events) effectEvents_.push_back(std::move(f));
  if (effectEvents_.size() > effectsCutAt_) CompactEffectEvents(sim.tick());  // [crash1]
  for (FrameGroundChange& g : ground) groundChanges_.push_back(std::move(g));
  combatKept_[0] = sim.collectHits;
  combatKept_[1] = sim.collectImpacts;
  combatKept_[2] = sim.collectHealth;
  {  // (a taker far behind loses the oldest hits and impacts; an entity's health changes not taken yet are one)
    auto keep = [](auto& list, auto& more) {
      for (auto& x : more) list.push_back(std::move(x));
      if (list.size() > kMostCombat) list.erase(list.begin(), list.begin() + static_cast<std::ptrdiff_t>(list.size() - kMostCombat));
    };
    keep(combat_.hits, combat.hits);
    keep(combat_.impacts, combat.impacts);
    for (const FrameHealth& h : combat.health) {
      auto waiting = healthWaiting_.find(h.entity);
      if (waiting != healthWaiting_.end()) {
        FrameHealth& was = combat_.health[waiting->second];
        was.tick = h.tick;
        was.kind = h.kind;
        was.fraction = h.fraction;
        continue;
      }
      healthWaiting_.emplace(h.entity, combat_.health.size());
      combat_.health.push_back(h);
    }
  }
  // (a change of a prop that has one waiting, not yet taken, takes its place: a fallen tree sinks a
  // little every beat, and whoever draws only now and then needs where it is, not where it was)
  // [propqueue] ... its place in what is told, not in the list: the newer change goes to the list's end and the one
  // waiting is dropped (TakePropEvents leaves it out), so that the list stays in the order of the beats. Written over
  // the waiting one where that stood, a change of the newest beat stood among the events of an early one, and the
  // world, which takes the list in order up to the moment it shows, stopped there: after a long stretch without a
  // frame (a run ahead, a jump) the frame of the moment before the newest beat had less than half of the scenery's
  // changes (2821 of 5188 props made in the game at beat 1201 of a test game), until the clock passed that beat.
  for (FramePropEvent& f : propEvents) {
    if (f.kind == FramePropEvent::Change) {
      auto waiting = propWaiting_.find(f.id);
      if (waiting != propWaiting_.end() && waiting->second < propEvents_.size() && propEvents_[waiting->second].id == f.id &&
          propEvents_[waiting->second].kind == FramePropEvent::Change) {
        propEvents_[waiting->second].superseded = true;
        ++propSuperseded_;
      }
      propWaiting_[f.id] = propEvents_.size();
    } else if (f.kind != FramePropEvent::Seen && f.kind != FramePropEvent::Pose) {  // ([wrecksseen], [wreckpose] no change of the prop)
      propWaiting_.erase(f.id);
    }
    propEvents_.push_back(std::move(f));
  }
  // (nobody took the list for a long while, a game run ahead without a frame: the dropped ones leave it, so that it
  // grows with the props that changed and not with the beats)
  if (propSuperseded_ > 4096 && propSuperseded_ * 2 > propEvents_.size()) {
    propEvents_.erase(std::remove_if(propEvents_.begin(), propEvents_.end(), [](const FramePropEvent& e) { return e.superseded; }),
                      propEvents_.end());
    propSuperseded_ = 0;
    propWaiting_.clear();
    for (size_t i = 0; i < propEvents_.size(); ++i) {
      if (propEvents_[i].kind == FramePropEvent::Change) propWaiting_[propEvents_[i].id] = i;
      else if (propEvents_[i].kind != FramePropEvent::Seen && propEvents_[i].kind != FramePropEvent::Pose) propWaiting_.erase(propEvents_[i].id);
    }
  }
  const size_t units = beat.units.size();
  bc.Mark(11, "the beat kept, the oldest let go");
  if (light) {  // [saveload] (its lists' room is the next one's; the beats kept stay)
    if (!haveSpare_) spare_ = std::move(beat), haveSpare_ = true;
    bc.End(units);
    viewsOffer = ViewsOffer{};
    return;
  }
  beats_.push_back(std::move(beat));
  while (beats_.size() > kBeatsKept) {
    if (!haveSpare_) spare_ = std::move(beats_.front()), haveSpare_ = true;  // ([supcom-fork] kept for its room)
    beats_.pop_front();
  }
  bc.End(units);  // [supcom-fork]
  viewsOffer = {&sim, sim.tick(), &e.views};  // [par2 S1] (nothing here reads them again before the next Beat fills them)
}

// [par2 S1] (MOHO64UI_VIEWS_ONCE) The offer of this thread's last Beat, if that was a beat of `sim` at the tick it stands
// at now: its unit views, the caller's to swap for a list of its own. Forgets the offer either way; with no `sim` it
// only forgets (GameSession::RunOneBeat calls it so before the picture's beat: an offer it then finds was made in
// between, of this beat, by a picture that is alive).
std::vector<moho::UnitView>* TakeBeatViewsOffer(const moho::Sim* sim) {
  const ViewsOffer offer = viewsOffer;
  viewsOffer = ViewsOffer{};
  return sim && offer.sim == sim && offer.tick == sim->tick() ? offer.views : nullptr;
}

uint32_t SimFrames::FirstTick() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return beats_.empty() ? 0 : beats_.front().tick;
}

uint32_t SimFrames::LastTick() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return beats_.empty() ? 0 : beats_.back().tick;
}

bool SimFrames::UnitAt(double tick, uint32_t id, float position[3], float orientation[4]) const {
  std::lock_guard<std::mutex> lock(mutex_);
  if (beats_.empty()) return false;
  tick = std::clamp(tick, static_cast<double>(beats_.front().tick), static_cast<double>(beats_.back().tick));
  size_t i = 0;
  while (i + 1 < beats_.size() && static_cast<double>(beats_[i + 1].tick) <= tick) ++i;
  const Beat_& a = beats_[i];
  const Beat_* b = i + 1 < beats_.size() ? &beats_[i + 1] : nullptr;
  const float t = b ? static_cast<float>((tick - a.tick) / static_cast<double>(b->tick - a.tick)) : 0;
  // (a beat's units are in the order of their ids, as BlendUnits walks them)
  auto find = [id](const std::vector<FrameUnit>& units) -> const FrameUnit* {
    auto it = std::lower_bound(units.begin(), units.end(), id, [](const FrameUnit& u, uint32_t want) { return u.id < want; });
    return it != units.end() && it->id == id ? &*it : nullptr;
  };
  const FrameUnit* u = find(a.units);
  if (!u) return false;
  std::vector<FrameUnit> blended;
  const FrameUnit* v = b && t > 0 ? find(b->units) : nullptr;
  BlendUnits(u, 1, v, v ? 1 : 0, t, &blended, 0, b ? farStep * static_cast<float>(b->tick - a.tick) : 0);  // (the same blend as the frame's)
  std::memcpy(position, blended[0].position, sizeof blended[0].position);
  std::memcpy(orientation, blended[0].orientation, sizeof blended[0].orientation);
  return true;
}

// [supcom-fork] (G3: 50,000 units) BlendUnits (frame.cpp) for a frame of many units, on the renderer's worker threads
// (WearPool): the same units with the same values, each written at its own place of `out` (kept from the frame before: a
// frame's 50,000 units are 8 MB, and filling the list anew one unit after the other took most of FrameAt's 2 ms).
//  - BlendUnits finds each unit's place in `b` by walking on through `b` from the place of the unit before (both lists in
//    the ids' order). A chunk's walk is begun where a search through `b` for the id of the unit before the chunk's first
//    ends - where BlendUnits' own walk stands there when both lists are in the ids' order - and each chunk says where
//    its walk ended; when every chunk began where the one before it ended, each had BlendUnits' own place to begin at,
//    and so every unit the same. Else (lists not in that order: never seen) BlendUnits itself does it over.
//  - Each task in the calling thread's floating-point state: the same sums.
// (MOHO64UI_NO_BLEND_WORKERS: BlendUnits, as before. MOHO64UI_CHECK_BLEND: BlendUnits run as well, every unit's every
// value compared bit for bit; counts in the log.)
namespace {
constexpr size_t kBlendOnWorkers = 4096, kBlendChunk = 2048;

bool SameBlended(const FrameUnit& x, const FrameUnit& y) {
  auto bits = [](const auto& p, const auto& q) { return std::memcmp(&p, &q, sizeof p) == 0; };
  return x.id == y.id && x.blueprint == y.blueprint && bits(x.position, y.position) && bits(x.orientation, y.orientation) && bits(x.health, y.health) &&
         bits(x.maxHealth, y.maxHealth) && bits(x.fractionComplete, y.fractionComplete) && x.layer == y.layer && x.dead == y.dead &&
         x.beingBuilt == y.beingBuilt && bits(x.workProgress, y.workProgress) && x.hasShield == y.hasShield && bits(x.shieldRatio, y.shieldRatio) &&
         x.paused == y.paused && x.toggleCaps == y.toggleCaps && x.scriptBits == y.scriptBits && x.intelOn == y.intelOn &&
         bits(x.stealthField, y.stealthField) && bits(x.scrollPrev, y.scrollPrev) && bits(x.scroll, y.scroll) && bits(x.treads, y.treads) &&
         x.recon == y.recon && x.mesh == y.mesh && x.firstBone == y.firstBone && x.boneCount == y.boneCount && x.nextFirstBone == y.nextFirstBone &&
         x.nextBoneCount == y.nextBoneCount;
}

void BlendUnitsOnWorkers(const FrameUnit* a, size_t countA, const FrameUnit* b, size_t countB, float t, std::vector<FrameUnit>* out,
                         uint32_t nextBoneOffset, float farStep) {
  static const bool off = std::getenv("MOHO64UI_NO_BLEND_WORKERS") != nullptr;
  static const bool check = std::getenv("MOHO64UI_CHECK_BLEND") != nullptr;
  // (MOHO64UI_WORKERS_FROM=<units>, checks: on the workers from that many units, for a check on an ordinary game)
  static const char* fromSaid = std::getenv("MOHO64UI_WORKERS_FROM");
  static const size_t from = fromSaid ? static_cast<size_t>(std::max(std::atoi(fromSaid), 1)) : kBlendOnWorkers;
  moho::WorkerPool& pool = WearPool();
  if (off || countA < from || pool.Threads() <= 1) {
    BlendUnits(a, countA, b, countB, t, out, nextBoneOffset, farStep);
    return;
  }
  out->resize(countA);
  FrameUnit* to = out->data();
  const size_t chunks = (countA + kBlendChunk - 1) / kBlendChunk;
  const bool walks = b && t > 0;
  static std::vector<size_t> begins, ends;
  begins.assign(chunks, 0), ends.assign(chunks, 0);
  if (walks)
    for (size_t c = 1; c < chunks; ++c)
      begins[c] = static_cast<size_t>(std::lower_bound(b, b + countB, a[c * kBlendChunk - 1].id, [](const FrameUnit& u, uint32_t id) { return u.id < id; }) - b);
  const moho::FpState fp = moho::GetFpState();
  pool.ParallelFor("render: units blended", countA, kBlendChunk, [&](size_t begin, size_t end, int) {
    moho::SetFpState(fp);  // (the pool's own state restored after its tasks)
    for (size_t at = begin; at < end;) {  // (a task is one chunk; without workers, all of them in turn)
      const size_t chunk = at / kBlendChunk, chunkEnd = std::min(end, (chunk + 1) * kBlendChunk);
      size_t j = begins[chunk];
      for (size_t i = at; i < chunkEnd; ++i) {
        // (BlendUnits' loop body, its `out->push_back(u)` the unit's own place)
        FrameUnit u = a[i];
        u.nextFirstBone = u.firstBone;
        u.nextBoneCount = u.boneCount;
        u.treads[0] = u.scroll[0];
        u.treads[1] = u.scroll[1];
        if (b && t > 0) {
          while (j < countB && b[j].id < u.id) ++j;
          if (j < countB && b[j].id == u.id && b[j].blueprint == u.blueprint) {
            const FrameUnit& v = b[j];
            float step2 = 0;
            for (int k = 0; k < 3; ++k) step2 += (v.position[k] - u.position[k]) * (v.position[k] - u.position[k]);
            if (farStep > 0 && step2 > farStep * farStep) {
              if (t >= 0.5f) {
                const float treads[2] = {v.scroll[0], v.scroll[1]};
                u = v;
                u.firstBone = u.nextFirstBone = v.firstBone + nextBoneOffset;
                u.nextBoneCount = v.boneCount;
                u.treads[0] = treads[0];
                u.treads[1] = treads[1];
              }
              to[i] = u;
              continue;
            }
            for (int k = 0; k < 3; ++k) u.position[k] += (v.position[k] - u.position[k]) * t;
            Quat q = Nlerp({u.orientation[0], u.orientation[1], u.orientation[2], u.orientation[3]},
                           {v.orientation[0], v.orientation[1], v.orientation[2], v.orientation[3]}, t);
            u.orientation[0] = q.x;
            u.orientation[1] = q.y;
            u.orientation[2] = q.z;
            u.orientation[3] = q.w;
            u.fractionComplete += (v.fractionComplete - u.fractionComplete) * t;
            u.health += (v.health - u.health) * t;
            u.nextFirstBone = v.firstBone + nextBoneOffset;
            u.nextBoneCount = v.boneCount;
            for (int k = 0; k < 2; ++k) u.treads[k] = v.scrollPrev[k] + (v.scroll[k] - v.scrollPrev[k]) * t;
          }
        }
        to[i] = u;
      }
      ends[chunk] = j;
      at = chunkEnd;
    }
  });
  bool inOrder = true;
  if (walks)
    for (size_t c = 1; c < chunks; ++c) inOrder = inOrder && begins[c] == ends[c - 1];
  static uint64_t frames = 0, redone = 0, unitsChecked = 0, unitsWrong = 0;
  ++frames;
  if (!inOrder) {  // (a chunk's walk did not begin where BlendUnits' own stands: all by BlendUnits)
    ++redone;
    BlendUnits(a, countA, b, countB, t, out, nextBoneOffset, farStep);
  }
  if (check) {
    static std::vector<FrameUnit> before;
    BlendUnits(a, countA, b, countB, t, &before, nextBoneOffset, farStep);
    if (before.size() != out->size()) unitsWrong += std::max(before.size(), out->size());
    for (size_t i = 0; i < before.size() && i < out->size(); ++i) {
      ++unitsChecked;
      if (!SameBlended(before[i], (*out)[i])) ++unitsWrong;
    }
    if (frames % 200 == 0)
      printf("render: blend check: %llu frames blended on the workers (%llu done over by BlendUnits), %llu units compared with BlendUnits', %llu not the same\n",
             static_cast<unsigned long long>(frames), static_cast<unsigned long long>(redone), static_cast<unsigned long long>(unitsChecked),
             static_cast<unsigned long long>(unitsWrong));
  }
}
}  // namespace

bool SimFrames::FrameAt(double tick, Frame* out) {
  std::lock_guard<std::mutex> lock(mutex_);
  // ([supcom-fork] the units' list is not emptied here: BlendUnits empties it itself, and the workers' blend writes each
  // unit at its place in the list kept; nor the bones': they are set whole below)
  out->projectiles.clear();
  out->beams.clear();
  out->entities.clear();
  out->blend = 0;
  out->displayPosed = false;  // [fatboychoice] (its bones are set anew below: the simulation's poses)
  for (size_t i = namesForFrames_.size(); i < names_.size(); ++i) namesForFrames_.push_back(names_[i]);
  out->blueprints = &namesForFrames_;
  if (beats_.empty()) {
    out->units.clear();
    out->bones.clear();
    return false;
  }
  tick = std::clamp(tick, static_cast<double>(beats_.front().tick), static_cast<double>(beats_.back().tick));
  size_t i = 0;
  while (i + 1 < beats_.size() && static_cast<double>(beats_[i + 1].tick) <= tick) ++i;
  const Beat_& a = beats_[i];
  const Beat_* b = i + 1 < beats_.size() ? &beats_[i + 1] : nullptr;
  const float t = b ? static_cast<float>((tick - a.tick) / static_cast<double>(b->tick - a.tick)) : 0;
  out->tick = a.tick;
  // (measuring only, MOHO64UI_RENDER_SIDEPARTS with MOHO64UI_RENDER_PARTS: this in its parts)
  static const bool parts = std::getenv("MOHO64UI_RENDER_SIDEPARTS") != nullptr;
  const char* outerPart = CpuTimes::Current();
  if (parts) CpuTimes::Part("FrameAt: bones copied");
  // the bones of both beats, this beat's first: the units' spans for the next beat are moved behind them
  // ([supcom-fork] G3: 50,000 units. With many bones, copied on the renderer's workers into the list kept from the
  // frame before - the same list: this beat's bones, then the next's; 0.7 ms a frame on this thread at 50,000 units.
  // MOHO64UI_NO_BLEND_WORKERS: as before. MOHO64UI_CHECK_BLEND: the list made as before too, every bone compared.)
  {
    static const bool bonesOff = std::getenv("MOHO64UI_NO_BLEND_WORKERS") != nullptr;
    static const bool bonesCheck = std::getenv("MOHO64UI_CHECK_BLEND") != nullptr;
    constexpr size_t kBonesOnWorkers = 65536, kBonesChunk = 32768;
    const size_t na = a.bones.size(), nb = b ? b->bones.size() : 0;
    moho::WorkerPool& pool = WearPool();
    if (!bonesOff && na + nb >= kBonesOnWorkers && pool.Threads() > 1) {
      out->bones.resize(na + nb);
      FrameBone* to = out->bones.data();
      const FrameBone* fromA = a.bones.data();
      const FrameBone* fromB = b ? b->bones.data() : nullptr;
      pool.ParallelFor("render: bones copied", na + nb, kBonesChunk, [&](size_t begin, size_t end, int) {
        if (begin < na) std::copy(fromA + begin, fromA + std::min(end, na), to + begin);
        if (end > na) std::copy(fromB + (std::max(begin, na) - na), fromB + (end - na), to + std::max(begin, na));
      });
      if (bonesCheck) {
        static uint64_t frames = 0, bones = 0, wrong = 0;
        std::vector<FrameBone> before = a.bones;
        if (b) before.insert(before.end(), b->bones.begin(), b->bones.end());
        if (before.size() != out->bones.size()) wrong += std::max(before.size(), out->bones.size());
        for (size_t k = 0; k < before.size() && k < out->bones.size(); ++k) {
          const FrameBone& x = before[k];
          const FrameBone& y = out->bones[k];
          ++bones;
          if (x.bone != y.bone || std::memcmp(x.position, y.position, sizeof x.position) != 0 || std::memcmp(x.orientation, y.orientation, sizeof x.orientation) != 0 ||
              x.hidden != y.hidden)
            ++wrong;
        }
        if (++frames % 200 == 0)
          printf("render: blend check: %llu frames' bones copied on the workers, %llu bones compared with the list made as before, %llu not the same\n",
                 static_cast<unsigned long long>(frames), static_cast<unsigned long long>(bones), static_cast<unsigned long long>(wrong));
      }
    } else {
      out->bones = a.bones;
      if (b) out->bones.insert(out->bones.end(), b->bones.begin(), b->bones.end());
    }
  }
  out->blend = t;
  if (parts) CpuTimes::Part("FrameAt: units blended");
  BlendUnitsOnWorkers(a.units.data(), a.units.size(), b ? b->units.data() : nullptr, b ? b->units.size() : 0, t, &out->units,
                      static_cast<uint32_t>(a.bones.size()), b ? farStep * static_cast<float>(b->tick - a.tick) : 0);  // ([supcom-fork] BlendUnits, above)
  if (parts) CpuTimes::Part(outerPart);
  // projectiles: between this beat and the next (a beat is a tenth of a second)
  out->projectiles = a.projectiles;
  const float span = b ? 0.1f * static_cast<float>(b->tick - a.tick) : 0;  // seconds from this beat to the next
  const float ahead = t * span;
  out->span = span;  // [instep]
  // each of this beat's projectiles in the next beat, found once per pair of beats
  if (b && (shellPair_[0] != a.tick || shellPair_[1] != b->tick || shellNext_.size() != a.projectiles.size() ||
            shellPairCount_ != b->projectiles.size())) {
    std::unordered_map<uint32_t, int32_t> at;
    at.reserve(b->projectiles.size());
    for (size_t n = 0; n < b->projectiles.size(); ++n) at.emplace(b->projectiles[n].id, static_cast<int32_t>(n));
    shellNext_.assign(a.projectiles.size(), -1);
    for (size_t n = 0; n < a.projectiles.size(); ++n) {
      const auto found = at.find(a.projectiles[n].id);
      if (found != at.end()) shellNext_[n] = found->second;
    }
    shellPair_[0] = a.tick;
    shellPair_[1] = b->tick;
    shellPairCount_ = b->projectiles.size();
  }
  for (size_t n = 0; n < out->projectiles.size(); ++n) {
    FrameProjectile& p = out->projectiles[n];
    const FrameProjectile* next = nullptr;
    if (b && !p.stopped) {
      const int32_t at = shellNext_[n];
      if (at >= 0 && static_cast<size_t>(at) < b->projectiles.size() && b->projectiles[at].id == p.id) next = &b->projectiles[at];
    }
    if (b) {  // [instep] (frame.h: its drawn way over this beat, the same rules as below)
      const bool fresh = shellStart && p.age <= 0 && !p.stopped;
      p.way = p.stopped ? 3 : fresh ? 2 : 1;
      for (int k = 0; k < 3; ++k) {
        const float came = p.hasPrevious ? p.previous[k] : p.position[k] - p.velocity[k] * 0.1f;
        p.wayFrom[k] = p.way == 1 ? p.position[k] : came;
        p.wayTo[k] = p.stopped ? p.position[k] : next ? next->position[k] : p.position[k] + p.velocity[k] * span;
      }
    }
    if (shellStart && p.age <= 0 && !p.stopped) {
      // [shellstart] one new in this beat: the simulation makes a shell at its muzzle in the weapons' stage and moves it
      // one whole step in the same beat (the engine's answer of 2026-11-14: Sim::Tick's order, as the original's), so
      // the first place the picture gets is the muzzle and one step, 3 units for a tank's shell, and that is where it
      // first showed, as its muzzle's flash came (the test of 2026-11-13: the Pillar's "projectile starts a tad far
      // from barrels"). Over this first beat it is drawn from where it was made (the engine's `previous`) to
      // where the next beat has it: it leaves the muzzle with the flash and is where the game has it from the next
      // beat on, its hit as before.
      float from[3], to[3];
      for (int k = 0; k < 3; ++k) {
        from[k] = p.hasPrevious ? p.previous[k] : p.position[k] - p.velocity[k] * 0.1f;
        to[k] = next ? next->position[k] : p.position[k] + p.velocity[k] * span;
        p.position[k] = from[k] + (to[k] - from[k]) * t;
      }
      if (next) {
        const Quat q = Nlerp({p.orientation[0], p.orientation[1], p.orientation[2], p.orientation[3]},
                             {next->orientation[0], next->orientation[1], next->orientation[2], next->orientation[3]}, t);
        p.orientation[0] = q.x;
        p.orientation[1] = q.y;
        p.orientation[2] = q.z;
        p.orientation[3] = q.w;
      }
    } else if (next && next->stopped) {
      // [shellstop] one that hits within this beat (the next beat has it stopped where it hit) is moved toward its
      // hit, not on along its velocity past it (the 2026-11-08 test: an ACU's bolt drawn up to two units past the
      // unit it hit, then snapping back)
      for (int k = 0; k < 3; ++k) p.position[k] += (next->position[k] - p.position[k]) * t;
    } else if (next && shellBlend) {
      // (shell curve) the next beat has it flying: the curve through both places that leaves with this beat's speed
      // and arrives with the next's, so that it is where the game has it at each beat and turns smoothly between
      // them. Only where both speeds fit the way it went (each between half and twice it, and along it): one a
      // script moves or sets down elsewhere goes straight.
      float way[3], out0[3], in1[3], way2 = 0, out2 = 0, in2 = 0, outAlong = 0, inAlong = 0;
      for (int k = 0; k < 3; ++k) {
        way[k] = next->position[k] - p.position[k];
        out0[k] = p.velocity[k] * span;
        in1[k] = next->velocity[k] * span;
        way2 += way[k] * way[k];
        out2 += out0[k] * out0[k];
        in2 += in1[k] * in1[k];
        outAlong += out0[k] * way[k];
        inAlong += in1[k] * way[k];
      }
      const bool curve = way2 > 1e-8f && out2 <= 4 * way2 && in2 <= 4 * way2 && out2 >= 0.25f * way2 && in2 >= 0.25f * way2 &&
                         outAlong > 0 && inAlong > 0;
      const float t2 = t * t, t3 = t2 * t;
      const float h1 = curve ? -2 * t3 + 3 * t2 : t, hOut = curve ? t3 - 2 * t2 + t : 0, hIn = curve ? t3 - t2 : 0;
      for (int k = 0; k < 3; ++k) p.position[k] += way[k] * h1 + out0[k] * hOut + in1[k] * hIn;
      const Quat q = Nlerp({p.orientation[0], p.orientation[1], p.orientation[2], p.orientation[3]},
                           {next->orientation[0], next->orientation[1], next->orientation[2], next->orientation[3]}, t);
      p.orientation[0] = q.x;
      p.orientation[1] = q.y;
      p.orientation[2] = q.z;
      p.orientation[3] = q.w;
    } else if (!p.stopped) {
      // gone by the next beat (or no next beat): on along its velocity. (Not one that has hit: it stands where it hit
      // until its script ends it next beat; moved on with the speed it came with, it was drawn through what it hit,
      // a tank's shell up to two and a half units: the "some go through the acu")
      for (int k = 0; k < 3; ++k) p.position[k] += p.velocity[k] * ahead;
    }
    for (int k = 0; k < 3; ++k) p.size[k] += p.growth[k] * ahead;
    p.age += ahead;
  }
  // (shell curve) a beam's ends go with what holds them: each toward where the next beat has it, unless that is far
  // (another target: the beam changes at the beat, as in the game). The lists of both beats are in the game's order,
  // so the next is looked for from where the last was found.
  out->beams = a.beams;
  if (b && shellBlend && !b->beams.empty()) {
    size_t from = 0;
    const size_t count = b->beams.size();
    for (FrameBeam& beam : out->beams)
      for (size_t tried = 0; tried < count; ++tried) {
        const size_t at = from + tried < count ? from + tried : from + tried - count;
        const FrameBeam& next = b->beams[at];
        if (next.id != beam.id) continue;
        from = at + 1 < count ? at + 1 : 0;
        for (float* end : {beam.start, beam.end}) {
          const float* to = end == beam.start ? next.start : next.end;
          const float d[3] = {to[0] - end[0], to[1] - end[1], to[2] - end[2]};
          if (d[0] * d[0] + d[1] * d[1] + d[2] * d[2] > 64) continue;
          for (int k = 0; k < 3; ++k) end[k] += d[k] * t;
        }
        break;
      }
  }
  // the scripts' entities: each moved toward where it is in the next beat, turned and sized with it
  out->entities = a.entities;
  if (b && !b->entities.empty()) {
    size_t from = 0;
    const size_t count = b->entities.size();
    for (FrameEntity& f : out->entities)
      for (size_t tried = 0; tried < count; ++tried) {
        const size_t at = from + tried < count ? from + tried : from + tried - count;
        const FrameEntity& next = b->entities[at];
        if (next.id != f.id) continue;
        from = at + 1 < count ? at + 1 : 0;
        for (int k = 0; k < 3; ++k) f.position[k] += (next.position[k] - f.position[k]) * t;
        if (shellBlend) {
          const Quat q = Nlerp({f.orientation[0], f.orientation[1], f.orientation[2], f.orientation[3]},
                               {next.orientation[0], next.orientation[1], next.orientation[2], next.orientation[3]}, t);
          f.orientation[0] = q.x;
          f.orientation[1] = q.y;
          f.orientation[2] = q.z;
          f.orientation[3] = q.w;
          for (int k = 0; k < 3; ++k) f.scale[k] += (next.scale[k] - f.scale[k]) * t;
        }
        break;
      }
  }
  return true;
}

void SimFrames::TakeGroundChanges(std::vector<FrameGroundChange>* out) {
  std::lock_guard<std::mutex> lock(mutex_);
  out->clear();
  out->swap(groundChanges_);
}

void SimFrames::TakePropEvents(std::vector<FramePropEvent>* out) {
  std::lock_guard<std::mutex> lock(mutex_);
  out->clear();
  out->swap(propEvents_);
  propWaiting_.clear();
  propSuperseded_ = 0;
  // [propqueue] (the changes a newer one of the same prop took the place of)
  out->erase(std::remove_if(out->begin(), out->end(), [](const FramePropEvent& e) { return e.superseded; }), out->end());
}

void SimFrames::TakeCombat(FrameCombat* out) {
  std::lock_guard<std::mutex> lock(mutex_);
  out->clear();
  std::swap(*out, combat_);
  healthWaiting_.clear();
  out->hitsKept = combatKept_[0];
  out->impactsKept = combatKept_[1];
  out->healthKept = combatKept_[2];
}

void SimFrames::TakeEffectEvents(std::vector<FrameEffectEvent>* out) {
  std::lock_guard<std::mutex> lock(mutex_);
  out->clear();
  out->swap(effectEvents_);
  effectsCutAt_ = kMostEffects;  // [crash1]
}

// [crash1] (mutex_ held) The effect events nobody took, cut to what a late taker still needs, in their order: of an effect
// made and ended in the list nothing (it came and went unseen); of one ended there but made before (the taker has it) the
// Destroy alone; a flash (CreateLightParticle: made and never ended, it goes out by itself within seconds) once 100 beats
// old. The rest stays as it was: the effects still there and what was done to them. A host that takes the list every
// frame never comes near this.
void SimFrames::CompactEffectEvents(uint32_t tick) {
  std::unordered_set<uint32_t> made, ended;
  for (const FrameEffectEvent& f : effectEvents_) {
    if (f.kind == FrameEffectEvent::Create) made.insert(f.id);
    else if (f.kind == FrameEffectEvent::Destroy) ended.insert(f.id);
  }
  const size_t before = effectEvents_.size();
  auto gone = [&](const FrameEffectEvent& f) {
    if (ended.count(f.id)) return f.kind != FrameEffectEvent::Destroy || made.count(f.id) != 0;
    return f.kind == FrameEffectEvent::Create && f.tick + 100 < tick &&
           (f.name == "CreateLightParticle" || f.name == "CreateLightParticleIntel");
  };
  effectEvents_.erase(std::remove_if(effectEvents_.begin(), effectEvents_.end(), gone), effectEvents_.end());
  effectsCutAt_ = std::max(kMostEffects, effectEvents_.size() * 2);
  static std::atomic<int> cuts{0};
  const int told = cuts++;
  if (told < 5 || told % 100 == 0)
    printf("render: effect events not taken (no frame drawn): beat %u: %zu cut to %zu%s\n", tick, before, effectEvents_.size(),
           told == 4 ? " (told again every 100th time)" : "");
}

std::vector<Vec3> SimFrames::ArmyColors() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return armyColors_;
}

std::vector<uint64_t> SimFrames::ArmyAllies() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return armyAllies_;
}

}  // namespace render
