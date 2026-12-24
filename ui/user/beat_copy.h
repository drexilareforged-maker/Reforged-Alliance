#pragma once
// [supcom-fork] What the interface takes of a beat, copied by the thread that ran it (step 9, 2026-12-24). In a local game
// or a replay the beats' thread may begin the next beat while the interface's thread is still busy with a frame
// (GameSession::RunBeats), so the interface no longer reads the simulation for a beat's sync: the views of the units, their
// recon, the states it asks for and the session's facts are in here. RefreshUserUnits and UserState::CopyFromSimulation
// read them in place of the simulation, with the same result.
#include <cstdint>
#include <map>
#include <string>
#include <vector>

#include "sim/sim.h"
#include "sim/sim_view.h"


namespace moho::ui {

// What the interface wants copied beside what every beat copies: told with each beat's sync (RefreshUnitCopies), taken by the
// beats that come after it.
struct BeatWants {
  std::vector<uint32_t> states;         // the units whose state was asked lately, and the selected ones
  std::map<std::string, bool> builders;  // whether a blueprint builds anything (UnitStore::builders)
  size_t categorySets = 0;               // how many category sets the interface has
};

struct BeatCopy {
  bool taken = false;  // (its units given to the interface: a second sync of the same beat brings them nothing new)
  std::vector<UnitView> views;
  std::vector<uint32_t> recon;  // beside `views`: ReconOf for the focus army
  size_t categoryFrom = 0;      // the category sets from this one on
  std::vector<std::vector<uint64_t>> categorySets;
  std::vector<std::string> armyRestricted;
  struct State {
    uint32_t id = 0;
    bool builds = false;  // (its `restricted` is there)
    UnitStateView state;
    std::vector<std::string> restricted;
  };
  std::vector<State> states;
  size_t stateCount = 0;  // (of `states`, those of this beat: the rest keeps its room)
  // the session's facts (UserState::CopyFromSimulation)
  EconomyTotals economy;
  uint32_t tick = 0;
  int focusArmy = -1, pauseOwner = -1;
  bool isReplay = false, endGame = false, hasMap = false, hasWater = false;
  float waterElevation = 0;
  std::vector<std::string> commandSources;
  std::vector<ArmyView> armies;
  std::vector<std::vector<int>> armySources;
  std::vector<ResourceDeposit> deposits;
};

// What the beats' thread keeps from one copy to the next: the units it knew, and where the round of the others' states goes on.
struct BeatCopyKept {
  std::vector<uint32_t> ids;
  uint32_t roundFrom = 0;
};

// The session's facts of `sim`; and all of a beat's copy. (No beat runs: on the beats' thread between two, or while none does.)
void CopySessionFacts(const Sim& sim, BeatCopy* out);
void TakeBeatCopy(Sim& sim, const BeatWants& wants, BeatCopyKept* kept, BeatCopy* out);

}  // namespace moho::ui
