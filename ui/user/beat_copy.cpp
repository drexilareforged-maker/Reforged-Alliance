// [supcom-fork] A beat's copy for the interface: beat_copy.h.
#include "user/beat_copy.h"

#include <algorithm>
#include <chrono>   // [par2 S1] (measuring only)
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include "core/log.h"
#include "core/workers.h"
#include "sim/session.h"

#include "sim/terrain.h"

namespace moho::ui {

// [par2 S1] (below; called by GameSession::RunOneBeat, which declares it beside itself: user/beat_copy.h is not this piece's)
void TakeBeatCopyGiven(Sim& sim, const BeatWants& wants, BeatCopyKept* kept, BeatCopy* out, std::vector<UnitView>* given);

void CopySessionFacts(const Sim& sim, BeatCopy* out) {
  out->economy = EconomyTotalsOf(sim, sim.focusArmy + 1);
  out->tick = sim.tick();
  out->focusArmy = sim.focusArmy;
  out->isReplay = sim.isReplay;
  out->endGame = sim.endGame;
  out->pauseOwner = sim.pauseOwner;
  out->commandSources.clear();
  for (const auto& source : sim.cmdSources) out->commandSources.push_back(source.name);
  out->armies = ArmyViews(sim);
  out->armySources.clear();
  for (const auto& a : sim.armies()) out->armySources.push_back(a->sources);
  out->deposits.assign(sim.deposits.begin(), sim.deposits.end());
  const TerrainMap* map = sim.map();
  out->hasMap = map != nullptr;
  if (map) out->hasWater = map->hasWater, out->waterElevation = map->waterElevation;
}

namespace {

// [par2 S1] (MOHO64UI_VIEWS_ONCE=check) The first field in which two views of a unit differ, bit for bit (floats too);
// nullptr: none. The function below it stops compiling when UnitView or WeaponView gets a field: add it here.
template <class T>
bool SameBits(const T& a, const T& b) { return std::memcmp(&a, &b, sizeof(T)) == 0; }
const char* ViewDifference(const UnitView& a, const UnitView& b) {
#define PAR2_FIELD(f) if (!SameBits(a.f, b.f)) return #f;
#define PAR2_VALUE(f) if (!(a.f == b.f)) return #f;
  PAR2_FIELD(id) PAR2_VALUE(blueprint) PAR2_FIELD(army) PAR2_FIELD(position) PAR2_FIELD(orientation) PAR2_FIELD(health)
  PAR2_FIELD(maxHealth) PAR2_FIELD(fractionComplete) PAR2_FIELD(workProgress) PAR2_FIELD(dead) PAR2_FIELD(beingBuilt)
  PAR2_FIELD(selectable) PAR2_FIELD(paused) PAR2_FIELD(refreshUI) PAR2_FIELD(queueLength) PAR2_FIELD(headCommand)
  PAR2_FIELD(commandCaps) PAR2_FIELD(toggleCaps) PAR2_FIELD(scriptBits) PAR2_FIELD(layer) PAR2_FIELD(attached)
  PAR2_FIELD(attachedCount) PAR2_FIELD(aircraft) PAR2_FIELD(parent) PAR2_VALUE(attachedUnits) PAR2_FIELD(creator) PAR2_VALUE(mesh) PAR2_VALUE(customName)
  PAR2_FIELD(hasShield) PAR2_FIELD(shieldRatio) PAR2_FIELD(stealthOn) PAR2_FIELD(scrollPrev) PAR2_FIELD(scroll)
  PAR2_FIELD(intel) PAR2_FIELD(categoryIndex) PAR2_FIELD(autoSurfaceMode)
  if (a.weapons.size() != b.weapons.size()) return "weapons (their count)";
  for (size_t i = 0; i < a.weapons.size(); ++i) {
    const WeaponView& x = a.weapons[i];
    const WeaponView& y = b.weapons[i];
    if (!SameBits(x.layerCaps, y.layerCaps) || !SameBits(x.minRadius, y.minRadius) || !SameBits(x.maxRadius, y.maxRadius) ||
        !SameBits(x.disallow, y.disallow) || !SameBits(x.onlyAllow, y.onlyAllow) || !SameBits(x.enabled, y.enabled))
      return "weapons";
  }
#undef PAR2_FIELD
#undef PAR2_VALUE
  return nullptr;
}
[[maybe_unused]] void ViewFieldsCounted(const UnitView& v, const WeaponView& w) {  // (37 and 6 fields: see above)
  [[maybe_unused]] const auto& [v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12, v13, v14, v15, v16, v17, v18, v19, v20, v21, v22, v23, v24, v25, v26, v27, v28, v29, v30, v31, v32, v33, v34, v35, v36, v37] = v;
  [[maybe_unused]] const auto& [w1, w2, w3, w4, w5, w6] = w;
}

// [par2 S1] (measuring only: MOHO64UI_BEAT_PARTS=1, as the picture's own parts) the copy's unit views, and all of the
// copy, on the beats' thread: the mean of 100 copies in the log
struct CopyClock {
  using Clock = std::chrono::steady_clock;
  const bool on = std::getenv("MOHO64UI_BEAT_PARTS") != nullptr;
  double viewsMs = 0, allMs = 0;
  int copies = 0, given = 0;
  static double Ms(Clock::time_point a, Clock::time_point b) { return std::chrono::duration<double, std::milli>(b - a).count(); }
  void Add(double views, double all, bool wasGiven, size_t units) {
    viewsMs += views, allMs += all, given += wasGiven ? 1 : 0;
    if (++copies < 100) return;
    Logf(LogLevel::Info, "moho64ui: the beat's copy for the interface, the mean of %d copies (%zu units): %.2f ms in all: unit views %.3f (the picture's list taken in %d of them) | the rest %.2f",
         copies, units, allMs / copies, viewsMs / copies, given, (allMs - viewsMs) / copies);
    viewsMs = allMs = 0, copies = given = 0;
  }
};

}  // namespace

void TakeBeatCopy(Sim& sim, const BeatWants& wants, BeatCopyKept* kept, BeatCopy* out) {
  TakeBeatCopyGiven(sim, wants, kept, out, nullptr);
}

// [par2 S1] (MOHO64UI_VIEWS_ONCE: 0 the views are read from the simulation here, as before; unset or 1 `given` is taken
// in their place; check both, compared) TakeBeatCopy with the unit views the picture's copy of the same beat has made
// already (render/sim_frames.cpp TakeBeatViewsOffer; nullptr: none, a beat without a picture): the same call of
// UnitViews on the same simulation, made earlier on this thread after the same tick, and nothing that runs between the
// two (the fingerprint, the sounds, the shakes, the sync and the prints handed out) writes a field a view reads, so
// the list is the one the call here would make. The check makes that call too and compares every field of every view.
// The lists are swapped, not copied: `given` gets this copy's old list, which the next UnitViews fills in place as it
// would have filled its own.
void TakeBeatCopyGiven(Sim& sim, const BeatWants& wants, BeatCopyKept* kept, BeatCopy* out, std::vector<UnitView>* given) {
  constexpr size_t kRound = 300;  // (as RefreshUnitCopies' kCopyRound)
  static const int viewsOnce = [] {
    const char* v = std::getenv("MOHO64UI_VIEWS_ONCE");
    return !v || !*v ? 1 : std::strcmp(v, "0") == 0 ? 0 : std::strcmp(v, "check") == 0 ? 2 : 1;
  }();
  static CopyClock copyClock;
  const auto t0 = copyClock.on ? CopyClock::Clock::now() : CopyClock::Clock::time_point{};
  out->taken = false;
  if (!given || viewsOnce == 0) {
    UnitViews(sim, &out->views, &sim.workers());
  } else if (viewsOnce == 1) {
    out->views.swap(*given);
  } else {
    UnitViews(sim, &out->views, &sim.workers());
    static struct Checked {
      uint64_t beats = 0, views = 0;
      ~Checked() {  // (the check's last word: its lines every 500 beats do not reach the end)
        if (beats) std::fprintf(stderr, "moho64ui MOHO64UI_VIEWS_ONCE=check: at the end: %llu beats, %llu views read both times, every field the same\n",
                                static_cast<unsigned long long>(beats), static_cast<unsigned long long>(views));
      }
    } checked;
    auto stop = [&](size_t at, const char* field) {
      const uint32_t id = at < out->views.size() ? out->views[at].id : 0;
      Logf(LogLevel::Error, "moho64ui: MOHO64UI_VIEWS_ONCE=check: beat %u: view %zu (unit %#x) differs in %s: the picture's list is not the one read here (%zu / %zu views)",
           sim.tick(), at, id, field, given->size(), out->views.size());
      std::fprintf(stderr, "moho64ui MOHO64UI_VIEWS_ONCE=check: beat %u: view %zu (unit %#x) differs in %s\n", sim.tick(), at, id, field);
      std::abort();
    };
    if (given->size() != out->views.size()) stop(given->size(), "the lists' size");
    for (size_t i = 0; i < out->views.size(); ++i)
      if (const char* field = ViewDifference((*given)[i], out->views[i])) stop(i, field);
    ++checked.beats, checked.views += out->views.size();
    if (checked.beats % 500 == 0)
      Logf(LogLevel::Info, "moho64ui: MOHO64UI_VIEWS_ONCE=check: %llu beats to beat %u: %llu views read both times, every field the same",
           static_cast<unsigned long long>(checked.beats), sim.tick(), static_cast<unsigned long long>(checked.views));
    out->views.swap(*given);  // (the same list: taken as with 1, so that the check runs the hand-on too)
  }
  const auto t1 = copyClock.on ? CopyClock::Clock::now() : CopyClock::Clock::time_point{};
  out->categoryFrom = wants.categorySets;
  out->categorySets.clear();
  CategorySets(sim, wants.categorySets, &out->categorySets);
  CopySessionFacts(sim, out);
  out->armyRestricted = RestrictedBlueprints(sim, sim.focusArmy + 1);
  const std::vector<UnitView>& views = out->views;
  const size_t count = views.size();
  const int focus = sim.focusArmy;
  out->recon.resize(count);
  for (size_t i = 0; i < count; ++i) out->recon[i] = focus < 0 ? 0xf : ReconOf(sim, focus + 1, views[i].id);
  // The states: those wanted, the units new since the last copy, and a round of the others.
  out->stateCount = 0;
  auto copy = [&](const UnitView& v) {
    if (out->stateCount == out->states.size()) out->states.emplace_back();
    BeatCopy::State& s = out->states[out->stateCount];
    if (!UnitStateOf(sim, v.id, &s.state)) return;
    ++out->stateCount;
    s.id = v.id;
    const auto known = wants.builders.find(v.blueprint);
    s.builds = known == wants.builders.end() || known->second;
    if (s.builds) s.restricted = UnitRestrictedBlueprints(sim, v.id);
  };
  std::vector<uint8_t> copied(count, 0);
  size_t want = 0, had = 0;  // (all three lists in the ids' order)
  for (size_t i = 0; i < count; ++i) {
    const uint32_t id = views[i].id;
    while (want < wants.states.size() && wants.states[want] < id) ++want;
    while (had < kept->ids.size() && kept->ids[had] < id) ++had;
    const bool wanted = want < wants.states.size() && wants.states[want] == id;
    const bool isNew = had >= kept->ids.size() || kept->ids[had] != id;
    if (wanted || isNew) copy(views[i]), copied[i] = 1;
  }
  size_t at = static_cast<size_t>(std::lower_bound(views.begin(), views.end(), kept->roundFrom,
                                                   [](const UnitView& v, uint32_t id) { return v.id < id; }) - views.begin());
  for (size_t seen = 0, round = 0; seen < count && round < kRound; ++seen) {
    if (at >= count) at = 0;
    if (!copied[at]) copy(views[at]), ++round;
    ++at;
  }
  kept->roundFrom = at < count ? views[at].id : 0;
  kept->ids.resize(count);
  for (size_t i = 0; i < count; ++i) kept->ids[i] = views[i].id;
  if (copyClock.on) copyClock.Add(CopyClock::Ms(t0, t1), CopyClock::Ms(t0, CopyClock::Clock::now()), given && viewsOnce != 0, count);
}

}  // namespace moho::ui
