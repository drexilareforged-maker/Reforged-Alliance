// The land navigator (the original's CAiNavigatorLand + CAiPathNavigator, FA exe, read
// 2026-10-09; engine-ref/specs/pathfinding.md section 4-7, land_motion_blocking.md):
// - SetGoal: the goal cell (moved by the free-spot spiral when the footprint does not fit there),
//   one tick of "thinking", then a search in the army's path queue.
// - The delivered path is a list of cells (with jumps between cluster boundary cells). Each tick
//   the navigator pops points it has passed and, when the unit has come half way to its current
//   target (or a periodic re-check says the way is blocked), advances the target: the farthest of
//   the next 10 path points within 50 cells that a corridor test reaches (TryAdvanceTargetPoint).
//   When none is reachable it searches again from where it is to the next point (a
//   "continuation") and splices the result in; repeated failures re-plan or fail the move.
// - The steering drives to the target; it brakes at the first waypoint after a goal, at spliced
//   continuation points and at the goal (unless a queued move follows), and passes through others.
// - A move succeeds when the unit stands in the last path cell, or when it has not moved for 31
//   ticks; it fails after the retry rules give up.
// - A unit standing where its footprint does not fit gets a terrain-blind path near its start
//   and follows it unchecked until it reaches a cell where it fits.
#pragma once
#include <memory>
#include <utility>
#include <vector>

#include "sim/entity.h"
#include "sim/flowfield.h"  // [flowfield] (step S0d: FlowHandle)
#include "sim/hpath.h"

namespace moho {

class Sim;
class Unit;
struct UnitCommand;

// [flowfield] step S0d, the goal tag (archive/flowfield/design/DESIGN.md 4.1): who gave the navigator its goal. A defaulted
// last parameter of MotionSetGoal, LandNavSetGoal and LandNavSetGoalRect; a caller that passes nothing sets a child goal.
// Four sites in commands.cpp pass a tag (the move task's goal, a dragged waypoint, the patrol / attack-move legs and their
// retarget), all serial (the command stage or a Lua thread). Recorded only: nothing reads it but the statistics until
// the steps that use it (S4, S5, S20).
enum : uint8_t { kGoalChild = 0, kGoalOrder = 1, kGoalFormCell = 2, kGoalReserved = 3 };
struct GoalTag {
  uint8_t kind = kGoalChild;
  UnitCommand* order = nullptr;
};
// [flowfield] step S0d: a tagging site's tag. In a flow game it also sets the order's flowPeak (the most holders it has
// had at a tagging site) and, once, its flowSerial (a number of this game's own, from 1: ids come from a pool and are
// used again). Serial only (the tripwire says so otherwise).
GoalTag LandNavTagOrder(Sim& sim, UnitCommand& c, uint8_t kind);
// [flowfield] step S0d, statistics only (patrol_regoal_arrived): a patrol / attack-move leg goal about to be given to u
// again, while u's navigator is idle and its last goal of this order (its flowSerial) ended in its goal rect, asked at
// the same cell. Reads only.
void LandNavCountRegoal(Sim& sim, Unit* u, const Vec3& goal, const UnitCommand& c);
// [flowfield] step S0d: the snapshot's goal bytes of a unit (5.6): snapGoalKind (0 inactive, else 1 + the goal kind) and
// snapOrderSerial (the goal's order serial; 0 for a child goal or an inactive navigator). Reads the unit's own navigator.
void LandNavSnapTag(Unit* u);

// MOHO64_PAR_NAV (sim/landnav.cpp): a unit test of a navigator's turn played ahead: kind 0 UnitInLine (a = ax, az,
// bx, bz), 1 PathUnitBlocked (a = x, z), its flags and its answer
struct NavQuery {
  uint8_t kind = 0, flags = 0;
  float a[4] = {0, 0, 0, 0};
  bool result = false;
};
struct NavAhead {
  // the recorded answers: [b, b + n) of the worker w's array of this round (sim/landnav.cpp LandNavAheadRun)
  uint32_t w = 0, b = 0, n = 0;
};

struct LandNav {
  PathTraveler pf;
  bool active = false;   // a goal is being worked on
  int state = 0;         // pathnav: 0 done, 1 failed, 2 thinking, 3 first path, 4 continuation, 5 following
  int goal[4] = {0, 0, 0, 0};
  std::vector<PathCell> path;
  PathCell cur, target;
  bool hasTarget = false;
  float advanceDist = 0;  // +0x6c
  int thinkDelay = 0, wait = 0, stuck = 0, retries = 0, replans = 0;
  int spliced = -1;       // +0x5c
  bool fits = false;      // +0x93: the unit's cell fits and is clear
  bool poke = false;      // +0x94: the steering reported a push
  bool attackVariant = false;  // +0x95
  bool adjacent = false;  // +0x96
  bool hasDeadEnd = false;
  PathCell deadEnd;       // +0x2c
  uint32_t lastAdvance = 0;
  int requestMode = 0;    // +0x98
  int pathLayer = 0;      // +0x54: the unit's layer as its navigator last took it (ctor 0x5ad513, 0x5ae4d3)
  bool speedThroughGoal = false;
  bool thinking = true;   // navigator status Thinking: the first waypoint brakes
  bool problem = false;   // ProblemGettingToGoal
  bool startedThisTick = false;
  Vec3 prevPos;
  // formation following (formations.md 9): +0x90 inFormation, +0x91 waiting for the leader,
  // +0x92 following the slot, +0x7c cached leader, +0x84 last followed slot, +0x78 last failed follow
  bool inFormation = false, waiting = false, following = false;
  uint32_t cachedLeader = 0;
  Vec3 lastFollow;  // +0x84: while +0x92 is set and this is not zero, it is the target position (GetTargetPos 0x5ad8b0)
  uint32_t lastFail = 0;
  // [flowfield] statistics (MOHO64_FLOW_STATS): the beat the goal was given, and whether its first path is still due
  uint32_t goalTick = 0;
  bool firstDue = false;
  // [flowfield] phase 3a, arrival spread: the goal the order gave (before FlowSpreadGoals moved this unit's own goal to
  // its spot beside it), which SetGoal's "the same goal again" test compares with while `spread` is set
  bool spread = false;
  int spreadFrom[4] = {0, 0, 0, 0};
  // [flowfield] phase 3b, patience: the goal's first path came from the flow fields (and reached the goal), and how
  // many times a move that ended far from it was taken up again (FlowPatience)
  bool flowMove = false, flowReached = false;
  int patience = 0;
  // [flowfield] build 4d: the goal belongs to a group order of a flow game (FlowGroupOrder at a first path's request),
  // whichever search served its paths: patience covers it too (a classic first path, a replan after retries)
  bool flowGroup = false;
  // [flowfield] statistics only (step S0c; never read by the game, not in the navigators' fingerprint part): the unit's
  // position at the last beat's count (LandNavStageEnd), for nav_stand_beats / flow_stand_beats
  Vec3 statPos;
  // [flowfield] step S0d, the data batch (DESIGN.md 4.1, 3.6, 3.7, 3.2; 5.6). Default-initialised; nothing of the game
  // reads them yet. They are in the navigators' fingerprint part (LandNavHash). The goal tag as SetGoal stored it: the
  // kind (kGoalChild ...), whether its order is a group order of a flow game (its flowPeak >= FlowMinGroup), the order's
  // serial (0: none), the rect as asked (before the free-spot search); the order serial of the last goal that ended in
  // its goal rect (not a stuck end; read from S5); the follower's hand-out mark (S24)
  uint8_t goalKind = kGoalChild;
  bool orderGroup = false;
  uint32_t orderSerial = 0;
  int asked[4] = {0, 0, 0, 0};
  uint32_t arrivedSerial = 0;
  bool ffOut = false;
  // (3.7) the stuck policy's hold: beats left, holds this goal, beats stood with the goal
  int hold = 0, holds = 0;
  uint32_t stoodBeats = 0;
  // (3.2, S24 to S28) the follower: its field, the field's change stamp, the last ensured tile (map, stamp), its stored
  // direction and hand direction, its cell and the last valid one, the watchdog's and the slow test's marks, the hand's
  // beat, its mode, wobble and hug counts, the near-enough radius
  FlowHandle fh;
  uint32_t fchange = 0;
  std::pair<int, uint32_t> ensured{-1, 0};
  float fdirX = 0, fdirZ = 0, handX = 0, handZ = 0;
  PathCell fcell{-1, -1}, fvalid{-1, -1};
  Vec3 watchPos;
  uint32_t watchTick = 0;
  Vec3 slowPos;
  uint32_t slowTick = 0, handTick = 0;
  uint8_t fmode = 0;
  int wobble = 0, hug = 0, arriveR = 0;
  // [flowfield] step S0d, STATISTICS ONLY (never read by the game; NOT in the fingerprint part): the odometer since the
  // goal (cells, added in LandNavStageEnd's count loop), where the goal was given, the beat a continuation was asked and
  // its cause (0 wait, 1 layer, 2 poke, 3 no advance), the beat and the reason of the last end (1 ok in the goal rect,
  // 2 ok short of it, 3 stuck, 4 failed, 5 taken up again by patience), the beat a reclaim walk ended (the 30-beat watch),
  // and whether the first path was read off the flow fields (FlowWork; OnPath's stretch); the odometer's last position
  // and the beat a replan after the retries (mode 1) was asked
  double odo = 0;
  Vec3 statFrom, odoPos;
  uint32_t statMode1Tick = 0;
  uint32_t contTick = 0;
  uint8_t contCause = 0;
  uint32_t statEndTick = 0;
  uint8_t statLastWhy = 0;
  uint32_t statReclaimTick = 0;
  bool statFlowPath = false;
  // (form_left_behind) a Form member's order goal (its UnitCommand's pos), the square of the reach round it the march
  // scene uses (8 + 2.2 sqrt(holders), tests/scene.lua; 0: not a Form member's goal), and whether it has stood within it
  Vec3 statOrderPos;
  float statReach2 = 0;
  bool statArrived = false;
  // (unit+0x124, the AltFootprint flag of UpdateWaterFavorAltFootprintMode 0x5adc70, is the unit's own:
  // Unit::altFootprintNav)
};

// [flowfield] Counters from code outside landnav.cpp (step S0c; archive/flowfield/design/design-measure.md 2.3): each
// kind is printed as "flowstats <name> <count>" (landnav.cpp kFlowNoteNames). Atomics added with relaxed order, so a
// count is the same at any thread count whenever the game is. Nothing unless MOHO64_FLOW_STATS; FlowNoteAdd never makes
// the navigators' state (a note before it exists is not counted). The steps after S0c add their kinds here.
enum class FlowNote : uint8_t {
  kMovesStarted,  // moves_started: goals given a first path request (RequestPath), both pathings
  // [flowfield] step S0d (DESIGN.md S0d, 5.6; design-measure.md 2.3). All counts, both pathings unless said.
  kGoalKindChild, kGoalKindOrder, kGoalKindFormCell, kGoalKindReserved,  // goal_kind_*: goals SetGoal took, by tag
  kSpreadChild, kSpreadOrder, kSpreadFormCell, kSpreadReserved,  // spread_*: spots given, by the goal's kind (kGoal* order)
  kSpreadRegive,      // spread_regive: spots given to a unit its order's spread had given one before
  kSpreadNoSlot,      // spread_noslot: travellers of a spread order left without a spot (more units than spots)
  kSpotsMade,         // spots_made: spots an order's spread made
  kSpotNotClear,      // spot_notclear: spots given with no clear line (Reach) from the order's centre
  kPatrolRegoalArrived,  // patrol_regoal_arrived: leg goals given again to a unit whose last goal of that order ended in its rect
  kFormEndN, kFormEndOffsetSum,  // form_end_n, form_end_offset_sum: formation-cell goals ended; milli-cells from the asked rect
  kRallyEndOnReserved, kRallyEndOffReserved,  // rally_end_*: reserved goals ended in / out of their rect
  kChildTaskMoves, kMovesOutOfRange,  // child goals of a work task ended; of those, out of the task's range (approximate)
  kReclaimWalks, kReclaimStarted,     // reclaim walks ended; of those, the reclaim started within 30 beats
  kEligLostPeak,      // elig_lost_peak: first requests too small for flow fields while their order's flowPeak was not
  kContCauseWait, kContCauseLayer, kContCausePoke, kContCauseNoAdvance,  // cont_cause_*: continuations asked, by cause
  kMode1Flow, kMode1Classic,  // mode1_*: replans after the retries (mode 1), by flowMove
  kDeliveriesFlow, kDeliveriesClassic,  // deliveries_*: paths delivered (OnPath), read off the flow fields or searched
  kRegoalUnderwayNear10, kRegoalUnderway10To30, kRegoalUnderwayFar,  // a new goal while following / continuing
  kPathEdgeCellsFlow, kPathInteriorFlow, kPathEdgeCellsClassic, kPathInteriorClassic,  // first paths' interior waypoints
  kSubPathBlocked,    // sub_path_blocked: flow paths of a Water-layer traveller with a cell its grid without Sub refuses
  kFavorWaterFlow,    // favor_water_flow: flow paths of FAVORSWATER units
  kDirtyStructureAdd, kDirtyStructureRemove, kDirtyProp, kDirtyPropNoCaps, kDirtyTerrain, kDirtyNoop,  // dirty_*
  kCount
};
void FlowNoteAdd(Sim& sim, FlowNote what, uint64_t n = 1);

// [flowfield] One beat's navigator and flow counts (step S0c), set by LandNavStageEnd when MOHO64_FLOW_STATS or
// MOHO64_FLOW_BEATS is on; the beat file's (sim.cpp PhaseTimer::WriteBeat).
struct LandNavBeat {
  uint32_t tick = 0;
  double flowMs = 0;       // FlowWork's wall time (MOHO64_PROFILE or MOHO64_FLOW_STATS; else 0)
  uint64_t flowWork = 0;   // FlowWork's work: goal-field nodes settled + 256 a tile made + path cells read (no clock)
  uint64_t flowPaths = 0;  // flow requests FlowWork answered (with a path, or sent to the classic queue)
  uint64_t units = 0;      // units in the armies' stage order
  uint64_t navActive = 0, flowActive = 0, stood = 0;  // navigators active; of those on a flow move; active and unmoved
};
// The last LandNavStageEnd's values (false: no navigators' state, or neither switch on).
bool LandNavBeatValues(const Sim& sim, LandNavBeat* out);

// [flowfield] The navigators' fingerprint part (MOHO64_FINGERPRINT_NAV=1, sim/fingerprint.cpp; step S0c; DESIGN.md 5.4):
// every land navigator in unit-id order (its state, goal, cells, path, counters, flags, the flow fields of the
// navigator and of its path request), the flow queue's units in order, the arrival spreads sorted by content, and per
// flow map its change stamps and its goal fields' identities (FlowTables::StateHash). Only sim records: never what the
// flow tables' caches hold (fields' contents, tiles), so the cache gate (MOHO64_FLOW_NOCACHE) compares it too; never
// the statistics' own fields. Reads only; on the sim's thread after the beat; never makes the navigators' state.
uint64_t LandNavHash(const Sim& sim);

// Start a move to world position `goal` (land units). speedThrough: drive through the goal. ([flowfield] tag: step
// S0d's goal tag, a child goal unless given)
void LandNavSetGoal(Sim& sim, Unit* u, const Vec3& goal, bool speedThrough, GoalTag tag = {});
// FindFreeSpot 0x62b200: the nearest place to *pos where the unit's footprint fits (false: none found).
bool LandFreeSpot(Sim& sim, const Unit* u, Vec3* pos);
// The path tables' background cluster build (beat start, before the armies).
void LandNavBackground(Sim& sim);
// The goal as a rect of cells [x0, x1) x [z0, z1) (a 1x1 goal moves to a free spot nearby).
void LandNavSetGoalRect(Sim& sim, Unit* u, int x0, int z0, int x1, int z1, bool speedThrough, GoalTag tag = {});
// The unit's move is aborted: the navigator forgets its goal (no event).
void LandNavStop(Sim& sim, Unit* u);
void LandNavGone(Sim& sim, Unit* u);  // KillCleanup deleted the navigator: its waiting search leaves the queue
void LandNavSetSpeedThrough(Unit* u, bool on);
// Per tick, the navigators' stages. CArmyImpl::OnTick 0x6ffd70 runs each army's brain stages in turn, army by army
// (0x6ffe83..0x6ffe9f: navigators brain+0xa8, steering +0xac, attackers +0xb0), so an army's navigators come after
// the armies before it have steered and fired: LandNavStageBegin once, LandNavTickUnits with each army's units in
// its turn (Sim::Tick), then LandNavStageEnd (the path queues' work and what it delivered).
void LandNavStageBegin(Sim& sim);
void LandNavTickUnits(Sim& sim, const std::vector<Unit*>& units);
void LandNavStageEnd(Sim& sim);
// The steering's push ended (Func1 0x5a3e80).
void LandNavPoke(Unit* u);
bool LandNavActive(const Unit* u);
// Lua navigator queries: the current target / goal (world), status 0 idle 1 thinking 2 steering.
bool LandNavTarget(const Unit* u, Vec3* out);
bool LandNavGoal(const Unit* u, Vec3* out);
int LandNavStatus(const Unit* u);
// CAiNavigatorLand::HasGoodPath 0x5a3eb0: the path navigator (+0x68) is in state 5 (following its path)
bool LandNavHasGoodPath(const Unit* u);
// The path navigator's state (+0xc; 0 without a navigator)
int LandNavPathState(const Unit* u);
// Structures changed occupancy in cells [x0, x1) x [z0, z1).
void LandNavDirty(Sim& sim, int x0, int z0, int x1, int z1);
// Before the occupancy (cells [x0, x1) x [z0, z1)) or the heights (vertices [vx0, vx1] x [vz0, vz1]) change: the
// cluster data the background paid for is made from the grids as they still are (HPathTables::BeforeOccupancyChange).
void LandNavBeforeOccupancy(Sim& sim, int x0, int z0, int x1, int z1);
void LandNavBeforeTerrain(Sim& sim, int vx0, int vz0, int vx1, int vz1);
// The heightfield vertices [vx0, vx1] x [vz0, vz1] changed (FlattenMapRect): the path tables drop the cluster data
// they made ahead there (HPathTables::TerrainChanged).
void LandNavTerrainChanged(Sim& sim, int vx0, int vz0, int vx1, int vz1);
// Can the unit's footprint stand at world (x, z)? (Unit::WontFitAt 0x62aa90, negated)
bool UnitFitsAt(Sim& sim, const Unit* u, float x, float z);
// FootprintFits at a cell (terrain and structures).
bool LandCellFits(Sim& sim, const Unit* u, int x, int z);
// SFootprint::FitsAt 0x720aa0 of the unit's BLUEPRINT footprint (bp+0xd8) at world (x, z): its own cell
bool LandFitsAtBp(Sim& sim, const Unit* u, float x, float z);
// The path navigator follows its formation slot (state 6): the land navigator's FollowingLeader.
bool LandNavFollowingSlot(const Unit* u);
// Drops the sim's path tables (Sim::~Sim: they point into this sim's navigation grids) and prints its profile
// (MOHO64_PROFILE).
void LandNavForget(Sim& sim);
// [flowfield] CanPathTo in a flow-field game (Options.ReforgedPathing): 1 / 0 from the flow tables' islands, -1 when
// the classic search is to answer (a classic game, a start that is not standable, a goal off the grid).
int LandFlowCanPath(Sim& sim, const NamedFootprint& f, const Vec3& from, const Vec3& to);
// [flowfield] a classic CanPathTo search and its seconds (MOHO64_FLOW_STATS)
void LandNavCountCanPath(Sim& sim, double seconds);
// [flowfield] MOHO64_FLOW_CHECK: an island answer against the classic one (counted; the first few differences logged)
void LandNavCheckCanPath(Sim& sim, bool island, bool classic, const Vec3& from, const Vec3& to);

}  // namespace moho
