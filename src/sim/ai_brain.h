// The classic AI brain's own small state and the CAiBrain methods that read or write it (sim/ai_brain.cpp):
// the current enemy (GetCurrentEnemy, SetCurrentEnemy), the current plan (SetCurrentPlan), the army's no-rush
// timer (GetNoRushTicks), SetGreaterOf, IsOpponentAIRunning, FindClosestArmyWithBase, and the attack vectors
// (SetUpAttackVectorsToArmy, GetAttackVectors, PickBestAttackVector).
//
// What the original keeps (FA exe, read 2026-10-15; the addresses are in sim/ai_brain.cpp):
// - CAiBrain +0x34 its army, +0x38 the current enemy (an IArmy*, null = none), +0x40 the plan (a std::string that
//   only SetCurrentPlan writes), +0x5c the attack vectors (a vector of SPointVector: a point and a direction, six
//   floats), +0x70 the category the last SetUpAttackVectorsToArmy used.
// - CArmyImpl +0x1cc the no-rush timer in beats: the army's ctor sets it from ScenarioInfo.Options.NoRushOption
//   (FAF's patch: 600 per minute, 'Off' = 0), and every OnTick takes one off while it is above 0.
// - The attack vectors are only computed when a script asks (SetUpAttackVectorsToArmy). CArmyImpl::OnTick
//   0x6fff4d also calls CAiBrain::ProcessAttackVectors for every army when the sim vars AI_RenderDebugAttackVectors
//   (default off) and AI_DebugArmyIndex (default -1) are set - a debug view set by console command only
//   (DoSimCommand, a DebugCommand message, which we do not handle), so that call is not made here.
#pragma once
#include "script/lua.hpp"

namespace moho {

class Sim;
class Army;  // [norush]

// Each army's brain state and no-rush timer, made with the armies (the CArmyImpl ctor reads NoRushOption): call
// after the armies exist and ScenarioInfo.Options is set, before the brains' OnCreateArmyBrain.
void InitBrainState(Sim& sim);

// The view's no-rush circle of the 0-based army (ui request 45): the timer in beats as GetNoRushTicks gives it now,
// the radius and the offsets in x and z (the original's army+0x1cc .. +0x1d8). False for no such army.
bool NoRushOf(const Sim& sim, int army, int* ticks, float* radius, float* offX, float* offZ);

// [norush] The no-rush rule (game fix 35). While an army's timer runs (GetNoRushTicks > 0) the original keeps its
// units to a circle: the army's start plus its offsets (army+0x1c4 + 0x1d4, +0x1c8 + 0x1d8), the radius army+0x1d0,
// on the map plane. Read in the Steam build of the original program (SupremeCommander.exe of 2011-08-29, whose army
// layout is FAF 3839's): the four places that read the timer, each "the place is outside when
// sqrt(dx^2 + dz^2) > radius", dx = centre x - place x:
// - ProcessUnitCommand (FAF 0x6ef9e0, Steam 0x6f6789..0x6f6803), right after the playable-rect test, on the same
//   place: an order with a target (an entity's position, else the order's point) outside the circle is refused by
//   the unit (it does not take it; the clear does not happen for it). Every way an order reaches a unit goes
//   through it (the command stream, the scripts' Issue*, platoons, the auto-attack): commands.cpp
//   RefusesTargetOutside, and the scripts' transport orders (transport.cpp).
// - UNIT_IssueFactoryCommand (FAF 0x6f14d0, Steam 0x6f7fa7..0x6f8016): a factory whose army's timer runs does not
//   get a rally order with a target whose issue point is outside (commands.cpp IssueFactoryFromStream, build.cpp
//   IssueFactoryCommand).
// - Unit::GetBlipsInRange (FAF 0x6acc60, Steam 0x6b3933..0x6b3982): the weapons' list of enemies leaves out every
//   unit standing outside the circle (combat.cpp BlipsInRange).
// - CUnitPatrolTask::EvaluatePatrolReclaimAttack (FAF 0x61bfd3, Steam 0x622abc..0x622b2a): a patrolling unit's
//   candidates outside the circle are passed over (commands.cpp PatrolReclaimTarget).
// Nothing else reads the timer: a unit that stands outside is not stopped or moved, and an order to a place inside
// is taken whatever the path. Off (or a run-out timer): every test below says "inside" and changes nothing.
struct NoRushCircle {
  float x = 0, z = 0, radius = 0;
};
// The army's circle when its timer runs now; false (and nothing to test) when it does not or there is no army.
bool NoRushCircleOf(const Sim& sim, const Army* army, NoRushCircle* out);
// (x, z) outside the circle: the original's float sqrt of dz^2 + dx^2 compared with the radius (a NaN is inside).
bool OutsideNoRush(const NoRushCircle& c, float x, float z);
// Both at once, for one place: ProcessUnitCommand's and UNIT_IssueFactoryCommand's test.
bool NoRushRefuses(const Sim& sim, const Army* army, float x, float z);

// The CAiBrain methods listed above.
void RegisterBrainBindings(lua_State* L);

}  // namespace moho
