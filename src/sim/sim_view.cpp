#include "sim/sim_view.h"
#include "core/sim_heap.h"

#include <algorithm>
#include <atomic>   // [par2] (PropEvents' counts)
#include <chrono>
#include <cmath>
#include <cstdio>   // [par2]
#include <cstring>
#include <cstdlib>        // [supcom-fork] (MOHO64_CHECK_POSES)
#include <functional>     // [supcom-fork] (UnitPoses' rest poses)
#include <unordered_map>  // [supcom-fork]

#include "core/log.h"
#include "core/workers.h"  // [supcom-fork] (UnitViews', UnitPoses' workers)

#include "sim/ai_brain.h"
#include "sim/blueprints.h"
#include "sim/build.h"
#include "sim/combat.h"
#include "sim/commands.h"
#include "sim/intel.h"
#include "sim/script_bits.h"
#include "sim/sim.h"
#include "sim/transport.h"
#include "sim/skeleton.h"
#include "sim/units.h"
#include "sim/vecmath.h"

namespace moho {

std::vector<ArmyView> ArmyViews(const Sim& sim) {
  std::vector<ArmyView> out;
  for (const auto& a : sim.armies()) {
    ArmyView v;
    v.index = a->index;
    v.name = a->name;
    v.nickname = a->nickname;
    v.faction = a->faction;
    v.human = a->human;
    v.sources = a->sources;  // [online4] (PR-86)
    v.civilian = a->civilian;
    v.outOfGame = a->outOfGame;
    v.showScore = a->showScore;
    v.armyColor = a->armyColor;
    v.playerColor = a->playerColor;
    for (int i = 0; i < 3; ++i) v.rgb[i] = a->rgb[i];
    v.alliance = a->alliance;
    v.start[0] = a->startX;
    v.start[1] = a->startZ;
    NoRushOf(sim, a->index - 1, &v.noRushTicks, &v.noRushRadius, &v.noRushOffset[0], &v.noRushOffset[1]);
    out.push_back(std::move(v));
  }
  return out;
}

EconomyTotals EconomyTotalsOf(const Sim& sim, int army) {
  EconomyTotals t;
  if (army < 1 || army > static_cast<int>(sim.armies().size())) return t;
  const ArmyEconomy& e = sim.armies()[army - 1]->econ;
  for (int i = 0; i < 2; ++i) {
    t.income[i] = e.incomeStat[i];
    t.lastUseRequested[i] = e.requested[i];
    t.lastUseActual[i] = e.usage[i];
    t.stored[i] = e.stored[i];
    t.maxStorage[i] = static_cast<float>(e.MaxStorage(i, sim.ReforgedRules()));  // [engine] (batch 2, E14)
    t.reclaimed[i] = e.reclaimed[i];
  }
  return t;
}

// The unit's caps without the sim's Lua (ui request 26): its own when a script changed them (u+0x488 / +0x48c),
// else its blueprint's as CopyToSim read them; the same numbers LiveCommandCaps / UnitToggleCaps give.
// [supcom-fork] (UnitViews, UnitPoses) from this many units, their views and poses are made on the pool's workers
constexpr size_t kParallelViews = 2048;

static uint32_t ViewCommandCaps(const Unit* u) {
  if (u->commandCaps >= 0) return static_cast<uint32_t>(u->commandCaps);
  return u->blueprint ? u->blueprint->commandCaps : 0;
}
static uint32_t ViewToggleCaps(const Unit* u) {
  if (u->toggleCaps >= 0) return static_cast<uint32_t>(u->toggleCaps);
  return u->blueprint ? u->blueprint->toggleCaps : 0;
}

void UnitViews(const Sim& sim, std::vector<UnitView>* out, WorkerPool* pool) {
  // [supcom-fork] The views already in `out` are filled again in place, every field set whatever it held, so that a
  // caller who keeps its vector from beat to beat (the interface's RefreshUserUnits, the picture's copy) no longer
  // makes each view's strings and lists anew (2026-11-29, G3: at 50,000 units the interface's views took 19.5 ms of
  // each beat). A fresh vector gets the same views as before.
  size_t n = 0;
  out->reserve(sim.units().size());
  // (who carries a shield: the shield entity is attached to its owner)
  std::vector<uint32_t> shielded;
  for (const ShieldEntity* s : sim.shields)
    if (!s->destroyQueued && s->attachParent) shielded.push_back(s->attachParent);
  std::sort(shielded.begin(), shielded.end());
  // (what hangs on whom: units on their parent, script entities and shields on theirs)
  std::vector<uint32_t> parents;
  for (const Unit* u : sim.units())
    if (!u->destroyQueued && u->parentId) parents.push_back(u->parentId);
  for (const Entity* e : sim.scriptEntities)
    if (!e->destroyQueued && e->attachParent) parents.push_back(e->attachParent);
  for (const ShieldEntity* s : sim.shields)
    if (!s->destroyQueued && s->attachParent) parents.push_back(s->attachParent);
  std::sort(parents.begin(), parents.end());
  // (the units on each parent, in attach order: the original's children list, Sim::NextAttachSeq)
  struct Kid {
    uint32_t parent;
    uint64_t seq;
    uint32_t id;
  };
  std::vector<Kid> kids;
  for (const Unit* u : sim.units())
    if (!u->destroyQueued && u->parentId) kids.push_back({u->parentId, u->attachSeq, u->id});
  std::sort(kids.begin(), kids.end(), [](const Kid& a, const Kid& b) {
    return a.parent != b.parent ? a.parent < b.parent : a.seq < b.seq;
  });
  auto idOf = [&](uint32_t ref) {
    const Entity* t = ref ? sim.FindEntity(ref) : nullptr;
    return t ? t->id : 0xffffffffu;
  };
  auto layerBits = [](const std::string& l) {
    if (l == "Land") return 1;
    if (l == "Seabed") return 2;
    if (l == "Sub") return 4;
    if (l == "Water") return 8;
    if (l == "Air") return 16;
    if (l == "Orbit") return 32;
    return 0;
  };
  // ([supcom-fork] G3: 50,000 units) each unit's view in its own place in `out`, in the units' order: with a pool and many
  // units, on its workers (each reads the simulation and writes its own view alone); the same list either way
  std::vector<const Unit*> live;
  live.reserve(sim.units().size());
  for (const Unit* u : sim.units())
    if (!u->destroyQueued) live.push_back(u);
  while (out->size() < live.size()) out->emplace_back();
  n = live.size();
  auto fill = [&](const Unit* u, UnitView& v) {
    v.layer = layerBits(u->layer);
    v.attached = u->parentId != 0;
    v.aircraft = u->motion.bp && u->motion.bp->motionType == kMotionAir;  // [docked]
    {
      const uint32_t me = EntityRef(u);
      auto r = std::equal_range(parents.begin(), parents.end(), me);
      v.attachedCount = static_cast<int>(r.second - r.first);
      auto k = std::lower_bound(kids.begin(), kids.end(), me, [](const Kid& a, uint32_t p) { return a.parent < p; });
      v.attachedUnits.clear();
      for (; k != kids.end() && k->parent == me; ++k) v.attachedUnits.push_back(k->id);
    }
    v.parent = idOf(u->parentId);
    v.creator = idOf(u->creatorId);
    v.hasShield = std::binary_search(shielded.begin(), shielded.end(), EntityRef(u));
    v.shieldRatio = u->shieldRatio;
    for (int i = 0; i < 8; ++i) v.intel[i] = u->intelAttr[i];
    {  // [supcom-fork] (sim_view.h stealthOn)
      const EntityIntel* ei = u->intel.get();
      v.stealthOn = !ei ? 0 : static_cast<uint8_t>((ei->has[12] && ei->on[12] ? 1 : 0) | (ei->has[13] && ei->on[13] ? 2 : 0) |
                                                   (ei->has[11] && ei->on[11] ? 4 : 0));
    }
    v.id = u->id;
    if (u->blueprint) v.blueprint = u->blueprint->id;
    else v.blueprint.clear();
    v.army = u->army ? u->army->index : 0;
    v.position[0] = u->position.x;
    v.position[1] = u->position.y;
    v.position[2] = u->position.z;
    v.orientation[0] = u->orientation.x;
    v.orientation[1] = u->orientation.y;
    v.orientation[2] = u->orientation.z;
    v.orientation[3] = u->orientation.w;
    v.health = u->health;
    v.maxHealth = u->maxHealth;
    v.fractionComplete = u->fractionComplete;
    v.workProgress = u->workProgress;
    v.dead = u->dead;
    v.beingBuilt = u->beingBuilt;
    v.selectable = u->unitStates.Has(US("UnSelectable")) == 0;
    v.paused = u->paused;
    v.refreshUI = u->refreshUISynced;
    v.queueLength = static_cast<int>(u->commands.size());
    v.headCommand = u->commands.empty() ? -1 : static_cast<int>(u->commands.front()->type);
    v.commandCaps = ViewCommandCaps(u);
    v.toggleCaps = ViewToggleCaps(u);
    v.scriptBits = u->scriptBits;
    v.mesh = u->mesh;
    v.customName = u->customName;
    for (int k = 0; k < 2; ++k) {
      v.scrollPrev[k] = u->scrollPrev[k];
      v.scroll[k] = u->scroll[k];
    }
    // ui request 37: the weapons as Unit::Sync 0x6abcc0 copies them (WeaponView in sim/sim_view.h)
    v.categoryIndex = u->blueprint ? u->blueprint->entityIndex : -1;
    v.autoSurfaceMode = u->autoSurfaceMode;
    v.weapons.resize(u->weapons.size());
    if (!u->weapons.empty()) {
      for (size_t i = 0; i < u->weapons.size(); ++i) {
        const UnitWeapon* w = u->weapons[i];
        WeaponView& wv = v.weapons[i];
        wv = WeaponView{};  // (a view filled again: its weapon's fields from their defaults, as a new one's)
        wv.layerCaps = w->layerCaps;
        // (0x6ac067 / 0x6ac081: the override unless 0 > it; the blueprint's when it is below 0)
        if (w->bp) {
          wv.minRadius = w->ovMinRadius < 0 ? w->bp->minRadius : w->ovMinRadius;
          wv.maxRadius = w->ovMaxRadius < 0 ? w->bp->maxRadius : w->ovMaxRadius;
        }
        wv.disallow = w->disallowSet;
        wv.onlyAllow = w->onlyAllowSet;
        wv.enabled = w->enabled;
      }
    }
  };
  if (pool && pool->Threads() > 1 && live.size() >= kParallelViews) {
    pool->ParallelFor("views: units", live.size(), 256, [&](size_t b, size_t e, int) {
      simheap::Scope host(false);  // (replayseek2: the views are the host's, not the sim's: their lists must not be made in the block)
      for (size_t i = b; i < e; ++i) fill(live[i], (*out)[i]);
    });
  } else {
    for (size_t i = 0; i < live.size(); ++i) fill(live[i], (*out)[i]);
  }
  out->resize(n);  // (views left over from a beat with more units go)
}

bool CategorySetHas(const Sim& sim, int set, int categoryIndex) {
  if (set < 0 || static_cast<size_t>(set) >= sim.categorySets.size() || categoryIndex < 0) return false;
  const std::vector<uint64_t>& words = sim.categorySets[static_cast<size_t>(set)];
  const size_t w = static_cast<size_t>(categoryIndex) >> 6;
  return w < words.size() && ((words[w] >> (categoryIndex & 63)) & 1);
}

void CategorySets(const Sim& sim, size_t from, std::vector<std::vector<uint64_t>>* out) {
  for (size_t i = from; i < sim.categorySets.size(); ++i) out->push_back(sim.categorySets[i]);
}

int CategoryIndexOf(const Sim& sim, const std::string& blueprintId) {
  const BlueprintInfo* bp = sim.blueprints().Find(blueprintId);
  return bp ? bp->entityIndex : -1;
}

void EntityViews(const Sim& sim, std::vector<EntityView>* out) {
  out->clear();
  for (const Entity* e : sim.scriptEntities) {
    if (e->destroyQueued || e->mesh.empty()) continue;
    EntityView v;
    v.id = e->id;
    v.shield = e->kind == Entity::Kind::Shield;
    v.mesh = e->mesh;
    v.army = e->army ? e->army->index : 0;
    v.position[0] = e->position.x;
    v.position[1] = e->position.y;
    v.position[2] = e->position.z;
    v.orientation[0] = e->orientation.x;
    v.orientation[1] = e->orientation.y;
    v.orientation[2] = e->orientation.z;
    v.orientation[3] = e->orientation.w;
    for (int i = 0; i < 3; ++i) v.scale[i] = e->scale[i];
    v.drawScale = e->drawScale;
    if (e->attachParent)
      if (const Entity* p = sim.FindEntity(e->attachParent)) {
        v.parent = p->id;
        v.parentBone = e->attachBone;
      }
    v.vizFocus = e->viz[0];
    v.vizAllies = e->viz[1];
    v.vizEnemies = e->viz[2];
    v.vizNeutrals = e->viz[3];
    out->push_back(std::move(v));
  }
}

void VisionCasters(const Sim& sim, std::vector<VisionCasterView>* out) {
  out->clear();
  for (const Entity* e : sim.scriptEntities) {
    const uint32_t word = e->intelAttr[0];  // Vision (EntityAttributes +0x128 word 0)
    if (e->destroyQueued || (word & 0x7fffffffu) == 0) continue;
    VisionCasterView v;
    v.id = e->id;
    v.army = e->army ? e->army->index : 0;
    v.position[0] = e->position.x;
    v.position[1] = e->position.y;
    v.position[2] = e->position.z;
    v.radius = static_cast<float>(word & 0x7fffffffu);
    v.enabled = (word & 0x80000000u) != 0;
    out->push_back(v);
  }
}

// [par2] A piece's switch, read once at its first use: "0" off (the code as it was), "check" the old result made beside
// the new one and the program stopped at the first difference, anything else and unset: on.
namespace {
constexpr int kPieceOff = 0, kPieceOn = 1, kPieceCheck = 2;
int PieceMode(const char* name) {
  const char* v = std::getenv(name);
  if (!v || !*v) return kPieceOn;
  if (!std::strcmp(v, "0")) return kPieceOff;
  if (!std::strcmp(v, "check")) return kPieceCheck;
  return kPieceOn;
}

// PropEvents' look at one prop, in three parts (the loop's body as it was): is it as the host was last told; the event
// that tells it; what was told kept in the prop.
inline bool PropAsTold(const Prop* p) {
  return p->viewSent && p->viewPos.x == p->position.x && p->viewPos.y == p->position.y &&
         p->viewPos.z == p->position.z && p->viewOri.x == p->orientation.x &&
         p->viewOri.y == p->orientation.y && p->viewOri.z == p->orientation.z &&
         p->viewOri.w == p->orientation.w && p->viewScale[0] == p->scale[0] &&
         p->viewScale[1] == p->scale[1] && p->viewScale[2] == p->scale[2] &&
         p->viewScale[3] == p->drawScale && p->viewMesh == p->mesh;
}
inline void FillPropEvent(const Prop* p, PropEvent* ev) {
  ev->kind = p->viewSent ? PropEvent::Change : PropEvent::Create;
  ev->id = p->id;
  ev->mapIndex = p->mapIndex;
  if (p->blueprint) ev->blueprint = p->blueprint->id;
  ev->mesh = p->mesh;
  ev->position[0] = p->position.x;
  ev->position[1] = p->position.y;
  ev->position[2] = p->position.z;
  ev->orientation[0] = p->orientation.x;
  ev->orientation[1] = p->orientation.y;
  ev->orientation[2] = p->orientation.z;
  ev->orientation[3] = p->orientation.w;
  for (int i = 0; i < 3; ++i) ev->scale[i] = p->scale[i];
  ev->drawScale = p->drawScale;
}
inline void KeepPropTold(Prop* p) {
  p->viewSent = true;
  p->viewPos = p->position;
  p->viewOri = p->orientation;
  for (int i = 0; i < 3; ++i) p->viewScale[i] = p->scale[i];
  p->viewScale[3] = p->drawScale;
  {
    simheap::Scope dom(simheap::Contains(p));  // (the prop's own memory: the host's call must not make a part of it outside the block)
    p->viewMesh = p->mesh;
  }
}
// One prop of the walk. True: it was not as told, its event is in `out`.
inline bool TellProp(Prop* p, std::vector<PropEvent>* out) {
  if (p->destroyQueued) return false;
  if (PropAsTold(p)) return false;
  PropEvent ev;
  FillPropEvent(p, &ev);
  out->push_back(std::move(ev));
  KeepPropTold(p);
  return true;
}
bool SamePropEvent(const PropEvent& a, const PropEvent& b) {
  return a.kind == b.kind && a.id == b.id && a.mapIndex == b.mapIndex && a.blueprint == b.blueprint && a.mesh == b.mesh &&
         std::memcmp(a.position, b.position, sizeof a.position) == 0 &&
         std::memcmp(a.orientation, b.orientation, sizeof a.orientation) == 0 &&
         std::memcmp(a.scale, b.scale, sizeof a.scale) == 0 && std::memcmp(&a.drawScale, &b.drawScale, sizeof a.drawScale) == 0;
}

// [par2 PIC1] what the touched list did, for the log (every simulation of the program together; counts only)
struct PropsToldCounts {
  std::atomic<uint64_t> beats{0}, fullWalks{0}, noted{0}, window{0}, events{0}, missed{0}, unordered{0};
  std::atomic<uint64_t> checkedBeats{0}, checkedProps{0}, checkedEvents{0};
  bool check = false;
  void Line(const char* when) const {
    char checked[160] = "";
    if (check)
      std::snprintf(checked, sizeof checked, "; MOHO64UI_PROPS_TOUCHED=check: %llu props compared in %llu beats, %llu events, all equal",
                    static_cast<unsigned long long>(checkedProps.load()), static_cast<unsigned long long>(checkedBeats.load()),
                    static_cast<unsigned long long>(checkedEvents.load()));
    Logf(LogLevel::Info,
         "moho64: props told when touched (%s): %llu beats by the list (%llu props noted, %llu in the window, %llu events), %llu walks of "
         "every prop, %llu props missed, %llu beats with the props out of the handles' order%s",
         when, static_cast<unsigned long long>(beats.load()), static_cast<unsigned long long>(noted.load()),
         static_cast<unsigned long long>(window.load()), static_cast<unsigned long long>(events.load()),
         static_cast<unsigned long long>(fullWalks.load()), static_cast<unsigned long long>(missed.load()),
         static_cast<unsigned long long>(unordered.load()), checked);
  }
  ~PropsToldCounts() {
    if (!beats.load() && !fullWalks.load()) return;
    std::fprintf(stderr, "moho64 props told when touched: %llu beats by the list, %llu walks of every prop, %llu props missed",
                 static_cast<unsigned long long>(beats.load()), static_cast<unsigned long long>(fullWalks.load()),
                 static_cast<unsigned long long>(missed.load()));
    if (check)
      std::fprintf(stderr, "; MOHO64UI_PROPS_TOUCHED=check: %llu props compared in %llu beats, %llu events, all equal",
                   static_cast<unsigned long long>(checkedProps.load()), static_cast<unsigned long long>(checkedBeats.load()),
                   static_cast<unsigned long long>(checkedEvents.load()));
    std::fputc('\n', stderr);
  }
};
PropsToldCounts g_propsTold;

void SayPropEvent(char* to, size_t room, const PropEvent& e) {
  static const char* const kKind[3] = {"Create", "Change", "Destroy"};
  std::snprintf(to, room, "%s of prop %#x (map index %d, %s, mesh '%s') at %.9g %.9g %.9g turned %.9g %.9g %.9g %.9g scale %.9g %.9g %.9g x %.9g",
                kKind[e.kind], e.id, e.mapIndex, e.blueprint.c_str(), e.mesh.c_str(), e.position[0], e.position[1], e.position[2],
                e.orientation[0], e.orientation[1], e.orientation[2], e.orientation[3], e.scale[0], e.scale[1], e.scale[2], e.drawScale);
}
}  // namespace

// [par2 PIC1] MOHO64UI_PROPS_TOUCHED (0 | 1 | check; unset: 1). The walk of every prop told nearly nothing in nearly
// every beat (props hardly change) and read every prop for it. On: only the props the simulation noted since the last
// call are looked at (Sim::viewPropsTouched: every place that writes a prop's place, turn, scale, draw scale or mesh,
// or makes one, notes it), in the order of sim.props as before, so the list is the one the walk of every prop makes:
// a prop that nothing wrote is as told and has no event. Every prop is walked, as before, in the first call, after
// PrimeViewAfterRestore, in a new simulation (a load), and after the list was dropped (Sim::collectPropViews not set).
// The net: each call also looks at a window of 1/64 of the props as before; a change found there that no note named
// is told then, counted and logged ("props missed": a writer without a note; it must be 0). check: the walk of every
// prop is made first, reading only, and the two lists are compared: the program stops at the first difference; every
// change no note named is counted as missed, in the window or not.
void PropEvents(Sim& sim, std::vector<PropEvent>* out) {
  out->clear();
  for (const auto& g : sim.propsGone) {
    PropEvent ev;
    ev.kind = PropEvent::Destroy;
    ev.id = g.first;
    ev.mapIndex = g.second;
    out->push_back(std::move(ev));
  }
  sim.propsGone.clear();
  static const int mode = PieceMode("MOHO64UI_PROPS_TOUCHED");
  if (mode == kPieceOff || !sim.collectPropViews) {
    for (Prop* p : sim.props) TellProp(p, out);
    if (mode != kPieceOff) {  // (from here on the notes name what changes)
      sim.viewPropsTouched.clear();
      sim.collectPropViews = true;
      g_propsTold.check = mode == kPieceCheck;
      if (g_propsTold.fullWalks.fetch_add(1) == 0)
        Logf(LogLevel::Info, "moho64: props told when touched: on%s (MOHO64UI_PROPS_TOUCHED; %zu props walked now)",
             mode == kPieceCheck ? ", every beat checked against the walk of every prop" : "", sim.props.size());
    }
    return;
  }
  const std::vector<Prop*>& props = sim.props;
  const size_t n = props.size();
  // the props noted, each once, in the order of their handles (the order they were made in: that of sim.props), and
  // each one's place in sim.props
  std::vector<uint32_t>& noted = sim.viewPropsTouched;
  std::sort(noted.begin(), noted.end());
  noted.erase(std::unique(noted.begin(), noted.end()), noted.end());
  std::vector<const Prop*> listed;
  std::vector<uint32_t> at;
  {
    simheap::Scope host(false);  // (this call's own lists: never in the block)
    listed.reserve(noted.size());
    for (uint32_t h : noted) {
      const Entity* e = sim.FindEntity(h);  // (null: gone since; a handle is never given out again)
      if (e && e->kind == Entity::Kind::Prop && !e->destroyQueued) listed.push_back(static_cast<const Prop*>(e));
    }
    at.resize(listed.size());
  }
  noted.clear();
  size_t left = listed.size();
  for (size_t i = n; i-- > 0 && left > 0;)
    if (props[i] == listed[left - 1]) at[--left] = static_cast<uint32_t>(i);
  if (left != 0) {  // (sim.props not in the handles' order: never seen. Each place looked up, then put in order.)
    simheap::Scope host(false);
    at.clear();
    for (const Prop* p : listed) {
      const auto it = std::find(props.begin(), props.end(), p);
      if (it != props.end()) at.push_back(static_cast<uint32_t>(it - props.begin()));
    }
    std::sort(at.begin(), at.end());
    at.erase(std::unique(at.begin(), at.end()), at.end());
    if (g_propsTold.unordered.fetch_add(1) == 0)
      Logf(LogLevel::Warning, "moho64: props told when touched: beat %u: sim.props is not in the order of the handles; each noted prop's place looked up",
           sim.tick());
  }
  // the net's window: 1/64 of the props, from where the last call's ended
  const size_t width = (n + 63) / 64;
  const size_t w0 = sim.viewPropsRoll < n ? sim.viewPropsRoll : 0;
  const size_t w1 = std::min(n, w0 + width);
  sim.viewPropsRoll = static_cast<uint32_t>(w1);
  auto sayMissed = [&](const Prop* p, const char* by) {
    if (g_propsTold.missed.fetch_add(1) < 20)
      Logf(LogLevel::Error, "moho64: props missed: beat %u: prop %#x (%s) is not as told and no note named it (found by %s)", sim.tick(), p->id,
           p->blueprint ? p->blueprint->id.c_str() : "?", by);
  };
  std::vector<PropEvent> every;  // (check) the list the walk of every prop makes, made reading only
  if (mode == kPieceCheck) {
    simheap::Scope host(false);
    std::vector<uint8_t> isNoted(n, 0);
    for (uint32_t i : at) isNoted[i] = 1;
    for (size_t i = 0; i < n; ++i) {
      const Prop* p = props[i];
      if (p->destroyQueued || PropAsTold(p)) continue;
      every.emplace_back();
      FillPropEvent(p, &every.back());
      if (!isNoted[i]) sayMissed(p, "the check's walk of every prop");
    }
  }
  const size_t first = out->size();
  size_t a = 0;
  for (; a < at.size() && at[a] < w0; ++a) TellProp(props[at[a]], out);
  for (size_t i = w0; i < w1; ++i) {
    const bool isNoted = a < at.size() && at[a] == i;
    if (isNoted) ++a;
    if (TellProp(props[i], out) && !isNoted && mode != kPieceCheck) sayMissed(props[i], "the window");
  }
  for (; a < at.size(); ++a) TellProp(props[at[a]], out);
  const size_t made = out->size() - first;
  if (mode == kPieceCheck) {
    size_t k = 0;
    while (k < made && k < every.size() && SamePropEvent((*out)[first + k], every[k])) ++k;
    if (made != every.size() || k != made) {
      char mine[600] = "nothing", theirs[600] = "nothing";
      if (k < made) SayPropEvent(mine, sizeof mine, (*out)[first + k]);
      if (k < every.size()) SayPropEvent(theirs, sizeof theirs, every[k]);
      std::fprintf(stderr, "moho64 MOHO64UI_PROPS_TOUCHED=check: beat %u: the lists differ at entry %zu (%zu by the touched list, %zu by the walk of every prop)\n  touched list: %s\n  every prop:   %s\n",
                   sim.tick(), k, made, every.size(), mine, theirs);
      Logf(LogLevel::Error, "moho64 MOHO64UI_PROPS_TOUCHED=check: beat %u: the lists differ at entry %zu (%zu by the touched list, %zu by the walk of every prop)\n  touched list: %s\n  every prop:   %s",
           sim.tick(), k, made, every.size(), mine, theirs);
      LogFlush();
      std::abort();
    }
    g_propsTold.checkedBeats.fetch_add(1);
    g_propsTold.checkedProps.fetch_add(n);
    g_propsTold.checkedEvents.fetch_add(made);
  }
  g_propsTold.noted.fetch_add(at.size());
  g_propsTold.window.fetch_add(w1 - w0);
  g_propsTold.events.fetch_add(made);
  const uint64_t beats = g_propsTold.beats.fetch_add(1) + 1;
  if (beats % (mode == kPieceCheck ? 500u : 6000u) == 0) g_propsTold.Line(mode == kPieceCheck ? "every 500 beats" : "every 6000 beats");
}

// ---- the wrecks' seen sets (Sim::collectPropsSeen) ------------------------------------------------------------------

namespace {

// The map's own wrecks are made up to this game tick: FAF's ScenarioUtilities makes a map's WRECKAGE groups in the
// setup (CreateWreckageUnit -> unit:CreateWreckageProp(0), then unit:Destroy()), and for a unit with a death
// animation in a thread (AnimateDeathThread: the animation set to its end, WaitFor, then the wreck), a beat or two
// later (seen by the renderer: beats 0 and 2). The engine cannot tell that path from a dying unit's (the same
// Unit:CreateWreckageProp, the same CreateProp). No unit can leave a wreck of its own by tick 10: the only units then
// are the start's (commanders warping in, the map's civilians), nothing has been built to the half a wreck needs,
// and no weapon has killed anything; only a player's self-destruct in the first second would be counted as the map's.
constexpr uint32_t kMapWreckTicks = 10;

// The prop blueprints that some unit blueprint names as its Wreckage.Blueprint, read once from the sim state's
// blueprint tables. Only lua_next / lua_rawgeti / lua_type / lua_tostring of strings and lua_settop: nothing is made
// in the Lua state, no string, no table, and the collector is never asked (lapi.c: none of them calls luaC_checkGC
// on these values), so the game's Lua runs on exactly as without it.
void ReadWreckBlueprints(Sim& sim) {
  simheap::Scope dom(simheap::Contains(&sim));  // (the sim's own state, filled by a host's call: in the sim's domain)
  Sim::PropsSeenState& s = sim.propsSeen;
  s.wreckBpsRead = true;
  lua_State* L = sim.L();
  if (!L) return;
  const SimBlueprints& bps = sim.blueprints();
  const int top = lua_gettop(L);
  for (int i = 0; i < bps.EntityCount(); ++i) {
    const BlueprintInfo* bp = bps.ByEntityIndex(i);
    if (!bp || bp->kind != BpKind::Unit) continue;
    bps.PushTable(L, *bp);
    if (lua_type(L, -1) == LUA_TTABLE) {
      const int t = lua_gettop(L);
      lua_pushnil(L);
      while (lua_next(L, t)) {
        if (lua_type(L, -2) == LUA_TSTRING && lua_type(L, -1) == LUA_TTABLE && std::strcmp(lua_tostring(L, -2), "Wreckage") == 0) {
          const int w = lua_gettop(L);
          lua_pushnil(L);
          while (lua_next(L, w)) {
            if (lua_type(L, -2) == LUA_TSTRING && lua_type(L, -1) == LUA_TSTRING &&
                std::strcmp(lua_tostring(L, -2), "Blueprint") == 0)
              if (const BlueprintInfo* wb = bps.Find(lua_tostring(L, -1)))
                if (wb->kind == BpKind::Prop) s.wreckBps[wb] = true;
            lua_pop(L, 1);
          }
        }
        lua_pop(L, 1);
      }
    }
    lua_settop(L, top);
  }
}

uint32_t AllArmiesMask(const Sim& sim) {
  const size_t n = std::min<size_t>(sim.armies().size(), 32);
  return n >= 32 ? 0xffffffffu : (1u << n) - 1u;
}

}  // namespace

void Sim::PropsSeenBeat() {
  PropsSeenState& s = propsSeen;
  const auto t0 = std::chrono::steady_clock::now();
  double checkMs = 0;
  if (!s.wreckBpsRead) ReadWreckBlueprints(*this);
  const bool fog = FogOfWarOn(*this);
  // the props made since the last beat's end: the wrecks join the table with no army, and the work list
  const size_t firstNew = s.work.size();
  s.madeSeen += s.made.size();
  for (uint32_t h : s.made) {
    Entity* e = FindEntity(h);
    if (!fog || !e || e->kind != Entity::Kind::Prop || e->destroyQueued || !e->blueprint) continue;
    if (tick_ <= kMapWreckTicks) continue;  // (the map's own wreck fields)
    if (s.wreckBps.find(e->blueprint) == s.wreckBps.end()) continue;
    s.armies[e->id] = 0;
    s.work.push_back(PropsSeenState::Work{h, e->id, 0});
  }
  s.made.clear();
  const auto t1 = std::chrono::steady_clock::now();
  // every wreck not yet seen by all: its place against each army's vision now (a wreck gone has left the table with
  // its destroy pass, and leaves the list here; one destroy-queued goes at the next pass and is not tested)
  const uint32_t all = AllArmiesMask(*this);
  // (2026-12-24: on the worker pool: a task reads the wrecks and the vision grids and writes its own wrecks' slots)
  constexpr size_t kParWrecksMin = 512;
  enum : uint8_t { kGone, kQueued, kTested };
  const size_t n = s.work.size();
  std::vector<uint8_t> state(n, kGone);
  std::vector<uint32_t> found(n, 0);
  auto look = [&](size_t b, size_t e, int) {
    static thread_local simheap::Scratch<std::vector<Vec3>> ptsList;
    static thread_local simheap::Scratch<std::vector<uint32_t>> knownList, whichList, seenList;
    std::vector<Vec3>& pts = ptsList;
    std::vector<uint32_t>&known = knownList, &which = whichList, &seen = seenList;
    pts.clear(), known.clear(), which.clear();
    for (size_t i = b; i < e; ++i) {
      const Entity* p = FindEntity(s.work[i].handle);
      if (!p || p->kind != Entity::Kind::Prop) continue;
      state[i] = p->destroyQueued ? kQueued : kTested;
      if (p->destroyQueued) continue;
      pts.push_back(p->position);
      known.push_back(s.work[i].armies);  // (those armies are not asked again)
      which.push_back(static_cast<uint32_t>(i));
    }
    ArmiesSeeingPoints(*this, pts, &seen, &known);
    for (size_t k = 0; k < which.size(); ++k) found[which[k]] = seen[k];
  };
  if (n >= kParWrecksMin || workers().Check().mode != ParCheck::kOff)
    workers().ParallelFor("props seen", n, 256, look);
  else
    look(0, n, 0);
  const auto t2 = std::chrono::steady_clock::now();
  std::vector<size_t> at;  // (each tested wreck's work entry)
  std::vector<uint32_t> seen;
  at.reserve(n);
  seen.reserve(n);
  size_t keep = 0, newFrom = n;
  for (size_t i = 0; i < n; ++i) {
    if (i == firstNew) newFrom = keep;
    if (state[i] == kGone) continue;
    s.work[keep] = s.work[i];
    if (state[i] == kTested) at.push_back(keep), seen.push_back(found[i]);
    ++keep;
  }
  if (newFrom > keep) newFrom = keep;
  s.work.resize(keep);
  s.tested += at.size();
  const auto t3 = std::chrono::steady_clock::now();
  s.madeMs += std::chrono::duration<double, std::milli>(t1 - t0).count();
  s.batchMs += std::chrono::duration<double, std::milli>(t2 - t1).count();
  s.gatherMs += std::chrono::duration<double, std::milli>(t3 - t2).count();
  if (s.verify) {  // (MOHO64_DEBUG_PROPSSEEN=2: each answer against ReconAt army by army; its time is not counted)
    const auto c0 = std::chrono::steady_clock::now();
    const int na = static_cast<int>(std::min<size_t>(armies().size(), 32));
    for (size_t i = 0; i < at.size(); ++i) {
      const Vec3 pt = FindEntity(s.work[at[i]].handle)->position;
      const uint32_t known = s.work[at[i]].armies;
      uint32_t r = 0;
      for (int a = 0; a < na; ++a)
        if (ReconAtPoint(*this, a, pt, 0) & 8) r |= 1u << a;
      ++s.verified;
      if ((r & ~known) != (seen[i] & ~known) && s.mismatches++ < 20)  // (the armies asked)
        Logf(LogLevel::Info, "propsseen: tick %u: wreck %#x at %.2f %.2f (known %#x): batch %#x, ReconAt %#x", tick_,
             s.work[at[i]].id, pt.x, pt.z, known, seen[i], r);
    }
    checkMs = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - c0).count();
  }
  // the sets grow; PropsSeen's list gets every wreck whose set grew and every wreck made since the last beat
  auto listIt = [&](uint32_t id, uint32_t armies) {
    auto it = s.eventAt.find(id);
    if (it != s.eventAt.end()) s.events[it->second].armies = armies;
    else {
      s.eventAt.emplace(id, s.events.size());
      s.events.push_back(PropSeenView{id, armies});
    }
  };
  bool anyDone = false;
  for (size_t i = 0; i < at.size(); ++i) {
    PropsSeenState::Work& w = s.work[at[i]];
    const uint32_t now = w.armies | (seen[i] & all);
    if (now == w.armies) continue;
    w.armies = now;
    s.armies[w.id] = now;
    NotePropTouched(FindEntity(w.handle));  // (the sync point's reclaim copy holds the set: a grown set is a touch)
    if (now == all) anyDone = true;
    if (at[i] < newFrom) listIt(w.id, now);
  }
  for (size_t k = newFrom; k < s.work.size(); ++k) {  // the new ones, grown or not (the copy too: from this beat on)
    listIt(s.work[k].id, s.work[k].armies);
    NotePropTouched(FindEntity(s.work[k].handle));
  }
  if (anyDone) {  // seen by every army: out of the work list (its set stays in the table)
    size_t k = 0;
    for (const PropsSeenState::Work& w : s.work)
      if (w.armies != all) s.work[k++] = w;
    s.work.resize(k);
  }
  const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count() - checkMs;
  s.lastMs = ms;
  s.maxMs = std::max(s.maxMs, ms);
  s.totalMs += ms;
  ++s.beats;
}

uint32_t PropSeenBy(const Sim& sim, uint32_t propId) {
  if (!sim.collectPropsSeen) return 0xffffffffu;
  auto it = sim.propsSeen.armies.find(propId);
  return it == sim.propsSeen.armies.end() ? 0xffffffffu : it->second;
}

void PropsSeen(Sim& sim, std::vector<PropSeenView>* out) {
  out->clear();
  Sim::PropsSeenState& s = sim.propsSeen;
  for (const PropSeenView& v : s.events)
    if (s.armies.find(v.id) != s.armies.end()) out->push_back(v);  // (a wreck gone since: left out)
  s.events.clear();
  s.eventAt.clear();
}

namespace {

// [supcom-fork] (G3: 50,000 units) A skeleton's rest pose at a scale, in the entity's frame: what PosedBones compares a
// pose with. It depends on the skeleton and the scale alone, so UnitPoses works it out once a beat for each pair instead
// of for every unit (the same sums in the same order: the same numbers). And the scratch PosedBones works in, kept
// from unit to unit. At 50,000 units UnitPoses took 29 ms of each beat, most of it the rest poses again and four
// lists allocated for every unit (measured 2026-11-29, MOHO64UI_BEAT_PARTS).
struct RestPose {
  std::vector<Vec3> p;
  std::vector<Quat> q;
};
struct PoseScratch {
  std::vector<Vec3> rp, pp;
  std::vector<Quat> rq, pq;
};

void MakeRestPose(const Skeleton& skeleton, float s, std::vector<Vec3>* rp, std::vector<Quat>* rq) {
  const auto& bones = skeleton.bones();
  const size_t n = bones.size();
  rp->resize(n), rq->resize(n);
  for (size_t i = 0; i < n; ++i) {
    const Bone& b = bones[i];
    const int par = b.parent;
    const bool hasParent = par >= 0 && static_cast<size_t>(par) < i;  // (.scm lists a parent before its children)
    const Vec3 restLocal{b.localPos.x * s, b.localPos.y * s, b.localPos.z * s};
    if (hasParent) {
      const size_t p = static_cast<size_t>(par);
      (*rp)[i] = vm::Add((*rp)[p], vm::RotateM((*rq)[p], restLocal));
      (*rq)[i] = vm::ComposeQ((*rq)[p], b.localRot);
    } else {
      (*rp)[i] = restLocal;
      (*rq)[i] = b.localRot;
    }
  }
}

// The bones of e whose transform in the entity's frame differs from the rest pose. ([supcom-fork] `rest`: its rest
// pose at its scale, already worked out (UnitPoses); null: worked out here. `scratch`: lists to work in; null: its own.)
void PosedBones(const Entity* e, std::vector<BonePose>* out, const RestPose* rest = nullptr, PoseScratch* scratch = nullptr) {
  out->clear();
  if (!e->skeleton) return;
  const auto& bones = e->skeleton->bones();
  const size_t n = bones.size();
  if (e->poseQ.size() != n || e->poseP.size() != n) return;  // no pose kept: the rest pose
  const float s = e->meshScale * e->scale[0];
  PoseScratch own;
  PoseScratch& w = scratch ? *scratch : own;
  if (!rest) MakeRestPose(*e->skeleton, s, &w.rp, &w.rq);
  const std::vector<Vec3>& rp = rest ? rest->p : w.rp;
  const std::vector<Quat>& rq = rest ? rest->q : w.rq;
  std::vector<Vec3>& pp = w.pp;
  std::vector<Quat>& pq = w.pq;
  pp.resize(n), pq.resize(n);
  for (size_t i = 0; i < n; ++i) {
    const Bone& b = bones[i];
    const int par = b.parent;
    const bool hasParent = par >= 0 && static_cast<size_t>(par) < i;  // (.scm lists a parent before its children)
    if (hasParent) {
      const size_t p = static_cast<size_t>(par);
      pp[i] = vm::Add(pp[p], vm::RotateM(pq[p], e->poseP[i]));
      pq[i] = vm::ComposeQ(pq[p], e->poseQ[i]);
    } else {
      pp[i] = e->poseP[i];
      pq[i] = e->poseQ[i];
    }
    const float eps = 1e-5f;
    const bool same = std::fabs(pp[i].x - rp[i].x) < eps && std::fabs(pp[i].y - rp[i].y) < eps &&
                      std::fabs(pp[i].z - rp[i].z) < eps && std::fabs(pq[i].x - rq[i].x) < eps &&
                      std::fabs(pq[i].y - rq[i].y) < eps && std::fabs(pq[i].z - rq[i].z) < eps &&
                      std::fabs(pq[i].w - rq[i].w) < eps;
    if (same) continue;
    BonePose bp;
    bp.bone = static_cast<int>(i);
    bp.position[0] = pp[i].x;
    bp.position[1] = pp[i].y;
    bp.position[2] = pp[i].z;
    bp.orientation[0] = pq[i].x;
    bp.orientation[1] = pq[i].y;
    bp.orientation[2] = pq[i].z;
    bp.orientation[3] = pq[i].w;
    out->push_back(bp);
  }
}

}  // namespace

bool UnitPoseOf(const Sim& sim, uint32_t unitId, std::vector<BonePose>* out) {
  out->clear();
  for (const Unit* u : sim.units())
    if (u->id == unitId && !u->destroyQueued) {
      PosedBones(u, out);
      return true;
    }
  return false;
}

void UnitPoses(const Sim& sim, std::vector<UnitPose>* out, WorkerPool* pool) {
  // [supcom-fork] (RestPose, above) each skeleton's rest pose at each scale once a beat; the poses written into the
  // entries `out` already holds (their lists keep their room from beat to beat, as UnitViews' do); the same list as
  // before, unit by unit
  struct Key {
    const Skeleton* skeleton;
    uint32_t scale;  // (the float's bits: the same scale is the same rest pose)
    bool operator==(const Key& o) const { return skeleton == o.skeleton && scale == o.scale; }
  };
  struct KeyHash {
    size_t operator()(const Key& k) const { return std::hash<const void*>()(k.skeleton) ^ (static_cast<size_t>(k.scale) * 0x9e3779b97f4a7c15ull); }
  };
  std::unordered_map<Key, RestPose, KeyHash> rests;
  // (each live unit with its rest pose, found here, before any worker reads them)
  std::vector<std::pair<const Unit*, const RestPose*>> items;
  items.reserve(sim.units().size());
  for (const Unit* u : sim.units()) {
    if (u->destroyQueued) continue;
    const RestPose* rest = nullptr;
    if (u->skeleton && u->poseQ.size() == u->skeleton->bones().size() && u->poseP.size() == u->skeleton->bones().size()) {
      const float s = u->meshScale * u->scale[0];
      uint32_t bits;
      std::memcpy(&bits, &s, sizeof bits);
      auto [it, fresh] = rests.try_emplace(Key{u->skeleton, bits});
      if (fresh) MakeRestPose(*u->skeleton, s, &it->second.p, &it->second.q);
      rest = &it->second;
    }
    items.emplace_back(u, rest);
  }
  // (each unit's pose in its own place in `out`; with a pool and many units on its workers, each with its own scratch)
  while (out->size() < items.size()) out->emplace_back();
  const bool parallel = pool && pool->Threads() > 1 && items.size() >= kParallelViews;
  std::vector<PoseScratch> scratch(parallel ? static_cast<size_t>(pool->Threads()) : 1);
  auto pose = [&](size_t i, int worker) {
    UnitPose& p = (*out)[i];
    PosedBones(items[i].first, &p.bones, items[i].second, &scratch[static_cast<size_t>(worker)]);
    p.id = items[i].first->id;
  };
  if (parallel) {
    pool->ParallelFor("views: poses", items.size(), 256, [&](size_t b, size_t e, int w) {
      simheap::Scope host(false);  // (replayseek2: the poses' bone lists are the host's, not the sim's)
      for (size_t i = b; i < e; ++i) pose(i, w);
    });
  } else {
    for (size_t i = 0; i < items.size(); ++i) pose(i, 0);
  }
  {  // (MOHO64_CHECK_POSES, checks: each unit's pose also found the old way, its rest pose its own, compared bit for bit)
    static const bool check = std::getenv("MOHO64_CHECK_POSES") != nullptr;
    static uint64_t checked = 0, wrong = 0;
    if (check)
      for (size_t i = 0; i < items.size(); ++i) {
        std::vector<BonePose> old;
        PosedBones(items[i].first, &old);
        const std::vector<BonePose>& now = (*out)[i].bones;
        const bool same = old.size() == now.size() && (old.empty() || std::memcmp(old.data(), now.data(), old.size() * sizeof(BonePose)) == 0);
        ++checked;
        if (!same) ++wrong;
        if (checked % 500000 == 0 || (!same && wrong <= 5))
          Logf(LogLevel::Info, "moho64: poses checked: %llu units, %llu not the same", static_cast<unsigned long long>(checked), static_cast<unsigned long long>(wrong));
      }
  }
  // (those at rest left out, the others kept in the units' order; the places let go of keep their lists' room)
  size_t n = 0;
  for (size_t i = 0; i < items.size(); ++i) {
    if ((*out)[i].bones.empty()) continue;
    if (n != i) std::swap((*out)[n], (*out)[i]);
    ++n;
  }
  out->resize(n);
}

void NoteCopiedPose(Sim& sim, const Unit* from, const Entity* to, bool withUnitTransform) {
  if (!sim.collectCopiedPoses) return;
  CopiedPose p;
  p.entityId = to->id;
  p.unitId = from->id;
  p.beat = sim.tick();
  p.withUnitTransform = withUnitTransform;
  const Entity* w = withUnitTransform ? static_cast<const Entity*>(from) : to;
  p.position[0] = w->position.x;
  p.position[1] = w->position.y;
  p.position[2] = w->position.z;
  p.orientation[0] = w->orientation.x;
  p.orientation[1] = w->orientation.y;
  p.orientation[2] = w->orientation.z;
  p.orientation[3] = w->orientation.w;
  PosedBones(from, &p.bones);
  sim.copiedPoses.push_back(std::move(p));
}

void CopiedPoses(Sim& sim, std::vector<CopiedPose>* out) {
  simheap::HandOut(sim.copiedPoses, out);
}

void HiddenBones(const Sim& sim, std::vector<UnitHiddenBones>* out) {
  out->clear();
  for (const Unit* u : sim.units()) {
    if (u->destroyQueued || u->hiddenBones.empty()) continue;
    UnitHiddenBones h;
    for (size_t i = 0; i < u->hiddenBones.size(); ++i)
      if (u->hiddenBones[i]) h.bones.push_back(static_cast<int>(i));
    if (h.bones.empty()) continue;
    h.id = u->id;
    out->push_back(std::move(h));
  }
}

void ProjectileViews(const Sim& sim, std::vector<ProjectileView>* out) {
  out->clear();
  for (const Projectile* p : sim.projectiles) {
    if (p->destroyQueued) continue;
    ProjectileView v;
    v.id = p->id;
    if (p->blueprint) v.blueprint = p->blueprint->id;
    v.army = p->army ? p->army->index : 0;
    if (p->launcher) v.launcher = p->launcher->id;  // (entities stay allocated until the Sim ends, damage.cpp)
    v.muzzleBone = p->muzzleBone;
    v.position[0] = p->position.x;
    v.position[1] = p->position.y;
    v.position[2] = p->position.z;
    v.stepped = p->prevPosTick == sim.tick();
    const Vec3 from = v.stepped ? p->prevPos : p->position;  // (the place its step of this beat began from)
    v.previous[0] = from.x;
    v.previous[1] = from.y;
    v.previous[2] = from.z;
    v.orientation[0] = p->orientation.x;
    v.orientation[1] = p->orientation.y;
    v.orientation[2] = p->orientation.z;
    v.orientation[3] = p->orientation.w;
    v.velocity[0] = p->velocity.x;
    v.velocity[1] = p->velocity.y;
    v.velocity[2] = p->velocity.z;
    for (int i = 0; i < 3; ++i) v.scale[i] = p->scale[i];
    v.drawScale = p->drawScale;
    v.scaleVelocity[0] = p->scaleVel.x;
    v.scaleVelocity[1] = p->scaleVel.y;
    v.scaleVelocity[2] = p->scaleVel.z;
    v.size[0] = p->drawSize.x;
    v.size[1] = p->drawSize.y;
    v.size[2] = p->drawSize.z;
    v.vizFocus = p->viz[0];
    v.vizAllies = p->viz[1];
    v.vizEnemies = p->viz[2];
    v.vizNeutrals = p->viz[3];
    v.stopped = p->hitFraction >= 0;  // (the impact waits for the next beat's Impact 0x69dec0)
    out->push_back(std::move(v));
  }
}

void BeamViews(const Sim& sim, std::vector<BeamView>* out) {
  out->clear();
  for (const CollisionBeam* b : sim.beams) {
    if (b->destroyQueued || !b->enabled) continue;
    BeamView v;
    v.id = b->id;
    if (b->blueprint) v.blueprint = b->blueprint->id;
    v.army = b->army ? b->army->index : 0;
    v.unit = b->weapon && b->weapon->unit ? b->weapon->unit->id : 0xffffffffu;
    const Vec3 end = vm::Add(b->position, vm::Mul(vm::Forward(b->orientation), b->length));
    v.start[0] = b->position.x;
    v.start[1] = b->position.y;
    v.start[2] = b->position.z;
    v.end[0] = end.x;
    v.end[1] = end.y;
    v.end[2] = end.z;
    out->push_back(std::move(v));
  }
}

bool UnitStateOf(Sim& sim, uint32_t unitId, UnitStateView* out) {
  Entity* e = sim.FindEntityById(unitId);
  if (!e || e->kind != Entity::Kind::Unit || e->destroyQueued) return false;
  Unit* u = static_cast<Unit*>(e);
  auto idOf = [&](uint32_t ref) {
    const Entity* t = ref ? sim.FindEntity(ref) : nullptr;
    return t ? t->id : 0xffffffffu;
  };
  UnitStateView v;
  v.id = u->id;
  auto viewOf = [&](const UnitCommand& c) {
    CommandView q;
    q.id = c.id;
    q.type = static_cast<int>(c.type);
    q.hasPosition = c.hasPos;
    q.position[0] = c.pos.x;
    q.position[1] = c.pos.y;
    q.position[2] = c.pos.z;
    q.entity = idOf(c.targetId);
    q.blueprint = c.blueprintId;
    q.count = c.count;
    return q;
  };
  v.queue.reserve(u->commands.size());
  for (const auto& c : u->commands) v.queue.push_back(viewOf(*c));
  v.hasFactoryQueue = u->isFactoryBuilder;
  v.factoryQueue.reserve(u->factoryCommands.size());
  for (const auto& c : u->factoryCommands) v.factoryQueue.push_back(viewOf(*c));
  v.focus = idOf(u->focusId);
  v.guarded = idOf(u->guardedId);
  v.creator = idOf(u->creatorId);
  v.fireState = u->fireState;
  v.scriptBits = u->scriptBits;
  v.paused = u->paused;
  v.repeatQueue = u->repeatQueue;
  v.autoMode = u->autoMode;
  v.autoSurfaceMode = u->autoSurfaceMode;
  v.overchargePaused = u->overchargePaused;  // (ui request 60)
  v.stunned = u->stunned > 0;
  lua_State* L = sim.L();
  v.commandCaps = ViewCommandCaps(u);
  v.toggleCaps = ViewToggleCaps(u);
  // the ratio the shield's script gives the unit (Unit:SetShieldRatio; kept on the unit by that call). This read
  // the scripts' stored value under the wrong key until 2026-10-13 and so was always 0.
  v.shieldRatio = u->shieldRatio;
  v.regenRate = u->regenRate;  // [regenshown]
  v.fuelRatio = u->fuelRatio;
  v.tacticalSiloCount = u->siloAmmo[0];
  v.nukeSiloCount = u->siloAmmo[1];
  {
    int building[2], room[2];
    SiloNumbers(sim, u, building, room);
    v.tacticalSiloBuildCount = building[0];
    v.nukeSiloBuildCount = building[1];
    v.tacticalSiloMaxStorage = room[0];
    v.nukeSiloMaxStorage = room[1];
  }
  if (u->HasLuaObject()) {  // values the scripts keep on the unit
    PeekObjectValue(L, u, "stat:KILLS");  // (not PushObjectValue: a view makes and checks nothing, StrField)
    if (lua_isnumber(L, -1)) v.kills = static_cast<int>(lua_tonumber(L, -1));
    lua_pop(L, 1);
    // (the keys are the setters' names without their "Set": entities.cpp's kAttrs. These two were read with it,
    // as the shield's ratio was, and so never saw what a script had set.)
    PeekObjectValue(L, u, "Capturable");
    if (!lua_isnil(L, -1)) v.capturable = lua_toboolean(L, -1) != 0;
    lua_pop(L, 1);
    PeekObjectValue(L, u, "Reclaimable");
    if (!lua_isnil(L, -1)) v.reclaimable = lua_toboolean(L, -1) != 0;
    lua_pop(L, 1);
    // the scripts' statistics (entities.cpp l_SetStat keeps each as the value "stat:<name>"): reads only, and
    // making nothing (lua_gpg_rawgetstr, StrField below; lua_next and lua_rawget make nothing either)
    lua_gpg_rawgetstr(L, LUA_REGISTRYINDEX, "moho64.values");  // (entities.cpp kValuesKey)
    if (lua_istable(L, -1)) {
      lua_rawgeti(L, -1, static_cast<int>(u->valuesKey));  // (entities.cpp SetObjectValue's key; 0: none, nil)
      if (lua_istable(L, -1)) {
        lua_pushnil(L);
        while (lua_next(L, -2)) {
          // (lua_type, not lua_isstring / lua_isnumber: those would turn a number key into a string mid-walk)
          if (lua_type(L, -2) == LUA_TSTRING && lua_type(L, -1) == LUA_TNUMBER) {
            const char* k = lua_tostring(L, -2);
            if (!std::strncmp(k, "stat:", 5)) v.stats.emplace_back(k + 5, static_cast<float>(lua_tonumber(L, -1)));
          }
          lua_pop(L, 1);
        }
      }
      lua_pop(L, 1);
    }
    lua_pop(L, 1);
    std::sort(v.stats.begin(), v.stats.end());
  }
  for (int i = 0; i < 2; ++i) {
    v.productionPerSecond[i] = u->production[i];
    v.consumptionPerSecond[i] = u->consumption[i];
    v.produced[i] = u->producedTick[i] * 10.0f;
    v.consumed[i] = u->consumedTick[i] * 10.0f;
  }
  v.buildRate = u->buildRate;
  *out = std::move(v);
  return true;
}

std::vector<std::string> RestrictedBlueprints(const Sim& sim, int army) {
  std::vector<std::string> out;
  if (army < 1 || army > static_cast<int>(sim.armies().size())) return out;
  const auto& words = sim.armies()[army - 1]->buildRestricted;
  const SimBlueprints& bps = sim.blueprints();
  for (int i = 0; i < bps.EntityCount(); ++i) {
    const BlueprintInfo* bp = bps.ByEntityIndex(i);
    if (!bp || bp->kind != BpKind::Unit) continue;
    const size_t w = static_cast<size_t>(i) >> 6;
    if (w < words.size() && (words[w] & (uint64_t(1) << (i & 63)))) out.push_back(bp->id);
  }
  return out;
}

std::vector<std::string> UnitRestrictedBlueprints(const Sim& sim, uint32_t unitId) {
  std::vector<std::string> out;
  const Entity* e = sim.FindEntityById(unitId);
  if (!e || e->kind != Entity::Kind::Unit) return out;
  const Unit* u = static_cast<const Unit*>(e);
  if (!u->bpData) return out;
  const auto& buildable = u->bpData->buildable;
  const auto& allowed = u->buildAllowed;
  const SimBlueprints& bps = sim.blueprints();
  for (int i = 0; i < bps.EntityCount(); ++i) {
    const BlueprintInfo* bp = bps.ByEntityIndex(i);
    if (!bp || bp->kind != BpKind::Unit) continue;
    const size_t w = static_cast<size_t>(i) >> 6;
    const uint64_t bit = uint64_t(1) << (i & 63);
    if (w < buildable.size() && (buildable[w] & bit) && w < allowed.size() && !(allowed[w] & bit)) out.push_back(bp->id);
  }
  return out;
}

bool UnitMayBuild(const Sim& sim, uint32_t unitId, const std::string& blueprintId) {
  const Entity* e = sim.FindEntityById(unitId);
  if (!e || e->kind != Entity::Kind::Unit) return false;
  const BlueprintInfo* bp = sim.blueprints().Find(blueprintId);
  return bp && bp->kind == BpKind::Unit && UnitCanBuild(static_cast<const Unit*>(e), *bp);
}

namespace {
// field `key` of the table at `idx` as a string ("" when it is not one) / a number (`def` when it is not one). The
// views' reads of the scripts' state go through lua_gpg_rawgetstr, never lua_pushstring: they run between beats as
// often as a host likes, and lua_pushstring makes a key's string when the state has none and runs the collector's
// check either way, so the host's frames would move the state's collections and change its heap (two players'
// machines, or a game and its replay, would then collect at other moments). This way a view makes and checks
// nothing.
std::string StrField(lua_State* L, int idx, const char* key) {
  lua_gpg_rawgetstr(L, idx, key);
  std::string s = lua_type(L, -1) == LUA_TSTRING ? lua_tostring(L, -1) : "";
  lua_pop(L, 1);
  return s;
}
float NumField(lua_State* L, int idx, const char* key, float def) {
  lua_gpg_rawgetstr(L, idx, key);
  float v = lua_type(L, -1) == LUA_TNUMBER ? static_cast<float>(lua_tonumber(L, -1)) : def;
  lua_pop(L, 1);
  return v;
}
}  // namespace

uint32_t SessionSeed(const Sim& sim) { return sim.sessionSeed(); }

uint32_t ReconAt(const Sim& sim, int army, const float position[3], int water) {
  return ReconAtPoint(sim, army - 1, Vec3{position[0], position[1], position[2]}, water);
}
void ReconGrid(const Sim& sim, int army, int w, int h, std::vector<uint8_t>* out, int water) {
  ReconGridPoints(sim, army - 1, w, h, water, out);
}
uint32_t ReconOf(const Sim& sim, int army, uint32_t entityId) {
  const Entity* e = sim.FindEntityById(entityId);
  return e && !e->destroyQueued ? ReconOfEntity(sim, army - 1, e) : 0;
}

void BlueprintDisplays(const Sim& sim, std::vector<BlueprintDisplay>* out) {
  out->clear();
  lua_State* L = sim.L();
  const SimBlueprints& bps = sim.blueprints();
  const int top = lua_gettop(L);
  lua_gpg_rawgetstr(L, LUA_GLOBALSINDEX, "__blueprints");  // (a view: no lua_pushstring, StrField above)
  const int all = lua_gettop(L);
  if (!lua_istable(L, all)) {
    lua_settop(L, top);
    return;
  }
  for (int i = 0; i < bps.EntityCount(); ++i) {
    const BlueprintInfo* bp = bps.ByEntityIndex(i);
    if (!bp || (bp->kind != BpKind::Unit && bp->kind != BpKind::Projectile && bp->kind != BpKind::Prop)) continue;
    lua_settop(L, all);
    bps.PushTable(L, *bp);
    const int t = lua_gettop(L);
    if (!lua_istable(L, t)) continue;
    lua_gpg_rawgetstr(L, t, "Display");
    const int disp = lua_gettop(L);
    if (!lua_istable(L, disp)) continue;
    const std::string meshId = StrField(L, disp, "MeshBlueprint");
    if (meshId.empty()) continue;
    lua_gpg_rawgetstr(L, all, meshId.c_str());
    const int mesh = lua_gettop(L);
    if (!lua_istable(L, mesh)) continue;
    lua_gpg_rawgetstr(L, mesh, "LODs");
    const int lods = lua_gettop(L);
    if (!lua_istable(L, lods)) continue;
    BlueprintDisplay d;
    d.id = bp->id;
    d.kind = bp->kind == BpKind::Unit ? 0 : bp->kind == BpKind::Projectile ? 1 : 2;
    d.uniformScale = NumField(L, disp, "UniformScale", 1.0f);
    for (int k = 1;; ++k) {
      lua_rawgeti(L, lods, k);
      if (!lua_istable(L, -1)) {
        lua_pop(L, 1);
        break;
      }
      const int lod = lua_gettop(L);
      DisplayLod x;
      x.mesh = StrField(L, lod, "MeshName");
      x.albedo = StrField(L, lod, "AlbedoName");
      x.normals = StrField(L, lod, "NormalsName");
      x.specular = StrField(L, lod, "SpecularName");
      x.secondary = StrField(L, lod, "SecondaryName");
      x.lookup = StrField(L, lod, "LookupName");
      x.shader = StrField(L, lod, "ShaderName");
      x.cutoff = NumField(L, lod, "LODCutoff", 0.0f);
      lua_gpg_rawgetstr(L, lod, "Scrolling");
      x.scrolling = lua_toboolean(L, -1) != 0;
      lua_pop(L, 1);
      d.lods.push_back(std::move(x));
      lua_pop(L, 1);
    }
    if (bp->kind == BpKind::Unit) {
      d.icon = StrField(L, t, "StrategicIconName");
      d.iconSortPriority = static_cast<int>(NumField(L, t, "StrategicIconSortPriority", 0.0f));
      d.selectionSizeX = NumField(L, t, "SelectionSizeX", 0.0f);
      d.selectionSizeZ = NumField(L, t, "SelectionSizeZ", 0.0f);
      d.lifeBarSize = NumField(L, t, "LifeBarSize", 0.0f);
      d.lifeBarHeight = NumField(L, t, "LifeBarHeight", 0.0f);
      d.lifeBarOffset = NumField(L, t, "LifeBarOffset", 0.0f);
      lua_gpg_rawgetstr(L, t, "LifeBarRender");
      d.lifeBarNone = lua_isboolean(L, -1) && !lua_toboolean(L, -1);
      lua_pop(L, 1);
      d.selectionThickness = NumField(L, t, "SelectionThickness", 0.0f);
      d.selectionCenterOffset[0] = NumField(L, t, "SelectionCenterOffsetX", 0.0f);
      d.selectionCenterOffset[1] = NumField(L, t, "SelectionCenterOffsetY", 0.0f);
      d.selectionCenterOffset[2] = NumField(L, t, "SelectionCenterOffsetZ", 0.0f);
      lua_gpg_rawgetstr(L, disp, "Mesh");
      if (lua_istable(L, -1)) d.iconFadeInZoom = NumField(L, lua_gettop(L), "IconFadeInZoom", 0.0f);
      lua_pop(L, 1);
    }
    out->push_back(std::move(d));
  }
  lua_settop(L, top);
}

bool BuildSiteOf(Sim& sim, const std::string& blueprint, const float pos[3], float site[3], bool* canBuild) {
  const BlueprintInfo* bp = sim.blueprints().Find(blueprint);
  if (!bp || bp->kind != BpKind::Unit) return false;
  ViewReadScope view;  // (the building ghost: its blueprint's data is read without filling the sim's cache)
  const Vec3 s = SnapStructurePosition(sim, *bp, Vec3{pos[0], pos[1], pos[2]});
  site[0] = s.x;
  site[1] = s.y;
  site[2] = s.z;
  if (canBuild) *canBuild = CanBuildStructureAt(sim, *bp, s.x, s.z);
  return true;
}

bool ReclaimableAt(Sim& sim, const float at[3], float within, ReclaimableView* out, uint32_t armyMask) {
  lua_State* L = sim.L();
  const float reach = (within > 0 ? within : 0.0f) + 16.0f;  // (no prop's box is wider than that)
  Prop* best = nullptr;
  float bestEdge = 0, bestCentre = 0, bestSx = 0, bestSz = 0;
  sim.ForPropsInRect(at[0] - reach, at[2] - reach, at[0] + reach, at[2] + reach, [&](Prop* p) {
    if (p->destroyQueued || !p->blueprint || !p->HasLuaObject()) return;
    // (the blueprint's RECLAIMABLE and size as CopyToSim read them: no sim Lua per prop, ui request 27)
    if (!p->blueprint->reclaimable) return;
    if (armyMask && !(PropSeenBy(sim, p->id) & armyMask)) return;  // (a wreck none of the mask's armies has seen)
    const float sx = p->blueprint->sizeX * p->scale[0];
    const float sz = p->blueprint->sizeZ * p->scale[2];
    const float dx = std::fabs(at[0] - p->position.x), dz = std::fabs(at[2] - p->position.z);
    const float ex = std::max(0.0f, dx - sx * 0.5f), ez = std::max(0.0f, dz - sz * 0.5f);
    const float edge = std::sqrt(ex * ex + ez * ez), centre = std::sqrt(dx * dx + dz * dz);
    if (edge > (within > 0 ? within : 0.0f)) return;
    if (best && (edge > bestEdge || (edge == bestEdge && centre >= bestCentre))) return;
    best = p;
    bestEdge = edge;
    bestCentre = centre;
    bestSx = sx;
    bestSz = sz;
  });
  if (!best) return false;
  if (out) {
    out->id = best->id;
    out->blueprint = best->blueprint->id;
    out->position[0] = best->position.x;
    out->position[1] = best->position.y;
    out->position[2] = best->position.z;
    out->sizeX = bestSx;
    out->sizeZ = bestSz;
    const int top = lua_gettop(L);
    PushObject(L, best);
    if (lua_istable(L, -1)) {
      const int t = lua_gettop(L);
      const float left = NumField(L, t, "ReclaimLeft", 1.0f);
      out->mass = NumField(L, t, "MaxMassReclaim", 0.0f) * left;
      out->energy = NumField(L, t, "MaxEnergyReclaim", 0.0f) * left;
    }
    lua_settop(L, top);
  }
  return true;
}

}  // namespace moho
