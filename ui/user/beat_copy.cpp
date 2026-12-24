// [supcom-fork] A beat's copy for the interface: beat_copy.h.
#include "user/beat_copy.h"

#include <algorithm>

#include "core/workers.h"
#include "sim/session.h"

#include "sim/terrain.h"

namespace moho::ui {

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

void TakeBeatCopy(Sim& sim, const BeatWants& wants, BeatCopyKept* kept, BeatCopy* out) {
  constexpr size_t kRound = 300;  // (as RefreshUnitCopies' kCopyRound)
  out->taken = false;
  UnitViews(sim, &out->views, &sim.workers());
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
}

}  // namespace moho::ui
