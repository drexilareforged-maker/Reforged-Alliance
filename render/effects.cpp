#include "effects.h"

#include <cmath>
#include <algorithm>
#include <array>
#include <cctype>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <set>

#include "blasts.h"
#include "build_effects.h"
#include "cpu_times.h"  // [supcom-fork] (measuring only: Update's parts)
#include "effect_files.h"
#include "exhausts.h"  // (unitsfx)
#include "jobs.h"  // [gpudrive] (Update's effects placed on the pool)
#include "volfx_log.h"  // (MOHO64_DEBUG_VOLFX)
#include "log_print.h"  // [logsink] (the last include: its printf / fprintf macros)

namespace render {
// [trails] (tests only; ribbons.cpp) whether a test measures the trails, and what a trail is on
bool TrailsMeasuredForTests();
void TagTrailForTests(uint32_t trail, const std::string& label);
void NoteTrailFrameForTests(uint32_t trail, bool here, bool hidden);
}  // namespace render

namespace render {
namespace {

constexpr uint32_t kNone = 0xffffffffu;

Vec3 V(const float p[3]) { return {p[0], p[1], p[2]}; }
Quat Q(const float q[4]) { return {q[0], q[1], q[2], q[3]}; }

// [snowkick] The snow's twin of a ground effect the game picked by the map's terrain type: an emitter named as the terrain
// types name theirs (/lua/TerrainTypes.lua: tt_<type>_<kind><nn>_<nn>_emit.bp, kind footfall, groundkickup or hover) of a
// type that is no snow's or water's -> the Snowy02 type's emitter for that kind, the same one of its list where it has as
// many. "": none (not such an emitter, or already snow's or water's).
std::string SnowKick(const std::string& path) {
  std::string low = path;
  for (char& c : low) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  const size_t slash = low.find_last_of('/');
  const size_t at = slash == std::string::npos ? 0 : slash + 1;
  if (low.compare(at, 3, "tt_") != 0) return std::string();
  const size_t type = at + 3, kind = low.find('_', type);
  if (kind == std::string::npos || low.compare(type, 5, "snowy") == 0 || low.compare(type, 5, "water") == 0) return std::string();
  // (Snowy02's lists, as TerrainTypes.lua gives them: its GroundKickup03 is its 01's)
  static const struct {
    const char* kind;
    const char* emitters[2];
  } kSnow[] = {{"footfall01", {"footfall01_01", "footfall01_02"}}, {"footfall02", {"footfall02_01", nullptr}},
               {"groundkickup01", {"groundkickup01_01", nullptr}}, {"groundkickup02", {"groundkickup02_01", "groundkickup02_02"}},
               {"groundkickup03", {"groundkickup01_01", nullptr}}, {"groundkickup04", {"groundkickup04_01", nullptr}},
               {"hover01", {"hover01_01", nullptr}}};
  for (const auto& s : kSnow) {
    const size_t n = std::strlen(s.kind);
    // <kind>_<nn>_emit.bp after the type's name
    if (low.compare(kind + 1, n, s.kind) != 0 || low.size() != kind + 1 + n + 11 || low[kind + 1 + n] != '_' ||
        low.compare(kind + 1 + n + 3, 8, "_emit.bp") != 0)
      continue;
    const int which = (low[kind + n + 2] - '0') * 10 + (low[kind + n + 3] - '0');
    const char* e = which >= 2 && s.emitters[1] ? s.emitters[1] : s.emitters[0];
    return path.substr(0, at) + "tt_snowy02_" + e + "_emit.bp";
  }
  return std::string();
}

}  // namespace

bool IsTeleportEffect(const std::string& path) {
  std::string low = path;
  for (char& c : low) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  return low.find("/unitteleport") != std::string::npos;
}

// [restart] (effects.h)
void Effects::Clear() {
  pending_.clear();
  held_.clear();  // [heldworld]
  heldOf_.clear();
  heldLater_.clear();
  heldSwept_ = 0;
  heldNow_ = 0;
  effects_.clear();
  decalOf_.clear();
  decalMade_.clear();  // [devicelost]
  timedMade_.clear();
  hanging_.clear();
  shotGlow_.clear();
  shotCells_.clear();
  projectileAt_.clear();
  beamAt_.clear();
  entityAt_.clear();
  armyFactions_.clear();
  armyFactionsTick_ = 0xffffffffu;
  hits_.clear();
  live = started = curvesSet = notShown = shotLights = 0;
}

void Effects::Queue(std::vector<FrameEffectEvent>&& events) {
  if (!held_.empty() || !heldLater_.empty()) ReleaseHeld();  // [heldworld] (what a hold kept came before these)
  for (FrameEffectEvent& e : events) pending_.push_back(std::move(e));
}

// [heldworld] (effects.h)
void Effects::QueueHeld(std::vector<FrameEffectEvent>&& events, double tick) {
  heldNow_ = std::max(heldNow_, tick);
  for (FrameEffectEvent& event : events) {
    // (the simulation runs two beats ahead of what is shown; a host that holds the picture may give no moment at all)
    heldNow_ = std::max(heldNow_, static_cast<double>(event.tick) - 2);
    heldLater_.push_back(std::move(event));
  }
  while (!heldLater_.empty() && static_cast<double>(heldLater_.front().tick) <= heldNow_) {
    Hold(std::move(heldLater_.front()));
    heldLater_.pop_front();
  }
  // (a long hold: what has run out meanwhile is let go of now and then, so that the list stays about as long as the list
  // of what would be alive)
  if (held_.size() > heldSwept_ * 2 + 4096) SweepHeld();
}

// [heldworld] One event whose beat has come while the world is not shown: kept, or let go of with what it ends.
void Effects::Hold(FrameEffectEvent&& event) {
  auto pendingMade = [&](uint32_t id) {  // (made before the hold and not yet due: it will be)
    for (const FrameEffectEvent& p : pending_)
      if (p.id == id && p.kind == FrameEffectEvent::Create) return true;
    return false;
  };
  auto keep = [&](FrameEffectEvent&& e, bool listed) {
    if (listed) heldOf_[e.id].push_back(heldNext_);
    held_.emplace(heldNext_++, std::move(e));
  };
  const uint32_t id = event.id;
  auto of = heldOf_.find(id);
  if (event.kind == FrameEffectEvent::Destroy) {
    // all that was kept of it goes; the Destroy itself is for an effect or a mark from before the hold
    bool madeHere = false;
    if (of != heldOf_.end()) {
      for (uint64_t at : of->second)
        if (auto it = held_.find(at); it != held_.end()) {
          madeHere = madeHere || it->second.kind == FrameEffectEvent::Create;
          held_.erase(it);
        }
      heldOf_.erase(of);
    }
    if (!madeHere && (effects_.count(id) || decalOf_.count(id) || pendingMade(id))) keep(std::move(event), false);
    return;
  }
  if (event.kind == FrameEffectEvent::Call) {
    if (of == heldOf_.end() && !effects_.count(id) && !pendingMade(id)) return;  // (on something let go of)
    // (the last call of each kind is enough, as Remember keeps them: a script that scales an emitter every beat)
    if (of != heldOf_.end())
      for (auto at = of->second.begin(); at != of->second.end(); ++at)
        if (auto it = held_.find(*at); it != held_.end() && it->second.kind == FrameEffectEvent::Call && it->second.name == event.name &&
                                       it->second.text == event.text) {
          held_.erase(it);
          of->second.erase(at);
          break;
        }
    keep(std::move(event), true);
    return;
  }
  const std::string& f = event.name;
  const bool lasts = f == "CreateAttachedEmitter" || f == "CreateEmitterOnEntity" || f == "CreateTrail" || f == "CreateBeamEmitter" ||
                     f == "CreateBeamEmitterOnEntity" || f == "CreateBeamEntityToEntity" || f == "AttachBeamEntityToEntity" ||
                     f == "CreateAttachedBeam" || f == "CreateBeamToEntityBone" || f == "CreateDecal" || f == "CreateSplat" ||
                     f == "CreateEmitterAtBone" || f == "CreateEmitterAtEntity";
  if (lasts) keep(std::move(event), true);
}

void Effects::SweepHeld() {
  for (auto it = held_.begin(); it != held_.end();) {
    const FrameEffectEvent& e = it->second;
    bool over = false;
    if (e.kind == FrameEffectEvent::Create) {
      if (e.name == "CreateDecal" || e.name == "CreateSplat") {  // (numbers[4]: the seconds it lies; 0 or less: for good)
        over = e.numbers.size() >= 5 && e.numbers[4] > 0 && static_cast<double>(e.tick) * 0.1 + static_cast<double>(e.numbers[4]) < heldNow_ * 0.1;
      } else if (e.name == "CreateAttachedEmitter" || e.name == "CreateEmitterOnEntity" || e.name == "CreateEmitterAtBone" || e.name == "CreateEmitterAtEntity") {
        const float shows = particles_->ShowsFor(e.blueprint);
        over = shows >= 0 && heldNow_ - static_cast<double>(e.tick) > static_cast<double>(shows);
        // (but not one a script gave another lifetime)
        if (over)
          if (auto of = heldOf_.find(e.id); of != heldOf_.end())
            for (uint64_t at : of->second)
              if (auto call = held_.find(at); call != held_.end() && call->second.kind == FrameEffectEvent::Call && call->second.name == "SetEmitterParam") over = false;
      }
    }
    if (!over) {
      ++it;
      continue;
    }
    const uint32_t id = e.id;
    it = held_.erase(it);
    if (auto of = heldOf_.find(id); of != heldOf_.end()) {  // (and the calls on it)
      for (uint64_t at : of->second)
        if (auto call = held_.find(at); call != held_.end()) {
          if (it != held_.end() && it->first == at) ++it;
          held_.erase(call);
        }
      heldOf_.erase(of);
    }
  }
  heldSwept_ = held_.size();
}

void Effects::ReleaseHeld() {
  SweepHeld();
  for (auto& [at, e] : held_) {
    // (what was made more than a second ago is no news: a mark is laid without a blast's wave, dust or burn, as one laid
    // again in a world made anew, Keep; an emitter at a place is started however long ago it began, Update's stale rule)
    if (e.kind == FrameEffectEvent::Create && heldNow_ - static_cast<double>(e.tick) > 10) e.replayed = true;
    pending_.push_back(std::move(e));
  }
  for (FrameEffectEvent& e : heldLater_) pending_.push_back(std::move(e));  // (not yet due: as they came, nothing let go of)
  held_.clear();
  heldOf_.clear();
  heldLater_.clear();
  heldSwept_ = 0;
  heldNow_ = 0;
}

// [supcom-fork] (G3: 50,000 units; effects.h) The place std::lower_bound gives for that id in the frame's units (the first
// whose id is not smaller). Through the units' ids alone while Update runs with this frame: the search takes its steps by
// the ids' order only, so it takes the same steps through the list of the ids and ends at the same place.
std::vector<FrameUnit>::const_iterator Effects::UnitAt(const Frame& frame, uint32_t entity) const {
  if (unitIdsOf_ != &frame)
    return std::lower_bound(frame.units.begin(), frame.units.end(), entity, [](const FrameUnit& u, uint32_t id) { return u.id < id; });
  std::vector<FrameUnit>::const_iterator found;
  if (unitAtKept_ && unitAtId_ == entity) {  // (the one just looked for: the same place)
    found = unitAtPlace_;
  } else {
    const auto at = std::lower_bound(unitIds_.begin(), unitIds_.end(), entity, [](uint32_t unit, uint32_t id) { return unit < id; });
    found = frame.units.begin() + (at - unitIds_.begin());
    unitAtKept_ = true, unitAtId_ = entity, unitAtPlace_ = found;
  }
  static const bool check = std::getenv("MOHO64UI_CHECK_EFFECT_UNITS") != nullptr;
  if (check) {  // (the place found through the units as before, compared; counts in the log)
    static uint64_t checked = 0, wrong = 0;
    const auto before = std::lower_bound(frame.units.begin(), frame.units.end(), entity, [](const FrameUnit& u, uint32_t id) { return u.id < id; });
    if (before != found) ++wrong;
    if (++checked % 1000000 == 0)
      printf("render: effects' units check: %llu units looked for by the ids' list, %llu not at the place the search through the units gives (%zu units)\n",
             static_cast<unsigned long long>(checked), static_cast<unsigned long long>(wrong), frame.units.size());
  }
  return found;
}

// [gpudrive] UnitAt's place without its kept answer: nothing is written, so any thread may ask
std::vector<FrameUnit>::const_iterator Effects::UnitFind(const Frame& frame, uint32_t entity) const {
  if (unitIdsOf_ != &frame)
    return std::lower_bound(frame.units.begin(), frame.units.end(), entity, [](const FrameUnit& u, uint32_t id) { return u.id < id; });
  const auto at = std::lower_bound(unitIds_.begin(), unitIds_.end(), entity, [](uint32_t unit, uint32_t id) { return unit < id; });
  return frame.units.begin() + (at - unitIds_.begin());
}

bool Effects::Hidden(const Frame& frame, uint32_t entity) const {
  if (entity == kNone) return false;
  return HiddenWith(frame, entity, UnitAt(frame, entity));
}

bool Effects::HiddenWith(const Frame& frame, uint32_t entity, std::vector<FrameUnit>::const_iterator unit) const {
  if (entity == kNone) return false;
  if (unit != frame.units.end() && unit->id == entity) return !unit->Seen();
  auto shot = projectileAt_.find(entity);
  if (shot != projectileAt_.end()) return !frame.projectiles[shot->second].seen;
  auto made = entityAt_.find(entity);
  if (made != entityAt_.end()) return !frame.entities[made->second].seen;
  // [fogbeam] a weapon's beam (by its unit)
  auto beam = beamAt_.find(entity);
  if (beam != beamAt_.end() && beam->second < frame.beams.size() && frame.beams[beam->second].id == entity) return !frame.beams[beam->second].seen;
  return false;
}

// [fogwar] Is that entity in the frame's lists (a unit, a shot, a script's entity with a mesh), so that Hidden can say?
bool Effects::Listed(const Frame& frame, uint32_t entity) const {
  if (entity == kNone) return false;
  return ListedWith(frame, entity, UnitAt(frame, entity));
}

bool Effects::ListedWith(const Frame& frame, uint32_t entity, std::vector<FrameUnit>::const_iterator unit) const {
  if (entity == kNone) return false;
  return (unit != frame.units.end() && unit->id == entity) || projectileAt_.count(entity) || entityAt_.count(entity) || beamAt_.count(entity);
}

bool Effects::Explosion(const FrameEffectEvent& event, const Frame& frame) const {
  // (what a reclaim ends with, /lua/EffectUtilitiesGeneric.lua PlayReclaimEndEffects: made on the thing reclaimed, which
  // may be gone from the frame already - a unit reclaimed)
  const std::vector<float>& n = event.numbers;
  if (n.size() >= 2 && n[0] == 4 && n[1] == 6 && event.blueprint == "glow_02" && event.text == "ramp_flare_02") return false;
  const uint32_t entity = event.entity;
  if (entity == kNone) return true;
  auto unit = UnitAt(frame, entity);
  if (unit != frame.units.end() && unit->id == entity) return unit->dead;
  if (auto shot = projectileAt_.find(entity); shot != projectileAt_.end()) {  // (but a warp-in's light, thrown by its own effect)
    const uint32_t bp = frame.projectiles[shot->second].blueprint;
    return !(frame.blueprints && bp < frame.blueprints->size() && IsTeleportEffect((*frame.blueprints)[bp]));
  }
  if (entityAt_.count(entity)) return true;
  return !(isProp && isProp(entity));  // (a shot gone with its impact is in no list: an explosion)
}

// [gpudrive] (AttachPoint's last part, shared with the workers' side of Update) Where a unit's bone is: its pose between the two
// beats, or where it stands at rest; the unit's own place when the model has no such bone. `position` and `orientation` hold
// the unit's own on the way in.
static void BonePlace(const Frame& frame, const FrameUnit& unit, const Model* model, int bone, const Vec3& unitPosition,
                      const Quat& unitOrientation, Vec3* position, Quat* orientation) {
  if (!model || !model->ok || static_cast<size_t>(bone) >= model->bones.size()) return;
  const ModelBone& rest = model->bones[static_cast<size_t>(bone)];
  auto posed = [&](uint32_t first, uint32_t count, Vec3* p, Quat* q) {
    *p = rest.position * model->scale;
    *q = rest.rotation;
    for (uint32_t i = first; i < first + count && i < frame.bones.size(); ++i)
      if (frame.bones[i].bone == static_cast<uint32_t>(bone)) {
        *p = V(frame.bones[i].position);
        *q = Q(frame.bones[i].orientation);
        return;
      }
  };
  Vec3 pa, pb;
  Quat qa, qb;
  posed(unit.firstBone, unit.boneCount, &pa, &qa);
  posed(unit.nextFirstBone, unit.nextBoneCount, &pb, &qb);
  *position = unitPosition + Rotate(unitOrientation, Lerp(pa, pb, frame.blend));
  *orientation = Mul(unitOrientation, Nlerp(qa, qb, frame.blend));
}

bool Effects::AttachPoint(const Frame& frame, uint32_t entity, int bone, Vec3* position, Quat* orientation, const Model** remembered) {
  if (entity == kNone) return false;
  // a unit: the frame's units are in entity-id order
  auto unit = UnitAt(frame, entity);
  if (unit != frame.units.end() && unit->id == entity) {
    Vec3 unitPosition = V(unit->position);
    Quat unitOrientation = Q(unit->orientation);
    const Model* model = remembered ? *remembered : nullptr;
    if (!frame.blueprints || unit->blueprint >= frame.blueprints->size()) return false;  // (a frame taken mid-change)
    const std::string& blueprint = (*frame.blueprints)[unit->blueprint];
    auto loadModel = [&] {
      if (model) return;
      model = blueprint.empty() ? nullptr : models_->Unit(blueprint);
      if (remembered) *remembered = model;
    };
    if (drawnMoves && drawnAt) {  // [whitecaps] (where the picture draws it: a ship riding the lifted waves)
      loadModel();
      drawnAt(blueprint, *unit, model, &unitPosition, &unitOrientation);
    }
    *position = unitPosition;
    *orientation = unitOrientation;
    if (bone < 0) return true;
    // the bone in the unit's frame: its pose between the two beats, or where it stands at rest
    loadModel();
    BonePlace(frame, *unit, model, bone, unitPosition, unitOrientation, position, orientation);
    return true;
  }
  return AttachOther(frame, entity, bone, position, orientation);
}

// [instep] (Particles::WayAt) An emitter on a shell is told the shell's way over the beat shown.
void Effects::GiveWay(const Frame& frame, const Effect& e, int place) const {
  if (frame.span <= 0) return;
  const auto shot = projectileAt_.find(e.entity);
  if (shot == projectileAt_.end()) return;
  const FrameProjectile& p = frame.projectiles[shot->second];
  if (!p.way) return;
  const Vec3 aside = Rotate(e.orientation, e.offset);
  const double beat = static_cast<double>(frame.tick) * 0.1;
  const float span = p.way == 3 ? 0.1f : frame.span;
  particles_->WayAt(place, V(p.wayFrom) + aside, V(p.wayTo) + aside, p.way == 3 ? beat - 0.1 : beat, span, p.way);
}

// [gpudrive] AttachPoint's part for what is not a unit
bool Effects::AttachOther(const Frame& frame, uint32_t entity, int bone, Vec3* position, Quat* orientation) const {
  auto projectile = projectileAt_.find(entity);
  if (projectile != projectileAt_.end()) {
    const FrameProjectile& p = frame.projectiles[projectile->second];
    *position = V(p.position);
    *orientation = Q(p.orientation);
    return true;
  }
  auto made = entityAt_.find(entity);
  if (made != entityAt_.end()) {  // something a script made (the nodes of an adjacency's link)
    const FrameEntity& f = frame.entities[made->second];
    *position = V(f.position);
    *orientation = Q(f.orientation);
    return true;
  }
  auto beam = beamAt_.find(entity);
  if (beam != beamAt_.end()) {  // a weapon's beam: bone 0 is its start, 1 and 2 its end
    const FrameBeam& b = frame.beams[beam->second];
    *position = bone >= 1 ? V(b.end) : V(b.start);
    // (both turned as the beam lies, its +z from its start to its end: the game's beam is an entity on the
    // muzzle facing along it, so what its scripts make on its ends faces that way too)
    const Vec3 along = V(b.end) - V(b.start);
    *orientation = Quat{};
    if (Length(along) > 1e-4f) {
      const Vec3 d = Normalize(along);
      const float heading = std::atan2(d.x, d.z), pitch = -std::asin(std::clamp(d.y, -1.0f, 1.0f));
      *orientation = Mul(Quat{0, std::sin(heading * 0.5f), 0, std::cos(heading * 0.5f)}, Quat{std::sin(pitch * 0.5f), 0, 0, std::cos(pitch * 0.5f)});
    }
    return true;
  }
  return false;
}

std::string Effects::FactionOfUnit(const std::string& id) {  // [wakes]
  std::string f = UnitFaction(id);  // (the game's own: by the id, without looking anything up)
  if (f.empty() && models_) f = models_->Faction(id);  // (a mod's: as its blueprint names it, read once a kind)
  return f;
}

float Effects::DyingWidth(const FrameEffectEvent& event, const Frame& frame) {
  if (event.entity == kNone || !frame.blueprints) return 0;
  auto unit = UnitAt(frame, event.entity);
  if (unit == frame.units.end() || unit->id != event.entity || !unit->dead || unit->blueprint >= frame.blueprints->size()) return 0;
  const Model* model = models_->Unit((*frame.blueprints)[unit->blueprint]);
  if (!model || !model->ok) return 0;
  const Vec3 size = (model->boundsMax - model->boundsMin) * model->scale;
  return 0.5f * std::max(size.x, size.z);
}

std::string Effects::FactionOf(const FrameEffectEvent& event, const Frame& frame) {
  if (!event.faction.empty()) return event.faction;
  if (!frame.blueprints) return std::string();
  int army = event.army > 0 ? event.army - 1 : -1;  // (the script's army is counted from 1)
  std::string own;
  if (event.entity != kNone) {
    auto unit = UnitAt(frame, event.entity);
    if (unit != frame.units.end() && unit->id == event.entity) {
      if (unit->blueprint < frame.blueprints->size()) own = FactionOfUnit((*frame.blueprints)[unit->blueprint]);
      if (army < 0) army = static_cast<int>(unit->Army());
    } else if (auto shot = projectileAt_.find(event.entity); shot != projectileAt_.end()) {
      const FrameProjectile& p = frame.projectiles[shot->second];
      if (p.blueprint < frame.blueprints->size()) own = PathFaction((*frame.blueprints)[p.blueprint]);
      if (army < 0 && p.army != 0xff) army = static_cast<int>(p.army);
    } else if (auto made = entityAt_.find(event.entity); made != entityAt_.end()) {
      const FrameEntity& f = frame.entities[made->second];
      if (f.mesh < frame.blueprints->size()) own = MeshFaction((*frame.blueprints)[f.mesh]);
      if (army < 0 && f.army != 0xff) army = static_cast<int>(f.army);
    }
  }
  return own.empty() ? ArmyFaction(frame, army) : own;
}

const std::string& Effects::ArmyFaction(const Frame& frame, int army) {
  static const std::string none;
  if (army < 0) return none;
  if (frame.tick != armyFactionsTick_) {
    armyFactionsTick_ = frame.tick;
    armyFactions_.clear();
    // (counted: uef, aeon, cybran, seraphim, per army)
    static const char* const kNames[4] = {"uef", "aeon", "cybran", "seraphim"};
    std::vector<std::array<int, 4>> counts;
    for (const FrameUnit& u : frame.units) {
      if (u.blueprint >= frame.blueprints->size()) continue;
      const std::string f = FactionOfUnit((*frame.blueprints)[u.blueprint]);
      for (int k = 0; k < 4; ++k)
        if (f == kNames[k]) {
          if (counts.size() <= u.Army()) counts.resize(u.Army() + 1, {0, 0, 0, 0});
          ++counts[u.Army()][static_cast<size_t>(k)];
        }
    }
    armyFactions_.resize(counts.size());
    for (size_t a = 0; a < counts.size(); ++a) {
      int best = -1, most = 0;
      for (int k = 0; k < 4; ++k)
        if (counts[a][static_cast<size_t>(k)] > most) {
          most = counts[a][static_cast<size_t>(k)];
          best = k;
        }
      if (best >= 0) armyFactions_[a] = kNames[best];
    }
  }
  return static_cast<size_t>(army) < armyFactions_.size() ? armyFactions_[static_cast<size_t>(army)] : none;
}

// [devicelost] (effects.h, Keep) An event that has just taken effect, kept if what it made lasts: with its effect where
// that hangs on something, in the marks' lists where it laid a mark. Moved, not copied: it was about to be let go of.
void Effects::Remember(FrameEffectEvent&& event) {
  if (event.kind == FrameEffectEvent::Destroy) return;  // (End has let go of what was kept of it)
  if (event.kind == FrameEffectEvent::Call) {
    auto it = effects_.find(event.id);
    if (it == effects_.end() || it->second.made.empty()) return;
    std::vector<FrameEffectEvent>& made = it->second.made;
    // (the last call of each kind is enough: a script that scales an emitter every beat would fill the list)
    for (size_t i = 1; i < made.size(); ++i)
      if (made[i].name == event.name && made[i].text == event.text) {
        made[i] = std::move(event);
        return;
      }
    made.push_back(std::move(event));
    return;
  }
  if (auto it = effects_.find(event.id); it != effects_.end()) {
    Effect& e = it->second;
    if (e.made.empty() && (e.attached || e.kind == Kind::Beam || e.kind == Kind::TextureBeam)) e.made.push_back(std::move(event));
    return;
  }
  if (event.name != "CreateDecal" && event.name != "CreateSplat") return;
  if (decalOf_.count(event.id)) {
    decalMade_[event.id] = std::move(event);
  } else if (event.numbers.size() >= 5 && event.numbers[4] > 0 && event.seen) {
    timedMade_.push_back(std::move(event));
    if (timedMade_.size() % 256 == 0) {  // (those run out, from the front: laid in the order of their beats)
      const double now = static_cast<double>(timedMade_.back().tick) * 0.1;
      while (!timedMade_.empty() && static_cast<double>(timedMade_.front().tick) * 0.1 + static_cast<double>(timedMade_.front().numbers[4]) < now)
        timedMade_.pop_front();
    }
  }
}

void Effects::Keep(std::vector<FrameEffectEvent>* out, uint32_t tick) const {
  const size_t first = out->size();
  const double now = static_cast<double>(tick) * 0.1;
  for (const FrameEffectEvent& e : timedMade_)
    if (static_cast<double>(e.tick) * 0.1 + static_cast<double>(e.numbers[4]) > now) out->push_back(e);
  for (const auto& [id, e] : decalMade_) out->push_back(e);
  const size_t marks = out->size();
  for (const auto& [id, e] : effects_)
    for (const FrameEffectEvent& made : e.made) {
      out->push_back(made);
      out->back().tick = tick;
    }
  for (size_t i = first; i < out->size(); ++i) (*out)[i].replayed = true;
  // (in the order the scripts made them: the marks by their beats, then the effects by their numbers, each one's event
  // that made it before its calls, which the stable sort leaves so)
  std::stable_sort(out->begin() + static_cast<std::ptrdiff_t>(first), out->begin() + static_cast<std::ptrdiff_t>(marks),
                   [](const FrameEffectEvent& a, const FrameEffectEvent& b) { return a.tick != b.tick ? a.tick < b.tick : a.id < b.id; });
  std::stable_sort(out->begin() + static_cast<std::ptrdiff_t>(marks), out->end(),
                   [](const FrameEffectEvent& a, const FrameEffectEvent& b) { return a.id < b.id; });
  for (const FrameEffectEvent& e : pending_) out->push_back(e);  // (not yet due: as they came)
  for (const auto& [at, e] : held_) out->push_back(e);  // [heldworld] (and what a hold has kept, which came after those)
  for (const FrameEffectEvent& e : heldLater_) out->push_back(e);
}

void Effects::End(uint32_t id) {
  if (auto d = decalOf_.find(id); d != decalOf_.end()) {  // a mark on the ground (DecalHandle:Destroy)
    decals_->Remove(d->second);
    decalOf_.erase(d);
    decalMade_.erase(id);  // [devicelost]
    return;
  }
  auto it = effects_.find(id);
  if (it == effects_.end()) return;
  const Effect& e = it->second;
  if (e.kind == Kind::Emitter) particles_->Stop(e.handle);
  if (e.kind == Kind::Trail) ribbons_->StopTrail(e.handle);
  if (e.attached) {
    auto h = hanging_.find(e.entity);
    if (h != hanging_.end() && --h->second <= 0) hanging_.erase(h);
  }
  effects_.erase(it);
}

void Effects::Apply(const FrameEffectEvent& event, const Frame& frame) {
  if (event.kind == FrameEffectEvent::Destroy) {
    End(event.id);
    return;
  }
  if (event.kind == FrameEffectEvent::Call) {
    if (VolfxLog* log = VolfxLog::Get(); log && event.name == "ScaleEmitter" && !event.numbers.empty()) log->Scaled(event.id, event.numbers[0]);  // (MOHO64_DEBUG_VOLFX)
    auto it = effects_.find(event.id);
    if (it == effects_.end()) return;
    Effect& e = it->second;
    const std::vector<float>& n = event.numbers;
    if (event.name == "ScaleEmitter" && !n.empty()) {
      if (e.kind == Kind::Emitter) particles_->SetScale(e.handle, n[0]);
    } else if (event.name == "OffsetEmitter" && n.size() >= 3) {
      e.offset = {n[0], n[1], n[2]};
      // (one that stays where it was made is moved now, in the frame of what it was made on: a shield's
      // hit sparks are made at its flash's centre and moved out to the hit, the flash turned toward it)
      if (!e.attached && e.kind == Kind::Emitter) {
        particles_->Move(e.handle, e.position + Rotate(e.orientation, e.offset), e.orientation);
        if (hits_.size() < 256) hits_.push_back({e.position + Rotate(e.orientation, e.offset), e.entity});
      }
    } else if (event.name == "SetEmitterParam" && !n.empty()) {
      std::string parameter = event.text;
      for (char& c : parameter) c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
      // the emitter's place in the frame of what it hangs on, or one of the parameters the particles know
      if (parameter == "POSITION_X") e.offset.x = n[0];
      else if (parameter == "POSITION_Y") e.offset.y = n[0];
      else if (parameter == "POSITION_Z") e.offset.z = n[0];
      else if (e.kind == Kind::Emitter) particles_->SetParam(e.handle, parameter, n[0]);
      // (ResizeEmitterCurve, SetBeamParam: not acted on; the game's scripts call neither)
    } else if (event.name == "SetBeamParam" && !n.empty() && e.kind == Kind::Beam) {
      // (unitsfx) a beam's length or thickness as a script sets it: kept for the real exhausts (exhausts.h), which ease
      // a drive's plume to it; the band itself is drawn as before
      std::string parameter = event.text;
      for (char& c : parameter) c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
      if (parameter == "LENGTH") e.beamLength = n[0];
      else if (parameter == "THICKNESS") e.beamThickness = n[0];
    } else if (event.name == "SetEmitterCurveParam" && n.size() >= 2) {
      if (e.kind == Kind::Emitter) {
        particles_->SetCurve(e.handle, event.text, n[0], n[1]);
        ++curvesSet;
      }
    } else if (event.name == "AttachBeamToEntity") {  // a beam made without a place gets one
      if (e.attached) {  // (hung on something before: that one let go of, as End does)
        auto h = hanging_.find(e.entity);
        if (h != hanging_.end() && --h->second <= 0) hanging_.erase(h);
      }
      e.entity = event.entity;
      e.bone = event.bone;
      e.attached = true;
      e.position = V(event.position);
      ++hanging_[e.entity];
    }
    return;
  }

  // Create
  const std::string& f = event.name;
  // (one made in the original effects' look whatever the world's: the effects stand's side by side)
  struct Look {
    Particles* p;
    Ribbons* r;
    bool particles, ribbons;
    ~Look() {
      p->remastered = particles;
      r->remastered = ribbons;
    }
  } look{particles_, ribbons_, particles_->remastered, ribbons_->remastered};
  if (event.original) particles_->remastered = ribbons_->remastered = false;
  // what is made at a place and stays there (an explosion, a flash of light, a mark on the ground)
  // is not made where the army the picture is for does not see; what hangs on a unit or a shot is
  // made all the same and hidden while that is not seen (Update)
  // (but a resource deposit's mark is part of the map: every army sees every deposit from the first
  // moment, explored or not, as the original shows them)
  const bool deposit = f == "CreateSplat" && Decals::IsDepositMark(event.blueprint);
  // [fogwar] (an emitter made at a unit's or a shot's bone stays where it was made, but it is that thing's: it is made
  // whatever the place, and shown or hidden at every frame by what the army sees of the thing now, Update; the big
  // test, 2026-11-01: glows of Cybran units in the fog of war. By the place, as before, when the thing is in no list)
  const bool onThing = (f == "CreateEmitterAtBone" || f == "CreateEmitterAtEntity") && Listed(frame, event.entity);
  if (!event.seen && !deposit && !onThing &&
      (f == "CreateEmitterAtBone" || f == "CreateEmitterAtEntity" || f.compare(0, 19, "CreateLightParticle") == 0 ||
       f == "CreateDecal" || f == "CreateSplat" || f == "CreateSplatOnBone"))
    return;
  if (verbose && (f.compare(0, 19, "CreateLightParticle") == 0 || f == "CreateDecal" || f == "CreateSplat" || f == "CreateSplatOnBone")) {
    std::string what = f + " " + event.blueprint + " | " + event.text + " | " + event.text2;
    if (!said_[what]++) {
      printf("render: effects: %s; numbers", what.c_str());
      for (float n : event.numbers) printf(" %g", n);
      printf("\n");
    }
  }
  // (what is not drawn is counted, and with `verbose` named once)
  auto missed = [&]() {
    ++notShown;
    if (!verbose) return;
    const std::string what = "not drawn: " + f + " " + event.blueprint + " | " + event.text2;
    if (!said_[what]++) printf("render: effects: %s\n", what.c_str());
  };
  Effect e;
  e.entity = event.entity;
  e.entity2 = event.entity2;
  e.bone = event.bone;
  e.bone2 = event.bone2;
  e.position = V(event.position);
  e.hasEnd = event.hasPosition2;
  e.end = V(event.position2);
  e.blueprint = event.blueprint;
  // (whose blueprint it plays: in the remastered look only, and only for what reads blueprints)
  const bool readsBlueprint = f == "CreateAttachedEmitter" || f == "CreateEmitterOnEntity" || f == "CreateEmitterAtBone" ||
                              f == "CreateEmitterAtEntity" || f == "CreateTrail" || f == "CreateBeamEmitter" ||
                              f == "CreateBeamEmitterOnEntity" || f == "CreateBeamEntityToEntity" || f == "AttachBeamEntityToEntity";
  if (readsBlueprint && (particles_->remastered || ribbons_->remastered)) {
    e.faction = FactionOf(event, frame);
    // [byunit] a shell's trail or emitter as the unit that fired it has it, where the visuals track made one (the Pillar's
    // wider Gauss trails: ModelCache::ShotEffectByUnit)
    if (event.entity != kNone && frame.blueprints)
      if (auto shot = projectileAt_.find(event.entity); shot != projectileAt_.end()) {
        const FrameProjectile& p = frame.projectiles[shot->second];
        if (p.launcher && p.launcher < frame.blueprints->size() && p.blueprint < frame.blueprints->size()) {
          std::string own = models_->ShotEffectByUnit((*frame.blueprints)[p.blueprint], event.blueprint, (*frame.blueprints)[p.launcher]);
          // ([unitfx] else the unit's own version of the emitter whatever it is on: the trails of the debris a dying
          // unit throws, its shells' trails without a folder per shell)
          if (own.empty() && unitEmitters && f != "CreateTrail" && f.compare(0, 10, "CreateBeam") != 0 && f != "AttachBeamEntityToEntity") {
            own = models_->EmitterByUnit(event.blueprint, (*frame.blueprints)[p.launcher]);
            if (!own.empty()) ++unitEmittersPlayed;
          }
          if (!own.empty()) e.blueprint = std::move(own);
        }
      }
    // [unitfx] an emitter made on or at a unit as that unit has it, where the visuals track made one (ModelCache::
    // EmitterByUnit): the pieces every unit's death plays, larger for an experimental, its script untouched. Before
    // the faction's own version of the same name.
    if (unitEmitters && event.entity != kNone && frame.blueprints &&
        (f == "CreateAttachedEmitter" || f == "CreateEmitterOnEntity" || f == "CreateEmitterAtBone" || f == "CreateEmitterAtEntity")) {
      auto unit = UnitAt(frame, event.entity);
      if (unit != frame.units.end() && unit->id == event.entity && unit->blueprint < frame.blueprints->size()) {
        std::string own = models_->EmitterByUnit(event.blueprint, (*frame.blueprints)[unit->blueprint]);
        if (!own.empty()) {
          e.blueprint = std::move(own);
          ++unitEmittersPlayed;
        }
      }
    }
  }
  // (MOHO64_DEBUG_FXOWN: each emitter blueprint once per owner, with what it was made on: for telling which file a
  // unit's own version of it belongs in, [byunit] / [unitfx])
  if (static const bool say = getenv("MOHO64_DEBUG_FXOWN") != nullptr; say && readsBlueprint && frame.blueprints) {
    std::string on = "nothing";
    if (event.entity != kNone) {
      auto unit = UnitAt(frame, event.entity);
      if (unit != frame.units.end() && unit->id == event.entity && unit->blueprint < frame.blueprints->size()) {
        on = "unit " + (*frame.blueprints)[unit->blueprint];
      } else if (auto shot = projectileAt_.find(event.entity); shot != projectileAt_.end()) {
        const FrameProjectile& p = frame.projectiles[shot->second];
        on = "projectile " + (p.blueprint < frame.blueprints->size() ? (*frame.blueprints)[p.blueprint] : std::string("?")) + " of " +
             (p.launcher && p.launcher < frame.blueprints->size() ? (*frame.blueprints)[p.launcher] : std::string("no unit"));
      } else if (entityAt_.count(event.entity)) {
        on = "a script's entity";
      } else {
        on = "something in no list";
      }
    }
    static std::set<std::string> said;
    if (said.insert(f + " " + event.blueprint + " " + on).second)
      printf("render: fxown: %s %s on %s -> %s\n", f.c_str(), event.blueprint.c_str(), on.c_str(), e.blueprint.c_str());
  }
  // [fxturn] (the test of 18 November: a hit-only shield's patch on the side away from the hit) The turn of the point it
  // is made at: the thing's in the frame where it is listed; else as the engine says it (FrameEffectEvent::orientation).
  // Before, an emitter made on a thing that is in no list had no turn at all, and OffsetEmitter moved it along the WORLD's
  // axes: a personal shield's script makes its hit sparks on a helper entity without a mesh, turned toward the hit, and
  // moves them out along that entity's z - so the sparks, and the place the shield's lattice lights up, which is read from
  // them, sat straight along the world's z from the shield's middle whatever side the shot came from.
  if (!AttachPoint(frame, e.entity, e.bone, &e.position, &e.orientation) && event.hasOrientation)
    e.orientation = Quat{event.orientation[0], event.orientation[1], event.orientation[2], event.orientation[3]};
  e.position = V(event.position);
  const double at = static_cast<double>(event.tick) * 0.1;
  if (f == "CreateAttachedEmitter" || f == "CreateEmitterOnEntity" || f == "CreateEmitterAtBone" || f == "CreateEmitterAtEntity") {
    e.kind = Kind::Emitter;
    e.attached = f == "CreateAttachedEmitter" || f == "CreateEmitterOnEntity";
    if (VolfxLog* log = VolfxLog::Get()) log->SetOrigin(event, frame);  // (MOHO64_DEBUG_VOLFX: what it is made on)
    // [fogflash] made on a thing the army does not see now: hidden from its start, and no flash of light (the update hides it
    // only a frame later, and the flash was already made)
    // ([fogbeam] on an entity in none of the frame's lists - a script's Entity() without a mesh, as the Cybran build beams'
    // far ends that carry their sparks: by its place when made, as long as it lasts)
    e.unlisted = e.attached && !Listed(frame, event.entity);
    e.unlistedUnseen = e.unlisted && !event.seen;
    const bool unseen = Hidden(frame, event.entity) || e.unlistedUnseen;
    // [snowkick] a ground effect of the map's terrain type, its snow's for the share of the snow lying (which ones: by the
    // effect's number, so that the same ones always are)
    if (snowLying > 0 && particles_->remastered && (event.id * 2654435761u >> 8) % 1000 < snowLying * 1000) {
      const std::string snow = SnowKick(event.blueprint);
      if (!snow.empty()) e.handle = particles_->Start(snow, e.position, e.orientation, 1, at, e.attached, e.faction, unseen);
    }
    if (!e.handle) e.handle = particles_->Start(e.blueprint, e.position, e.orientation, 1, at, e.attached, e.faction, unseen);
    if (VolfxLog* log = VolfxLog::Get()) log->ClearOrigin();
    if (!e.handle) return;
  } else if (f == "CreateTrail") {
    e.kind = Kind::Trail;
    e.attached = true;
    // [trails] (2026-12-09, a player's pictures of the live game: "a bright whitish streak a few tank-lengths long hanging
    // in the air at an odd angle" over Strikers firing) The trail begins where its shell is drawn, not where the event
    // says. The event's place is the shell's at the end of the beat that made it (the muzzle and one whole step on:
    // 3.8 units for a Striker's shell), while [shellstart] draws a shell in its first beat from its muzzle on. So every
    // trail's first place lay a step ahead of its shell, which then came out of the muzzle behind it: each trail of
    // every faction began with a fold, a step out and back (turns of 178-180 degrees measured in every unit's trails,
    // ui/tests/trails_fight.lua), and a tracer's swollen white head drawn on that fold made a white bar beside a
    // thin bright line at an angle to it, a chevron. Where the frame draws the thing, the trail starts there: for a
    // new shell its muzzle, as the original's first segment does (one a tick, from where the emitter was at the tick's
    // start: docs/engine-answers.md, render 10).
    {
      Vec3 drawn;
      Quat turn;
      if (AttachPoint(frame, e.entity, e.bone, &drawn, &turn, &e.model)) e.position = drawn + Rotate(turn, e.offset);
      // [instep] a new shell's at its muzzle itself: the first frame that draws the shell has it up to a unit and more on
      // its way already (two steps' way in its first beat, [shellstart]), and the band began there, a gap before the gun
      if (auto shot = projectileAt_.find(e.entity); shot != projectileAt_.end()) {
        const FrameProjectile& p = frame.projectiles[shot->second];
        if (p.hasPrevious && p.age < 0.1001f && !p.stopped) e.position = V(p.previous);
      }
    }
    e.handle = ribbons_->StartTrail(e.blueprint, e.position, e.faction);
    if (!e.handle) return;
    if (TrailsMeasuredForTests()) {  // [trails] (tests: what the trail is on, ribbons.cpp TagTrailForTests)
      std::string on = "entity " + std::to_string(event.entity);
      if (auto shot = projectileAt_.find(event.entity); shot != projectileAt_.end() && frame.blueprints) {
        const FrameProjectile& p = frame.projectiles[shot->second];
        on = (p.blueprint < frame.blueprints->size() ? (*frame.blueprints)[p.blueprint] : std::string("?")) + "|" +
             (p.launcher && p.launcher < frame.blueprints->size() ? (*frame.blueprints)[p.launcher] : std::string("-")) + "|" +
             std::to_string(event.entity);
      } else if (auto unit = UnitAt(frame, event.entity); unit != frame.units.end() && unit->id == event.entity && frame.blueprints &&
                                                         unit->blueprint < frame.blueprints->size()) {
        on = "unit " + (*frame.blueprints)[unit->blueprint] + "|-|" + std::to_string(event.entity);
      }
      TagTrailForTests(e.handle, on + "|tick " + std::to_string(event.tick));
    }
    e.unlisted = !Listed(frame, event.entity);  // [fogbeam] (as a beam's, below)
    e.unlistedUnseen = e.unlisted && !event.seen;
  } else if (f == "CreateBeamEmitter" || f == "CreateBeamEmitterOnEntity" || f == "CreateBeamEntityToEntity" || f == "AttachBeamEntityToEntity") {
    e.kind = Kind::Beam;
    e.attached = e.entity != kNone;
    e.buildBeam = BuildEffects::IsBuildBeam(event.blueprint);  // (buildfx)
    e.original = event.original;
    // [fogbeam] (review of 2026-11-09, effects 5) a beam hung on an entity in none of the frame's lists (a script's Entity()
    // without a mesh: the corner nodes of an adjacency's link, a mod's helpers): no list says whether the army sees it, and
    // Update draws it where it was made, so that it was drawn in the fog of war, a glowing band that gave an unseen base
    // away. Like the emitters above it is hidden where the army did not see the place when it was made; and since a beam
    // lasts (an adjacency's as long as its structures), Update asks again each frame what the army sees of the place.
    e.unlisted = e.attached && !Listed(frame, event.entity);
    e.unlistedUnseen = e.unlisted && !event.seen;
  } else if (f == "CreateAttachedBeam" || f == "CreateBeamToEntityBone") {
    e.kind = Kind::TextureBeam;
    e.attached = true;
    e.unlisted = !Listed(frame, event.entity);  // [fogbeam] (as a beam's, above)
    e.unlistedUnseen = e.unlisted && !event.seen;
    const std::vector<float>& n = event.numbers;
    if (f == "CreateAttachedBeam" && n.size() >= 2) {
      e.length = n[0];
      e.halfWidth = n[1];
    } else if (!n.empty()) {
      e.halfWidth = n[0];
    }
  } else if (f == "CreateLightParticle" || f == "CreateLightParticleIntel") {
    // numbers: size, lifetime in ticks; the texture and the ramp are names in /textures/particles
    const std::vector<float>& n = event.numbers;
    if (VolfxLog* log = VolfxLog::Get()) log->SetOrigin(event, frame);  // (MOHO64_DEBUG_VOLFX: what the flash is on)
    // [scars] not a light that is no explosion's: 2026-10-20, a black mass under every wall begun and wherever a
    // wreck or a tree was reclaimed; nor a volume explosion where nothing exploded (Lights::onFlash)
    const bool explosion = Explosion(event, frame);
    // [warpin] (effects.h, warpInColours) a warp-in's flash in its army's faction's ramp: one thrown by the warp-in's own
    // effect (no explosion, on a projectile of /effects/entities/UnitTeleport..), where the visuals track has made that
    // ramp for the faction; every other flash, and this one without her file, by the game's ramp as always
    std::string ramp = "/textures/particles/" + event.text + ".dds";
    if (warpInColours && particles_->remastered && !explosion && !event.text.empty()) {
      auto shot = projectileAt_.find(event.entity);
      const uint32_t bp = shot != projectileAt_.end() ? frame.projectiles[shot->second].blueprint : kNone;
      if (frame.blueprints && bp < frame.blueprints->size() && IsTeleportEffect((*frame.blueprints)[bp])) {
        const std::string faction = FactionOf(event, frame);
        std::string own = std::string(kRemasteredEffects) + "/textures/particles/warpin/" + faction + "_" + event.text + ".dds";
        for (char& c : own) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
        if (!faction.empty() && lights_->HasRamp(own)) {
          ramp = own;
          ++warpInFlashes;
          if (verbose) printf("render: effects: a warp-in's flash (%s, size %g) in the %s ramp %s\n", event.blueprint.c_str(), n.empty() ? 0.0 : static_cast<double>(n[0]), faction.c_str(), own.c_str());
        }
      }
    }
    // the modern look gets a light; the original look the glow on the ground the original draws
    if (n.size() >= 2 && !event.blueprint.empty() && !Hidden(frame, event.entity)) {
      FlashFrom from;  // (for the volume explosions: whose it is, and how large a unit it is that dies)
      from.explosion = explosion;
      if (explosion && lights_->onFlash && n[0] >= 5) {
        from.faction = FactionOf(event, frame);
        from.dyingWidth = DyingWidth(event, frame);
      }
      lights_->Flash(ramp, e.position, n[0], at, n[1] * 0.1f, from);
    }
    if (VolfxLog* log = VolfxLog::Get()) log->ClearOrigin();
    // (a blast, blasts.h)
    if (blasts_ && n.size() >= 2 && !Hidden(frame, event.entity) && explosion) blasts_->FromFlash(e.position, n[0], at, event.entity);
    if (n.size() >= 2 && !event.blueprint.empty() && !Hidden(frame, event.entity))  // ([fogwar] as the flash: not on an unseen thing)
      decals_->AddLight("/textures/particles/" + event.blueprint + ".dds", ramp, e.position, n[0], at, n[1] * 0.1f, explosion);
    return;
  } else if (f == "CreateDecal" || f == "CreateSplat") {
    // numbers: heading, sizeX, sizeZ, lod, duration (seconds - a GUESS), fidelity; a decal's kind is text2
    const std::vector<float>& n = event.numbers;
    // (the kind comes in text2 after a second texture's name, or in text when the script gave no
    // second texture, which is the usual: seen so in games)
    std::string kind = event.text2.empty() ? event.text : event.text2;
    for (char& c : kind) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    // (one laid for good is remembered, for the script to take away: DecalHandle:Destroy)
    auto keep = [&]() {
      if (n[4] <= 0) decalOf_[event.id] = decals_->LastAdded();
    };
    // [tarmac] (one the original effects lay, the effects stand's right side: a pad of it keeps the game's pictures)
    struct Original {
      Decals* d;
      ~Original() { d->addingOriginal = false; }
    } original{decals_};
    decals_->addingOriginal = event.original;
    // ([devicelost] not one laid again in a world made anew: the explosion was long ago)
    // ([softmark] as large as the mark one sees, which a picture with a small mark in a large square is not: the Seraphim
    // strategic bomber's bomb lays Scorch_012 40 across for a damage radius of 5, and burnt the ground 57 across, as a
    // nuke does)
    if (blasts_ && n.size() >= 5 && Decals::IsScar(event.blueprint) && !event.replayed) {
      const float fill = Decals::ScarFill(event.blueprint);
      blasts_->FromScar(e.position, n[1] * fill, n[2] * fill, at);  // (a blast, blasts.h)
    }
    if (n.size() >= 5 && (f == "CreateSplat" || kind == "albedo") && decals_->Add(event.blueprint, e.position, n[1], n[2], n[0], n[3], at, n[4])) return keep();
    // the campaign's objective areas ("Water Albedo": unlit, and over water on its surface)
    if (n.size() >= 5 && kind == "water albedo" && decals_->AddWater(event.blueprint, e.position, n[1], n[2], n[0], n[3], at, n[4])) return keep();
    // the ground's shape under it: a crater's dent, the joints of a building's tarmac ("Normals",
    // "Alpha Normals": both drawn as the map's own normal decals are)
    if (n.size() >= 5 && kind.find("normals") != std::string::npos && decals_->AddNormal(event.blueprint, e.position, n[1], n[2], n[0], n[3], at, n[4])) return keep();
    missed();
    return;
  } else if (f == "CreateSplatOnBone") {
    // a mark left on the ground under a part of a unit (a footprint, a track's print): where that
    // bone is now, moved by the offset in the unit's own frame, turned as the unit is.
    // numbers: offset x, y, z, sizeX, sizeZ, lod, duration
    const std::vector<float>& n = event.numbers;
    Vec3 place;
    Quat turn;
    if (n.size() >= 7 && AttachPoint(frame, e.entity, e.bone, &place, &turn) && !Hidden(frame, e.entity)) {
      const Vec3 forward = Rotate(turn, {0, 0, 1});
      const Vec3 centre = place + Rotate(turn, {n[0], n[1], n[2]});
      const float heading = std::atan2(forward.x, forward.z);
      // (in lying snow the print is pressed into the snow as well: the unit's track there; with deep tracks on it
      // is pressed into the ground by its own shape, and its picture is not laid)
      if (tracks_ && tracks_->AddPrint(e.entity, centre, n[3], n[4], heading, event.blueprint)) return;
      if (decals_->Add(event.blueprint, centre, n[3], n[4], heading, n[5], at, n[6])) return;
    }
    missed();
    return;
  } else {
    missed();  // anything new
    return;
  }
  if (e.attached) ++hanging_[e.entity];
  effects_[event.id] = std::move(e);
  ++started;
}

// [gpudrive3] (Cut) The effects the budget and cut may take away: what hangs on a unit and is an emitter, or a beam of that one
// unit alone (an engine's band or plume; not a build beam, not a weapon's beam between two things). Not the trails: they are
// cut as they are drawn (Ribbons).
bool Effects::Cuttable(const Effect& e) const {
  if (!e.attached || e.entity == kNone || e.original || e.buildBeam) return false;
  return e.kind == Kind::Emitter || (e.kind == Kind::Beam && e.entity2 == kNone);
}

// [gpudrive3] An effect's radius on the screen, in pixels, at `at` with `radius` world units: 0 when it lies outside the picture
// (a plane's distance past the radius and the margin particles may drift), else the radius over its distance times the pixels
// one unit measures at distance 1. A plain look at the cut's numbers: any thread may ask.
float Effects::PixelsOf(Vec3 at, float radius, float margin) const {
  const float reach = radius + margin;
  for (const Vec4& p : cut.planes)
    if (p.x * at.x + p.y * at.y + p.z * at.z + p.w < -reach) return 0.0f;
  return radius * cut.pixelsPerUnit / std::max(Length(at - cut.eye), 1.0f);
}

// [gpudrive] One effect's place worked out on the pool, as the loop in Update would work it out (see Probe): `e` is the
// effect's own, nothing else of it is touched but the emitter it plays (its position and whether it is hidden). Nothing here
// writes what another effect reads. Left undone (the loop does it): an effect on a thing in no list (it asks the world where
// the army sees), an emitter that has run out, an effect on a unit whose model is not looked up yet.
void Effects::PlaceOne(const Frame& frame, Effect& e, Probe* out) const {
  Probe pr;
  *out = pr;
  if (e.unlisted || e.unlistedUnseen) return;
  const bool emitter = e.kind == Kind::Emitter;
  if (emitter) {
    pr.place = particles_->PlaceOf(e.handle);
    if (!particles_->RunningAt(pr.place)) return;
  }
  if (!e.attached) {
    // [fogwar] (one made at a thing's bone and left there: hidden while the army does not see that thing now)
    if (emitter && e.entity != kNone) {
      const auto unit = UnitFind(frame, e.entity);
      if (ListedWith(frame, e.entity, unit)) particles_->HideAt(pr.place, HiddenWith(frame, e.entity, unit));
    }
    pr.done = true;
    *out = pr;
    return;
  }
  Vec3 p;
  Quat q;
  bool here = false, hidden = false;
  if (e.entity != kNone) {
    const auto unit = UnitFind(frame, e.entity);
    if (unit != frame.units.end() && unit->id == e.entity) {
      hidden = !unit->Seen();
      if (frame.blueprints && unit->blueprint < frame.blueprints->size()) {
        const std::string& blueprint = (*frame.blueprints)[unit->blueprint];
        const bool riding = drawnMoves && drawnAt;  // [whitecaps] (a hull riding the waves is placed by the loop: see drawnMayAt)
        if ((e.bone >= 0 || riding) && !e.model && !blueprint.empty()) return;  // (its model is looked up by the loop, once)
        if (riding && (!drawnMayAt || drawnMayAt(blueprint, *unit, e.model))) return;
        const Vec3 unitPosition = V(unit->position);
        const Quat unitOrientation = Q(unit->orientation);
        if (cut.on && Cuttable(e)) {  // [gpudrive3] (small, far or off the picture: not placed; see Cut)
          // the unit's size (its model's bounds, half the diagonal) and what the effect adds: an emitter's particles a couple of
          // units, an engine's beam as long as it is; where the model is not known yet, a medium unit's
          float radius = 3.0f;
          if (e.model && e.model->ok) radius = 0.5f * Length((e.model->boundsMax - e.model->boundsMin) * e.model->scale);
          const float reach = emitter ? 2.0f : std::clamp(e.beamLength > -1e29f ? std::fabs(e.beamLength) : 4.0f, 2.0f, 30.0f);
          pr.pixels = PixelsOf(unitPosition, radius + reach, (unit->layer & 0x10) ? cut.margin : cut.marginGround);
          if (pr.pixels <= sizeLine_) {  // (0 is off the picture; the line is above 0 only while the count is over the budget)
            if (emitter) particles_->HideAt(pr.place, true);  // (its particles already out live on)
            pr.cut = pr.done = true;
            *out = pr;
            return;
          }
        }
        p = unitPosition;
        q = unitOrientation;
        if (e.bone >= 0) BonePlace(frame, *unit, e.model, e.bone, unitPosition, unitOrientation, &p, &q);
        here = true;
      }
    } else {
      here = AttachOther(frame, e.entity, e.bone, &p, &q);
      hidden = HiddenWith(frame, e.entity, unit);
    }
  }
  if (here) {
    e.position = p + Rotate(q, e.offset);
    e.orientation = q;
    e.everHere = true;
  } else if (e.kind == Kind::Beam && e.entity2 != kNone && !e.everHere) {
    here = true;  // (hung on a thing the frame never listed: it stands where it was made)
  }
  if (emitter) {
    particles_->MoveAt(pr.place, e.position, e.orientation);
    GiveWay(frame, e, pr.place);  // [instep]
    particles_->HideAt(pr.place, hidden);
  }
  pr.done = true;
  pr.here = here;
  pr.hidden = hidden;
  // [gpudrive3] (Cut on) a trail's move is its own work and touches no other trail (Ribbons::MoveTrail finds its trail by its
  // number, read-only, and appends to that trail alone), so with a battle's tens of thousands of them it is done here, where
  // the loop would do the same at the same place: `if (!hidden) MoveTrail(e.handle, e.position)`
  if (cut.on && e.kind == Kind::Trail && !hidden) {
    ribbons_->MoveTrail(e.handle, e.position);
    pr.moved = true;
  }
  *out = pr;
}

// [gpudrive] (MOHO64UI_CHECK_EFFECT_PLACES) What the pool worked out for an effect, compared bit for bit with what AttachPoint and
// Hidden give now, on this thread: the place it was set at, its orientation, whether it hangs on something the frame
// lists, whether that is hidden, the emitter's place. A count in the log now and then.
void Effects::CheckPlace(const Frame& frame, const Effect& e, const Probe& pr) {
  static uint64_t checked = 0, wrong = 0;
  bool bad = false;
  if (e.attached) {
    Vec3 p;
    Quat q;
    const Model* model = e.model;
    const bool here = AttachPoint(frame, e.entity, e.bone, &p, &q, &model);
    if (here) {
      const Vec3 want = p + Rotate(q, e.offset);
      bad = bad || !pr.here || std::memcmp(&want, &e.position, sizeof want) != 0 || std::memcmp(&q, &e.orientation, sizeof q) != 0;
    }
    bad = bad || pr.hidden != Hidden(frame, e.entity);
  } else {
    bad = bad || pr.hidden || pr.here;
  }
  if (e.kind == Kind::Emitter) bad = bad || pr.place != particles_->PlaceOf(e.handle);
  ++checked;
  if (bad) ++wrong;
  if (checked % 200000 == 0)
    printf("render: effects placed on the pool check: %llu effects compared with AttachPoint's and Hidden's own answers, %llu different\n",
           static_cast<unsigned long long>(checked), static_cast<unsigned long long>(wrong));
}

// [gpudrive] Every effect's PlaceOne, in pieces on the Jobs pool (nothing when there are few). The effects on a hull that the
// lifted waves may move are left to the loop (PlaceOne, Effects::drawnMayAt: the drawn place of a hull is the ocean's to work
// out, from the frame's thread alone). MOHO64UI_NO_EFFECT_POOL: always as before.
void Effects::PlaceOnPool(const Frame& frame) {
  const size_t count = placed_.size();
  probes_.assign(count, Probe());
  static const bool off = std::getenv("MOHO64UI_NO_EFFECT_POOL") != nullptr;
  constexpr size_t kLeast = 192, kPiece = 96;
  if (off || count < kLeast || (drawnMoves && drawnAt && !drawnMayAt)) return;
  Jobs::Shared().Run(static_cast<int>((count + kPiece - 1) / kPiece), [&](int k) {
    const size_t end = std::min(count, static_cast<size_t>(k + 1) * kPiece);
    for (size_t i = static_cast<size_t>(k) * kPiece; i < end; ++i) PlaceOne(frame, *placed_[i], &probes_[i]);
  });
}

void Effects::Update(double tick, const Frame& frame) {
  const auto t0 = std::chrono::steady_clock::now();
  // [supcom-fork] (G3: 50,000 units; effects.h, UnitAt) the frame's units' ids, for as long as this runs
  static const bool idsOff = std::getenv("MOHO64UI_NO_EFFECT_IDS") != nullptr;
  struct IdsHeld {
    const Frame** of;
    bool* kept;
    ~IdsHeld() { *of = nullptr, *kept = false; }
  } idsHeld{&unitIdsOf_, &unitAtKept_};
  unitAtKept_ = false;
  if (!idsOff) {
    unitIds_.resize(frame.units.size());
    for (size_t i = 0; i < frame.units.size(); ++i) unitIds_[i] = frame.units[i].id;
    unitIdsOf_ = &frame;
  }
  // (measuring only, MOHO64UI_RENDER_SIDEPARTS with MOHO64UI_RENDER_PARTS: this in its parts)
  static const bool parts = std::getenv("MOHO64UI_RENDER_SIDEPARTS") != nullptr;
  const char* outerPart = CpuTimes::Current();
  if (parts) CpuTimes::Part("effects: the frame's lists");
  projectileAt_.clear();
  beamAt_.clear();
  shotGlow_.clear();
  shotLights = 0;
  entityAt_.clear();
  for (uint32_t i = 0; i < frame.entities.size(); ++i) entityAt_[frame.entities[i].id] = i;
  for (uint32_t i = 0; i < frame.projectiles.size(); ++i) projectileAt_[frame.projectiles[i].id] = i;
  for (uint32_t i = 0; i < frame.beams.size(); ++i) beamAt_[frame.beams[i].id] = i;
  if (VolfxLog* log = VolfxLog::Get()) log->SeeShots(frame);  // (MOHO64_DEBUG_VOLFX: an impact's shot, once it is gone)
  if (build_ && build_->On()) build_->TakeSites(frame, models_);  // (buildfx: the units under construction)

  if (!held_.empty() || !heldLater_.empty()) ReleaseHeld();  // [heldworld] (the world is shown again)
  if (drawnMoves && drawnAhead) {  // [bobahead] (the hulls on the waves, all at once on the pool: the events and the loop below ask for them)
    if (parts) CpuTimes::Part("effects: the hulls on the waves, on the pool");
    drawnAhead(frame);
  }
  if (parts) CpuTimes::Part("effects: the beat's events applied");
  while (!pending_.empty() && static_cast<double>(pending_.front().tick) <= tick) {
    FrameEffectEvent& event = pending_.front();
    // when the game has run ahead: what began long ago and does not hang on anything is over, or
    // would only now throw out all it should have thrown over that time
    // ([heldworld] but not one a hold kept, ReleaseHeld: it has let go of those with nothing left to show, and the
    // particles make up no more than an emitter's last 24 ticks)
    bool stale = event.kind == FrameEffectEvent::Create && tick - static_cast<double>(event.tick) > 100 && !event.replayed &&
                 (event.name == "CreateEmitterAtBone" || event.name == "CreateEmitterAtEntity");
    // [stalelast] (the review of 2026-11-09, effects 10) ... but only what IS over: an emitter left at a place whose
    // blueprint never ends (a lasting fire or smoke, a structure's lamps and ambient effects made at one of its bones)
    // is still burning however long ago it began, and one with a long life may have time left. They were dropped with
    // the rest whenever the picture's clock jumped more than ten seconds past them (a replay's jump forward, the first
    // frame after a long load or hitch) and stayed missing until their Destroy. Such a one is started as no news (as
    // a hold's are, ReleaseHeld): without its flash, and the particles make up no more than its last 24 ticks.
    if (stale && keepLastingStale) {
      const float shows = particles_->ShowsFor(event.blueprint);  // (ticks; under 0: until it is stopped)
      if (shows < 0 || tick - static_cast<double>(event.tick) <= static_cast<double>(shows)) {
        stale = false;
        event.replayed = true;
        ++staleKept;
      }
    }
    if (!stale) {
      Apply(event, frame);
      Remember(std::move(event));  // [devicelost] (what it made that lasts, for a world made anew: Keep)
    }
    pending_.pop_front();
  }

  unlistedHidden = 0;  // [fogbeam]
  if (parts) CpuTimes::Part("effects: each effect placed");
  if (parts) {  // (measuring only: how many effects there are, of which kinds; in the log now and then)
    static uint64_t calls = 0;
    if (++calls % 600 == 0) {
      size_t emitters = 0, trails = 0, beams = 0, attached = 0, onUnits = 0;
      for (const auto& [id, e] : effects_) {
        emitters += e.kind == Kind::Emitter, trails += e.kind == Kind::Trail, beams += e.kind == Kind::Beam || e.kind == Kind::TextureBeam;
        attached += e.attached;
        if (e.attached && e.entity != kNone) {
          const auto unit = UnitAt(frame, e.entity);
          onUnits += unit != frame.units.end() && unit->id == e.entity;
        }
      }
      printf("render: effects: %zu live (%zu emitters, %zu trails, %zu beams), %zu attached, %zu of them on units; %zu projectiles, %zu entities, %zu units\n",
             effects_.size(), emitters, trails, beams, attached, onUnits, frame.projectiles.size(), frame.entities.size(), frame.units.size());
      if (cut.on)  // [gpudrive3]
        printf("render: effects budget (the frame before): %d on the picture of the ones that may be cut, %d cut off the picture or by the line of the one before, %d cut by the budget of %d, %d kept in full (size line %.3f pixels); ribbons laid: %d trails (%d left out), %d beams (%d left out)\n",
               cutOnPicture, cutSmall, cutOver, cut.budget, cutKept, sizeLine_, ribbons_->laidTrails, ribbons_->cutTrails, ribbons_->laidBeams, ribbons_->cutBeams);
    }
  }
  // [gpudrive] the effects in the order the loop takes them, their places worked out on the pool (PlaceOnPool); what is left to
  // this loop is what must keep its order
  placed_.clear();
  placedIds_.clear();
  for (auto& entry : effects_) {
    placedIds_.push_back(entry.first);
    placed_.push_back(&entry.second);
  }
  if (parts) CpuTimes::Part("effects: placed on the pool");
  PlaceOnPool(frame);
  if (parts) CpuTimes::Part("effects: each effect placed");
  // [gpudrive3] (Cut) of what the pool did not cut for its size, the `budget` largest on the screen stay, the rest are cut below:
  // the pixel size of the budget's last one is the line (what is at or under it goes)
  float overLine = -1;
  cutSmall = cutOver = cutKept = cutOnPicture = 0;
  if (!cut.on) sizeLine_ = 0;
  if (cut.on) {
    // (the ones on the picture, those the line of the frame before cut included: they have their size too)
    cutPixels_.clear();
    for (const Probe& pr : probes_)
      if (pr.pixels > 0) cutPixels_.push_back(pr.pixels);
    cutOnPicture = static_cast<int>(cutPixels_.size());
    float line = 0;
    if (cut.budget > 0 && cutPixels_.size() > static_cast<size_t>(cut.budget)) {
      std::nth_element(cutPixels_.begin(), cutPixels_.begin() + cut.budget, cutPixels_.end(), std::greater<float>());
      overLine = line = cutPixels_[static_cast<size_t>(cut.budget)];
    }
    sizeLine_ = line;  // (the next frame's PlaceOne cuts by it: 0 while the count is under the budget)
  }
  static const bool checkPlaces = std::getenv("MOHO64UI_CHECK_EFFECT_PLACES") != nullptr;
  for (size_t at = 0; at < placed_.size(); ++at) {
    Effect& e = *placed_[at];
    const Probe& pr = probes_[at];
    if (cut.on && (pr.cut || pr.pixels >= 0)) {  // [gpudrive3] (Cut: this one hangs on a unit and may be cut)
      if (pr.cut) {
        ++cutSmall;
        continue;
      }
      if (pr.pixels <= overLine) {
        if (e.kind == Kind::Emitter) particles_->HideAt(pr.place, true);
        ++cutOver;
        continue;
      }
      ++cutKept;
    }
    bool here = false;  // is what it hangs on in this frame
    if (pr.done) {
      here = pr.here;  // (e.position and the emitter's are set)
      if (checkPlaces) CheckPlace(frame, e, pr);
    } else if (e.attached) {
      Vec3 p;
      Quat q;
      here = AttachPoint(frame, e.entity, e.bone, &p, &q, &e.model);
      if (here) {
        e.position = p + Rotate(q, e.offset);
        e.orientation = q;
        e.everHere = true;
      } else if (e.kind == Kind::Beam && e.entity2 != kNone && !e.everHere) {
        here = true;  // (hung on a thing the frame never listed: it stands where it was made)
      }
    }
    // [fogbeam] (a beam or a trail on a thing in no list: by what the army sees of its place now, where the world can say;
    // once the thing is in a list, by the thing, as any other. An emitter on such a thing stays by the place's answer
    // when it was made, as before.)
    if (e.unlisted) {
      if (Listed(frame, e.entity)) e.unlisted = e.unlistedUnseen = false;
      else if (seenAt && e.kind != Kind::Emitter) e.unlistedUnseen = !seenAt(e.position);
    }
    // what hangs on something the army the picture is for does not see is not shown
    // ([fogbeam] also one on a beam or on a script's entity without a mesh, which AttachPoint may not place)
    const bool hidden = pr.done ? pr.hidden : e.attached && (Hidden(frame, e.entity) || (e.unlistedUnseen && !Listed(frame, e.entity)));
    if (hidden && e.unlistedUnseen) ++unlistedHidden;
    switch (e.kind) {
      case Kind::Emitter: {
        // ([supcom-fork] G3: the emitter found once for Running, Move and Hide below: Particles::PlaceOf; [gpudrive] on the
        // pool, with the move and the hiding, for a running one)
        const int place = pr.done ? pr.place : particles_->PlaceOf(e.handle);
        // one that is not attached and has run out is forgotten (the particle system has ended it)
        if (!pr.done && !particles_->RunningAt(place)) {
          End(placedIds_[at]);
          continue;
        }
        // [fogwar] (one made at a thing's bone and left there: hidden while the army does not see that thing now, as long
        // as the thing is in the frame; its particles already out live on)
        if (!pr.done && !e.attached && e.entity != kNone && Listed(frame, e.entity)) particles_->HideAt(place, Hidden(frame, e.entity));
        if (e.attached) {
          if (!pr.done) {
            particles_->MoveAt(place, e.position, e.orientation);
            GiveWay(frame, e, place);  // [instep]
            particles_->HideAt(place, hidden);
          }
          if (!e.shotAsked && projectileAt_.count(e.entity)) e.shotAsked = true, particles_->OnShot(e.handle);  // [shotday]
          // (a glow on a shot in flight: it lights what it passes)
          if (here && !hidden && shotLight > 0) {
            auto shot = projectileAt_.find(e.entity);
            if (shot != projectileAt_.end()) {
              if (e.glows < 0) {  // (once: whether it glows, and in which colour)
                std::string ramp;
                float unused = 1;
                e.glows = particles_->Glows(e.handle, &ramp, &unused) ? 1 : 0;
                if (e.glows) e.glowColor = lights_->RampGlow(ramp);
              }
              if (e.glows) {
                ShotGlow& g = shotGlow_[shot->second];
                const Vec3 c = e.glowColor;
                if (c.x + c.y + c.z > g.color.x + g.color.y + g.color.z) g.color = c;
                g.scale = std::max(g.scale, particles_->ScaleOf(e.handle));
                ++g.count;
              }
            }
          }
        }
        break;
      }
      case Kind::Trail:
        if (TrailsMeasuredForTests()) NoteTrailFrameForTests(e.handle, here, hidden);  // [trails] (tests)
        if (!hidden && !pr.moved) ribbons_->MoveTrail(e.handle, e.position);
        if (!e.shotAsked && projectileAt_.count(e.entity)) e.shotAsked = true, ribbons_->OnShot(e.handle);  // [shotday]
        if (here && !hidden && shotLight > 0) {  // (a glowing trail's head lights as a glow does)
          auto shot = projectileAt_.find(e.entity);
          if (shot != projectileAt_.end()) {
            if (e.glows < 0 || e.glowTracers != ribbons_->tracers) {  // (once, and again when tracers are switched)
              std::string ramp;
              Vec3 own;
              e.glows = ribbons_->Glows(e.blueprint, &ramp, &own, e.faction) ? 1 : 0;
              if (e.glows) e.glowColor = ramp.empty() ? own : lights_->RampGlow(ramp);  // (a tracer says its colour itself)
              e.glowTracers = ribbons_->tracers;
            }
            if (e.glows) {
              ShotGlow& g = shotGlow_[shot->second];
              const Vec3 c = e.glowColor;
              if (c.x + c.y + c.z > g.color.x + g.color.y + g.color.z) g.color = c;
              ++g.count;
            }
          }
        }
        break;
      case Kind::Beam:
      case Kind::TextureBeam: {
        if (!here || hidden) break;  // made but not yet put anywhere, or its weapon's beam is off, or not seen
        Vec3 end;
        Quat unused;
        // between two things; with the second one gone the original falls back to the form on one thing
        if (e.entity2 != kNone && AttachPoint(frame, e.entity2, e.bone2, &end, &unused)) {
          e.everEnd = true;
        } else if (e.entity2 != kNone && !e.everEnd && e.hasEnd) {
          end = e.end;  // (its far end is a thing the frame never lists: it stands where the simulation said)
        } else if (e.entity2 != kNone && !e.everEnd) {
          break;  // (... and where that is was not said)
        } else if (beamAt_.count(e.entity)) {
          // on a weapon's beam: from where it is to where the simulation's beam ends this beat (the
          // beam entity's own turn is not the way it shoots: a Galactic Colossus's laser was drawn
          // straight south, away from what it hit)
          const FrameBeam& b = frame.beams[beamAt_[e.entity]];
          end = Vec3{b.end[0], b.end[1], b.end[2]};
        } else {
          // on one thing: along the way that thing faces, as long as the blueprint (or the call) says
          const Vec3 forward = Rotate(e.orientation, {0, 0, 1});
          if (e.kind == Kind::Beam) {
            // (unitsfx) an engine's exhaust while the real exhausts are on: a plume (exhausts.h) in place of the band
            if (exhausts_ && exhausts_->On() && !e.original && exhausts_->Takes(e.blueprint, e.faction, ribbons_->remastered)) {
              Vec3 origin = e.position;
              Quat turn;
              AttachPoint(frame, e.entity, -1, &origin, &turn);
              exhausts_->Add((static_cast<uint64_t>(e.entity) << 32) | static_cast<uint32_t>(e.bone + 1), e.blueprint, e.faction, ribbons_->remastered,
                             e.position, forward, e.beamLength, e.beamThickness, origin);
              break;
            }
            ribbons_->BeamAlong(e.blueprint, e.position, forward, e.faction);
            break;
          }
          end = e.position + forward * e.length;
        }
        if (e.kind == Kind::Beam) ribbons_->Beam(e.blueprint, e.position, end, e.faction);
        else ribbons_->TextureBeam(e.blueprint, e.position, end, e.halfWidth);
        // (buildfx) a build beam, for the remastered build look's light and sparks where it meets what it builds
        if (e.buildBeam && !e.original && build_ && build_->On()) {
          std::string unusedRamp;
          Vec3 glow{0, 0, 0};
          if (!ribbons_->Glows(e.blueprint, &unusedRamp, &glow, e.faction)) glow = Vec3{0, 0, 0};
          build_->AddBeam(e.position, end, e.faction, glow, (static_cast<uint64_t>(e.entity) << 32) ^ e.entity2 ^ (static_cast<uint64_t>(e.bone + 1) << 24));
        }
        // a weapon's beam lights the ground it runs over and, more, what it hits
        if (e.kind == Kind::Beam && shotLight > 0 && beamAt_.count(e.entity)) {
          std::string unusedRamp;
          Vec3 color{1, 1, 1};
          if (ribbons_->Glows(e.blueprint, &unusedRamp, &color, e.faction)) {
            const Vec3 light = color * (1.4f * shotLight * lights_->night * lights_->ByDay(shotLightByDay));  // [shotday]
            const float length = Length(end - e.position);
            const int steps = std::min(static_cast<int>(length / 5), 8);
            for (int k = 1; k <= steps; ++k)
              lights_->Add(e.position + (end - e.position) * (static_cast<float>(k) / static_cast<float>(steps + 1)), 4.5f, light * 0.3f);
            lights_->Add(end + Vec3{0, 0.3f, 0}, 5.5f, light);
            shotLights += steps + 1;
          }
        }
        break;
      }
    }
  }
  if (parts) CpuTimes::Part(outerPart);
  // the shots in flight that glow: one light each, in its glow's colour (at most 400 lights a frame).
  // Only what flies: the slices of light the UEF builds with are "projectiles" too, dozens standing
  // in one place, and would pile their lights on a building site until it is white. And of shots
  // flying close together (a salvo) one light to a pace of ground, the others' being the same light.
  shotCells_.clear();
  for (const auto& g : shotGlow_) {
    if (shotLights >= 400 || g.first >= frame.projectiles.size()) break;
    const FrameProjectile& p = frame.projectiles[g.first];
    if (p.velocity[0] * p.velocity[0] + p.velocity[1] * p.velocity[1] + p.velocity[2] * p.velocity[2] < 1) continue;
    const uint64_t cell = (static_cast<uint64_t>(static_cast<uint32_t>(static_cast<int32_t>(std::floor(p.position[0] / 3.0f)))) << 32) |
                          static_cast<uint32_t>(static_cast<int32_t>(std::floor(p.position[2] / 3.0f)));
    if (!shotCells_.insert(cell).second) continue;
    const float most = std::max({g.second.color.x, g.second.color.y, g.second.color.z, 1e-3f});
    if (most < 0.02f) continue;
    // (as bright as its colour is strong, in the colour's own hue)
    const Vec3 tint = g.second.color * (std::min(most * 3, 1.0f) / most);
    // (it reaches six paces: a shot skimming the ground lays a clear patch under it, one flying
    // four paces up a faint one, one high in its arc none)
    lights_->Add(V(p.position), 6.0f * std::clamp(g.second.scale, 0.8f, 2.0f), tint * (1.1f * shotLight * lights_->night * lights_->ByDay(shotLightByDay)));  // [shotday]
    ++shotLights;
  }
  live = static_cast<int>(effects_.size());
  const float ms = std::chrono::duration<float, std::milli>(std::chrono::steady_clock::now() - t0).count();
  cpuMs = cpuMs == 0 ? ms : cpuMs * 0.95f + ms * 0.05f;
}

}  // namespace render
