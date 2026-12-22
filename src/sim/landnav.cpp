// The land navigator (see landnav.h). Function names and addresses refer to the FA exe;
// engine-ref/specs/pathfinding.md and land_motion_blocking.md give the details.
#include "core/sim_heap.h"
#include "sim/landnav.h"
#include "sim/write_trap.h"
#include "sim/collision.h"
#include "sim/entity_grid.h"
#include "sim/steering.h"
#include "sim/formation.h"
#include "sim/air.h"
#include "sim/commands.h"
#include "sim/combat.h"
#include "sim/flowfield.h"  // [flowfield]
#include "sim/build.h"            // [flowfield] (step S0d: the work tasks of child goals, statistics only)
#include "sim/placement_test.h"   // [flowfield] (step S0d: placement::FootprintOf)

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <map>
#include <optional>
#include <set>

#include "core/log.h"
#include "core/trace.h"
#include "core/speculate.h"
#include "core/workers.h"
#include "sim/navigation.h"
#include "sim/sim.h"
#include "sim/terrain.h"
#include "sim/units.h"
#include "sim/vecmath.h"

namespace moho {

namespace {

constexpr float kInf = std::numeric_limits<float>::infinity();
// TryAdvance's distance limit (0x5af8c7..0x5af8df): the path point's distance from the current cell in cells,
// sqrt(dx^2 + dz^2) on the x87 (fild, fmul, faddp, fsqrt), against FAF's exe global 0x1292b54, a float, default 50.0,
// which FAF's simInit.lua (589-590) sets to 9999 through SetNavigatorPersonalPosMaxDistance (setter 0x128cf27:
// luaL_optnumber(L, 1, 50.0), fstp). That is why the oracle took targets 86 cells ahead (2026-10-09). Sim::
// navPersonalPosMaxDistance holds it per sim; the distance is taken in double (exact for the squares; its sqrt
// compares with the limit as the x87's does). MOHO64_NAV_LOOK overrides.
float LookAhead(const Sim& sim) {
  static const char* e = getenv("MOHO64_NAV_LOOK");
  return e ? static_cast<float>(atof(e)) : sim.navPersonalPosMaxDistance;
}

bool Dbg() {
  static const bool on = getenv("MOHO64_DEBUG_NAV") != nullptr;
  return on;
}

// ---- MOHO64_PAR_NAV: a navigator's turn played ahead (see LandNavAheadRun) ----
// (the play-ahead stops at the first step that would change shared state or make something lazily)
struct NavDryStop {};
struct NavDry {
  ReadLog* log;
  std::vector<NavQuery>* q;
  std::vector<const Unit*>* logged;  // (the units logged in this turn: each once)
};
struct NavReplay {
  const NavQuery* q = nullptr;  // (n of them)
  size_t n = 0;
  size_t at = 0;
  bool on = false, verify = false;
  std::string diff;
};
thread_local NavDry* tl_navDry = nullptr;        // a worker playing a turn ahead
thread_local NavReplay* tl_navReplay = nullptr;  // the sim's thread at a turn played ahead

// What a unit test reads of a unit that the navigators' stage can change (an Execute or the air navigator before
// the unit's turn): its states (the bit word of UnitStateSet), footprint flags, life, attachment, layer, formation,
// guard / focus / creator. (Positions, shapes, the grids and the blueprints do not change in this stage.)
// (one derived read: the fields packed one after another into a fixed record, the layer as its length and its first
// 16 characters; a longer layer is also read as its string object, as before)
constexpr size_t kLayerChars = 16;
void NavPackUnit(const void* obj, void* out) {
  const Unit* e = static_cast<const Unit*>(obj);
  unsigned char* o = static_cast<unsigned char*>(out);
  size_t at = 0;
  auto put = [&](const void* p, size_t n) {
    std::memcpy(o + at, p, n);
    at += n;
  };
  put(e->unitStates.bitsAddress(), sizeof(uint64_t));
  put(&e->altFootprintNav, sizeof e->altFootprintNav);
  put(&e->altFootprintForced, sizeof e->altFootprintForced);
  put(&e->dead, sizeof e->dead);
  put(&e->destroyQueued, sizeof e->destroyQueued);
  put(&e->immobile, sizeof e->immobile);
  put(&e->parentId, sizeof e->parentId);
  put(&e->transport, sizeof e->transport);
  put(&e->army, sizeof e->army);
  put(&e->form, sizeof e->form);
  put(&e->formLeader, sizeof e->formLeader);
  put(&e->formPathDelay, sizeof e->formPathDelay);
  put(&e->formRank, sizeof e->formRank);
  put(&e->guardedId, sizeof e->guardedId);
  put(&e->focusId, sizeof e->focusId);
  put(&e->creatorId, sizeof e->creatorId);
  const uint64_t len = e->layer.size();
  put(&len, sizeof len);
  put(e->layer.data(), std::min<size_t>(len, kLayerChars));
}
constexpr uint32_t kNavPackBytes = sizeof(uint64_t) + 5 * sizeof(bool) + sizeof(uint32_t) +
                                   sizeof(std::shared_ptr<struct TransportObj>) + sizeof(Army*) + sizeof(void*) +
                                   sizeof(uint32_t) + sizeof(int) + sizeof(float) + 3 * sizeof(uint32_t) +
                                   sizeof(uint64_t) + kLayerChars;
static_assert(kNavPackBytes <= ReadLog::kMaxDerived, "NavPackUnit");
void NavLogUnit(ReadLog& log, const Unit* e) {
  static_assert(sizeof(*e->unitStates.bitsAddress()) == sizeof(uint64_t), "the state bits");
  static_assert(sizeof(e->form) == sizeof(void*), "form");
  log.Derived(NavPackUnit, e, kNavPackBytes);
  if (e->layer.size() > kLayerChars) log.Raw(&e->layer, sizeof e->layer);
}
// (the filters' category caches are made lazily from the sim's blueprints: a turn played ahead that would make one
// stops; the serial turn makes it)
// (a unit whose naval / airCat value is not cached: readable ahead when its category mask is made)
bool CategoryCachesReadable(const Unit* w) {
  const MotionBlueprint* b = w->motion.bp;
  if (!b || !w->blueprint) return true;
  const Sim& sim = *Sim::From(w->luaState());
  if (b->naval < 0 && !BpCategoryMaskIfMade(sim, "NAVAL")) return false;
  if (b->airCat < 0 && !BpCategoryMaskIfMade(sim, "AIR")) return false;
  return true;
}
void NavDryCandidate(const Unit* e) {
  // (each unit once a turn: the turn played ahead changes nothing, so a unit's bytes are the same at every test)
  std::vector<const Unit*>& seen = *tl_navDry->logged;
  if (std::find(seen.begin(), seen.end(), e) != seen.end()) return;
  seen.push_back(e);
  NavLogUnit(*tl_navDry->log, e);
  if (!CategoryCachesReadable(e)) throw NavDryStop{};
}
// sim.EnsureUnitGrid() in the navigators' tests: a turn played ahead finds it made (LandNavAheadRun) or stops
void NavEnsureUnitGrid(Sim& sim) {
  if (tl_navDry) {
    if (sim.UnitGridDue()) throw NavDryStop{};
    return;
  }
  sim.EnsureUnitGrid();
}
// A unit test at a turn played ahead: the recorded answer of the next test, if it is this one; a test asked out of
// that order ends the recorded answers for this turn. In verify, the answer is made anyway and compared.
bool NavReplayTake(uint8_t kind, uint8_t flags, const float* a, bool* out) {
  NavReplay& r = *tl_navReplay;
  if (!r.on) return false;
  if (r.at >= r.n) {
    r.on = false;
    return false;
  }
  const NavQuery& q = r.q[r.at];
  if (q.kind != kind || q.flags != flags || std::memcmp(q.a, a, sizeof q.a) != 0) {
    r.on = false;
    return false;
  }
  ++r.at;
  *out = q.result;
  return true;
}
void NavRecord(uint8_t kind, uint8_t flags, const float* a, bool result) {
  NavQuery q;
  q.kind = kind;
  q.flags = flags;
  std::memcpy(q.a, a, sizeof q.a);
  q.result = result;
  tl_navDry->q->push_back(q);
}

}  // namespace

// [flowfield] MOHO64_FLOW_STATS (archive/flowfield/PLAN.md phase 0): the navigators' path statistics, printed when the
// sim goes, in either pathing mode; "1" prints them to stderr, any other value is also a file to write them to. They
// change nothing in the game.
namespace {
// (its own read, not Sim::flow's: BlocksFor and ~LandNavState ask it with no sim at hand; Sim::flow.stats holds the
// same value, for the print of the switches)
bool FlowStatsOn() {
  static const bool on = FLOW_TEST_GETENV("MOHO64_FLOW_STATS") != nullptr;  // ([flowfield rel51] never in a release build)
  return on;
}
}  // namespace
struct NavPathStats {
  std::atomic<uint64_t> firstAsked{0}, contAsked{0}, retries{0}, stuckEnds{0}, succeeded{0}, failed{0};
  // continuations and stuck give-ups by the unit's distance (cells) from its goal: within 10, 10 to 30, farther
  std::atomic<uint64_t> contBy[3] = {0, 0, 0}, stuckBy[3] = {0, 0, 0};
  std::atomic<uint64_t> patienceTaken{0}, patienceSpent{0};  // phase 3b: moves taken up again; given up after all tries
  // phase 3b part 2: what the navigator's unit tests of a flow traveller (in its own turn) met: 0 another army's unit,
  // 1 an own unit not moving (no move, or its flow move ended), 2 an own unit on a classic move, 3 an own flow traveller
  // of another order standing (not Moving), 4 the same moving; 5 own flow travellers passed (the pass-through rule);
  // 6 an own flow traveller of the same order
  std::atomic<uint64_t> blockBy[8] = {0, 0, 0, 0, 0, 0, 0, 0};  // (7: an own unit whose move ended more than 30 cells from its goal)
  // flow moves ended more than 20 cells from the goal without patience: the path stopped short of the goal (another
  // island, or the nearest cell), patience spent, or in a goal rect that is that far (never)
  std::atomic<uint64_t> farEnds[4] = {0, 0, 0, 0};  // (3: a move whose path is not a flow path)
  uint64_t flowQueued = 0, flowFound = 0, flowFallback = 0, flowWhy[5] = {0, 0, 0, 0, 0};
  uint64_t flowBeats = 0, flowMostInBeat = 0;
  double flowSeconds = 0, flowMostBeatSeconds = 0;
  // CanPathTo (scripts, on the sim's thread): answered from the flow tables' islands, or by the classic search
  uint64_t canPathIsland = 0, canPathClassic = 0, canPathChecked = 0, canPathDiffer = 0;
  double canPathIslandSeconds = 0, canPathClassicSeconds = 0;
  uint64_t spreadGroups = 0, spreadUnits = 0, spreadRestored = 0;  // phase 3a: groups and units given spots
  std::vector<uint32_t> waits;  // beats from a goal to its first path (OnPath, on the sim's thread)
  // step S0c (DESIGN.md 5.6, design-measure.md 2.3): FlowNoteAdd's counts (atomics: also from turns); the flow work from
  // FlowCounters' deltas round FlowWork (sim's thread); the navigators each beat (LandNavStageEnd, sim's thread)
  std::atomic<uint64_t> notes[static_cast<size_t>(FlowNote::kCount)]{};
  uint64_t flowWorkTotal = 0, flowWorkMax = 0;
  uint32_t flowWorkMaxTick = 0;
  uint64_t navActiveBeats = 0, navFlowBeats = 0, navStandBeats = 0, flowStandBeats = 0;
  // [flowfield] step S0d (DESIGN.md S0d, 5.6; design-measure.md 2.3). Atomics where turns add (only added to: the same at
  // any thread count whenever the game is); the samples and the gauge on the sim's thread only (OnPath, LandNavStageEnd).
  // first path requests by order type (kOrderNames) and eligibility reason (kEligNames), both pathings (QueueSearch)
  std::atomic<uint64_t> elig[14][8]{};
  // moves ended (Execute): [ok, stuck, failed][order type][flowMove: 0 flow, 1 classic]; and by goal kind
  std::atomic<uint64_t> ends[3][14][2]{};
  std::atomic<uint64_t> endsKind[3][4]{};
  // the blocks of a flow traveller's unit tests that passed the shape test, by BlocksFor's kind (blockhit_*)
  std::atomic<uint64_t> blockHit[8]{};
  std::atomic<uint64_t> formEndMax{0};  // form_end_offset_max (milli-cells)
  // beats from a continuation's request to its delivery; from a mode-1 replan's to its delivery [flow, classic]
  std::vector<uint32_t> contWaits, mode1Waits[2];
  // x 1000: a first path's waypoint line over its straight line (stretch) and over the octile distance (stretch_oct);
  // a move's odometer over its straight line (travel); [flow, classic]
  std::vector<uint32_t> stretch[2], stretchOct[2], travel[2];
  // form_left_behind, the last beat's gauge: [state: 0..6 active, 7 idle][last end: none ok short stuck failed patience]
  uint64_t formLeft[8][6] = {};
  uint64_t formLeftTotal = 0;
  uint64_t bytesPeak = 0;  // tables_bytes_peak (FlowTables::BytesEstimate after a beat's flow work)
};
// (step S0c) FlowNote's names in flowstats.txt, in FlowNote's order
constexpr const char* kFlowNoteNames[] = {
    "moves_started",
    // [flowfield] step S0d
    "goal_kind_child", "goal_kind_order", "goal_kind_formcell", "goal_kind_reserved",
    "spread_child", "spread_order", "spread_formcell", "spread_reserved",
    "spread_regive", "spread_noslot", "spots_made", "spot_notclear",
    "patrol_regoal_arrived",
    "form_end_n", "form_end_offset_sum",
    "rally_end_on_reserved", "rally_end_off_reserved",
    "child_task_moves", "moves_out_of_range", "reclaim_walks", "reclaim_started",
    "elig_lost_peak",
    "cont_cause_wait", "cont_cause_layer", "cont_cause_poke", "cont_cause_noadvance",
    "mode1_flow", "mode1_classic",
    "deliveries_flow", "deliveries_classic",
    "regoal_underway_near10", "regoal_underway_10_30", "regoal_underway_far",
    "path_edge_cells_flow", "path_interior_flow", "path_edge_cells_classic", "path_interior_classic",
    "sub_path_blocked", "favor_water_flow",
    "dirty_structure_add", "dirty_structure_remove", "dirty_prop", "dirty_prop_nocaps", "dirty_terrain", "dirty_noop"};
static_assert(sizeof(kFlowNoteNames) / sizeof(kFlowNoteNames[0]) == static_cast<size_t>(FlowNote::kCount),
              "a name for each FlowNote");
// [flowfield] step S0d: the order types and eligibility reasons of the elig_ / ok_ / stuck_ / failed_ keys
// (design-measure.md 2.3), the goal kinds' names, the end reasons and navigator states of form_left_behind
constexpr const char* kOrderNames[14] = {"none",  "move",       "formmove", "aggmove",  "formaggmove",
                                         "attack", "formattack", "patrol",   "formpatrol", "guard",
                                         "build",  "reclaimrepair", "transport", "other"};
constexpr const char* kEligNames[8] = {"flow", "mode", "nostart", "nogoal", "rect", "small1", "small2_3", "small4_7"};
constexpr const char* kKindNames[4] = {"child", "order", "formcell", "reserved"};
constexpr const char* kEndNames[3] = {"ok", "stuck", "failed"};
constexpr const char* kWhyNames[6] = {"none", "ok", "short", "stuck", "failed", "patience"};
constexpr const char* kStateNames[8] = {"s0", "s1", "think", "first", "cont", "follow", "slot", "idle"};
namespace {
// the unit's head order as a key's order type (CommandType, commands.h)
int OrderClass(const Unit* u) {
  if (u->commands.empty() || !u->commands.front()) return 0;
  switch (u->commands.front()->type) {
    case CommandType::Move: return 1;
    case CommandType::FormMove: return 2;
    case CommandType::AggressiveMove: return 3;
    case CommandType::FormAggressiveMove: return 4;
    case CommandType::Attack: return 5;
    case CommandType::FormAttack: return 6;
    case CommandType::Patrol: return 7;
    case CommandType::FormPatrol: return 8;
    case CommandType::Guard: return 9;
    case CommandType::BuildFactory: case CommandType::BuildMobile: case CommandType::BuildAssist:
    case CommandType::Upgrade: case CommandType::BuildSiloTactical: case CommandType::BuildSiloNuke: return 10;
    case CommandType::Reclaim: case CommandType::Repair: case CommandType::Capture: return 11;
    case CommandType::Ferry: case CommandType::TransportLoadUnits: case CommandType::TransportReverseLoadUnits:
    case CommandType::TransportUnloadUnits: case CommandType::TransportUnloadSpecificUnits:
    case CommandType::DetachFromTransport: return 12;
    default: return 13;
  }
}
// a sample vector's percentile (nearest rank as PrintStats' waits), 0 when empty; sorts a copy
uint32_t Pct(std::vector<uint32_t> v, double p) {
  if (v.empty()) return 0;
  std::sort(v.begin(), v.end());
  const size_t i = static_cast<size_t>(p * static_cast<double>(v.size() - 1) + 0.5);
  return v[std::min(i, v.size() - 1)];
}
uint32_t MaxOf(const std::vector<uint32_t>& v) { return v.empty() ? 0 : *std::max_element(v.begin(), v.end()); }
// (step S0d) set by UpdateCurrentPosition's stuck give-up, read by the Execute that called it (one turn, one thread)
thread_local bool tl_navGaveUp = false;
}  // namespace
// [flowfield] statistics: the navigator's distance band from its goal rect's centre (0: within 10 cells, 1: to 30, 2)
static int GoalBand(const LandNav& n) {
  const float gx = (n.goal[0] + n.goal[2]) * 0.5f, gz = (n.goal[1] + n.goal[3]) * 0.5f;
  const float dx = n.cur.x - gx, dz = n.cur.z - gz, d2 = dx * dx + dz * dz;
  return d2 <= 100.0f ? 0 : d2 <= 900.0f ? 1 : 2;
}

// [flowfield] phase 3a, arrival spread: a big move order's spots around its goal (FlowSpreadGoals), kept for the order
// while its units' first paths may still come (dropped 3000 beats after they were made, or when the order is gone).
// Found by the order object itself: an order's id comes from a pool and is used again (AssignEngineCommandId), and a
// player's order has the id its client gave it and no serial. The weak pointer tells a gone order from a new one made
// at the same address; the spreads are only looked up, never walked in the address order for anything the game sees.
struct FlowSpread {
  std::weak_ptr<const UnitCommand> order;
  uint32_t beat = 0;
  PathCell centre;              // the order's goal cell as its first unit's SetGoal gave it
  int spacing = 0;              // cells between spots: the largest footprint of its units then, + 1
  std::vector<PathCell> slots;  // nearest the centre first
  std::vector<uint8_t> taken;
  // [flowfield] step S0d, statistics only (spread_regive; not in the fingerprint part, read by nothing else): the units
  // this order's spread gave a spot
  std::set<uint32_t> statGiven;
};

// The sim's path tables and the land navigators' profile (Sim::landNavState). Multicore step 1: the tables were
// in a process-wide map by the sim's address (TablesMap), the profile was process-wide (g_navProf).
struct LandNavState {
  std::unique_ptr<HPathTables> tables;
  double exec = 0, work = 0, deliver = 0, bg = 0;  // MOHO64_PROFILE: seconds, printed when the sim goes
  double stageExec = 0;                            // (this beat's navigator stages so far)
  std::vector<std::vector<NavQuery>> aheadQ;  // MOHO64_PAR_NAV: the round's recorded answers, one array a worker
  uint64_t n = 0;
  // [flowfield] the flow tables (made at the first flow request), the travellers waiting for a flow path (in the order
  // their requests were made; a cancelled one's place is null), the statistics
  std::unique_ptr<FlowTables> flow;
  std::vector<PathTraveler*> flowQ;
  std::map<const UnitCommand*, FlowSpread> spreads;  // phase 3a: by the order (see FlowSpread)
  NavPathStats stats;
  int pathing = -1;
  uint32_t lastTick = 0;
  // (step S0b, taken from the sim when this state is made, as the destructor that prints has no sim: the statistics'
  // file is MOHO64_FLOW_STATS + the sim's recordSuffix, so the replay timeline's scan writes flowstats.txt.scan and
  // never the played game's file; the switches' lines, "flowstats switch <name> <value>")
  std::string statsSuffix, switchLines;
  // (step S0c) this beat's counts (LandNavStageEnd; LandNavBeatValues: the beat file), whether they were made this beat
  LandNavBeat beat;
  bool beatOn = false;
  bool firstFlowSaid = false;  // the log line of the first flow path (gate.ps1 reads it in a run without statistics)
  // (step S0c) MOHO64_FLOW_PERTURB: the request held (still in flowQ), until when; done once per sim
  PathTraveler* perturbHeld = nullptr;
  uint32_t perturbUntil = 0;
  bool perturbDone = false;
  // [flowfield] step S0d, the goal tag: the order serials given so far (LandNavTagOrder; a sim record, in the
  // navigators' fingerprint part)
  uint32_t orderSerials = 0;
  void PrintStats() const {
    std::vector<uint32_t> w = stats.waits;
    std::sort(w.begin(), w.end());
    auto pct = [&](double p) -> double {
      if (w.empty()) return 0;
      size_t i = static_cast<size_t>(p * static_cast<double>(w.size() - 1) + 0.5);
      return w[std::min(i, w.size() - 1)];
    };
    double sum = 0;
    for (uint32_t x : w) sum += x;
    char b[4096];
    std::snprintf(
        b, sizeof b,
        "flowstats pathing %s\nflowstats ticks %u\nflowstats first_paths %llu\nflowstats waits_n %zu\n"
        "flowstats wait_avg %.2f\nflowstats wait_p50 %.0f\nflowstats wait_p95 %.0f\nflowstats wait_max %.0f\n"
        "flowstats continuations %llu\nflowstats retries %llu\nflowstats stuck_ends %llu\nflowstats moves_ok %llu\n"
        "flowstats moves_failed %llu\nflowstats flow_queued %llu\nflowstats flow_found %llu\nflowstats flow_fallback %llu\n"
        "flowstats flow_fallback_nostart %llu\nflowstats flow_fallback_nogoal %llu\nflowstats flow_fallback_island %llu\n"
        "flowstats flow_fallback_failed %llu\nflowstats flow_seconds %.4f\nflowstats flow_beats %llu\n"
        "flowstats flow_most_in_beat %llu\nflowstats flow_most_beat_ms %.3f\n"
        "flowstats canpath_island %llu\nflowstats canpath_island_ms %.3f\n"
        "flowstats canpath_classic %llu\nflowstats canpath_classic_ms %.3f\n"
        "flowstats canpath_checked %llu\nflowstats canpath_differ %llu\n"
        "flowstats cont_near10 %llu\nflowstats cont_10_30 %llu\nflowstats cont_far %llu\n"
        "flowstats stuck_near10 %llu\nflowstats stuck_10_30 %llu\nflowstats stuck_far %llu\n"
        "flowstats spread_groups %llu\nflowstats spread_units %llu\nflowstats spread_restored %llu\n"
        "flowstats patience_taken %llu\nflowstats patience_spent %llu\n"
        "flowstats block_other_army %llu\nflowstats block_own_still %llu\nflowstats block_own_classic %llu\n"
        "flowstats block_flow_standing %llu\nflowstats block_flow_moving %llu\nflowstats block_passed %llu\n"
        "flowstats block_same_order %llu\nflowstats block_own_ended_far %llu\n"
        "flowstats farend_short %llu\nflowstats farend_spent %llu\nflowstats farend_classic %llu\n",
        pathing == 1 ? "flowfield" : "classic", lastTick, static_cast<unsigned long long>(stats.firstAsked.load()),
        w.size(), w.empty() ? 0.0 : sum / static_cast<double>(w.size()), pct(0.5), pct(0.95), w.empty() ? 0.0 : w.back(),
        static_cast<unsigned long long>(stats.contAsked.load()), static_cast<unsigned long long>(stats.retries.load()),
        static_cast<unsigned long long>(stats.stuckEnds.load()), static_cast<unsigned long long>(stats.succeeded.load()),
        static_cast<unsigned long long>(stats.failed.load()), static_cast<unsigned long long>(stats.flowQueued),
        static_cast<unsigned long long>(stats.flowFound), static_cast<unsigned long long>(stats.flowFallback),
        static_cast<unsigned long long>(stats.flowWhy[1]), static_cast<unsigned long long>(stats.flowWhy[2]),
        static_cast<unsigned long long>(stats.flowWhy[3]), static_cast<unsigned long long>(stats.flowWhy[4]),
        stats.flowSeconds, static_cast<unsigned long long>(stats.flowBeats),
        static_cast<unsigned long long>(stats.flowMostInBeat), stats.flowMostBeatSeconds * 1000.0,
        static_cast<unsigned long long>(stats.canPathIsland), stats.canPathIslandSeconds * 1000.0,
        static_cast<unsigned long long>(stats.canPathClassic), stats.canPathClassicSeconds * 1000.0,
        static_cast<unsigned long long>(stats.canPathChecked), static_cast<unsigned long long>(stats.canPathDiffer),
        static_cast<unsigned long long>(stats.contBy[0].load()), static_cast<unsigned long long>(stats.contBy[1].load()),
        static_cast<unsigned long long>(stats.contBy[2].load()), static_cast<unsigned long long>(stats.stuckBy[0].load()),
        static_cast<unsigned long long>(stats.stuckBy[1].load()), static_cast<unsigned long long>(stats.stuckBy[2].load()),
        static_cast<unsigned long long>(stats.spreadGroups), static_cast<unsigned long long>(stats.spreadUnits),
        static_cast<unsigned long long>(stats.spreadRestored), static_cast<unsigned long long>(stats.patienceTaken.load()),
        static_cast<unsigned long long>(stats.patienceSpent.load()), static_cast<unsigned long long>(stats.blockBy[0].load()),
        static_cast<unsigned long long>(stats.blockBy[1].load()), static_cast<unsigned long long>(stats.blockBy[2].load()),
        static_cast<unsigned long long>(stats.blockBy[3].load()), static_cast<unsigned long long>(stats.blockBy[4].load()),
        static_cast<unsigned long long>(stats.blockBy[5].load()), static_cast<unsigned long long>(stats.blockBy[6].load()),
        static_cast<unsigned long long>(stats.blockBy[7].load()),
        static_cast<unsigned long long>(stats.farEnds[0].load()), static_cast<unsigned long long>(stats.farEnds[1].load()),
        static_cast<unsigned long long>(stats.farEnds[3].load()));
    std::string text = b;
    text += switchLines;
    // (step S0c: the navigators' beats, the flow work, FlowNoteAdd's counts)
    std::snprintf(b, sizeof b,
                  "flowstats nav_active_beats %llu\nflowstats nav_flow_beats %llu\nflowstats nav_stand_beats %llu\n"
                  "flowstats flow_stand_beats %llu\nflowstats flow_work_total %llu\nflowstats flow_work_max %llu\n"
                  "flowstats flow_work_max_tick %u\n",
                  static_cast<unsigned long long>(stats.navActiveBeats), static_cast<unsigned long long>(stats.navFlowBeats),
                  static_cast<unsigned long long>(stats.navStandBeats), static_cast<unsigned long long>(stats.flowStandBeats),
                  static_cast<unsigned long long>(stats.flowWorkTotal), static_cast<unsigned long long>(stats.flowWorkMax),
                  stats.flowWorkMaxTick);
    text += b;
    for (size_t i = 0; i < static_cast<size_t>(FlowNote::kCount); ++i) {
      std::snprintf(b, sizeof b, "flowstats %s %llu\n", kFlowNoteNames[i], static_cast<unsigned long long>(stats.notes[i].load()));
      text += b;
    }
    // [flowfield] step S0d's keys (DESIGN.md S0d, 5.6; design-measure.md 2.3). Every value an integer (ratios x 1000,
    // offsets in milli-cells): statcmp.py reads unknown keys as integers. The elig_ and the end keys only above zero.
    auto line = [&](const std::string& k, uint64_t v) {
      std::snprintf(b, sizeof b, "flowstats %s %llu\n", k.c_str(), static_cast<unsigned long long>(v));
      text += b;
    };
    line("order_serials", orderSerials);
    for (int o = 0; o < 14; ++o)
      for (int r = 0; r < 8; ++r)
        if (const uint64_t v = stats.elig[o][r].load()) line(std::string("elig_") + kOrderNames[o] + "_" + kEligNames[r], v);
    for (int e = 0; e < 3; ++e)
      for (int o = 0; o < 14; ++o)
        for (int f = 0; f < 2; ++f)
          if (const uint64_t v = stats.ends[e][o][f].load())
            line(std::string(kEndNames[e]) + "_" + kOrderNames[o] + (f ? "_classic" : "_flow"), v);
    for (int e = 0; e < 3; ++e)
      for (int k = 0; k < 4; ++k)
        if (const uint64_t v = stats.endsKind[e][k].load()) line(std::string(kEndNames[e]) + "_kind_" + kKindNames[k], v);
    static const char* const kBlockNames[8] = {"other_army",    "own_still",   "own_classic", "flow_standing",
                                               "flow_moving",   "passed",      "same_order",  "own_ended_far"};
    for (int k = 0; k < 8; ++k) line(std::string("blockhit_") + kBlockNames[k], stats.blockHit[k].load());
    line("form_end_offset_max", stats.formEndMax.load());
    line("cont_waits_n", stats.contWaits.size());
    line("cont_wait_p50", Pct(stats.contWaits, 0.5));
    line("cont_wait_p95", Pct(stats.contWaits, 0.95));
    line("cont_wait_max", MaxOf(stats.contWaits));
    for (int f = 0; f < 2; ++f) {
      const std::string m = f ? "classic" : "flow";
      line("mode1_" + m + "_wait_n", stats.mode1Waits[f].size());
      line("mode1_" + m + "_wait_p50", Pct(stats.mode1Waits[f], 0.5));
      line("mode1_" + m + "_wait_p95", Pct(stats.mode1Waits[f], 0.95));
      line("mode1_" + m + "_wait_max", MaxOf(stats.mode1Waits[f]));
      line("stretch_" + m + "_n", stats.stretch[f].size());
      line("stretch_" + m + "_p50", Pct(stats.stretch[f], 0.5));
      line("stretch_" + m + "_p95", Pct(stats.stretch[f], 0.95));
      line("stretch_" + m + "_max", MaxOf(stats.stretch[f]));
      line("stretch_oct_" + m + "_p50", Pct(stats.stretchOct[f], 0.5));
      line("stretch_oct_" + m + "_p95", Pct(stats.stretchOct[f], 0.95));
      line("travel_" + m + "_n", stats.travel[f].size());
      line("travel_" + m + "_p50", Pct(stats.travel[f], 0.5));
      line("travel_" + m + "_p95", Pct(stats.travel[f], 0.95));
    }
    line("form_left_behind", stats.formLeftTotal);
    for (int st = 0; st < 8; ++st)
      for (int w = 0; w < 6; ++w)
        if (stats.formLeft[st][w]) line(std::string("form_left_behind_") + kStateNames[st] + "_" + kWhyNames[w], stats.formLeft[st][w]);
    if (flow) {
      const FlowCounters& c = flow->counters;
      std::snprintf(b, sizeof b,
                    "flowstats tables_paths %llu\nflowstats tables_cells %llu\nflowstats tables_tiles %llu\n"
                    "flowstats tables_goal_tiles %llu\nflowstats tables_fields %llu\nflowstats tables_field_nodes %llu\n"
                    "flowstats tables_sectors_built %llu\nflowstats tables_refreshes %llu\nflowstats tables_dists %llu\n"
                    "flowstats tables_nearest %llu\nflowstats tables_dist_tiles %llu\n",
                    static_cast<unsigned long long>(c.paths), static_cast<unsigned long long>(c.cells),
                    static_cast<unsigned long long>(c.tilesMade), static_cast<unsigned long long>(c.goalTilesMade),
                    static_cast<unsigned long long>(c.fieldsMade), static_cast<unsigned long long>(c.fieldNodes),
                    static_cast<unsigned long long>(c.sectorsBuilt), static_cast<unsigned long long>(c.refreshes),
                    static_cast<unsigned long long>(c.distsMade), static_cast<unsigned long long>(c.nearest),
                    static_cast<unsigned long long>(c.distTiles));
      text += b;
      // [flowfield] step S0d
      line("tables_field_hits", c.fieldHits);
      line("tables_fields_stale", c.fieldsStale);
      line("tables_fields_evicted", c.fieldsEvicted);
      line("tables_tile_clears", c.tileClears);
      line("tables_maps", flow->MapCount());
      line("tables_bytes_peak", stats.bytesPeak);
      line("tables_sectors_again", c.sectorsAgain);
      line("refresh_sectors_same", c.sectorsSame);
    }
    fputs(text.c_str(), stderr);
    const char* to = FLOW_TEST_GETENV("MOHO64_FLOW_STATS");  // [flowfield rel51]
    if (to && std::strcmp(to, "1") != 0) {
      if (FILE* f = fopen((std::string(to) + statsSuffix).c_str(), "w")) {
        fputs(text.c_str(), f);
        fclose(f);
      }
    }
  }
  ~LandNavState() {
    if (FlowStatsOn()) PrintStats();
    if (getenv("MOHO64_PROFILE")) {
      fprintf(stderr, "landnav profile: execute %.2f s, path work %.2f s, deliver %.2f s, background %.2f s (%llu ticks)\n",
              exec, work, deliver, bg, static_cast<unsigned long long>(n));
      if (tables) {
        const HPathTables::AheadCounts& a = tables->aheadCounts;
        fprintf(stderr, "landnav profile: pre-pass %.2f s; clusters made ahead %llu (taken by searches %llu, dropped "
                        "%llu), made by searches themselves %llu (%llu of them in the queues' work)\n",
                a.seconds, static_cast<unsigned long long>(a.made), static_cast<unsigned long long>(a.taken),
                static_cast<unsigned long long>(a.dropped), static_cast<unsigned long long>(a.lazy),
                static_cast<unsigned long long>(a.lazyInWork));
      }
    }
  }
};

namespace {

LandNavState& LNS(Sim& sim) {
  if (!sim.landNavState) {
    sim.landNavState = std::make_shared<LandNavState>();
    sim.landNavState->statsSuffix = sim.recordSuffix;  // [flowfield] (step S0b)
    sim.landNavState->switchLines = "flowstats switch " + FlowSwitchText(sim.flow, "\nflowstats switch ") + "\n";
  }
  return *sim.landNavState;
}

const MotionBlueprint& Bp(const Unit* u) { return *u->motion.bp; }
// Entity::GetFootprint 0x678880: the AltFootprint while unit+0x124 or +0x125 is set (UnitFootprint, sim/motion.h)
const NamedFootprint& Fp(const Unit* u) { return UnitFootprint(u); }
int SX(const Unit* u) { return std::max<int>(1, Fp(u).sizeX); }
int SZ(const Unit* u) { return std::max<int>(1, Fp(u).sizeZ); }

// SFootprint::ToCellPos 0x579300: fistp of each, kept as a 16-bit pair (word stores 0x579359 / 0x57935d). A NaN (a
// formation slot made from a formation centred on a gone target) gives fistp's indefinite 0x80000000, low word 0: cell 0.
// (Converting the NaN in C++ is undefined.)
PathCell CellOf(const Unit* u, float x, float z) {
  const float fx = x - SX(u) * 0.5f, fz = z - SZ(u) * 0.5f;
  return {std::isnan(fx) ? 0 : static_cast<int>(std::nearbyint(fx)), std::isnan(fz) ? 0 : static_cast<int>(std::nearbyint(fz))};
}

const PathGrid* Grid(Sim& sim, const Unit* u) {
  if (tl_navDry && !UnitFootprintGridReady(sim, u)) throw NavDryStop{};
  return UnitFootprintGrid(sim, u);
}

// FootprintFits(cell, MobileCheck caps): terrain and structures
bool Fits(Sim& sim, const Unit* u, const PathCell& c) {
  const PathGrid* g = Grid(sim, u);
  return !g || g->Passable(c.x, c.z);
}

// The fit test of Reach 0x5af4e0 (manhattan <= 1: 0x5af53a..0x5af576) and of its corridor's trace 0x720b50
// (0x720bae..0x720c0e): OCCUPY_MobileCheck's caps for the unit's footprint, without Sub when the unit is on the
// Water layer (unit+0x120 == 8), then OCCUPY_FootprintFits 0x7209e0. So a surfacing sub on the surface goes round a
// structure in the water instead of under it. Seen: MP1 8634, army 4's Seraphim destroyer 0x40004e (xss0201,
// SurfacingSub4x4, layer Water) looks 20 cells ahead from (596,278) to (577,279), past the floating structures
// 0x4000cd (xsb4201, being built, (578.5, 282.5)) and 0x400092 (xsb2104, (587.5, 282.5)): the original's look-ahead
// fails and it turns for (576,276) (its course from 8637 aims at (578, 278)); ours kept Sub, found the way clear and
// held on to (536,284).
bool FitsReach(Sim& sim, const Unit* u, const PathCell& c) {
  const PathGrid* g = Grid(sim, u);
  return !g || g->Passable(c.x, c.z, u->layer == "Water" ? kLayerSub : 0);
}

float Dist(const PathCell& a, const PathCell& b) {
  float dx = static_cast<float>(a.x - b.x), dz = static_cast<float>(a.z - b.z);
  return std::sqrt(dx * dx + dz * dz);
}
int Manhattan(const PathCell& a, const PathCell& b) { return std::abs(a.x - b.x) + std::abs(a.z - b.z); }

LandNav* Nav(const Unit* u) { return u->motion.nav.get(); }

// One trace of the corridor test (0x720b50): a 4-connected walk over the cells the segment
// a+off -> b+off crosses (mirrored so it runs toward +x, +z); every cell must fit.
bool Trace(Sim& sim, const Unit* u, const PathCell& a, const PathCell& b, float ox, float oz) {
  float ax = a.x + ox, az = a.z + oz, bx = b.x + ox, bz = b.z + oz;
  float sx, ex, sz, ez;
  int mx, mz;
  if (bx >= ax) { sx = ax; ex = bx; mx = 0; } else { sx = -ax; ex = -bx; mx = -1; }
  if (bz >= az) { sz = az; ez = bz; mz = 0; } else { sz = -az; ez = -bz; mz = -1; }
  float dx = ex - sx, dz = ez - sz;
  int cx = static_cast<int>(std::floor(sx)), cz = static_cast<int>(std::floor(sz));
  for (;;) {
    PathCell c{cx ^ mx, cz ^ mz};
    if (!FitsReach(sim, u, c)) return false;
    int nx = cx + 1, nz = cz + 1;
    float tx = (static_cast<float>(nx) - ex) * dz, tz = (static_cast<float>(nz) - ez) * dx;
    if (tz > tx) cx = nx;
    else cz = nz;
    if (static_cast<float>(cx) > ex || static_cast<float>(cz) > ez) return true;
  }
}

// 0x720c90: one trace along a row/column (cell centres), else two (offsets by direction)
bool Corridor(Sim& sim, const Unit* u, const PathCell& a, const PathCell& b) {
  if (a.x == b.x || a.z == b.z) return Trace(sim, u, a, b, 0.5f, 0.5f);
  bool same = (b.x > a.x && b.z > a.z) || (b.x < a.x && b.z < a.z);
  if (same) return Trace(sim, u, a, b, 0.1f, 0.9f) && Trace(sim, u, a, b, 0.9f, 0.1f);
  return Trace(sim, u, a, b, 0.1f, 0.1f) && Trace(sim, u, a, b, 0.9f, 0.9f);
}

// Reach 0x5af4e0
bool Reach(Sim& sim, const Unit* u, const PathCell& a, const PathCell& b) {
  if (Manhattan(a, b) <= 1) return FitsReach(sim, u, b);
  return Corridor(sim, u, a, b);
}

// The unit filter of the occupancy tests (0x62eea0): does `e` count as an obstacle for `self`?
// flags 1: units that moved this tick never block; flags 2 (attacking): everyone blocks.
// [flowfield] Phase 3b part 2, pass-through (PLAN.md phase 3). In a flow-field game, units of one army on flow moves
// under way don't count as obstacles for each other in the navigator's unit tests (the look-ahead, the target point's
// tests, the continuation's search; not an attack's, flags 2). The original routes a mover around every own unit that
// stands (UnitPriority: a standing unit has priority over a mover), and in a crowd the units that stop to wait for
// their way round are the next ones' obstacles: the jam where streams of units cross (the 500-tank scene, 2026-12-09:
// 19-25k continuations far from the goals in every mode). Here they keep to their paths, as flow-field units do, and
// the steering and the contact push part them. Units that ended their moves, units of the same order, other armies'
// units and classic movers still block. Only a flow traveller (n.flowMove, set by FlowWork in a flow game only)
// passes: classic games are untouched. Another unit's kind comes from the navigators' snapshot in parallel order's
// stage (snapFlowKind).
// Off by default since build 4e (measured 2026-12-09: at 500 units the second crossing was slower with it, leg 2 p50 2,040
// against 1,828; at 2,000 more units arrived within leg 1, 1,136 against 337): MOHO64_FLOW_PASS=1 turns it on.
uint8_t LandFlowKind(const Unit* u) {
  const LandNav* n = u->motion.nav.get();
  if (!n || !n->active) return 0;
  if (!n->flowMove) return 1;
  return n->state >= 2 ? 2 : 3;
}
bool FlowPassOn() {  // (its own read: BlocksFor has no sim at hand; Sim::flow.pass holds the same value, for the print)
  static const bool on = [] { const char* e = FLOW_TEST_GETENV("MOHO64_FLOW_PASS"); return e && *e == '1'; }();  // [flowfield rel51]
  return on;
}
// ([flowfield] step S0d: *counted gets the kind the statistics counted, -1 when they counted none; its callers count the
// blocks that also pass the shape test, blockhit_*)
bool BlocksFor(const Unit* self, const Unit* e, int flags, int* counted = nullptr) {
  if (counted) *counted = -1;
  if (UnitIgnores(self, e, flags)) return false;
  const LandNav* sn = self->motion.nav.get();
  // (not a flow traveller, or an attack's test, which everyone blocks: the original's rule; the other unit's navigator
  // is not read then)
  if (flags == 2 || !sn || !sn->flowMove || !sn->active) return true;
  const bool own = e->army == self->army;
  const uint8_t kind = own ? (SeesNavSnapshot(e) ? e->snapFlowKind : LandFlowKind(e)) : 0;
  // (units of one order never push each other apart, DoCollisionsFor: they keep the original's rule, so a group queues
  // behind its own units and never drives through them)
  const UnitCommand* cs = self->commands.empty() ? nullptr : self->commands.front().get();
  const UnitCommand* ce = e->commands.empty() ? nullptr : e->commands.front().get();
  const bool pass = own && kind == 2 && sn->state >= 2 && cs != ce && FlowPassOn();
  if (FlowStatsOn() && tl_navTurn == self && !tl_navDry) {
    int k = !own ? 0 : pass ? 5 : (kind == 0 || kind == 3) ? 1 : kind == 1 ? 2 : cs == ce ? 6 : SeenState(e, US("Moving")) ? 4 : 3;
    // (a unit with no move under way is not changed by this stage's turns: its navigator's last goal can be read)
    if (k == 1 && kind == 0)
      if (const LandNav* en = e->motion.nav.get()) {
        const float gx = (en->goal[0] + en->goal[2]) * 0.5f - en->cur.x, gz = (en->goal[1] + en->goal[3]) * 0.5f - en->cur.z;
        if (gx * gx + gz * gz > 900.0f) k = 7;
      }
    ++LNS(*Sim::From(self->luaState())).stats.blockBy[k];
    if (counted) *counted = k;  // [flowfield] (step S0d)
  }
  return !pass;
}

}  // namespace

// COGrid::UnitIsBlocked 0x721340: the square [x, x+S] x [z, z+S] (S = the larger footprint byte), y in
// [-1000, 1000]. Candidates are the units whose collision AABB touches the square (GatherUnmarkedUnitsInBox
// 0x721c00, inclusive), not the blueprint size around the position: a turned 0.6 box reaches further.
static bool PathUnitBlockedCore(Unit* u, int x, int z, int flags) {
  if (!u) return false;
  Sim& sim = *Sim::From(u->luaState());
  // (MOHO64_PAR_PATH: a search played ahead reads the unit grid as it is, and stops where it would make it)
  if (tl_pathAheadDry && (!sim.entityGrid().ready() || sim.UnitGridDue())) throw PathAheadStop{4};
  int S = std::max(SX(u), SZ(u));
  float x0 = static_cast<float>(x), z0 = static_cast<float>(z), x1 = x0 + S, z1 = z0 + S;
  bool blocked = false;
  const Unit* by = nullptr;
  Vec3 byMn{}, byMx{};
  auto visit = [&](Unit* e) {
    if (blocked || e == u) return;
    // (the gather asks the entity grid first: a unit is found only in the cells the grid has it in, its span as of
    // the last AdvanceCoords, skirt-wide (Unit::UpdateCollision; GridFindsInBox, as the formation's spot test), not
    // its collision box's own cells. Seen (probe mp1_5397): MP1 beat 5397, army 0's engineer 0x1b on a Repair walk
    // tries (827,225) from (819,228); 0x4c, repairing at (828.46, 224.79), has a box from x 828.0 exactly but is
    // registered from cell 206 (x 827.9 skirt-wide): the original finds it touching the square, tries (826,225) next
    // and takes it; ours left 0x4c out (the box alone starts in cell 207) and took (827,225), 2.5 degrees aside.)
    // (The checks run cheapest first: the grid's span and the unit filters before the collision shape is made and
    // tested. All are reads and a unit blocks only when it passes all of them, so the answer and the blocking unit are
    // the same.)
    if (!GridFindsInBox(sim, e, x0, z0, x1, z1)) return;
    if (tl_navDry) NavDryCandidate(e);
    if (tl_pathAheadDry) {  // (MOHO64_PAR_PATH: the filters' category caches are made lazily: there it stops)
      for (const Unit* w : {static_cast<const Unit*>(u), static_cast<const Unit*>(e)})
        if (!CategoryCachesReadable(w)) throw PathAheadStop{5};
    }
    // 0x721488: a Land-layer unit counts for an IgnoreStructures footprint only when its own has the flag;
    // Air and Sub layer units never count
    if (e->layer == "Land") {
      if ((Fp(u).flags & 1) && !(e->motion.bp && (Fp(e).flags & 1))) return;
    } else if (e->layer == "Air" || e->layer == "Sub") {
      return;
    }
    int counted = -1;  // [flowfield] (step S0d: blockhit_*)
    if (SameFormationLayer(u, e) || !BlocksFor(u, e, flags, &counted)) return;
    WorldShape s;
    if (!GetWorldShape(e, &s)) return;
    Vec3 mn, mx;
    ShapeBounds(s, &mn, &mx);
    if (x0 > mx.x || mn.x > x1 || -1000.0f > mx.y || mn.y > 1000.0f || z0 > mx.z || mn.z > z1) return;
    by = e;
    byMn = mn;
    byMx = mx;
    // 0x721540: a unit whose footprint is at most 1 blocks outright; a bigger one only when its collision
    // primitive meets the box (square centre, half extents = the path-finder's footprint / 2, 1000) (0x67a9d0)
    if (std::max(Fp(e).sizeX, Fp(e).sizeZ) <= 1) {
      blocked = true;
      if (counted >= 0) ++LNS(sim).stats.blockHit[counted];  // [flowfield] (step S0d)
      return;
    }
    float cx = (x1 + x0) * 0.5f, cz = (z1 + z0) * 0.5f;
    float hx = static_cast<float>(Fp(u).sizeX) * 0.5f, hz = static_cast<float>(Fp(u).sizeZ) * 0.5f;
    // Entity::Intersects 0x67a9d0 hands the box (0x474170: centre (cx, 0, cz), identity axes) to the primitive's own
    // test (vt+0x1c): a Box primitive goes through BoxBox 0x474830 (CColPrimitive_Box::CollideBox 0x4ff260), as the
    // line test above does, not a plain separation test. Seen: MP1 17338, army 7's destroyer 0x7000d8 searches a
    // continuation; 0x700109's box reaches x 490.99869, 0.0013 into the square (487, 438)'s box by the plain test, apart
    // by BoxBox's arithmetic: the original's search steps through (487, 438) and takes the southern way round (its
    // waypoint (491, 438) at 17339); ours found the cell blocked and went north.
    static const Vec3 kAxes[3] = {{1.0f, 0.0f, 0.0f}, {0.0f, 1.0f, 0.0f}, {0.0f, 0.0f, 1.0f}};
    const Vec3 centre{cx, 0.0f, cz};
    const float half[3] = {hx, 1000.0f, hz};
    if (s.type == ShapeType::Box ? BoxPrimitiveMeetsBox(s, centre, kAxes, half) : ShapeOverlapsOBox(s, centre, kAxes, half)) {
      blocked = true;
      if (counted >= 0) ++LNS(sim).stats.blockHit[counted];  // [flowfield] (step S0d)
    }
  };
  if (sim.entityGrid().ready()) {
    // 0x721c00 -> 0x722df0 (mask 0x100): the candidates are the units in the entity grid's lists of the square's
    // cells (each once), not the units by their centres around it. (Counted on B1, 36000 beats: the path searches ask
    // 160 M squares; 8.8 units per square had their centres within 8 of it, 1.2 are in its cells.) The position grid
    // behind ForUnitsInRect, which this used to make here when it was due, is still made here, at the same moment for
    // its other askers.
    NavEnsureUnitGrid(sim);
    static thread_local simheap::Scratch<std::vector<Entity*>> cand;
    sim.entityGrid().GatherUnitsBox(x0, z0, x1, z1, &cand);
    for (Entity* c : cand) {
      visit(static_cast<Unit*>(c));
      if (blocked) break;
    }
  } else {
    sim.ForUnitsInRect(x0 - 8, z0 - 8, x1 + 8, z1 + 8, visit);
  }
  static const long dbgClear = getenv("MOHO64_DEBUG_CLEAR") ? atol(getenv("MOHO64_DEBUG_CLEAR")) : -1;
  if (blocked && dbgClear == static_cast<long>(u->id))
    Logf(LogLevel::Info, "clear %u unit %u cell (%d,%d) flags %d: blocked by unit %u at %.4f %.4f, box x %.5f..%.5f z %.5f..%.5f",
         sim.tick(), u->id, x, z, flags, by ? by->id : 0u, by ? by->position.x : 0.0f, by ? by->position.z : 0.0f,
         byMn.x, byMx.x, byMn.z, byMx.z);
  return blocked;
}

bool PathUnitBlocked(Unit* u, int x, int z, int flags) {
  const float a[4] = {static_cast<float>(x), static_cast<float>(z), 0.0f, 0.0f};
  bool r;
  if (tl_navReplay && NavReplayTake(1, static_cast<uint8_t>(flags), a, &r)) {
    if (!tl_navReplay->verify) return r;
    const bool now = PathUnitBlockedCore(u, x, z, flags);
    if (now != r && tl_navReplay->diff.empty())
      tl_navReplay->diff = "square (" + std::to_string(x) + "," + std::to_string(z) + ") answered " + std::to_string(r);
    return now;
  }
  r = PathUnitBlockedCore(u, x, z, flags);
  if (tl_navDry) NavRecord(1, static_cast<uint8_t>(flags), a, r);
  return r;
}

namespace {

// 0x7216d0: units in the box along the line from (ax, az) to (bx, bz); air/sub units and formation mates are
// skipped before the unit filter
bool UnitInLineCore(Sim& sim, Unit* u, float ax, float az, float bx, float bz, int flags) {
  // LineBlocked 0x7216d0 (read 2026-10-11): an oriented box around the line (centre = the midpoint, forward = the
  // line's direction in the plane, half length = half its plane length, half width = the unit's SizeX x 0.5555556,
  // half height 1000), and every unit whose COLLISION PRIMITIVE meets that box (CollectEntitiesInBox 0x721dc0:
  // AABB reject, then the primitive's own box test) goes through the filters. (Ours used to test the units'
  // centres with a radius: a turned or long hull was judged wrong by a few tenths.)
  float dx = bx - ax, dz = bz - az, len = std::sqrt(dz * dz + dx * dx);
  if (len <= 0) return false;
  // 0x72170d..0x72173d: the direction is normalised by 0x44f7e0, the components times 1 / length (not divided by it),
  // and the side axis is that direction turned a quarter turn about +y through the quaternion of 0x10b965c and its
  // matrix (0x721785..0x7217a3), which is a float step off (fz, 0, -fx) now and then. Seen: MP1 5689, army 4's Seraphim
  // engineer 0x400020 asks its line to the path cell (668, 320) past its fellow 0x40006b (bit-equal in both games): the
  // two boxes overlap by 1e-5 with (fz, 0, -fx) and stand 1.5e-5 apart with the original's axis; the original takes
  // (668, 320) (its watch line "wn 5689"), ours took (672, 324) and its hull turned 0.03 degrees aside.
  const float inv = 1.0f / len;
  const float fx = dx * inv, fz = dz * inv, hw = Bp(u).sizeX * 0.5555556f;
  const Vec3 centre{(ax + bx) * 0.5f, u->position.y, (az + bz) * 0.5f};
  const Vec3 side = RotateQuarterTurnY(Vec3{fx, 0.0f, fz});
  const Vec3 axes[3] = {side, {0.0f, 1.0f, 0.0f}, {fx, 0.0f, fz}};
  const float half[3] = {hw, 1000.0f, len * 0.5f};
  bool blocked = false;
  // the line box's own bounds (0x721de9: 0x4fe2d0, its corners' aligned box), for the entity grid (0x4fcbe0) and the
  // AABB test
  Vec3 boxMn, boxMx;
  OrientedBoxAabb(centre, axes, half, &boxMn, &boxMx);
  auto visit = [&](Unit* e) {
    if (blocked || e == u) return;
    // CollectEntitiesInBox 0x721dc0 takes its candidates from the grid's lists for the box's cells
    // (0x722df0), where a unit is registered by its span as of the last AdvanceCoords, skirt-wide
    // (GridFindsInBox, as PathUnitBlocked and the spot test), not by its box's own cells; then the
    // AABB test against the entity's (0x721ea0..0x721ee6, touching passes)
    // (The checks run cheapest first: the grid's span and the unit filters before the collision
    // shape is made and its primitive tested. All are reads and a unit is in the way only when it
    // passes all of them, so the answer is the same. Counted on B1: of the units the grid finds,
    // 7 in 8 fail the filters, and their primitive tests were most of the navigator's execute
    // time, 51.6 -> 32.3 s.)
    if (!GridFindsInBox(sim, e, boxMn.x, boxMn.z, boxMx.x, boxMx.z)) return;
    if (tl_navDry) NavDryCandidate(e);
    int counted = -1;  // [flowfield] (step S0d: blockhit_*)
    if (e->layer == "Air" || e->layer == "Sub" || SameFormationLayer(u, e) ||
        !BlocksFor(u, e, flags, &counted))
      return;
    WorldShape s;
    if (!GetWorldShape(e, &s)) return;
    Vec3 mn, mx;
    ShapeBounds(s, &mn, &mx);
    if (boxMn.x > mx.x || mn.x > boxMx.x || boxMn.y > mx.y || mn.y > boxMx.y || boxMn.z > mx.z ||
        mn.z > boxMx.z)
      return;
    // (CollectEntitiesInBox's primitive test: a box goes through BoxBox 0x474830, whose interval
    // arithmetic is not the plain separation test's to the last bit. Seen: Skirmish 3095, army 4's
    // 0x40001b checking its line to (610, 192) past 0x40002e, 4.7e-5 apart by the plain test: the
    // original finds it in the way and takes (610, 193); ours took (610, 192), 2 degrees aside.)
    if (s.type == ShapeType::Box ? !BoxPrimitiveMeetsBox(s, centre, axes, half)
                                 : !ShapeOverlapsOBox(s, centre, axes, half))
      return;
    blocked = true;
    if (counted >= 0) ++LNS(sim).stats.blockHit[counted];  // [flowfield] (step S0d)
    static const long dbgClear = getenv("MOHO64_DEBUG_CLEAR") ? atol(getenv("MOHO64_DEBUG_CLEAR")) : -1;
    if (dbgClear == static_cast<long>(u->id))
      Logf(LogLevel::Info, "clear %u unit %u line (%.4f,%.4f)-(%.4f,%.4f) half width %.4f: unit %u at %.4f %.4f in the way",
           sim.tick(), u->id, ax, az, bx, bz, hw, e->id, e->position.x, e->position.z);
  };
  if (sim.entityGrid().ready()) {
    // CollectEntitiesInBox 0x721dc0 (mask 0x100 from LineBlocked 0x7218aa): the candidates are the units in the entity
    // grid's lists of the line box's cells (0x722df0), each once, not the units by their centres around the line.
    // (Counted on B1, 36000 beats: TryAdvance's lines visited 33 units each by centre, 11 are in the box's cells.) The
    // position grid behind ForUnitsInRect, which this used to make here when it was due, is still made here.
    NavEnsureUnitGrid(sim);
    static thread_local simheap::Scratch<std::vector<Entity*>> cand;
    sim.entityGrid().GatherUnitsBox(boxMn.x, boxMn.z, boxMx.x, boxMx.z, &cand);
    for (Entity* c : cand) {
      visit(static_cast<Unit*>(c));
      if (blocked) break;
    }
  } else {
    const float reach = hw + 16.0f;  // (no grid: candidates by their centre, far enough for the biggest hulls)
    sim.ForUnitsInRect(std::min(ax, bx) - reach, std::min(az, bz) - reach, std::max(ax, bx) + reach,
                       std::max(az, bz) + reach, visit);
  }
  return blocked;
}
bool UnitInLine(Sim& sim, Unit* u, float ax, float az, float bx, float bz, int flags) {
  const float a[4] = {ax, az, bx, bz};
  bool r;
  if (tl_navReplay && NavReplayTake(0, static_cast<uint8_t>(flags), a, &r)) {
    if (!tl_navReplay->verify) return r;
    const bool now = UnitInLineCore(sim, u, ax, az, bx, bz, flags);
    if (now != r && tl_navReplay->diff.empty()) tl_navReplay->diff = "a line answered " + std::to_string(r);
    return now;
  }
  r = UnitInLineCore(sim, u, ax, az, bx, bz, flags);
  if (tl_navDry) NavRecord(0, static_cast<uint8_t>(flags), a, r);
  return r;
}
bool UnitInWay(Sim& sim, Unit* u, const PathCell& a, const PathCell& b, int flags) {
  if (a == b) return PathUnitBlocked(u, a.x, a.z, flags);
  return UnitInLine(sim, u, a.x + SX(u) * 0.5f, a.z + SZ(u) * 0.5f, b.x + SX(u) * 0.5f, b.z + SZ(u) * 0.5f, flags);
}
// UnitClear 0x5af670 (cur -> p) and UnitClearTo 0x5af5b0 (the line from the unit's own position to p's centre,
// then p itself)
bool UnitClear(Sim& sim, Unit* u, const LandNav& n, const PathCell& p) {
  return !UnitInWay(sim, u, n.cur, p, n.attackVariant ? 2 : 1);
}
bool UnitClearTo(Sim& sim, Unit* u, const LandNav& n, const PathCell& p) {
  int f = n.attackVariant ? 2 : 1;
  if (UnitInLine(sim, u, u->position.x, u->position.z, p.x + SX(u) * 0.5f, p.z + SZ(u) * 0.5f, f)) return false;
  return !PathUnitBlocked(u, p.x, p.z, f);
}

HPathTables& Tables(Sim& sim) {
  std::unique_ptr<HPathTables>& m = LNS(sim).tables;
  if (!m) {
    const TerrainMap* map = sim.map();
    m = std::make_unique<HPathTables>(&sim.navigation(), map ? map->width() : 0, map ? map->height() : 0);
    m->playRect = sim.playableRect;
    m->CreateMaps(sim.blueprints().Footprints());
  }
  return *m;
}

// (parallel order's navigators' stage, step 5.3: the path queues are the sim's, so a turn's queueing and cancelling
// are made in the stage's commit, in the turns' order; the traveler's own fields are set at once, as before. No turn
// reads the queues' flags of its traveler: only the path stage after the armies' stages does.)
void PathQueue(Sim& sim, PathTraveler* t) {
  HPathTables& T = Tables(sim);
  if (tl_navTurn && sim.DeferringScripts()) return sim.DeferAction([&T, t] { T.Queue(t); });
  T.Queue(t);
}
// [flowfield] The flow tables (made at the first flow request) and the flow queue: a traveller eligible for a flow path
// waits there instead of in its army's queue, and LandNavStageEnd answers it in the same beat (FlowWork). Classic games
// never queue one: their travellers' flowAt stays -1 and FlowCancelNow does nothing.
FlowTables& Flow(Sim& sim) {
  FlowTripwire(&sim, "Flow(sim): the flow tables");  // (step S0b: no turn reaches the tables; prints only)
  LandNavState& ns = LNS(sim);
  if (!ns.flow) {
    const TerrainMap* map = sim.map();
    ns.flow = std::make_unique<FlowTables>(&sim.navigation(), map ? map->width() : 0, map ? map->height() : 0, &sim);
  }
  return *ns.flow;
}
void FlowCancelNow(Sim& sim, PathTraveler* t) {
  if (t->flowAt < 0) return;
  LandNavState& ns = LNS(sim);
  const size_t at = static_cast<size_t>(t->flowAt);
  if (at < ns.flowQ.size() && ns.flowQ[at] == t) ns.flowQ[at] = nullptr;
  t->flowAt = -1;
  t->pending = false;
}
void FlowQueueNow(Sim& sim, PathTraveler* t) {
  Tables(sim).Cancel(t);  // (a traveller waits in one queue: HPathTables::Queue cancels first too)
  FlowCancelNow(sim, t);
  LandNavState& ns = LNS(sim);
  t->pending = true;
  t->delivered = false;
  t->flowAt = static_cast<int>(ns.flowQ.size());
  ns.flowQ.push_back(t);
  ++ns.stats.flowQueued;
}
void FlowQueue(Sim& sim, PathTraveler* t) {
  if (tl_navTurn && sim.DeferringScripts()) return sim.DeferAction([&sim, t] { FlowQueueNow(sim, t); });
  FlowQueueNow(sim, t);
}
// Flow fields serve a unit's first path (mode 0) toward its goal when its head order has MOHO64_FLOW_MIN_GROUP units or
// more (8 by default: group moves; PLAN.md), it stands where it fits, the goal can be stood in, and the whole map is
// playable (or its army may use the whole map). Anything else keeps the original's search.
// (step S0b: the switch is Sim::flow's, read once by Sim::Start, with the same default)
int FlowMinGroup(const Sim& sim) { return sim.flow.minGroup; }
// the unit's head order has MOHO64_FLOW_MIN_GROUP units or more
bool FlowGroupOrder(const Sim& sim, const Unit* u) {
  size_t group = 1;
  if (!u->commands.empty() && u->commands.front()) group = u->commands.front()->units.size();
  return group >= static_cast<size_t>(FlowMinGroup(sim));
}
bool FlowEligible(Sim& sim, const Unit* u, const PathTraveler& t) {
  if (t.mode != 0 || !t.startStandable || !t.goalReachable) return false;
  const TerrainMap* map = sim.map();
  if (!map) return false;
  const bool whole = sim.playableRect[0] == 0 && sim.playableRect[1] == 0 && sim.playableRect[2] == map->width() &&
                     sim.playableRect[3] == map->height();
  if (!whole && !t.useWholeMap) return false;
  return FlowGroupOrder(sim, u);
}
// [flowfield] step S0d, statistics only (elig_<order>_<reason>): FlowEligible's tests in its order, as a reason (kEligNames:
// 0 eligible, 1 mode, 2 nostart, 3 nogoal, 4 rect, 5..7 the head order's size 1, 2-3, 4 up to FlowMinGroup); asked in
// both pathings, so a classic game shows what a flow game would admit
int FlowEligReason(Sim& sim, const Unit* u, const PathTraveler& t) {
  if (t.mode != 0) return 1;
  if (!t.startStandable) return 2;
  if (!t.goalReachable) return 3;
  const TerrainMap* map = sim.map();
  if (!map) return 4;
  const bool whole = sim.playableRect[0] == 0 && sim.playableRect[1] == 0 && sim.playableRect[2] == map->width() &&
                     sim.playableRect[3] == map->height();
  if (!whole && !t.useWholeMap) return 4;
  if (FlowGroupOrder(sim, u)) return 0;
  const size_t group = (!u->commands.empty() && u->commands.front()) ? u->commands.front()->units.size() : 1;
  return group <= 1 ? 5 : group <= 3 ? 6 : 7;
}

void PathCancel(Sim& sim, PathTraveler* t) {
  HPathTables& T = Tables(sim);
  // The cancel also empties the finder's list of recent start boxes (+0x68): ResetPathState 0x5ad9c0 unlinks the
  // finder (0x5ad9e4..0x5ada03) and calls the list clear 0x5aaf60 (0x5ada05..0x5ada08) whether or not a search was
  // pending; the finder's own cancel 0x5aa550 does the same (0x5aa573..0x5aa576). So a new goal (SetGoal), an idle
  // navigator (MakeIdle) or an emptied continuation starts the next continuations' "interesting" area afresh, and a
  // waiting follower's RequestPath (no QueueSearch, so no clear there) after a new goal has none. Seen: FAF 3840 pro
  // replay 4v4_setons_1 6125, army 1's 0x100038: its mode-3 continuation at 3843 (goal set at 3831, a waiting
  // follower's request at 3832) still had the start boxes of its 3571 and 3617 continuations in ours, searched level
  // 0 around them and spliced 38 cells (24 left at 3977, the original's 12); 2v2_3 7586, army 2's 0x2000be: ours' old
  // boxes made level-0 steps down to (348,448), the original's route left at (352,456). (The traveler's own field:
  // set at once, as the search's other inputs.)
  t->boxes.clear();
  if (tl_navTurn && sim.DeferringScripts()) return sim.DeferAction([&T, &sim, t] {
      T.Cancel(t);
      FlowCancelNow(sim, t);  // [flowfield] (nothing in a classic game)
    });
  T.Cancel(t);
  FlowCancelNow(sim, t);  // [flowfield]
}

Vec3 WorldOf(Sim& sim, const Unit* u, const PathCell& c) {
  float x = c.x + SX(u) * 0.5f, z = c.z + SZ(u) * 0.5f;
  const TerrainMap* map = sim.map();
  float y = map ? map->TerrainHeight(x, z) : 0;
  if (map && map->hasWater && y < map->waterElevation && !(Fp(u).caps & kLayerSeabed)) y = map->waterElevation;
  return {x, y, z};
}

// ConsumePathPrefix 0x5ad830 (read): m = min(k, the path's length) points go, and the splice count drops by m, not
// by k (0x5ad848..0x5ad88d: edi = min(esi, size)), clamped to -1. (No gate replay changes with it.)
void Pop(LandNav& n, int k) {
  int m = std::max(0, std::min<int>(k, static_cast<int>(n.path.size())));
  if (m > 0) n.path.erase(n.path.begin(), n.path.begin() + m);
  if (n.path.empty()) n.wait = 0;
  n.spliced -= m;
  if (n.spliced < -1) n.spliced = -1;
}

bool InGoal(const LandNav& n, const PathCell& c) {
  return n.goal[0] <= c.x && c.x < n.goal[2] && n.goal[1] <= c.z && c.z < n.goal[3];
}

// QueueSearch 0x5aa310 ([flowfield] first: RequestPath's, a goal's first path; a flow game may answer it with flow
// fields, FlowEligible)
void QueueSearch(Sim& sim, Unit* u, LandNav& n, bool first = false) {
  PathTraveler& t = n.pf;
  t.unit = u;
  // BeginQuery takes the cluster map of slot 0 0x5a9d30: unit+0x124 ? the AltFootprint (+0x20 = bp+0x300) :
  // the Footprint (+0x1c = bp+0x2fc), both named ones; CanTraverseCell tests level 0 with Entity::GetFootprint
  // (0x5aa73e / 0x5aa7ca), which also follows +0x125
  t.fp = PathFinderFootprint(u);
  t.fitGrid[0] = FootprintGrid(sim, Bp(u));
  t.fitGrid[1] = AltFootprintGrid(sim, Bp(u));
  t.S = std::max(SX(u), SZ(u));
  t.armyIndex = u->army ? u->army->index : 0;
  PathCell c = CellOf(u, u->position.x, u->position.z);
  t.startStandable = Fits(sim, u, c);
  t.dropSub = u->layer == "Water";  // CanTraverseCell 0x5aa788 / 0x5aa7ea (FitsReach)
  const TerrainMap* map = sim.map();
  int w = map ? map->width() : 0, h = map ? map->height() : 0;
  // 0x5aa348: +0x74 the army's whole-map flag (vt+0xb8); +0x75 the unit's position with a margin of the footprint
  // size inside the playable rect (the search keeps a unit that starts outside it free to leave)
  t.useWholeMap = Sim::UseWholeMap(u->army);
  float m = static_cast<float>(t.S);
  t.insidePlayable = map && sim.IsWithin(u->position.x, u->position.z, m, false);
  if (t.mode != 0) {
    t.boxes.push_back({std::max(0, c.x - 8), std::max(0, c.z - 8), std::min(w - 2, c.x + 8), std::min(h - 2, c.z + 8)});
    while (t.boxes.size() > 3) t.boxes.pop_front();
  } else {
    t.boxes.clear();
  }
  if (first && FlowStatsOn()) {  // [flowfield] step S0d (statistics only): the first request's eligibility, both pathings
    const int why = FlowEligReason(sim, u, t);
    NavPathStats& st = LNS(sim).stats;
    ++st.elig[OrderClass(u)][why];
    // (a small order while its order's peak was a group: the order's flowPeak is set only in a flow game)
    if (why >= 5 && !u->commands.empty() && u->commands.front() &&
        u->commands.front()->flowPeak >= static_cast<size_t>(FlowMinGroup(sim)) && sim.pathing == 1)
      FlowNoteAdd(sim, FlowNote::kEligLostPeak);
  }
  if (first && sim.pathing == 1) {  // [flowfield]
    if (FlowGroupOrder(sim, u)) n.flowGroup = true;
    if (FlowEligible(sim, u, t)) {
      FlowQueue(sim, &t);
      return;
    }
  }
  PathQueue(sim, &t);
}

// CAiPathFinder::SetGoal 0x5aa120: is some cell on the goal ring free?
void SetFinderGoal(Sim& sim, Unit* u, LandNav& n, const int* g) {
  PathTraveler& t = n.pf;
  std::copy(g, g + 4, t.goal);
  std::fill(t.inner, t.inner + 4, 0);
  t.goalReachable = false;
  for (int x = g[0]; x <= g[2] && !t.goalReachable; ++x)
    for (int z = g[1]; z <= g[3]; ++z)
      if ((x == g[0] || x == g[2] || z == g[1] || z == g[3]) && FitsReach(sim, u, {x, z})) {  // (0x5aa1c7: Sub off on Water)
        t.goalReachable = true;
        break;
      }
}

// UpdateWaterFavorAltFootprintMode 0x5adc70 (the first step of RequestPath; RequestContinuationPath keeps the
// flag): only for a unit in category FAVORSWATER (the Cybran destroyer that walks ashore). unit+0x124 := 0; it
// becomes 1 (paths with the AltFootprint, water only) unless some point of the move is on land, 0x5adc20: the
// terrain elevation (0x44fb90) above the water elevation (map+0x1538; -10000 without water).
//   head command: for each FAVORSWATER unit of the head command's unit list (not dead, 0x57d3f0 / vt+0x28 /
//   vt+0x2c): its position; its place in the command (CUnitCommand::GetPosition 0x6e8a30: the formation cell, else
//   the target, as the footprint-origin cell fistp(p - size / 2) and back to its centre 0x50b1a0); the same for its
//   own head command when that is another one.
//   no command: the unit's position, then the goal's corner cell (nav+0x30 / +0x34) at its centre (0x50b0f0).
// Seen (Naval): the Salem 0x44's continuation at 495 searches the Water4x4 map, whose clusters the ships' searches
// had already built, and is capped in beat 506 as the original's (target at wn 507); on WaterLand4x4 every cluster
// it touched was still to make (about 2,950 x 10 budget) and the answer came a beat later.
void UpdateWaterFavor(Sim& sim, Unit* u, LandNav& n) {
  if (!BpInCategory(sim, u->blueprint, "FAVORSWATER")) return;
  u->altFootprintNav = false;
  const TerrainMap* map = sim.map();
  if (!map) return;
  auto onLand = [&](float x, float z) {
    return map->TerrainHeight(x, z) > (map->hasWater ? map->waterElevation : -10000.0f);
  };
  auto cellCentreOnLand = [&](const Unit* v, const Vec3& p) {
    const float sx = static_cast<float>(SX(v)), sz = static_cast<float>(SZ(v));
    return onLand(std::nearbyint(p.x - sx * 0.5f) + sx * 0.5f, std::nearbyint(p.z - sz * 0.5f) + sz * 0.5f);
  };
  auto commandPos = [&](UnitCommand& c, Unit* v) {
    Vec3 g;
    if (c.form && FormationGoal(sim, c, v, &g)) return g;
    if (c.targetId)
      if (Entity* e = sim.FindEntity(c.targetId)) return e->position;
    return c.pos;
  };
  if (!u->commands.empty() && u->commands.front()) {
    UnitCommand& c = *u->commands.front();
    for (Unit* v : c.units) {
      if (!v || v->dead || v->destroyQueued || !BpInCategory(sim, v->blueprint, "FAVORSWATER")) continue;
      if (onLand(v->position.x, v->position.z)) return;
      if (cellCentreOnLand(v, commandPos(c, v))) return;
      if (!v->commands.empty() && v->commands.front() && v->commands.front().get() != &c &&
          cellCentreOnLand(v, commandPos(*v->commands.front(), v)))
        return;
    }
    u->altFootprintNav = true;
    return;
  }
  if (onLand(u->position.x, u->position.z)) return;
  if (onLand(n.goal[0] + SX(u) * 0.5f, n.goal[1] + SZ(u) * 0.5f)) return;
  u->altFootprintNav = true;
}

// RequestPath 0x5adfe0
void RequestPath(Sim& sim, Unit* u, LandNav& n, int mode) {
  if (tl_navDry) throw NavDryStop{};
  if (tl_navReplay) tl_navReplay->on = false;  // (it may change the unit's own state: no recorded answer after it)
  UpdateWaterFavor(sim, u, n);
  if (Dbg() && BpInCategory(sim, u->blueprint, "FAVORSWATER"))
    Logf(LogLevel::Info, "nav: tick %u unit %u water favor: alt footprint %d (forced %d)", sim.tick(), u->id,
         u->altFootprintNav ? 1 : 0, u->altFootprintForced ? 1 : 0);
  FlowNoteAdd(sim, FlowNote::kMovesStarted);  // [flowfield] (step S0c: statistics only)
  n.pf.anchor = n.cur;
  SetFinderGoal(sim, u, n, n.goal);
  n.pf.mode = mode;
  n.lastFollow = {};
  n.wait = 0;
  n.poke = false;
  if (n.waiting) {
    // a formation follower waiting for its leader does not search: its goal corner joins the path and it
    // follows its slot (0x5ae04c, state 6)
    n.path.push_back(PathCell{n.goal[0], n.goal[1]});
    n.state = 6;
  } else {
    u->unitStates.Insert(US("PathFinding"));
    if (FlowStatsOn()) ++LNS(sim).stats.firstAsked;  // [flowfield]
    QueueSearch(sim, u, n, true);
    n.state = 3;
  }
  n.adjacent = false;
  n.fits = Fits(sim, u, n.cur) && UnitClearTo(sim, u, n, n.cur);
}

void ResetPathState(Sim& sim, Unit* u, LandNav& n) {
  PathCancel(sim, &n.pf);
  // (0x5ad9c0 leaves the path vector, +0x14..+0x20, as it is: the cells of the last path stay until a search result
  // replaces them, and RequestPath's waiting-follower branch 0x5ae06e..0x5ae08b appends its goal corner behind them
  // (0x5afec0 is push_back). Seen in the oracle (probe mp2_2056): MP2 army 0's Mantis 0x1a, in a guard formation,
  // still holds the cell (337, 403) of its last move after SetGoal at 2053; RequestPath at 2054 makes it
  // [(337, 403), (333, 406)] (state 6). With two cells the formation block does not re-path; TryAdvance asks for a
  // continuation, whose 5 cells are spliced in (+0x5c = 4), so the first real waypoint at 2056 has speed-through
  // 0 (splice count >= 0). Ours had emptied the path, the follower's one-cell path made it re-path in full (no
  // splice) and the waypoint had 1.)
  n.state = 0;
  n.wait = 0;
  n.adjacent = false;  // (0x5ada10: +0x96, the 'target was adjacent' flag of the periodic re-check)
  // 0x5ad9c0: the target is the cell the unit stood in at its last Execute (+0x28 := +0x24)
  n.target = n.cur;
  n.hasTarget = true;
  // 0x5ada19: the unit's PathFinding and ProblemGettingToGoal states go with the path (a search cut short by a
  // new goal does not leave PathFinding standing)
  u->unitStates.Erase(US("PathFinding"));
  u->unitStates.Erase(US("ProblemGettingToGoal"));
  // 0x5ada33: unit+0x124 := 0 (the navigator's AltFootprint flag; RequestPath sets it again for a FAVORSWATER unit)
  u->altFootprintNav = false;
  // (0x5ad9c0 leaves the splice count +0x5c alone: only ConsumePathPrefix 0x5ad830 and the splice itself write
  // it, so a move dropped with spliced cells ahead hands the count to the next goal's first waypoints)
  // 0x5ada4a..0x5ada72, 0x5ada8f: the followed slot point +0x84 := (0, 0, 0) and following +0x92 := 0. (0x5ad9c0
  // also zeroes +0x90, +0x91, +0x78 and unlinks the leader +0x7c; ours leaves those to ConfigureGoal's next goal.)
  n.following = false;
  n.lastFollow = {};
}

// RequestContinuationPath 0x5aec70
// ([flowfield] step S0d: cause, statistics only: 0 the wait ran out, 1 a surfacing sub's layer, 2 the steering's push,
// 3 no target to advance to)
void RequestContinuation(Sim& sim, Unit* u, LandNav& n, int mode, int cause = 3) {
  if (tl_navDry) throw NavDryStop{};
  if (tl_navReplay) tl_navReplay->on = false;
  if (Dbg())
    Logf(LogLevel::Info, "nav: tick %u unit %u continuation mode %d cur (%d,%d) path %zu front (%d,%d)", sim.tick(), u->id,
         mode, n.cur.x, n.cur.z, n.path.size(), n.path.empty() ? -1 : n.path[0].x, n.path.empty() ? -1 : n.path[0].z);
  if (!n.path.empty() && n.path[0] == n.cur) {
    Pop(n, 1);
    if (n.path.empty()) {
      ResetPathState(sim, u, n);
      return;
    }
  }
  if (n.path.empty()) {
    ResetPathState(sim, u, n);
    return;
  }
  // 0x5aecb1: Reach(path[0], path[0]) / UnitClear(path[0], path[0]): the point itself, not the way to it
  while (n.path.size() > 1 && (!FitsReach(sim, u, n.path[0]) ||
                               UnitInWay(sim, u, n.path[0], n.path[0], n.attackVariant ? 2 : 1) ||
                               Manhattan(n.path[0], n.cur) < 2))
    Pop(n, 1);
  n.fits = Fits(sim, u, n.cur) && UnitClearTo(sim, u, n, n.cur);
  if (u->unitStates.Has(US("Attacking"))) mode = 3;
  if (mode == 3) n.attackVariant = true;
  n.adjacent = false;  // (0x5aedef: +0x96 cleared with the request; FollowSlot leaves it, see there)
  n.pf.mode = mode;
  n.pf.anchor = n.cur;
  int g[4] = {n.path[0].x, n.path[0].z, n.path[0].x + 1, n.path[0].z + 1};
  SetFinderGoal(sim, u, n, g);
  if (FlowStatsOn()) {  // [flowfield]
    NavPathStats& st = LNS(sim).stats;
    ++st.contAsked;
    ++st.contBy[GoalBand(n)];
    // [flowfield] step S0d: by cause; the beat it was asked (its own navigator), for the wait at delivery
    FlowNoteAdd(sim, cause == 0 ? FlowNote::kContCauseWait : cause == 1 ? FlowNote::kContCauseLayer
                     : cause == 2 ? FlowNote::kContCausePoke : FlowNote::kContCauseNoAdvance);
    n.contTick = sim.tick();
    n.contCause = static_cast<uint8_t>(cause);
  }
  QueueSearch(sim, u, n);
  n.state = 4;
}

void RetryRule(Sim& sim, Unit* u, LandNav& n) {
  if (FlowStatsOn()) ++LNS(sim).stats.retries;  // [flowfield]
  if (n.retries < 3) {
    ++n.retries;
    n.wait = 10;
    n.state = 5;
    return;
  }
  if (++n.replans >= 3) {
    n.state = 1;
    return;
  }
  n.retries = 0;
  if (FlowStatsOn() && !tl_navDry) {  // [flowfield] step S0d (statistics only): a replan after the retries, by flowMove
    FlowNoteAdd(sim, n.flowMove ? FlowNote::kMode1Flow : FlowNote::kMode1Classic);
    n.statMode1Tick = sim.tick();
  }
  RequestPath(sim, u, n, 1);
}

// [flowfield] step S0d, statistics only (design-measure.md 2.3; on the sim's thread): a first path at delivery. Its
// stretch (a mode-0 path at least 20 cells from its start to its end: the waypoint line's length over the straight line,
// and over the octile distance, x 1000), its interior waypoints on a sector line (x or z mod 16 in {0, 15}), and a
// mode-1 replan's wait. "flow" is a path read off the flow fields (FlowWork); the rest were searched.
void OnPathStats(Sim& sim, const Unit* u, const LandNav& n, const std::vector<PathCell>& got, bool fromFlow) {
  LandNavState& ns = LNS(sim);
  const int f = fromFlow ? 0 : 1;
  if (n.pf.mode == 1 && n.statMode1Tick) ns.stats.mode1Waits[n.flowMove ? 0 : 1].push_back(sim.tick() - n.statMode1Tick);
  if (n.pf.mode != 0 || got.size() < 2) return;
  const PathCell a = got.front(), e = got.back();
  const double sx = e.x - a.x, sz = e.z - a.z, straight = std::sqrt(sx * sx + sz * sz);
  constexpr int K = FlowTables::kSector;
  uint64_t edge = 0, interior = 0;
  double len = 0;
  for (size_t i = 1; i < got.size(); ++i) {
    const double dx = got[i].x - got[i - 1].x, dz = got[i].z - got[i - 1].z;
    len += std::sqrt(dx * dx + dz * dz);
    if (i + 1 < got.size()) {
      ++interior;
      const int mx = ((got[i].x % K) + K) % K, mz = ((got[i].z % K) + K) % K;
      if (mx == 0 || mx == K - 1 || mz == 0 || mz == K - 1) ++edge;
    }
  }
  FlowNoteAdd(sim, fromFlow ? FlowNote::kPathInteriorFlow : FlowNote::kPathInteriorClassic, interior);
  FlowNoteAdd(sim, fromFlow ? FlowNote::kPathEdgeCellsFlow : FlowNote::kPathEdgeCellsClassic, edge);
  if (straight < 20.0) return;
  const double ax = std::fabs(sx), az = std::fabs(sz);
  const double oct = std::max(ax, az) + (std::sqrt(2.0) - 1.0) * std::min(ax, az);
  ns.stats.stretch[f].push_back(static_cast<uint32_t>(std::lround(len / straight * 1000.0)));
  ns.stats.stretchOct[f].push_back(static_cast<uint32_t>(std::lround(len / oct * 1000.0)));
  (void)u;
}

// OnEvent 0x5aeeb0: a search finished
void OnPath(Sim& sim, Unit* u, LandNav& n) {
  n.pf.delivered = false;
  std::vector<PathCell> got = std::move(n.pf.result);
  n.pf.result.clear();
  if (Dbg()) {
    std::string s;
    for (const auto& c : got) s += " (" + std::to_string(c.x) + "," + std::to_string(c.z) + ")";
    Logf(LogLevel::Info, "nav: tick %u unit %u path state %d accepted %d:%s", sim.tick(), u->id, n.state,
         n.pf.accepted ? 1 : 0, s.c_str());
  }
  // [flowfield] step S0d (statistics only, on the sim's thread): the delivery, read off the flow fields or searched
  const bool st = FlowStatsOn();
  const bool fromFlow = n.statFlowPath;
  n.statFlowPath = false;
  if (st && (n.state == 3 || n.state == 4))
    FlowNoteAdd(sim, fromFlow ? FlowNote::kDeliveriesFlow : FlowNote::kDeliveriesClassic);
  if (n.state == 3) {
    if (n.firstDue && FlowStatsOn()) LNS(sim).stats.waits.push_back(sim.tick() - n.goalTick);  // [flowfield]
    n.firstDue = false;
    u->unitStates.Erase(US("PathFinding"));
    if (st) OnPathStats(sim, u, n, got, fromFlow);  // [flowfield] step S0d
    n.path = std::move(got);
    // The unit state ProblemGettingToGoal (bit 24) is set here, in the beat the search is delivered (0x5af211 for
    // an empty path, 0x5af2bf for a path that ends outside the goal), not by the next beat's Execute; an empty path
    // of a Patrolling unit (IsUnitState(12), 0x5af224) also sets NeedToTerminateTask (bit 25, 0x5af238). (Seen:
    // LAND 1650, a Spearhead (xel0306) on a patrol whose search toward (310.5, 753.5) ended short at 1650: the
    // original's unit record has ProblemGettingToGoal in that beat, ours one beat later.)
    if (n.path.empty()) {
      n.state = 1;
      n.problem = true;
      u->unitStates.Insert(US("ProblemGettingToGoal"));
      if (u->unitStates.Has(US("Patrolling"))) u->unitStates.Insert(US("NeedToTerminateTask"));
      return;
    }
    const PathCell& last = n.path.back();
    if (!InGoal(n, last)) {
      n.problem = true;
      u->unitStates.Insert(US("ProblemGettingToGoal"));
      // the goal centre is appended when the footprint fits there (OnEvent 0x5aeeb0, pathfinding.md 4.4): the test is
      // Reach(centre, centre) (0x5af2d5..0x5af30b, Reach 0x5af4e0), so a unit on the Water layer takes it without Sub
      // (FitsReach), not the caps -1 test
      PathCell c{(n.goal[0] + n.goal[2]) / 2, (n.goal[1] + n.goal[3]) / 2};
      if (Reach(sim, u, c, c)) n.path.push_back(c);
    }
    n.state = 5;
    n.wait = 0;
    n.advanceDist = kInf;
    n.pf.mode = 0;
    return;
  }
  if (n.state != 4) return;
  if (st && n.contTick) {  // [flowfield] step S0d: the continuation's wait
    LNS(sim).stats.contWaits.push_back(sim.tick() - n.contTick);
    n.contTick = 0;
  }
  int k = static_cast<int>(got.size());
  if (got.empty()) {
    RetryRule(sim, u, n);
    return;
  }
  if (!n.path.empty() && got.back() == n.path[0]) {
    n.retries = 0;
    n.hasDeadEnd = false;
    n.path.insert(n.path.begin(), got.begin(), got.end() - 1);
    n.spliced = n.spliced < 0 ? k - 1 : n.spliced + k - 1;
  } else {
    if (!n.path.empty() && k < 3) {
      // OnEvent 0x5af0e0: Reach(path[0], path[0]) = the footprint fits at path[0] (manhattan 0)
      if (!FitsReach(sim, u, n.path[0]) || UnitInWay(sim, u, n.path[0], n.path[0], n.attackVariant ? 2 : 1)) {
        if (n.retries < 3) RetryRule(sim, u, n);
        else n.state = 1;
        return;
      }
      if (n.hasDeadEnd && n.deadEnd == n.path[0]) {
        n.state = 1;
        n.retries = 0;
        return;
      }
      n.deadEnd = n.path[0];
      n.hasDeadEnd = true;
    }
    n.path.insert(n.path.begin(), got.begin(), got.end());
    n.spliced = n.spliced < 0 ? k : n.spliced + k;
  }
  n.state = 5;
  n.wait = 0;
  n.advanceDist = kInf;
  n.pf.mode = 0;
}

// StraightRun 0x5af360
int StraightRun(Sim& sim, Unit* u, LandNav& n) {
  if (n.path.empty()) return 0;
  if (n.path[0] == n.cur && n.path.size() > 1) Pop(n, 1);
  int dx = n.path[0].x - n.cur.x, dz = n.path[0].z - n.cur.z;
  if (std::abs(dx) >= 2 || std::abs(dz) >= 2) return 0;
  if (!Reach(sim, u, n.cur, n.path[0]) || !UnitClearTo(sim, u, n, n.path[0])) return 0;
  int k = 0;
  for (;;) {
    if (k + 1 == static_cast<int>(n.path.size())) return k;
    const PathCell& a = n.path[k];
    const PathCell& b = n.path[k + 1];
    if (b.x - a.x != dx || b.z - a.z != dz) return k;  // 0x5b0880: the step changes
    if (!Reach(sim, u, n.cur, b) || !UnitClearTo(sim, u, n, b)) return k;
    ++k;
  }
}

void SetTargetPoint(LandNav& n, int i) {
  Pop(n, i);
  if (n.path.empty()) return;
  n.target = n.path[0];
  n.hasTarget = true;
  n.state = 5;
  n.wait = 0;
  n.adjacent = Manhattan(n.cur, n.target) <= 1;
}

// TryAdvanceTargetPoint 0x5af7e0
bool TryAdvance(Sim& sim, Unit* u, LandNav& n) {
  int lo = 0;
  if (n.fits) lo = std::max(0, StraightRun(sim, u, n));
  int size = static_cast<int>(n.path.size());
  int hi;
  if (n.fits) hi = std::min(size - 1, std::max(10, lo));
  else hi = std::min(size - 1, 1);
  for (int i = hi; i >= lo; --i) {
    const double ddx = n.path[i].x - n.cur.x, ddz = n.path[i].z - n.cur.z;
    if (!(std::sqrt(ddx * ddx + ddz * ddz) < LookAhead(sim) || i == lo)) continue;
    bool ok1 = Reach(sim, u, n.cur, n.path[i]);
    // (0x5af946: for a neighbouring cell UnitClear 0x5af670 gets the cell twice, which is the test of the cell
    // itself, not of the way from the current cell to it; further cells get the line from the unit's position)
    // The original makes the unit test whatever Reach found (0x5af900 Reach, then 0x5af95d / 0x5af965), but reads it
    // only with Reach's (0x5af96a..0x5af973: both, or neither and the fits / poke rule below), and the test changes
    // nothing. So it is made only when Reach held; else the unit grid is made due here as the test would have made it
    // (ForUnitsInRect), so later queries see the grid of the same moment. (B1 on 7a9f107: a crowd of pushed tanks
    // tried up to 11 path points a beat, most of them far points Reach refused, each with a line test over hundreds
    // of cells: 13.3 M UnitClearTo, navigators' execute 625 s against 128 s.)
    bool ok2 = false;
    if (ok1)
      ok2 = Manhattan(n.path[i], n.cur) <= 1 ? !UnitInWay(sim, u, n.path[i], n.path[i], n.attackVariant ? 2 : 1)
                                            : UnitClearTo(sim, u, n, n.path[i]);
    else
      NavEnsureUnitGrid(sim);
    if (Dbg())
      Logf(LogLevel::Info, "nav: tick %u unit %u advance? i %d (%d,%d) from (%d,%d) reach %d clear %d fits %d lo %d hi %d",
           sim.tick(), u->id, i, n.path[i].x, n.path[i].z, n.cur.x, n.cur.z, ok1 ? 1 : 0, ok2 ? 1 : 0, n.fits ? 1 : 0, lo, hi);
    bool set = false;
    if (ok1 && ok2) {
      n.fits = true;
      set = true;
    } else if (!n.fits && !n.poke) {
      set = true;
    }
    if (!set) continue;
    if (i == 0 && lo < hi && n.path.size() > 1 && UnitInWay(sim, u, n.path[0], n.path[1], n.attackVariant ? 2 : 1) &&
        Dist(n.cur, n.path[0]) < 10.0f) {
      Pop(n, 1);
      return false;
    }
    if (n.stuck > 30 && i == 0) return false;
    SetTargetPoint(n, i);
    n.attackVariant = false;
    n.following = false;
    n.lastFollow = {};
    return true;
  }
  if (n.attackVariant && hi > 0) {
    SetTargetPoint(n, 0);
    n.attackVariant = false;
    return true;
  }
  if (lo > 0) Pop(n, lo - 1);
  return false;
}

// (+0x84 against the zero vector: memcmp 0x4f0a50 in GetTargetPos 0x5ad8c9..0x5ad8dd and UpdateCurrentPosition
// 0x5ae7d8..0x5ae7ea)
bool IsZeroVec(const Vec3& v) { return vm::BitsZero(v); }
// GetTargetPos 0x5ad8b0: the followed slot point +0x84 is the target position while +0x92 is set and the point is not
// (0, 0, 0) (0x4f0a50 against the zero vector 0xf3d21c)
bool FollowsSlotPoint(const LandNav& n) { return n.following && !IsZeroVec(n.lastFollow); }

// The formation block of UpdateCurrentPosition (formations.md 9.2). 1: return now, 0: go on to the tail.
int FollowSlot(Sim& sim, Unit* u, LandNav& n) {
  Formation* F = GetFormation(sim, u);
  if (!F) {
    n.inFormation = false;
    n.cachedLeader = 0;
    n.following = false;
    n.lastFollow = {};
    return 0;
  }
  const uint32_t self = EntityRef(u);
  uint32_t L = u->formLeader;
  bool changed = L != n.cachedLeader;
  n.cachedLeader = L;
  if (!L || L == self) {
    if (changed && n.cachedLeader == self) {  // just became the leader: re-path to its own goal
      n.path.clear();
      n.wait = 0;
      n.lastFollow = {};
      n.following = false;
      n.waiting = false;
      RequestPath(sim, u, n, 0);
      return 1;
    }
    n.lastFollow = {};
    n.following = false;
    n.cachedLeader = 0;
    n.inFormation = false;
    return 0;
  }
  Entity* le = sim.FindEntity(L);
  Unit* lu = le && le->kind == Entity::Kind::Unit ? static_cast<Unit*>(le) : nullptr;
  // (the leader's status: in parallel order's navigators' stage as that stage began, step 5.3)
  if (lu && (SeesNavSnapshot(lu) ? lu->snapNavStatus : LandNavStatus(lu)) == 1) {  // the leader is still computing its path: hold
    if (!n.hasTarget || n.target != n.cur) {
      n.target = n.cur;
      n.hasTarget = true;
    }
    n.waiting = true;
    return 0;
  }
  n.waiting = false;
  const Vec3 p = u->formSlot;
  PathCell s = CellOf(u, p.x, p.z);
  if (u->id % 13 != sim.tick() % 13 && !IsZeroVec(n.lastFollow)) return 1;  // between phases: keep following
  if (n.hasTarget && n.target == s) {
    n.lastFollow = p;  // (the target position while following: a new position in the same cell is a new waypoint)
    return 1;
  }
  float dd = Dist(n.cur, s);
  float step = std::min(dd, 10.0f);
  // 0x5ae170 (0x5ae843): one factor step / sqrt(dz^2 + dx^2) times each cell difference, truncated; none when the
  // two cells are the same
  PathCell probe = n.cur;
  const float fdx = static_cast<float>(s.x - n.cur.x), fdz = static_cast<float>(s.z - n.cur.z);
  const float len2 = fdz * fdz + fdx * fdx;
  if (len2 != 0.0f) {
    const float k = step / std::sqrt(len2);
    probe = {n.cur.x + static_cast<int>(fdx * k), n.cur.z + static_cast<int>(k * fdz)};
  }
  // 0x5ae8a5: the followed point with a margin of 1 inside the playable rect (the whole map: the army's flag)
  bool within = !sim.map() || sim.IsWithin(p.x, p.z, 1.0f, Sim::UseWholeMap(u->army));
  if (Reach(sim, u, n.cur, probe) && UnitClearTo(sim, u, n, probe) && within) {
    n.advanceDist = 0.5f * dd;
    n.target = s;
    n.hasTarget = true;
    n.following = true;
    n.lastFollow = p;
    n.state = 6;
    // (0x5ae8b5..0x5ae936 write +0x6c, the target +0x28, +0x92, +0x84 and the state; not +0x96, the 'target was
    // adjacent' flag of the periodic re-check, which keeps what the last SetTargetPoint gave it until ResetPathState,
    // RequestPath or RequestContinuationPath clears it. Seen: FAF 3840 pro replay 2v2_5 6108, army 1's naval
    // 0x100002 in a GrowthFormation move: its TryAdvance of 6095 took the path's goal corner (587,910) from
    // (587,911), adjacent; from then on the original's 13-beat look-ahead toward its far slot is skipped and it
    // follows the slot (max speed 6, speed-through 1 at 6108); ours had cleared the flag when it took the slot
    // again, so the look-ahead failed over the shallows at 6108 and it turned back for (587,910).)
    if (n.path.size() > 1) n.path = {PathCell{n.goal[0], n.goal[1]}};
    return 1;
  }
  n.lastFail = sim.tick();
  if (n.following || n.path.size() == 1) {
    n.lastFollow = {};
    n.following = false;
    n.path.clear();
    n.wait = 0;
    RequestPath(sim, u, n, 0);
    return 1;
  }
  return 0;
}

// SetCurrentPosition 0x5ae210: the cell the unit stands in (+0x24), by the size of the path-finder's footprint
// (+0x124 only). Called by UpdateCurrentPosition and by SetGoal (0x5a415d).
void SetCurrentPosition(Unit* u, LandNav& n) {
  const NamedFootprint& f = PathFinderFootprint(u);
  n.cur = {static_cast<int>(std::nearbyint(u->position.x - std::max<int>(1, f.sizeX) * 0.5f)),
           static_cast<int>(std::nearbyint(u->position.z - std::max<int>(1, f.sizeZ) * 0.5f))};
}

// UpdateCurrentPosition 0x5ae2d0
void UpdateCurrentPosition(Sim& sim, Unit* u, LandNav& n) {
  SetCurrentPosition(u, n);
  if (n.thinkDelay > 0) {
    if (--n.thinkDelay == 0) RequestPath(sim, u, n, n.requestMode);
    n.target = n.cur;  // (0x5ae37f) the target is the own cell
    n.hasTarget = true;
    return;
  }
  if (n.wait > 0) {
    if (--n.wait == 0) RequestContinuation(sim, u, n, 2, 0);
    return;
  }
  while (n.path.size() > 1 && Dist(n.path[0], n.cur) >= Dist(n.path[1], n.cur) && UnitClearTo(sim, u, n, n.path[1]))
    Pop(n, 1);
  if (n.state != 5 && n.state != 6) {  // (0x5ae477) no path is being followed: the target is the own cell
    n.target = n.cur;
    n.hasTarget = true;
    return;
  }
  if (!n.path.empty() && n.cur == n.path.back()) {
    n.state = 0;
    n.target = n.cur;  // (0x5ae498)
    return;
  }
  // 0x5ae4a6..0x5ae4e4: a SurfacingSub (Physics.MotionType 5, bp+0x290) whose layer (unit+0x120) is not the one
  // its navigator holds (+0x54: the layer the unit was made in, until this changes it) takes the new layer and
  // asks for a continuation path (mode 2),
  // and does nothing else in this beat. (Seen: Skirmish 2978, army 4's sub 0x400028 reaches the surface on its
  // aggressive move; the original's target goes from (225, 525) to (310, 461) at 2980, ours kept the far one.)
  if (Bp(u).motionType == kMotionSurfacingSub) {
    const std::string& l = u->layer;
    const int layer = l == "Land" ? 1 : l == "Seabed" ? 2 : l == "Sub" ? 4 : l == "Water" ? 8 : l == "Air" ? 0x10
                    : l == "Orbit" ? 0x20 : 0;
    if (n.pathLayer != layer) {
      n.pathLayer = layer;
      RequestContinuation(sim, u, n, 2, 1);
      return;
    }
  }
  float d = n.hasTarget ? Dist(n.cur, n.target) : kInf;
  bool force = n.poke;  // the steering's push report forces a TryAdvance (Func1 0x5a3e80)
  const MotionBlueprint& b = Bp(u);
  const uint32_t t13 = sim.tick() % 13, t7 = sim.tick() % 7;
  bool ok = !n.poke;
  if (n.hasTarget && (n.inFormation ? u->id % 13 == t13 : u->id % 7 == t7) && n.cur != n.target && !n.waiting &&
      !n.adjacent && !n.poke && Fits(sim, u, n.cur)) {
    float look = std::max(4.0f * std::max(SX(u), SZ(u)), 4.0f * b.maxSpeed);
    PathCell t = n.target;
    float dd = Dist(n.cur, t);
    if (dd > look) {
      // 0x5ae170: the point `look` along the way, each part cut toward zero (cvttss2si at 0x5ae1f3), not rounded
      const float dx = static_cast<float>(t.x - n.cur.x), dz = static_cast<float>(t.z - n.cur.z);
      const float k = look / std::sqrt(dz * dz + dx * dx);
      t = {n.cur.x + static_cast<int>(dx * k), n.cur.z + static_cast<int>(dz * k)};
    }
    const bool reach = Reach(sim, u, n.cur, t), clear = reach && UnitClear(sim, u, n, t);
    if (Dbg())
      Logf(LogLevel::Info, "nav: tick %u unit %u look ahead %.3f from (%d,%d) to (%d,%d) of target (%d,%d): reach %d clear %d",
           sim.tick(), u->id, look, n.cur.x, n.cur.z, t.x, t.z, n.target.x, n.target.z, reach ? 1 : 0, clear ? 1 : 0);
    if (!clear) {
      force = true;
      ok = false;
    } else if (b.turnRadius > b.turnRate && sim.tick() > n.lastAdvance + 10) {
      force = true;
    }
  }
  // formation block (0x5ae63a)
  static const long dbgF = getenv("MOHO64_DEBUG_FOLLOW") ? atol(getenv("MOHO64_DEBUG_FOLLOW")) : -1;
  if (dbgF == static_cast<long>(u->id))
    Logf(LogLevel::Info, "follow %u inForm %d ok %d lastFail %u waiting %d following %d state %d target (%d,%d) poke %d",
         sim.tick(), n.inFormation ? 1 : 0, ok ? 1 : 0, n.lastFail, n.waiting ? 1 : 0, n.following ? 1 : 0, n.state,
         n.target.x, n.target.z, n.poke ? 1 : 0);
  if (n.inFormation && ok && sim.tick() > n.lastFail + 100) {
    switch (FollowSlot(sim, u, n)) {
      case 1: return;      // following / re-pathed
      default: break;      // TAIL
    }
  }
  if (n.waiting) return;   // waiting for the leader: no stuck count, no advance
  // (0x5aeaef..0x5aeb09: the position, u+0xb4, against the one before, u+0xd0, by memcmp 0x4f0a50)
  bool still = vm::SameBits(u->position, n.prevPos);
  n.stuck = (still && !u->immobile) ? n.stuck + 1 : 0;
  if (n.advanceDist < d && !force && n.stuck < 31) return;
  n.lastAdvance = sim.tick();
  if (TryAdvance(sim, u, n)) {
    n.advanceDist = 0.5f * Dist(n.cur, n.target);
    n.poke = false;  // 0x5aebaa: a target taken clears the steering's push report (else it forces one every beat)
    return;
  }
  if (n.stuck > 30) {  // (0x5aebb9: given up; the target is the own cell, which Execute then hands over)
    tl_navGaveUp = true;  // [flowfield] step S0d (Execute's end: a stuck end, never an arrival)
    if (!tl_navDry && FlowStatsOn()) {  // [flowfield]
      NavPathStats& st = LNS(sim).stats;
      ++st.stuckEnds;
      ++st.stuckBy[GoalBand(n)];
    }
    n.state = 0;
    n.target = n.cur;
    n.hasTarget = true;
    n.wait = 0;
    return;
  }
  if (n.poke) {
    n.poke = false;
    RequestContinuation(sim, u, n, 3, 2);
    return;
  }
  // 0x5aec1a: the target cell goes to UnitBlocked 0x62aba0 as the point (x, 0, z) of its corner, not its centre, and
  // 0x62aba0 tests the cell of a unit standing at that point: fistp(x - SizeX/2), fistp(z - SizeZ/2), rounded half
  // to even. So an odd footprint tests the cell itself or the one before it (x - 0.5 rounds to the even one), an
  // even one the cell diagonally before it. Seen: LAND 1306, Titan 4 one diagonal step from its goal cell (285, 683),
  // whose corner a standing AA unit's box touches by 0.05: the original tests (284, 682), finds it free and asks for
  // a continuation path at once (its target becomes (287, 684) at 1307 and the move ends at 1310); ours tested
  // (285, 683) and waited ten beats.
  if (!n.path.empty() && n.path.back() == n.target && !u->unitStates.Has(US("WaitingForTransport"))) {
    const PathCell c = CellOf(u, static_cast<float>(n.target.x), static_cast<float>(n.target.z));
    if (PathUnitBlocked(u, c.x, c.z, 1)) {
      n.wait = 10;
      return;
    }
  }
  RequestContinuation(sim, u, n, 2, 3);
}

// [flowfield] Phase 3b, patience (PLAN.md phase 3). A flow-field move, or any move of a group order in a flow game
// (build 4d), whose path reached its goal, but which ended more than 20 cells from that goal, is taken up again
// instead of ended. That end is a stuck give-up, or a failed path
// after the retries: the jam where streams of units cross (the 500-tank scene, 2026-12-09: the units that never
// arrived stood in the map's middle). The original ends the move there, and the unit stands in the way for good.
// Here the unit thinks again after a short wait (10 beats + its id mod 23 + 10 a try: units don't all try at once)
// and asks for a new first path from where it stands, up to 8 times a goal. Near its goal, or with a goal it can't
// reach, the move ends as in the original. MOHO64_FLOW_PATIENCE=0 turns it off.
bool FlowPatience(Sim& sim, Unit* u, LandNav& n) {
  if (!sim.flow.patience || !n.active) return false;  // (Sim::flow since step S0b)
  const float gx = (n.goal[0] + n.goal[2]) * 0.5f, gz = (n.goal[1] + n.goal[3]) * 0.5f;
  const float dx = n.cur.x - gx, dz = n.cur.z - gz;
  // (statistics: a move of a flow game that ends more than 20 cells from its goal without patience, and why; the first
  // 40 are logged)
  auto ends = [&](int why) {
    if (!FlowStatsOn() || tl_navDry || dx * dx + dz * dz <= 400.0f) return false;
    static const char* const kWhy[4] = {"path short of goal", "patience spent", "in goal", "not a flow path"};
    ++LNS(sim).stats.farEnds[why];
    static std::atomic<int> shown{0};
    if (shown.fetch_add(1) < 40)
      Logf(LogLevel::Info, "flowend: tick %u unit %u state %d at (%d,%d) goal (%d,%d)-(%d,%d) d %.0f: %s (patience %d)",
           sim.tick(), u->id, n.state, n.cur.x, n.cur.z, n.goal[0], n.goal[1], n.goal[2], n.goal[3],
           std::sqrt(dx * dx + dz * dz), kWhy[why], n.patience);
    return false;
  };
  // (build 4d: a group order's move whose paths came from the classic search counts too, with the classic first path's
  // own answer for "reached": ProblemGettingToGoal not set; before, such a move ended where it failed, for good)
  if (!n.flowMove && !n.flowGroup) return sim.pathing == 1 ? ends(3) : false;
  if (n.flowMove ? !n.flowReached : n.problem) return ends(0);
  if (InGoal(n, n.cur)) return ends(2);
  if (dx * dx + dz * dz <= 400.0f) return false;
  if (n.patience >= 8) {
    if (!tl_navDry && FlowStatsOn()) ++LNS(sim).stats.patienceSpent;
    return ends(1);
  }
  if (tl_navDry) throw NavDryStop{};  // (it changes the navigator's course: not in a beat played ahead)
  ++n.patience;
  n.state = 2;
  n.requestMode = 0;
  n.thinkDelay = 10 + static_cast<int>(u->id % 23) + 10 * n.patience;
  n.retries = n.replans = 0;
  n.stuck = 0;
  n.wait = 0;
  n.target = n.cur;
  n.hasTarget = true;
  if (FlowStatsOn()) ++LNS(sim).stats.patienceTaken;
  n.statLastWhy = 5;  // [flowfield] step S0d (statistics only: form_left_behind's "patience")
  return true;
}

// [flowfield] step S0d, statistics only (in the unit's turn: atomics, and the navigator's own statistics fields): a move's
// end by result, order type, flowMove and goal kind; a formation cell's end offset from its asked rect; a reserved spot's
// end in or out of it; the end's beat and reason for LandNavStageEnd's loop (travel, child goals, form_left_behind)
void ExecuteEndStats(Sim& sim, const Unit* u, LandNav& n, bool ok, bool gaveUp, bool inRect) {
  NavPathStats& st = LNS(sim).stats;
  const int res = !ok ? 2 : gaveUp ? 1 : 0;
  ++st.ends[res][OrderClass(u)][n.flowMove ? 0 : 1];
  ++st.endsKind[res][n.goalKind & 3];
  n.statLastWhy = static_cast<uint8_t>(!ok ? 4 : gaveUp ? 3 : inRect ? 1 : 2);
  n.statEndTick = sim.tick();
  if (n.goalKind == kGoalFormCell) {
    const int dx = std::max({n.asked[0] - n.cur.x, 0, n.cur.x - (n.asked[2] - 1)});
    const int dz = std::max({n.asked[1] - n.cur.z, 0, n.cur.z - (n.asked[3] - 1)});
    const uint64_t milli = static_cast<uint64_t>(std::lround(std::sqrt(static_cast<double>(dx * dx + dz * dz)) * 1000.0));
    FlowNoteAdd(sim, FlowNote::kFormEndN);
    FlowNoteAdd(sim, FlowNote::kFormEndOffsetSum, milli);
    uint64_t m = st.formEndMax.load(std::memory_order_relaxed);
    while (milli > m && !st.formEndMax.compare_exchange_weak(m, milli, std::memory_order_relaxed)) {
    }
  }
  if (n.goalKind == kGoalReserved) FlowNoteAdd(sim, inRect ? FlowNote::kRallyEndOnReserved : FlowNote::kRallyEndOffReserved);
}

// Execute 0x5a4280: the steering gets the new waypoint; a finished path ends the move
void Execute(Sim& sim, Unit* u, LandNav& n) {
  tl_navGaveUp = false;  // [flowfield] step S0d
  UpdateCurrentPosition(sim, u, n);
  n.prevPos = u->position;
  // 0x5a4342: while the goal still waits for its search (path state 2: a formation's path delay, the thinking
  // beat) the steering is told nothing. Else (0x5a434c) what decides is whether the navigator's target point
  // differs from the steering's last waypoint (memcmp 0x4f0a50 of the two; GetWaypoint 0x5d2170), not whether
  // the target changed this beat: then the steering gets it and the status becomes 2 (ours: thinking off). The
  // target is the unit's own cell whenever no path is being followed, so a unit whose search runs brakes on the
  // cell it is in, cell after cell while it still rolls; and a formation member that sat out its path delay on
  // its own cell hands that cell over in the beat its search starts, so that the path's first waypoint is then
  // a drive-through one.
  if (n.active && n.state != 2 && n.hasTarget) {
    // following a formation slot: the target position is the slot's own (not the cell centre). GetTargetPos 0x5ad8b0
    // reads only +0x92 and +0x84, whatever the target cell is: in the beat a follower arrives (cur == path.back(),
    // 0x5ae498 sets the target to its own cell) the slot point still stands, equals the steering's last waypoint and
    // nothing new goes over; MakeIdle then stops it, and the motion's drive-through byte keeps that waypoint's value.
    // Seen (probe mp2_2201): MP2 army 0's Mantis 0x1a arrives at 2201 with no SetWaypoints(1) and speed-through 1
    // until its next goal's first waypoint at 2204; ours handed over its own cell, in the goal, with 0.
    // The point is the whole stored slot point, its height included (0x5ad923..0x5ad932 copy +0x84, +0x88, +0x8c),
    // not the target cell's ground: a follower that holds for its leader (target := its own cell, 0x5ae75a) keeps
    // the same waypoint. Seen (probe mp3_follow): MP3 3142, army 3's guards 0x30002f / 0x300030 hold while their
    // commander's path is searched (its status 1 at their turns, +0x91 = 1 at 3143) and the steering gets nothing;
    // ours took the height of the own cell, so the point differed and went over as a new waypoint, drive-through 1.
    const Vec3 wp = FollowsSlotPoint(n) ? n.lastFollow : WorldOf(sim, u, n.target);
    const UnitMotion& m = u->motion;
    const bool same = m.steerWpSet && vm::SameBits(m.steerWp, wp);  // (0x5a434c..0x5a4366: memcmp 0x4f0a50)
    if (!same) {
      bool inGoal = InGoal(n, n.target);
      bool f9e = n.thinking ? false : n.spliced < 0;
      bool through = inGoal ? n.speedThroughGoal : f9e;
      if (Dbg())
        Logf(LogLevel::Info, "nav: tick %u unit %u through: in goal %d (through goal %d) thinking %d spliced %d", sim.tick(), u->id,
             inGoal ? 1 : 0, n.speedThroughGoal ? 1 : 0, n.thinking ? 1 : 0, n.spliced);
      n.thinking = false;
      MotionSetWaypoint(sim, u, wp, through);
      u->motion.wpInGoal = inGoal;
      if (Dbg())
        Logf(LogLevel::Info, "nav: tick %u unit %u target (%d,%d) through %d cur (%d,%d) path %zu", sim.tick(), u->id,
             n.target.x, n.target.z, through ? 1 : 0, n.cur.x, n.cur.z, n.path.size());
    }
  }
  if (n.state < 2 && sim.pathing == 1 && FlowPatience(sim, u, n)) return;  // [flowfield] phase 3b
  if (n.state < 2) {
    bool ok = n.state == 0;
    if (FlowStatsOn()) ++(ok ? LNS(sim).stats.succeeded : LNS(sim).stats.failed);  // [flowfield]
    // [flowfield] step S0d, the goal tag's arrival (DESIGN.md 3.6; read from S5): the order serial of a goal that ended
    // in its goal rect, not by the stuck give-up (a child goal's is 0)
    const bool inRect = InGoal(n, n.cur);
    if (ok && !tl_navGaveUp && inRect) n.arrivedSerial = n.orderSerial;
    if (FlowStatsOn()) ExecuteEndStats(sim, u, n, ok, tl_navGaveUp, inRect);  // [flowfield] step S0d (statistics only)
    if (Dbg()) Logf(LogLevel::Info, "nav: tick %u unit %u %s", sim.tick(), u->id, ok ? "succeeded" : "failed");
    n.active = false;
    n.hasTarget = false;  // (a navigator that went idle starts its next goal with a target change)
    PathCancel(sim, &n.pf);
    u->unitStates.Erase(US("PathFinding"));
    // (0x5a43fb: MakeIdle, vt+0x4c = 0x5a3e00, runs ResetPathState 0x5ad9c0, which clears unit+0x124: a FAVORSWATER
    // unit stands on its Footprint again once its move is over)
    u->altFootprintNav = false;
    // ... and the same ResetPathState takes ProblemGettingToGoal off with the path (0x5ada19). Seen (MP3 1258): army
    // 0's engineer 5, whose reclaim walk failed (the goal could not be reached), loses the state in the beat its walk
    // ends in the original; ours kept it until the reclaim was over.
    u->unitStates.Erase(US("ProblemGettingToGoal"));
    n.problem = false;
    n.following = false;  // (and +0x84, +0x92: MakeIdle's ResetPathState)
    n.lastFollow = {};
    MotionNavDone(u, ok);
  }
}

}  // namespace

// FindSlotFor 0x59aa20 asks OCCUPY_FootprintFits 0x7209e0 with caps -1 (0x59ab10 through 0x720aa0, 0x59acca..0x59ace1):
// a footprint of size 1 goes to OCCUPY_Filter 0x720920, whose terrain caps are the one cell's own (0x564df0: its terrain
// type and its four vertices' heights), not OCCUPY_MobileCheck 0x564ab0's, which also refuses a blocking terrain type on
// any of the cell's four vertices. Seen (probe v3840_2v2_3_slots): 2v2_3 (FAF 3840) 3669, army 3's ten-unit formation
// Move: the original's 0x300013 takes its slot's cell (833,551), whose vertex (834,552) is of type 9 (blocking) while the
// cell itself is type 8; ours refused it and every member after it shifted one cell.
bool LandCellFits(Sim& sim, const Unit* u, int x, int z) {
  const NamedFootprint& fp = Fp(u);
  Navigation& nav = sim.navigation();
  return nav.FootprintFits(nav.CellCaps(fp, x, z, true), fp, x, z) != 0;
}

bool LandFitsAtBp(Sim& sim, const Unit* u, float x, float z) {
  const NamedFootprint& fp = Bp(u).footprint;
  const int cx = static_cast<int>(std::nearbyint(x - std::max<int>(1, fp.sizeX) * 0.5f));
  const int cz = static_cast<int>(std::nearbyint(z - std::max<int>(1, fp.sizeZ) * 0.5f));
  Navigation& nav = sim.navigation();
  return nav.FootprintFits(nav.CellCaps(fp, cx, cz, true), fp, cx, cz) != 0;
}

bool LandNavFollowingSlot(const Unit* u) {
  const LandNav* n = u->motion.nav.get();
  return n && n->active && n->state == 6;
}

bool UnitFitsAt(Sim& sim, const Unit* u, float x, float z) {
  const TerrainMap* map = sim.map();
  if (map && (x < 0 || z < 0 || x > map->width() || z > map->height())) return false;
  // 0x720aa0 -> OCCUPY_FootprintFits 0x7209e0 (caps = -1): the occupancy layers only clear the land (1, 2) and water
  // (8) bits, so a footprint that may be in the Air (16) fits over a structure (a build drone over a factory). But the
  // caps it starts from are the terrain's: OCCUPY_MobileCheck 0x564ab0 (a footprint of size 1: OCCUPY_Filter 0x720920
  // -> 0x564df0, one cell), which give NONE at all (0x564dd6: xor eax, eax) for a footprint off the map or on a cell of a
  // blocking terrain type (0x564bb0: the type table +0x1434), Air included: such a flyer does not fit. Seen: 4v4_2
  // (FAF 3840) 3389, army 0's Cybran build drone 0x7 (ura0001o), drifting while it guards engineer 0x9's walls: over
  // (479.09, 708.26) the original's repair child (state 0, 0x5f9638..0x5f96cd) finds it does not fit and walks it back
  // to the wall (Moving, the Guard kept at 3390); ours said it fits, stayed (gap 63.45 < MaxBuildDistance 100), and its
  // Guard ended with the wall.
  if (u->blueprint && u->blueprint->hasFootprint && (Fp(u).caps & 0x10)) {
    const NamedFootprint& fp = Fp(u);
    const PathCell c = CellOf(u, x, z);
    Navigation& nav = sim.navigation();
    return nav.FootprintFits(nav.CellCaps(fp, c.x, c.z, true), fp, c.x, c.z) != 0;
  }
  return Fits(sim, u, CellOf(u, x, z));
}

// The fit test of FindFreeSpot 0x62b200 (the point, then each ring candidate): func_LocationIsFree 0x720d90 on the
// unit's BLUEPRINT (CAiNavigatorLand::SetGoal hands it GetBlueprint, 0x5a401c -> edi), whose footprint is the
// blueprint's own Footprint (bp+0xd8, the sizes at 0x720dcf / 0x720de8), not the AltFootprint GetFootprint 0x678880
// gives a unit with +0x124 / +0x125 set; the cells around it are still stepped and converted with GetFootprint's.
// Seen: FAF 3840 pro replay 6v6_2 6722, army 5's Salem 0x500067 (urs0201: AltFootprint water only, forced by its
// script at 6721) leaves its naval factory for the rally cell (855,573): the original keeps that cell and drives
// straight out; ours found the cell unfit for the water-only footprint, took (851,569) and turned at once.
//
// A structure under the footprint makes the place unfit WHATEVER the footprint's IgnoreStructures flag: 0x720d90's
// mobile branch (0x720e5e..0x720eba) takes Land + Seabed off the caps OCCUPY_Check 0x5652e0 gave (its mobile path,
// OCCUPY_MobileCheck 0x564ab0: the terrain's) where the land grid (ogrid+0x38, GetRectOr 0x8d8460) holds a cell of
// the blueprint footprint's rect, and Water where the water grid (+0x48) does; it has no test of the flag, which
// only OCCUPY_FootprintFits 0x7209e0 reads (0x720a2b: test byte ptr [fp + 3], 1), the path search's and Reach's fit.
// So a unit that drives over structures (Amphibious6x6, Amphibious3x3, Vehicle5x5) is still never SENT onto one:
// its 1x1 goal moves to the first free ring place. Seen (weapons range, scene uefland, R0 appr, 3377 on): the
// Fatboy MkII uelb0401 (no Footprint of its own: Amphibious6x6) attacks a T1 power generator at (251, 404); its
// attack task's later goals are the generator's place, cell (248,401). The original's waypoints (from its headings)
// are (243,393) at 3405 / 3446 and (242,394) at 3451: the end of a path to (242,395), the first ring candidate
// (-6, -6); ours kept (248,401) and went by (244,400), (245,401).
static bool FreeSpotGridFits(const PathGrid* g, int x, int z) {
  if (!g) return true;
  return FitsCaps(g->Caps(x, z), false, g->BlockedLand(x, z), g->BlockedWater(x, z)) != 0;
}
static bool FreeSpotFits(Sim& sim, const Unit* u, const PathCell& c) {
  if (!(u->altFootprintNav || u->altFootprintForced)) return FreeSpotGridFits(Grid(sim, u), c.x, c.z);
  const MotionBlueprint& b = Bp(u);
  if (tl_navDry && b.gridOwner != &sim.navigation()) throw NavDryStop{};
  const PathGrid* g = FootprintGrid(sim, b);
  if (!g) return true;
  const float x = c.x + SX(u) * 0.5f, z = c.z + SZ(u) * 0.5f;
  const float bx = x - std::max<int>(1, b.footprint.sizeX) * 0.5f, bz = z - std::max<int>(1, b.footprint.sizeZ) * 0.5f;
  return FreeSpotGridFits(g, static_cast<int>(std::nearbyint(bx)), static_cast<int>(std::nearbyint(bz)));
}

// The rings of the free-spot search 0x62b200 around a cell that does not fit: square rings stepping by the
// footprint size, up to 900 candidates. true: *gc is the first cell where the unit fits; false: *gc unchanged.
static bool FreeSpotRings(Sim& sim, const Unit* u, PathCell* gc, bool wholeMap) {
  int step = std::max(SX(u), SZ(u));
  int tested = 0;
  bool found = false;
  const TerrainMap* map = sim.map();
  float W = map ? static_cast<float>(map->width()) : 1e9f, H = map ? static_cast<float>(map->height()) : 1e9f;
  Vec3 base = WorldOf(sim, u, *gc);
  // FindFreeSpot 0x62b200 tests the point it was given (not each candidate) with STIMap::IsWithin, margin = the
  // size, CAiNavigatorLand::SetGoal's flag the army's (0x5a4012): outside, no candidate is taken (0x62b4f7)
  if (map && !sim.IsWithin(base.x, base.z, static_cast<float>(step), wholeMap)) return false;
  for (int r = 1; !found; ++r) {
    for (int i = -r; i <= r && !found; ++i) {
      int jStep = (i == -r || i == r) ? 1 : 2 * r;
      for (int j = -r; j <= r; j += jStep) {
        ++tested;
        float x = base.x + i * step, z = base.z + j * step;
        float m = static_cast<float>(step);
        if (!(x - m >= 0 && z - m >= 0 && x + m < W && z + m < H)) continue;
        PathCell c = CellOf(u, x, z);
        if (FreeSpotFits(sim, u, c)) {
          *gc = c;
          found = true;
          break;
        }
      }
    }
    if (tested > 899) break;
  }
  return found;
}

// FindFreeSpot 0x62b200 for a point: where the unit's footprint fits, at the point or on the rings around it (the
// teleport's: the whole map, 0x60ad60 pushes 1).
bool LandFreeSpot(Sim& sim, const Unit* u, Vec3* pos) {
  PathCell c = CellOf(u, pos->x, pos->z);
  if (!FreeSpotFits(sim, u, c) && !FreeSpotRings(sim, u, &c, true)) return false;
  *pos = WorldOf(sim, u, c);
  return true;
}

// CAiNavigatorLand::SetGoal 0x5a3ed0 (1x1 goal) with the free-spot spiral 0x62b200
void LandNavSetGoal(Sim& sim, Unit* u, const Vec3& goalPos, bool speedThrough, GoalTag tag) {
  PathCell gc = CellOf(u, goalPos.x, goalPos.z);
  LandNavSetGoalRect(sim, u, gc.x, gc.z, gc.x + 1, gc.z + 1, speedThrough, tag);
}

// SetGoal 0x5a3ed0 with a goal rect [x0, x1) x [z0, z1) of cells: a 1x1 goal is moved to a free spot nearby,
// larger rects are taken as they are (pathfinding.md 4.1)
void LandNavSetGoalRect(Sim& sim, Unit* u, int x0, int z0, int x1, int z1, bool speedThrough, GoalTag tag) {
  // 0x5a3f3d..0x5a3f46: a goal rect whose corner is cell (0, 0) is no goal: SetGoal returns at once (0x5a416a) and the
  // navigator keeps what it had. Seen (probe mp2_8416b): MP2 8416, army 1's Striker 0x10000d starts a queued Attack
  // whose target is gone; its task's lastPos is (0, 0, 0), its Update asks for the cell (0, 0) every beat, and the
  // original's unit stands Attacking for 150 beats; ours searched a path to the map's corner and drove off.
  if (x0 == 0 && z0 == 0) return;
  // (No facing change here: the motion's facing (+0x20, SetFacing 0x6b8590) is replaced only when the steering hands
  // the motion a target, CUnitMotion::SetTarget 0x6b85e0 by way of 0x6b88f0 with no facing (for a unit that cannot
  // fly, 0x6b878d -> 0x6b8872: zero): DriveToNextWaypoint 0x5d310e and two collision cases (SteeringTick,
  // ProcessSplineMovement).)
  if (!u->motion.nav) {
    u->motion.nav = std::make_shared<LandNav>();
    u->motion.nav->pathLayer = u->createLayer;  // (the navigator ctor 0x5ad513: +0x54 = unit+0x120 then)
  }
  LandNav& n = *u->motion.nav;
  PathCell gc{x0, z0};
  const bool single = x1 == x0 + 1 && z1 == z0 + 1;
  // 0x5a3edc: while the navigator's status is 1 (a goal given, no target handed to the steering yet: also while
  // its search runs and in the beat the path arrived) the same goal again changes nothing. A formation gives
  // every member its goal each beat while it forms up, so a member whose slot did not move keeps its search.
  const bool same = n.active && n.thinking;
  // [flowfield] (a goal moved to its spot by the arrival spread is compared as the order gave it; never in classic)
  const int* had = n.spread ? n.spreadFrom : n.goal;
  if (same && had[0] == x0 && had[1] == z0 && had[2] == x1 && had[3] == z1) {
    n.speedThroughGoal = speedThrough;
    return;
  }
  // the free-spot spiral: the cell itself, then square rings stepping by the footprint size
  if (single && !FreeSpotFits(sim, u, gc)) FreeSpotRings(sim, u, &gc, Sim::UseWholeMap(u->army));
  if (single && same && had[0] == gc.x && had[1] == gc.z) {  // (0x5a4056: the spot found is the one it has)
    n.speedThroughGoal = speedThrough;
    return;
  }
  if (FlowStatsOn() && sim.pathing == 1 && n.active && n.flowMove) {  // [flowfield] (statistics: a flow move given a new goal)
    static std::atomic<int> shown{0};
    if (shown.fetch_add(1) < 30)
      Logf(LogLevel::Info, "flowregoal: tick %u unit %u state %d thinking %d cur (%d,%d) goal (%d,%d) to (%d,%d)-(%d,%d) "
           "spread %d patience %d", sim.tick(), u->id, n.state, n.thinking ? 1 : 0, n.cur.x, n.cur.z, n.goal[0], n.goal[1],
           x0, z0, x1, z1, n.spread ? 1 : 0, n.patience);
  }
  // [flowfield] step S0d (statistics only): a new goal while the last one's path is followed or continued (states 4 to 6),
  // by the distance from the last goal (as its order gave it) to this one's asked rect, centre to centre
  if (FlowStatsOn() && n.active && n.state >= 4 && n.state <= 6) {
    const float dx = (had[0] + had[2] - x0 - x1) * 0.5f, dz = (had[1] + had[3] - z0 - z1) * 0.5f, d2 = dx * dx + dz * dz;
    FlowNoteAdd(sim, d2 <= 100.0f ? FlowNote::kRegoalUnderwayNear10 : d2 <= 900.0f ? FlowNote::kRegoalUnderway10To30
                                                                    : FlowNote::kRegoalUnderwayFar);
  }
  ResetPathState(sim, u, n);
  n.spread = false;  // [flowfield]
  n.flowMove = n.flowReached = n.flowGroup = false;
  n.patience = 0;
  // [flowfield] step S0d, the goal tag (DESIGN.md 4.1): stored, read by nothing but the statistics. (The two returns for
  // "the same goal again" above leave the tag as it was.) A group order of a flow game by its peak of holders.
  n.goalKind = tag.kind;
  n.orderSerial = tag.order ? tag.order->flowSerial : 0;
  n.orderGroup = sim.pathing == 1 && tag.order && tag.order->flowPeak >= static_cast<size_t>(FlowMinGroup(sim));
  n.asked[0] = x0, n.asked[1] = z0, n.asked[2] = x1, n.asked[3] = z1;
  if (FlowStatsOn()) {  // (statistics only: the goal's kind; the odometer and the last end start again)
    FlowNoteAdd(sim, static_cast<FlowNote>(static_cast<int>(FlowNote::kGoalKindChild) + (tag.kind & 3)));
    n.odo = 0;
    n.statFrom = n.odoPos = u->position;
    n.statLastWhy = 0;
    n.contTick = 0;
    n.statMode1Tick = 0;
    n.statFlowPath = false;
    // (form_left_behind: a Form member's order goal and the scene's reach round it, kept while the order's goal stays)
    if (tag.kind == kGoalFormCell && tag.order && tag.order->hasPos) {
      const Vec3& o = tag.order->pos;
      if (!(n.statReach2 > 0 && o.x == n.statOrderPos.x && o.z == n.statOrderPos.z)) {
        const double r = 8.0 + 2.2 * std::sqrt(static_cast<double>(std::max(tag.order->flowPeak, tag.order->units.size())));
        n.statOrderPos = o;
        n.statReach2 = static_cast<float>(r * r);
        n.statArrived = false;
      }
    } else {
      n.statReach2 = 0;
      n.statArrived = false;
    }
  }
  n.active = true;
  n.goal[0] = gc.x;
  n.goal[1] = gc.z;
  n.goal[2] = single ? gc.x + 1 : x1;
  n.goal[3] = single ? gc.z + 1 : z1;
  n.speedThroughGoal = speedThrough;
  n.thinking = true;
  n.problem = false;
  n.retries = n.replans = 0;
  n.hasDeadEnd = false;
  // (n.stuck goes on: the path navigator's still-beat count +0x74 is written only by its ctor (0x5ad646) and by
  // UpdateCurrentPosition (0x5aeb1a / 0x5aeb20); ResetPathState 0x5ad9c0 clears +0x60, +0x64, +0x68 and +0x78
  // (0x5ada7d..0x5ada86) but not it. So a unit that gave up a walk by the stuck rule and gets a new goal without having
  // moved gives that one up too at its first TryAdvance that finds nothing. Seen: MP3 6184, army 1's commander
  // 0x100000 on patrol, boxed in by its own idle tanks: its reclaim walk ends by the stuck rule at 6176 (still since
  // 6143); the next reclaim walk (6182) ends at 6184 in the original and the reclaim starts from where it stands;
  // ours had counted from 0 again and kept asking for continuations.)
  n.poke = false;
  n.attackVariant = false;
  // (the target point survives a new goal: seen in the original's navigator lines, a unit re-ordered while its
  // target is already its own cell reports no target change the next beat, so the first waypoint of the new path
  // still counts as the goal's first ("thinking") and is not a drive-through one)
  n.requestMode = 0;
  n.state = 2;
  // ConfigureGoal 0x5ad6e0: the formation flags
  n.lastFail = 0;
  n.cachedLeader = 0;
  n.waiting = false;
  n.following = false;
  n.lastFollow = {};
  n.inFormation = false;
  if (!(u->navIgnoreFormation || (u->navigator && u->navigator->ignoreFormation))) {
    Formation* F = GetFormation(sim, u);
    n.inFormation = F && FormationIsForm(*F);
    if (n.inFormation) {
      n.cachedLeader = u->formLeader;
      if (u->formLeader && u->formLeader != EntityRef(u)) n.waiting = true;
    }
  }
  // BeginThinking 0x5adba0: a formation member waits its path delay
  n.thinkDelay = u->unitStates.Has(US("TransportLoading")) ? 1 : FormationPathDelay(sim, u);
  // 0x5a4147..0x5a4165: after ResetPathState (the target := the cell of the last SetCurrentPosition) and
  // ConfigureGoal, SetGoal sets the status to 1 and calls SetCurrentPosition 0x5ae210 with the unit's position of now,
  // then BeginThinking. So the cell is the unit's own also while the navigator is idle and nothing executes it, and
  // the next goal's ResetPathState hands it to the target. Ours had the cell of the last Execute. Seen (watch lines,
  // "wn"): an idle navigator's GetCurrentTargetPos 0x5ad8b0 answers the target cell; MP1 4592, army 7's 0x700027
  // gets a goal in the cell it stands in (657) while its last Execute's cell was 658: the move ends at once, and the
  // original's target from 4593 on is (351, 657), ours stayed (351, 658); 243 of MP1's 270 differing wn lines.
  SetCurrentPosition(u, n);
  n.startedThisTick = true;
  n.prevPos = u->position;
  n.goalTick = sim.tick();  // [flowfield] (statistics)
  n.firstDue = true;
  u->unitStates.Erase(US("ProblemGettingToGoal"));
  MotionNavBegin(u);
  if (Dbg())
    Logf(LogLevel::Info, "nav: tick %u unit %u goal (%d,%d) from (%.3f,%.3f) asked (%d,%d)..(%d,%d)", sim.tick(), u->id,
         gc.x, gc.z, u->position.x, u->position.z, x0, z0, x1, z1);
}

void LandNavStop(Sim& sim, Unit* u) {
  LandNav* n = Nav(u);
  if (!n || !n->active) return;
  ResetPathState(sim, u, *n);
  n->active = false;
  n->hasTarget = false;
  u->unitStates.Erase(US("PathFinding"));
}

// Unit::KillCleanup 0x6a8790 deletes the navigator (0x6a8804..0x6a881a), and with it its CAiPathFinder, whose dtor
// 0x5aa000 unlinks the finder from the army's path queue (the node +4, 0x5aa038..0x5aa051, and +0xc): a killed unit's
// waiting search is never begun. (The unit's PathFinding state stays: the original's dead units keep it.) Seen: FAF
// 3840 pro replay 1v1_4, army 0x1's xsl0105 0x1000fe, given a goal at 12391 and killed at 12392 with its search queued
// behind the army's backlog of failed searches: probe P5D6 shows the original's queue going on without it at 12399;
// ours began it (8 work units), and the backlog's phase moved: 0x100053's continuation came a beat early (12434).
void LandNavGone(Sim& sim, Unit* u) {
  LandNav* n = Nav(u);
  if (n) PathCancel(sim, &n->pf);
}

void LandNavSetSpeedThrough(Unit* u, bool on) {
  // CAiNavigatorLand::SetSpeedThroughGoal 0x5a4240 -> CAiSteeringImpl 0x5d2390: the request is stored, and the
  // motion's byte becomes it when the steering's last waypoint lay in the goal (also when the navigator is idle:
  // two patrol points given to standing tanks set it at once); else the byte keeps that waypoint's own flag.
  LandNav* n = Nav(u);
  if (!n) return;
  n->speedThroughGoal = on;
  if (u->motion.wpInGoal) u->motion.passThrough = on;
}

// The steering's push report (navigator vt Func1 0x5a3e80..0x5a3e93): +0x94 is set only while the formation's waiting
// byte +0x91 is clear. A follower that holds for its leader (ConfigureGoal sets +0x91 for a member whose leader is
// another unit) is not poked, so its formation block still runs at its next beat (ok = !+0x94), finds the leader's path
// done, clears +0x91 and takes up its slot. Seen: MP2 9717, army 0's guard 0xda (url0103): its guard re-goals it at
// 9712, a push ends at 9713; the original follows its slot on from 9714 and rolls on at 9717; ours set +0x94, so the
// formation block never ran, +0x91 stayed (the tail returns while it is set) and the own cell went over as the
// waypoint: it braked at 9717 until the guard's next goal.
void LandNavPoke(Unit* u) {
  if (LandNav* n = Nav(u))
    if (!n->waiting) n->poke = true;
}

bool LandNavActive(const Unit* u) {
  const LandNav* n = u->motion.nav.get();
  return n && n->active;
}

namespace {
double NowS() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
}  // namespace

// Whether UpdateCurrentPosition can make a unit test this turn, from its first steps' own tests (a quick look: it only
// decides which turns are played ahead; a turn left out is made at its time as ever). It answers yes wherever it is
// not sure.
static bool NavMayTest(Sim& sim, const Unit* u, const LandNav& n) {
  const NamedFootprint& f = PathFinderFootprint(u);
  const PathCell cur{static_cast<int>(std::nearbyint(u->position.x - std::max<int>(1, f.sizeX) * 0.5f)),
                     static_cast<int>(std::nearbyint(u->position.z - std::max<int>(1, f.sizeZ) * 0.5f))};
  if (n.path.size() > 1 && Dist(n.path[0], cur) >= Dist(n.path[1], cur)) return true;  // (the pop loop's first test)
  if (n.state != 5 && n.state != 6) return false;
  if (!n.path.empty() && cur == n.path.back()) return false;
  const uint32_t t7 = sim.tick() % 7;
  if (n.hasTarget && u->id % 7 == t7 && cur != n.target && !n.waiting && !n.adjacent && !n.poke) return true;
  if (n.waiting) return false;
  const Vec3& prev = n.startedThisTick ? u->position : n.prevPos;
  const int stuck = (vm::SameBits(u->position, prev) && !u->immobile) ? n.stuck + 1 : 0;
  const float d = n.hasTarget ? Dist(cur, n.target) : kInf;
  if (n.advanceDist < d && !n.poke && stuck < 31) return false;
  return true;
}

// Every navigator's own copy of its state for a turn played ahead (all but its traveller, which UpdateCurrentPosition
// does not read: a path request ends the play-ahead before it).
static void CopyNavState(LandNav& d, const LandNav& s) {
  d.active = s.active, d.state = s.state;
  std::memcpy(d.goal, s.goal, sizeof d.goal);
  d.path = s.path;
  d.cur = s.cur, d.target = s.target, d.hasTarget = s.hasTarget, d.advanceDist = s.advanceDist;
  d.thinkDelay = s.thinkDelay, d.wait = s.wait, d.stuck = s.stuck, d.retries = s.retries, d.replans = s.replans;
  d.spliced = s.spliced, d.fits = s.fits, d.poke = s.poke, d.attackVariant = s.attackVariant, d.adjacent = s.adjacent;
  d.hasDeadEnd = s.hasDeadEnd, d.deadEnd = s.deadEnd, d.lastAdvance = s.lastAdvance, d.requestMode = s.requestMode;
  d.pathLayer = s.pathLayer, d.speedThroughGoal = s.speedThroughGoal, d.thinking = s.thinking, d.problem = s.problem;
  d.startedThisTick = s.startedThisTick, d.prevPos = s.prevPos;
  d.inFormation = s.inFormation, d.waiting = s.waiting, d.following = s.following, d.cachedLeader = s.cachedLeader;
  d.lastFollow = s.lastFollow, d.lastFail = s.lastFail;
}

// MOHO64_PAR_NAV (multicore, the navigators' phase): before the stage, each land navigator that is not a formation
// member's and has no wait running plays its UpdateCurrentPosition ahead on the worker pool, on a copy of its state,
// by the same code; its unit tests' answers are recorded with the reads they depend on that this stage can change
// (NavLogUnit), and the entity grid's unit lists. At the unit's turn (Execute), if all those still read the same,
// each test asked with the same arguments in the same order takes its answer (NavReplayTake). The unit grid the tests
// would make when due is made here first: no position changes in this stage, so it is the one they would make.
static void LandNavAheadRun(Sim& sim, const std::vector<Unit*>& all) {
  // [flowfield] a flow game's turns are never played ahead (archive/flowfield/design/DESIGN.md 5.2): the record holds
  // none of the flow code's questions. Such a game is in the original order only with MOHO64_FLOW_ORIGINAL=1 (Start).
  if (sim.pathing == 1) return;
  Speculation<NavAhead>& spec = sim.navSpec();
  // (the tests' debug lines are written at the unit's own turn: with them on nothing is played ahead)
  static const bool dbgOn = getenv("MOHO64_DEBUG_FOLLOW") || getenv("MOHO64_DEBUG_CLEAR");
  if (!spec.active() || Dbg() || dbgOn) return;
  if (!sim.entityGrid().ready()) return;
  const uint32_t tick = sim.tick();
  static thread_local simheap::Scratch<std::vector<Unit*>> mine;  // (the sim's own thread: the tasks read it through `items`)
  std::vector<Unit*>& items = mine;
  items.clear();
  for (Unit* u : all) {
    const LandNav* n = Nav(u);
    if (!n || !n->active || u->destroyQueued || u->dead || n->inFormation) continue;
    if (n->thinkDelay > 0 || n->wait > 0) continue;  // (no unit test in that turn)
    if (!NavMayTest(sim, u, *n)) continue;
    u->navSpecItem = static_cast<uint32_t>(items.size());
    u->navSpecRound = tick;
    items.push_back(u);
  }
  if (items.empty()) return;
  // (an army's stage with few navigators testing: they test at their own turns, as with the switch off; the minimum
  // counts per call, which is per army since the stages run army by army)
  if (spec.Below(items.size(), tick)) return;
  sim.EnsureUnitGrid();
  // (MOHO64_PAR_NAV_GRAIN: navigators per task; 8 by default: a turn's cost varies a lot, B3-16k's longest task was
  // 17 ms with 64 and 7 ms with 8, the stage's wall 6.4 -> 2.9 s)
  static const size_t grain = getenv("MOHO64_PAR_NAV_GRAIN") ? std::max(1L, atol(getenv("MOHO64_PAR_NAV_GRAIN"))) : 8;
  // (the recorded answers: one array a worker for the round, its capacity kept)
  LandNavState& ns = LNS(sim);
  if (ns.aheadQ.size() < static_cast<size_t>(sim.workers().Threads()) + 1)
    ns.aheadQ.resize(static_cast<size_t>(sim.workers().Threads()) + 1);
  for (auto& q : ns.aheadQ) q.clear();
  spec.Run(sim.workers(), "navigators' unit tests ahead", tick, items.size(), grain,
           [&](size_t i, ReadLog& log, NavAhead& out) {
             Unit* u = items[i];
             static thread_local LandNav scratch;
             {
               simheap::Scope off(false);  // (the thread's scratch copy: its path is not the block's)
               CopyNavState(scratch, *Nav(u));
             }
             if (scratch.startedThisTick) {  // (as the stage does before Execute)
               scratch.startedThisTick = false;
               scratch.prevPos = u->position;
             }
             std::vector<NavQuery>& q = ns.aheadQ[static_cast<size_t>(tl_specWorker)];
             out.w = static_cast<uint32_t>(tl_specWorker);
             out.b = static_cast<uint32_t>(q.size());
             static thread_local simheap::Scratch<std::vector<const Unit*>> logged;
             logged.clear();
             logged.push_back(u);
             log.Raw(sim.entityGrid().version(0));
             NavLogUnit(log, u);
             NavDry d{&log, &q, &logged};
             tl_navDry = &d;
             tl_specDryReads = true;
             try {
               UpdateCurrentPosition(sim, u, scratch);
             } catch (const NavDryStop&) {
             }
             tl_navDry = nullptr;
             tl_specDryReads = false;
             out.n = static_cast<uint32_t>(q.size()) - out.b;
             return out.n > 0;
           });
}

void LandNavStageBegin(Sim& sim) {
  LandNavState& ns = LNS(sim);
  ns.stageExec = 0;
  ++ns.n;
}

// One army's navigator stage (brain+0xa8: its units in creation order), in that army's turn of the armies' stages.
// The turns played ahead (MOHO64_PAR_NAV) are made here, for this army's navigators only: the armies before it have
// had their steering and weapons stages by now, and what those change is then already in place.
// Parallel order's navigators' stage (docs/parallel-mode.md 3.1, step 5.3): every army's navigators at once. The
// snapshot first: what a turn reads of another unit and that unit's own turn changes (its layer, states, formation,
// footprint choice, navigator status, spline: Unit::snap*), and what a turn would make at its first read (the
// footprint grids, the path tables, the unit grid). Then the turns through Sim::RunTurns (the worker pool), each
// writing its own unit and navigator only: its path queueing and cancelling (PathQueue / PathCancel), a woken command
// thread (MotionNavDone, AirNavArrival) and the predictions a finished move makes for the units around it
// (SteeringCheckCollisions, as in the steering stage: tl_steerTurn) are messages; then the commit, in the turns' order.
// No turn played ahead (MOHO64_PAR_NAV): the turns themselves run on the pool.
static void LandNavTickParallel(Sim& sim, const std::vector<Unit*>& all) {
  (void)Tables(sim);
  AirTiersReady(sim);
  // (2026-11-13: the per-unit snapshot on the worker pool, the spline's with it (SteeringSnapshotUnit). A unit's part
  // reads that unit and its blueprint, writes that unit only. The footprint grids a blueprint still lacks (a shared
  // cache, made at its first read) are made afterwards on the sim's thread, by the same units in the same order as the
  // one loop made them: nothing the parts copy depends on them.)
  const size_t n = all.size();
  std::vector<uint8_t> needGrid(n, 0);
  const void* navp = &sim.navigation();
  sim.workers().ParallelFor("navigators snapshot", n, 256, [&](size_t b, size_t e, int) {
    for (size_t i = b; i < e; ++i) {
      Unit* u = all[i];
      if (const MotionBlueprint* bp = u->motion.bp)
        needGrid[i] = bp->gridOwner != navp || (!bp->altFootprint.name.empty() && bp->altGridOwner != navp);
      u->snapLayer = u->layer;
      u->snapStates = u->unitStates.Bits();
      u->snapForm = u->form;
      u->snapAltFp = u->altFootprintNav || u->altFootprintForced;
      u->snapNavStatus = LandNavStatus(u);
      u->snapNavGoodPath = LandNavHasGoodPath(u);
      u->snapAirSteering = u->motion.air && u->motion.air->steering;
      u->snapFlowKind = LandFlowKind(u);  // [flowfield]
      LandNavSnapTag(u);                  // [flowfield] step S0d
      SteeringSnapshotUnit(u);
    }
  });
  for (size_t i = 0; i < n; ++i)
    if (needGrid[i]) {
      const MotionBlueprint& bp = *all[i]->motion.bp;
      FootprintGrid(sim, bp);
      if (!bp.altFootprint.name.empty()) AltFootprintGrid(sim, bp);
    }
  sim.EnsureUnitGrid();
  std::optional<wtrap::Phase> trap;  // (MOHO64_PAR_WRITETRAP: the turns; the snapshot before and the commit after are serial)
  if (wtrap::On()) trap.emplace(sim.tick(), "navigators");
  sim.RunTurns("navigators", all.size(), [&](size_t i) {
    Unit* u = all[i];
    wtrap::Turn trapTurn(u);
    tl_navTurn = u;
    tl_steerTurn = u;
    if (u->motion.air && !u->destroyQueued && !u->dead) {  // (the air navigator, same stage: CAiNavigatorAir::Execute)
      if (!AirNavArrival(sim, u) && !u->parentId) AirFormationFollow(sim, u);
    }
    LandNav* n = Nav(u);
    if (n && n->active && !u->destroyQueued && !u->dead) {
      if (n->startedThisTick) {  // (navigators run at the beat start, before the command stage)
        n->startedThisTick = false;
        n->prevPos = u->position;
      }
      Execute(sim, u, *n);
      if (n->problem) u->unitStates.Insert(US("ProblemGettingToGoal"));
    }
    tl_navTurn = nullptr;
    tl_steerTurn = nullptr;
  });
  trap.reset();
  sim.RunDeferredScriptCalls();
}

void LandNavTickUnits(Sim& sim, const std::vector<Unit*>& all) {
  static const bool prof = getenv("MOHO64_PROFILE") != nullptr;
  const double t0 = prof ? NowS() : 0;
  if (sim.order == SimOrder::kParallel) {
    LandNavTickParallel(sim, all);
    if (prof) LNS(sim).stageExec += NowS() - t0;
    return;
  }
  LandNavAheadRun(sim, all);  // MOHO64_PAR_NAV
  Speculation<NavAhead>& navSpec = sim.navSpec();
  for (size_t i = 0; i < all.size(); ++i) {
    Unit* u = all[i];
    wtrap::Turn trapTurn(u);  // (MOHO64_PAR_WRITETRAP: the unit's own pages writable for its turn)
    if (u->motion.air && !u->destroyQueued && !u->dead) {  // (the air navigator, same stage: CAiNavigatorAir::Execute)
      if (!AirNavArrival(sim, u) && !u->parentId) AirFormationFollow(sim, u);
    }
    LandNav* n = Nav(u);
    if (!n || !n->active || u->destroyQueued || u->dead) continue;
    if (n->startedThisTick) {  // (navigators run at the beat start, before the command stage)
      n->startedThisTick = false;
      n->prevPos = u->position;
    }
    SteeringNavStageArmy(sim, u->army ? u->army->index : 0);
    const NavAhead* ahead =
        navSpec.active() && u->navSpecRound == sim.tick() ? navSpec.Take(u->navSpecItem) : nullptr;
    NavReplay replay;
    if (ahead) {
      replay.q = LNS(sim).aheadQ[ahead->w].data() + ahead->b;
      replay.n = ahead->n;
      replay.on = true;
      replay.verify = navSpec.mode() == SpecMode::kVerify;
      tl_navReplay = &replay;
    }
    Execute(sim, u, *n);
    if (ahead) {
      tl_navReplay = nullptr;
      if (replay.verify) {
        char b[64];
        std::snprintf(b, sizeof b, "tick %u unit 0x%x: ", sim.tick(), u->id);
        navSpec.Checked(replay.diff.empty(), u->navSpecItem, replay.diff.empty() ? std::string() : b + replay.diff);
      }
    }
    SteeringNavStageArmy(sim, 0);
    if (n->problem) u->unitStates.Insert(US("ProblemGettingToGoal"));
  }
  if (prof) LNS(sim).stageExec += NowS() - t0;
}

namespace {
// [flowfield] A flow path's cells to the navigator's path points: the start, every cell where the step changes, a
// point at least every kFlowSpan cells on a straight run, and the last cell (the original's paths also hold jumps
// between cells several apart; the navigator's look-ahead tests the way to each point).
constexpr int kFlowSpan = 16;
void FlowCompress(const std::vector<PathCell>& d, std::vector<PathCell>* out) {
  out->clear();
  if (d.empty()) return;
  out->push_back(d[0]);
  for (size_t i = 1; i + 1 < d.size(); ++i) {
    const int dx0 = d[i].x - d[i - 1].x, dz0 = d[i].z - d[i - 1].z;
    const int dx1 = d[i + 1].x - d[i].x, dz1 = d[i + 1].z - d[i].z;
    const PathCell& last = out->back();
    const int span = std::max(std::abs(d[i].x - last.x), std::abs(d[i].z - last.z));
    if (dx0 != dx1 || dz0 != dz1 || span >= kFlowSpan) out->push_back(d[i]);
  }
  if (d.size() > 1) out->push_back(d.back());
}

// [flowfield] Phase 3a, arrival spread (PLAN.md phase 3). A plain move or attack-move of FlowMinGroup units or more
// gives each of its units its own spot around the goal, so the first to arrive don't stand on the cell the rest are
// driving to. (That is the classic pile: in the 500-tank scene, 2026-12-09, 30-40% never reached the goal in either
// mode.)
// - The spots are cells `spacing` apart (the largest footprint + 1), nearest the goal first, where the footprint stands
//   and on the goal's island.
// - Each unit, the front of the group first, takes the free spot nearest its own place in the group, drawn in to the
//   spots' size. So the group keeps its shape and its units don't cross.
// - Serial (the stage's end), in the queue's order, from the units' positions as the beat left them: the same in
//   every run.
// - Formations keep their slots; a goal rect larger than a cell is kept. MOHO64_FLOW_SPREAD=0 turns it off.
bool FlowSpreadOn(const Sim& sim) { return sim.flow.spread; }  // (Sim::flow since step S0b)
void FlowSpreadGoals(Sim& sim, LandNavState& ns, const std::vector<PathTraveler*>& q) {
  FlowTables& F = Flow(sim);
  const uint32_t now = sim.tick();
  for (auto it = ns.spreads.begin(); it != ns.spreads.end();)
    it = (now - it->second.beat > 3000 || it->second.order.expired()) ? ns.spreads.erase(it) : std::next(it);
  // the queue's travellers by their order, the orders in the order of their first traveller in the queue
  std::vector<std::pair<const UnitCommand*, std::vector<PathTraveler*>>> by;
  std::map<const UnitCommand*, size_t> at;  // (a lookup only)
  for (PathTraveler* t : q) {
    if (!t || !t->unit) continue;
    Unit* u = t->unit;
    if (u->commands.empty() || !u->commands.front()) continue;
    const UnitCommand& c = *u->commands.front();
    if (c.type != CommandType::Move && c.type != CommandType::AggressiveMove) continue;
    if (c.units.size() < static_cast<size_t>(FlowMinGroup(sim))) continue;
    LandNav* n = Nav(u);
    if (!n || &n->pf != t || n->inFormation || n->spread) continue;
    if (t->goal[2] != t->goal[0] + 1 || t->goal[3] != t->goal[1] + 1) continue;
    auto [it, fresh] = at.emplace(&c, by.size());
    if (fresh) by.push_back({&c, {}});
    by[it->second].second.push_back(t);
  }
  for (auto& [order, ts] : by) {
    FlowSpread& sp = ns.spreads[order];
    // (an entry left by a gone order at the same address: made again)
    if (sp.order.lock().get() != order) {
      sp = FlowSpread{};
      sp.order = order->weak_from_this();
    }
    // (the order's units: those still holding it, a count only; who they are comes from the queue, in its order)
    const size_t total = std::max(ts.size(), ts.front()->unit->commands.front()->units.size());
    const NamedFootprint& fp0 = ts.front()->fp;
    if (sp.slots.empty() && sp.spacing == 0) {
      sp.beat = now;
      sp.centre = {ts.front()->goal[0], ts.front()->goal[1]};
      int big = 1;
      for (PathTraveler* t : ts) big = std::max({big, static_cast<int>(t->fp.sizeX), static_cast<int>(t->fp.sizeZ)});
      sp.spacing = big + 1;
      // the spacing's grid around the centre, nearest first (ties: z, then x), until every unit has a spot
      const int R = static_cast<int>(std::ceil(std::sqrt(static_cast<double>(total)) * 0.75)) + 3;
      struct Cand {
        int d2, j, i;
      };
      std::vector<Cand> cand;
      cand.reserve(static_cast<size_t>(2 * R + 1) * (2 * R + 1));
      for (int j = -R; j <= R; ++j)
        for (int i = -R; i <= R; ++i) cand.push_back({i * i + j * j, j, i});
      std::sort(cand.begin(), cand.end(), [](const Cand& a, const Cand& b) {
        return a.d2 != b.d2 ? a.d2 < b.d2 : a.j != b.j ? a.j < b.j : a.i < b.i;
      });
      for (const Cand& c : cand) {
        const PathCell s{sp.centre.x + c.i * sp.spacing, sp.centre.z + c.j * sp.spacing};
        if (F.SameIsland(fp0, s, sp.centre) != 1) continue;
        sp.slots.push_back(s);
        if (sp.slots.size() >= total) break;
      }
      sp.taken.assign(sp.slots.size(), 0);
      ++ns.stats.spreadGroups;
      FlowNoteAdd(sim, FlowNote::kSpotsMade, sp.slots.size());  // [flowfield] step S0d
    }
    if (sp.slots.empty()) continue;
    // the group as it stands (its centre, its reach) against the spots' (cells are world units)
    const double hx = fp0.sizeX * 0.5, hz = fp0.sizeZ * 0.5;
    double cx = 0, cz = 0;
    for (PathTraveler* t : ts) cx += t->unit->position.x, cz += t->unit->position.z;
    cx /= static_cast<double>(ts.size());
    cz /= static_cast<double>(ts.size());
    const double gx = sp.centre.x + hx, gz = sp.centre.z + hz;
    // (step S0b, DESIGN.md 5.1: the square root of a sum in a written order, exactly rounded everywhere, instead of
    // std::hypot, whose last bit is the math library's; the square roots keep order, so the maxima are taken over the
    // squares. The old calls gave the same game in S0b's comparison and were taken out in step S0c.)
    double dx = gx - cx, dz = gz - cz;
    double rg2 = 0, rs2 = 0;
    for (PathTraveler* t : ts) {
      const double ax = t->unit->position.x - cx, az = t->unit->position.z - cz;
      rg2 = std::max(rg2, ax * ax + az * az);
    }
    for (const PathCell& s : sp.slots) {
      const double ax = static_cast<double>(s.x - sp.centre.x), az = static_cast<double>(s.z - sp.centre.z);
      rs2 = std::max(rs2, ax * ax + az * az);
    }
    const double rg = std::sqrt(rg2), rs = std::sqrt(rs2);
    const double dl = std::sqrt(dx * dx + dz * dz);
    const double k = rg > 1e-6 ? std::min(1.0, rs / rg) : 0.0;
    if (dl > 1e-6) dx /= dl, dz /= dl; else dx = 0, dz = 1;
    std::vector<PathTraveler*> front = ts;
    std::sort(front.begin(), front.end(), [&](const PathTraveler* a, const PathTraveler* b) {
      const double da = (a->unit->position.x - cx) * dx + (a->unit->position.z - cz) * dz;
      const double db = (b->unit->position.x - cx) * dx + (b->unit->position.z - cz) * dz;
      return da != db ? da > db : a->unit->id < b->unit->id;  // the front of the group first
    });
    for (PathTraveler* t : front) {
      Unit* u = t->unit;
      const double wx = gx + k * (u->position.x - cx), wz = gz + k * (u->position.z - cz);
      int best = -1;
      double bd = 0;
      for (size_t s = 0; s < sp.slots.size(); ++s) {
        if (sp.taken[s]) continue;
        const double ex = sp.slots[s].x + hx - wx, ez = sp.slots[s].z + hz - wz, d = ex * ex + ez * ez;
        if (best < 0 || d < bd) best = static_cast<int>(s), bd = d;
      }
      if (best < 0) {  // (more units than spots: the rest keep the order's goal)
        // [flowfield] step S0d (statistics only): the travellers left without a spot, this one and the rest
        const auto at = std::find(front.begin(), front.end(), t);
        FlowNoteAdd(sim, FlowNote::kSpreadNoSlot, static_cast<uint64_t>(front.end() - at));
        break;
      }
      const PathCell s = sp.slots[static_cast<size_t>(best)];
      // (another footprint than the spots were made for: the spot must hold it too)
      if ((t->fp.sizeX != fp0.sizeX || t->fp.sizeZ != fp0.sizeZ) && F.SameIsland(t->fp, s, PathCell{t->goal[0], t->goal[1]}) != 1)
        continue;
      sp.taken[static_cast<size_t>(best)] = 1;
      LandNav& n = *Nav(u);
      std::copy(n.goal, n.goal + 4, n.spreadFrom);
      n.spread = true;
      n.goal[0] = s.x, n.goal[1] = s.z, n.goal[2] = s.x + 1, n.goal[3] = s.z + 1;
      t->goal[0] = s.x, t->goal[1] = s.z, t->goal[2] = s.x + 1, t->goal[3] = s.z + 1;
      ++ns.stats.spreadUnits;
      // [flowfield] step S0d (statistics only, on the sim's thread): the spot by the goal's kind; given to a unit this
      // spread gave one before; with no clear line from the order's centre (Reach: the unit's grid, made by its request)
      if (FlowStatsOn()) {
        FlowNoteAdd(sim, static_cast<FlowNote>(static_cast<int>(FlowNote::kSpreadChild) + (n.goalKind & 3)));
        if (!sp.statGiven.insert(u->id).second) FlowNoteAdd(sim, FlowNote::kSpreadRegive);
        if (!Reach(sim, u, sp.centre, s)) FlowNoteAdd(sim, FlowNote::kSpotNotClear);
      }
    }
  }
}

// [flowfield] The flow queue answered, in the order its requests were made: a path read off the flow fields, or, when
// the fields cannot answer (no island in common with the goal, the start or the goal not standable, a broken walk),
// the traveller goes to its army's queue for the original's search (it finds the nearest point).
// [flowfield] MOHO64_FLOW_PERTURB=<k> (step S0c; DESIGN.md 5.5, the noise floor): the first flow request FlowWork meets at
// beat 100 or later waits k beats more, so the game goes another way, as a changed build's would. It stays in the flow
// queue meanwhile (FlowWork puts it back first each beat), so a cancel reaches it as any request's; it is served at the
// head of the queue of beat (its beat + k). It CHANGES THE GAME on purpose and is only for measuring the noise floor.
void FlowPerturb(Sim& sim, LandNavState& ns, const std::vector<PathTraveler*>& q) {
  if (ns.perturbHeld) {
    // (a cancelled request's slot is null: then the hold ends with it; pointers are compared, never followed)
    if (std::find(q.begin(), q.end(), ns.perturbHeld) == q.end()) ns.perturbHeld = nullptr;
    return;
  }
  if (ns.perturbDone || sim.tick() < 100) return;
  for (PathTraveler* t : q) {
    if (!t) continue;
    ns.perturbDone = true;
    ns.perturbHeld = t;
    ns.perturbUntil = sim.tick() + static_cast<uint32_t>(sim.flow.perturb);
#ifndef REFORGED_RELEASE  // [flowfield rel51] (never reached in a release build: flow.perturb is always 0 there)
    Logf(LogLevel::Info, "moho64: MOHO64_FLOW_PERTURB=%d: the flow request of unit %u at tick %u waits %d beats more (served "
                         "at tick %u): this game plays differently on purpose (the noise floor)",
         sim.flow.perturb, t->unit ? t->unit->id : 0u, sim.tick(), sim.flow.perturb, ns.perturbUntil);
#endif
    return;
  }
}

void FlowWork(Sim& sim, LandNavState& ns, HPathTables& T) {
  static const bool prof = getenv("MOHO64_PROFILE") != nullptr;
  const bool st = FlowStatsOn();
  const bool timed = st || prof;  // (step S0c: also under the profile, for the beat file's flow_ms)
  const double t0 = timed ? NowS() : 0;
  FlowTables& F = Flow(sim);
  // (step S0c, the cache gate GC: every computed content dropped first; DESIGN.md 2.8. =2 drops again before each
  //  request, below: in a beat a group's units share a goal and its field, which the design's drop at the top leaves)
  if (sim.flow.noCache) F.DropCaches();
  const FlowCounters c0 = F.counters;  // (step S0c: the flow work is the deltas round this beat's work)
  std::vector<PathTraveler*> q;
  q.swap(ns.flowQ);
  if (FlowSpreadOn(sim)) FlowSpreadGoals(sim, ns, q);
  if (sim.flow.perturb > 0) FlowPerturb(sim, ns, q);
  std::vector<PathCell> cells;
  uint64_t done = 0;
  for (PathTraveler* t : q) {
    if (!t) continue;
    if (t == ns.perturbHeld) {  // (MOHO64_FLOW_PERTURB: held, back into the queue, first)
      if (sim.tick() < ns.perturbUntil) {
        t->flowAt = static_cast<int>(ns.flowQ.size());
        ns.flowQ.push_back(t);
        continue;
      }
      ns.perturbHeld = nullptr;
    }
    t->flowAt = -1;
    if (sim.flow.noCache >= 2) F.DropCaches();  // (step S0c, MOHO64_FLOW_NOCACHE=2: the cache gate per request)
    const FlowTables::Result r = F.FindPath(t->fp, t->anchor, t->goal, &cells);
    if (r == FlowTables::kFound) {
      FlowCompress(cells, &t->result);
      // (a goal another island holds: the path ends at the nearest cell this one has, not in the goal)
      const PathCell& e = cells.back();
      t->accepted = e.x >= t->goal[0] && e.x < t->goal[2] && e.z >= t->goal[1] && e.z < t->goal[3];
      if (LandNav* n = t->unit ? Nav(t->unit) : nullptr; n && &n->pf == t) n->flowMove = true, n->flowReached = t->accepted;
      if (st && t->unit) {  // [flowfield] step S0d (statistics only)
        if (LandNav* n = Nav(t->unit); n && &n->pf == t) n->statFlowPath = true;
        // a Water-layer traveller (the classic search drops Sub for it) on a path its grid refuses without Sub
        if (t->dropSub)
          if (const PathGrid* g = F.GridIfMade(t->fp))
            for (const PathCell& c : cells)
              if (!g->Passable(c.x, c.z, kLayerSub)) {
                FlowNoteAdd(sim, FlowNote::kSubPathBlocked);
                break;
              }
        if (BpInCategory(sim, t->unit->blueprint, "FAVORSWATER")) FlowNoteAdd(sim, FlowNote::kFavorWaterFlow);
      }
      if (st && !t->accepted && t->unit) {  // (statistics: the first 20 paths that end short of their goals)
        static int shown = 0;
        if (shown++ < 20) {
          const Vec3& p = t->unit->position;
          Logf(LogLevel::Info,
               "flowshort: tick %u unit %u at (%.1f,%.1f) anchor (%d,%d) goal (%d,%d)-(%d,%d) path end (%d,%d) cells %zu "
               "island anchor-goal %d",
               sim.tick(), t->unit->id, p.x, p.z, t->anchor.x, t->anchor.z, t->goal[0], t->goal[1], t->goal[2],
               t->goal[3], e.x, e.z, cells.size(), F.SameIsland(t->fp, t->anchor, PathCell{t->goal[0], t->goal[1]}));
        }
      }
      t->pending = false;
      t->delivered = true;
      ++ns.stats.flowFound;
      if (!ns.firstFlowSaid) {  // (step S0c: a run without statistics still shows that flow fields answered)
        ns.firstFlowSaid = true;
        Logf(LogLevel::Info, "moho64: flow fields: the first flow path was found at tick %u", sim.tick());
      }
    } else {
      ++ns.stats.flowFallback;
      ++ns.stats.flowWhy[std::min<int>(static_cast<int>(r), 4)];
      // (a unit given a spot goes back to the order's own goal for the original's search)
      if (LandNav* n = t->unit ? Nav(t->unit) : nullptr; n && &n->pf == t && n->spread) {
        std::copy(n->spreadFrom, n->spreadFrom + 4, n->goal);
        std::copy(n->spreadFrom, n->spreadFrom + 4, t->goal);
        n->spread = false;
        ++ns.stats.spreadRestored;
      }
      T.Queue(t);
    }
    ++done;
  }
  // (step S0c: the work, a count with no clock: goal-field nodes settled + 256 a tile made (TileOf's, the goal tiles,
  //  EnsureDist's window tiles) + path cells read; design-measure.md 2.3, DESIGN.md 2.6)
  const FlowCounters& c1 = F.counters;
  const uint64_t work = (c1.fieldNodes - c0.fieldNodes) +
                        256 * ((c1.tilesMade - c0.tilesMade) + (c1.goalTilesMade - c0.goalTilesMade) +
                               (c1.distTiles - c0.distTiles)) +
                        (c1.cells - c0.cells);
  ns.stats.flowWorkTotal += work;
  if (work > ns.stats.flowWorkMax) ns.stats.flowWorkMax = work, ns.stats.flowWorkMaxTick = sim.tick();
  ns.beat.flowWork += work;
  ns.beat.flowPaths += done;
  if (timed && done) {
    const double s = NowS() - t0;
    ns.beat.flowMs += s * 1000.0;
    if (st) {
      ns.stats.flowSeconds += s;
      ++ns.stats.flowBeats;
      ns.stats.flowMostInBeat = std::max<uint64_t>(ns.stats.flowMostInBeat, done);
      ns.stats.flowMostBeatSeconds = std::max(ns.stats.flowMostBeatSeconds, s);
    }
  }
}
}  // namespace

// [flowfield] Phase 2: CanPathTo from the flow tables' islands. Navigation::FindPath (the classic answer) says yes
// exactly when its search reaches the goal's own cell: the cells are the footprint's origins (GoalCell), moves are 8
// ways without cutting corners over PathGrid::Passable, which joins the same cells as 4 ways, and that is how the
// flow tables' regions and islands are made. So when both cells are standable the islands answer the same question
// at once. The rest goes to the classic search: a start that is not standable (a unit inside a structure may walk
// out through it), a goal off the grid. A goal cell that is not standable is a no there too (its path ends at the
// nearest standable cell, another cell), unless it is the start's own cell.
int LandFlowCanPath(Sim& sim, const NamedFootprint& f, const Vec3& from, const Vec3& to) {
  if (sim.pathing != 1) return -1;
  const PathGrid* g = sim.navigation().Grid(f);
  if (!g) return -1;
  const double t0 = NowS();
  int sx, sz, gx, gz;
  GoalCell(f, from.x, from.z, &sx, &sz);
  GoalCell(f, to.x, to.z, &gx, &gz);
  const int W = g->width(), H = g->height();
  if (gx < 0 || gz < 0 || gx >= W || gz >= H) return -1;
  sx = std::clamp(sx, 0, W - 1);
  sz = std::clamp(sz, 0, H - 1);
  int r;
  if (sx == gx && sz == gz) {
    r = 1;
  } else if (!g->Passable(sx, sz) || g->Blocked(sx, sz)) {
    return -1;
  } else if (!g->Passable(gx, gz)) {
    r = 0;
  } else {
    r = Flow(sim).SameIsland(f, PathCell{sx, sz}, PathCell{gx, gz});
    if (r < 0) return -1;
  }
  LandNavState& ns = LNS(sim);
  ++ns.stats.canPathIsland;
  ns.stats.canPathIslandSeconds += NowS() - t0;
  return r;
}
void LandNavCountCanPath(Sim& sim, double seconds) {
  LandNavState& ns = LNS(sim);
  ++ns.stats.canPathClassic;
  ns.stats.canPathClassicSeconds += seconds;
}
void LandNavCheckCanPath(Sim& sim, bool island, bool classic, const Vec3& from, const Vec3& to) {
  LandNavState& ns = LNS(sim);
  ++ns.stats.canPathChecked;
  if (island == classic) return;
  ++ns.stats.canPathDiffer;
  if (ns.stats.canPathDiffer <= 20)
    fprintf(stderr, "flowcheck: CanPathTo differs at tick %u: islands %d, classic %d, from (%.1f, %.1f) to (%.1f, %.1f)\n",
            sim.tick(), island ? 1 : 0, classic ? 1 : 0, from.x, from.z, to.x, to.z);
}

// [flowfield] step S0d, statistics only (LandNavStageEnd's loop, on the sim's thread, after the beat's paths were
// delivered; reads only, writes the navigator's statistics fields):
// - the odometer (cells driven since the goal) and, at a move's end this beat, travel_* (a move that ended ok, not by the
//   stuck give-up, at least 20 cells from where it was ordered: the odometer over the straight line, x 1000)
// - a child goal's end under a work task: child_task_moves, and moves_out_of_range when it ended farther from the task's
//   target than its range (approximate, read without Lua: the gap = the distance less the builder footprint's larger
//   side less the target's larger side (a unit's skirt, else its footprint; a build site's footprint; 0 for a prop),
//   against MaxBuildDistance + 1); a transport task's walk when it ended outside its goal rect
// - reclaim_walks (a child goal's end while a reclaim task has not started) and reclaim_started (it started within 30
//   beats)
// - form_left_behind: units of a formation cell goal, alive, that never stood within the march scene's reach of their
//   order's goal (8 + 2.2 sqrt(holders), tests/scene.lua's never_arrived), by navigator state and last end reason; the
//   gauge of this beat
namespace {
// the work task under which a child goal walks: the deepest build / repair / reclaim / capture / transport task of the
// unit's task and its children (TaskChildren), or null
const BuildTask* WalkTask(const Unit* u, const BuildTask** reclaim) {
  const BuildTask* found = nullptr;
  *reclaim = nullptr;
  const BuildTask* t = u->task;
  for (int depth = 0; t && depth < 6; ++depth) {
    switch (t->type) {
      case CommandType::BuildMobile: case CommandType::BuildAssist: case CommandType::Repair: case CommandType::Reclaim:
      case CommandType::Capture: found = t; break;
      default: if (t->tdata) found = t; break;
    }
    if (t->type == CommandType::Reclaim && !t->reclaimStarted) *reclaim = t;
    BuildTask* ch[8] = {};
    const int k = TaskChildren(*t, ch);
    t = k > 0 ? ch[0] : nullptr;  // (a task's one walking child: the first of them)
  }
  return found;
}
bool ReclaimStartedIn(const Unit* u) {
  for (const BuildTask* t = u->task; t;) {
    if (t->type == CommandType::Reclaim && t->reclaimStarted) return true;
    BuildTask* ch[8] = {};
    t = TaskChildren(*t, ch) > 0 ? ch[0] : nullptr;
  }
  return false;
}
void EndOfBeatStats(Sim& sim, LandNavState& ns, const Unit* u, LandNav& n, const Vec3& p) {
  const uint32_t now = sim.tick();
  const bool endedNow = n.statEndTick == now && n.statEndTick != 0;
  if (n.active || endedNow) {
    const double dx = p.x - n.odoPos.x, dz = p.z - n.odoPos.z;
    n.odo += std::sqrt(dx * dx + dz * dz);
  }
  n.odoPos = p;
  if (u->dead) return;
  if (endedNow) {
    if (n.statLastWhy == 1 || n.statLastWhy == 2) {
      const double sx = p.x - n.statFrom.x, sz = p.z - n.statFrom.z, straight = std::sqrt(sx * sx + sz * sz);
      if (straight >= 20.0)
        ns.stats.travel[n.flowMove ? 0 : 1].push_back(static_cast<uint32_t>(std::lround(n.odo / straight * 1000.0)));
    }
    if (n.goalKind == kGoalChild && u->task) {
      const BuildTask* reclaim = nullptr;
      if (const BuildTask* t = WalkTask(u, &reclaim)) {
        FlowNoteAdd(sim, FlowNote::kChildTaskMoves);
        bool out = false;
        if (t->tdata && t->type != CommandType::BuildMobile && t->type != CommandType::Repair &&
            t->type != CommandType::Reclaim && t->type != CommandType::Capture) {
          out = !InGoal(n, n.cur);
        } else if (u->bpData && u->blueprint) {
          const Entity* e = nullptr;
          for (uint32_t id : {t->goalId, t->targetId, t->workId})
            if (!e && id) e = sim.FindEntity(id);
          Vec3 at = t->site;
          float size = 0;
          if (e) {
            at = e->position;
            if (e->kind == Entity::Kind::Unit) {
              const Unit* tu = static_cast<const Unit*>(e);
              if (tu->bpData && (tu->bpData->skirtSizeX > 0 || tu->bpData->skirtSizeZ > 0))
                size = std::max(tu->bpData->skirtSizeX, tu->bpData->skirtSizeZ);
              else if (tu->blueprint) {
                const NamedFootprint& tf = placement::FootprintOf(*tu->blueprint);
                size = static_cast<float>(std::max(tf.sizeX, tf.sizeZ));
              }
            }
          } else if (t->bp && !t->reclaimAtPoint) {
            const NamedFootprint& tf = placement::FootprintOf(*t->bp);
            size = static_cast<float>(std::max(tf.sizeX, tf.sizeZ));
          }
          const NamedFootprint& bf = placement::FootprintOf(*u->blueprint);
          const float gx = u->position.x - at.x, gz = u->position.z - at.z;
          const float gap = std::sqrt(gx * gx + gz * gz) - static_cast<float>(std::max(bf.sizeX, bf.sizeZ)) - size;
          out = gap > u->bpData->maxBuildDistance + 1.0f;
        }
        if (out) FlowNoteAdd(sim, FlowNote::kMovesOutOfRange);
      }
      if (reclaim) {
        FlowNoteAdd(sim, FlowNote::kReclaimWalks);
        n.statReclaimTick = now;
      }
    }
  } else if (n.statReclaimTick) {
    if (now - n.statReclaimTick > 30) {
      n.statReclaimTick = 0;
    } else if (ReclaimStartedIn(u)) {
      FlowNoteAdd(sim, FlowNote::kReclaimStarted);
      n.statReclaimTick = 0;
    }
  }
  // (form_left_behind, a gauge of this beat: the Form members that never stood within the scene's reach of their order's
  // goal since it was given, as tests/scene.lua counts its never_arrived, by navigator state and last end reason)
  if (n.goalKind == kGoalFormCell && n.statReach2 > 0 && !n.statArrived) {
    const double dx = p.x - n.statOrderPos.x, dz = p.z - n.statOrderPos.z;
    if (dx * dx + dz * dz <= static_cast<double>(n.statReach2)) n.statArrived = true;
  }
  if (n.goalKind == kGoalFormCell && n.statReach2 > 0 && !n.statArrived && !u->destroyQueued) {
    const int state = n.active ? std::clamp(n.state, 0, 6) : 7;
    ++ns.stats.formLeft[state][std::min<int>(n.statLastWhy, 5)];
    ++ns.stats.formLeftTotal;
  }
}
}  // namespace

// After every army's stages: the path queues' work and what it delivered (see LandNavStageBegin in landnav.h).
void LandNavStageEnd(Sim& sim) {
  static const bool prof = getenv("MOHO64_PROFILE") != nullptr;
  LandNavState& ns = LNS(sim);
  const double t0 = prof ? NowS() : 0;
  const std::vector<Unit*> all = sim.ArmyStageOrder();
  HPathTables& T = Tables(sim);
  // Multicore step 2a: what the searches would make lazily, made before the work loop (HPathTables::
  // PrepareSearches; the unit grid for a search that units block: COGrid::UnitIsBlocked reads it). Neutral: the
  // searches compute and are charged as without it. MOHO64_PATH_AHEAD=N (N > 0) also makes the data of the dirty or
  // stale clusters within N 32-clusters of each search's start-goal box ahead; -1 leaves the pre-pass out.
  // MOHO64_PATH_AHEAD=all[:N] makes the data of every stale cluster of the cluster maps that have a search (paid by
  // the background, its data not made yet), and that of the dirty or stale clusters within N (default 1) of each
  // search's box. The data is made on the worker pool (HPathTables::PrepareSearches). "0" or "off": only the grids.
  // Unset: "all" when the sim's pool has workers (the navigators' spike beats, 25-150 ms on the 8-army SETONS_R
  // session, were bursts of stale clusters made inside one beat's searches; on the pool they cost about 2.4 ms of
  // worker time a beat there), and only the grids at 1 thread (one thread would make them all itself).
  static const char* aheadEnv = getenv("MOHO64_PATH_AHEAD");
  static const bool envOff = aheadEnv && !std::strcmp(aheadEnv, "off");
  const bool aheadAll = aheadEnv ? !std::strncmp(aheadEnv, "all", 3) : sim.workers().Threads() > 1;
  const int margin = aheadAll ? ((aheadEnv && aheadEnv[3] == ':') ? std::atoi(aheadEnv + 4) : 1)
                              : ((aheadEnv && !envOff) ? std::atoi(aheadEnv) : 0);
  const bool ahead = aheadAll || margin >= 0;
  // (the path grids' deferred FlattenMapRect work, here on one thread: before the pre-pass, whose cluster data reads
  // the grids on the worker pool; a grid's cells are a function of the map, so taking them now reads the same)
  sim.navigation().ApplyTerrainChanges();
  // [flowfield] the flow requests answered first (the ones the fields cannot answer join their army's queue here)
  ns.lastTick = sim.tick();
  ns.pathing = sim.pathing;
  // (step S0c: this beat's counts, for the statistics and the beat file)
  const bool counting = FlowStatsOn() || !sim.flow.beats.empty();
  ns.beat = LandNavBeat{};
  ns.beat.tick = sim.tick();
  ns.beatOn = counting;
  if (!ns.flowQ.empty()) {
    FlowWork(sim, ns, T);
    if (FlowStatsOn() && ns.flow) ns.stats.bytesPeak = std::max(ns.stats.bytesPeak, ns.flow->BytesEstimate());  // [flowfield] S0d
  }
  const double prepBefore = T.aheadCounts.seconds;
  if (ahead) {
    const double p0 = prof ? NowS() : 0;
    // MOHO64_PATH_AHEAD_COOL=N: with "all", the stale clusters dirtied within the last N beats are left to the
    // searches (HPathTables::PrepareSearches; default 200, 0: none)
    static const int cool = getenv("MOHO64_PATH_AHEAD_COOL") ? std::atoi(getenv("MOHO64_PATH_AHEAD_COOL")) : 200;
    if (T.PrepareSearches(margin, aheadAll, &sim.workers(), cool)) sim.EnsureUnitGrid();
    if (prof) T.aheadCounts.seconds += NowS() - p0;
  }
  double t1 = prof ? NowS() : 0;
  T.SettleSearchesAhead(sim.ParDefault());
  T.SearchesAhead(sim.workers(), sim.tick());  // MOHO64_PAR_PATH (on by default in a game with the fixes: ParDefault)
  T.WorkAll(0);
  double t2 = prof ? NowS() : 0;
  // A search that ends the move (state 1, Failed: an empty first path, a continuation blocked after its
  // retries, the same dead end twice) only sets the path state here: OnEvent 0x5aeeb0 writes +0xc = 1 and
  // returns (0x5af004, 0x5af17a, 0x5af1fb; it never calls the broadcaster 0x5a6c50, whose only land caller is
  // Execute 0x5a4409). The move task hears of it from the NEXT beat's Execute (0x5a43d4: state <= 1 -> the
  // steering's stop, MakeIdle, event 0 / 2), so the command thread wakes one beat later (Economy 2006/2007,
  // the oracle's wn lines of unit 0x27: its new goal comes in beat 2007).
  for (size_t i = 0; i < all.size(); ++i) {
    Unit* u = all[i];
    LandNav* n = Nav(u);
    if (!n || !n->active || !n->pf.delivered) continue;
    OnPath(sim, u, *n);
  }
  // [flowfield] step S0c (DESIGN.md 5.6; design-measure.md 2.3): the navigators this beat, after the paths were delivered,
  // in one loop on the sim's thread. Active navigators; of those on a flow move; of each, those that stand where the last
  // beat's count found them (the position the motion of the beat before left them at). Statistics only: statPos is read
  // by nothing else.
  if (counting) {
    LandNavBeat& b = ns.beat;
    b.units = all.size();
    uint64_t flowStood = 0;
    const bool st = FlowStatsOn();
    if (st) std::memset(ns.stats.formLeft, 0, sizeof ns.stats.formLeft), ns.stats.formLeftTotal = 0;
    for (Unit* u : all) {
      LandNav* n = Nav(u);
      if (!n) continue;
      const Vec3 p = u->position;
      const bool stood = p.x == n->statPos.x && p.y == n->statPos.y && p.z == n->statPos.z;
      if (st) EndOfBeatStats(sim, ns, u, *n, p);  // [flowfield] step S0d
      n->statPos = p;
      if (!n->active || u->dead) continue;
      ++b.navActive;
      if (stood) ++b.stood;
      if (n->flowMove) {
        ++b.flowActive;
        if (stood) ++flowStood;
      }
    }
    ns.stats.navActiveBeats += b.navActive;
    ns.stats.navFlowBeats += b.flowActive;
    ns.stats.navStandBeats += b.stood;
    ns.stats.flowStandBeats += flowStood;
  }
  // [flowfield] statistics: MOHO64_FLOW_DUMP=<beat>: at that beat, every flow navigator more than 30 cells from its
  // goal, with its state (on the sim's thread, after the beat's paths are delivered)
  const long dumpAt = sim.flow.dump;  // (Sim::flow since step S0b)
  if (dumpAt >= 0 && sim.tick() == static_cast<uint32_t>(dumpAt)) {
    FlowTables& F = Flow(sim);
    for (Unit* u : all) {
      LandNav* n = Nav(u);
      if (!n || u->dead) continue;
      const float gx = (n->goal[0] + n->goal[2]) * 0.5f - n->cur.x, gz = (n->goal[1] + n->goal[3]) * 0.5f - n->cur.z;
      if (gx * gx + gz * gz <= 900.0f) continue;
      const int isl = F.SameIsland(PathFinderFootprint(u), n->cur, PathCell{n->goal[0], n->goal[1]});
      Logf(LogLevel::Info,
           "flowdump: tick %u unit %u active %d state %d think %d wait %d stuck %d patience %d retries %d replans %d "
           "path %zu target (%d,%d) cur (%d,%d) goal (%d,%d) d %.0f flow %d reached %d problem %d moving %d commands %zu "
           "island %d",
           sim.tick(), u->id, n->active ? 1 : 0, n->state, n->thinkDelay, n->wait, n->stuck, n->patience, n->retries,
           n->replans, n->path.size(), n->target.x, n->target.z, n->cur.x, n->cur.z, n->goal[0], n->goal[1],
           std::sqrt(gx * gx + gz * gz), n->flowMove ? 1 : 0, n->flowReached ? 1 : 0, n->problem ? 1 : 0,
           u->unitStates.Has(US("Moving")) ? 1 : 0, u->commands.size(), isl);
    }
  }
  if (prof) {
    double t3 = NowS();
    ns.exec += ns.stageExec + (t1 - t0) - (ahead ? T.aheadCounts.seconds - prepBefore : 0);  // (the pre-pass apart)
    ns.work += t2 - t1;
    ns.deliver += t3 - t2;
  }
}

// Sim::AdvanceBeat step 3 (0x74a078), before the armies: PathTables::UpdateBackground with
// path_BackgroundBudget (1000) when path_BackgroundUpdate is on (default).
void LandNavBackground(Sim& sim) {
  MOHO_ZONE("path tables: background build");
  static const bool prof = getenv("MOHO64_PROFILE") != nullptr;
  double t0 = prof ? NowS() : 0;
  Tables(sim).UpdateBackground(1000);
  if (prof) LNS(sim).bg += NowS() - t0;
}

// (both answers are COORDS_ToWorldPos 0x50b0f0 of a cell: its footprint centre at the height of the ground there,
// or of the water above it unless the footprint may stand on the seabed: CAiPathNavigator::GetTargetPos 0x5ad9a9,
// CAiNavigatorLand::GetGoalPos 0x5a3dec. Ours answered height 0; the oracle's "wn" lines show the ground's.)
// CAiNavigatorLand::GetCurrentTargetPos 0x5a4260 -> CAiPathNavigator 0x5ad8b0: the path navigator's target cell
// (+0x28 / +0x2a) in the world (COORDS_ToWorldPos 0x50b0f0 with the unit's footprint), or its formation slot while it
// follows one; whatever the status: an idle navigator answers the last target (cell (0, 0) before its first goal).
bool LandNavTarget(const Unit* u, Vec3* out) {
  const LandNav* n = u->motion.nav.get();
  *out = WorldOf(*Sim::From(u->luaState()), u, n ? n->target : PathCell{});
  if (n && n->hasTarget && FollowsSlotPoint(*n)) *out = n->lastFollow;  // (its height too: 0x5ad929)
  return true;
}
bool LandNavGoal(const Unit* u, Vec3* out) {
  const LandNav* n = u->motion.nav.get();
  if (!n || !n->active) return false;
  *out = WorldOf(*Sim::From(u->luaState()), u, PathCell{n->goal[0], n->goal[1]});
  return true;
}
int LandNavPathState(const Unit* u) {
  const LandNav* n = u->motion.nav.get();
  return n ? n->state : 0;
}

bool LandNavHasGoodPath(const Unit* u) {
  const LandNav* n = u->motion.nav.get();
  return n && n->state == 5;  // (0x5a3eb0..0x5a3eb9: [nav+0x68]+0xc == 5; the status +0x54 is not read)
}

int LandNavStatus(const Unit* u) {
  const LandNav* n = u->motion.nav.get();
  if (!n || !n->active) return 0;
  return n->thinking ? 1 : 2;
}

void LandNavDirty(Sim& sim, int x0, int z0, int x1, int z1) {
  Tables(sim).DirtyRect(x0, z0, x1, z1);
  if (sim.landNavState && sim.landNavState->flow) {  // [flowfield]
    FlowTripwire(&sim, "LandNavDirty (the flow tables)");
    sim.landNavState->flow->DirtyCells(x0, z0, x1, z1);
  }
}
void LandNavBeforeOccupancy(Sim& sim, int x0, int z0, int x1, int z1) {
  if (sim.landNavState && sim.landNavState->tables) sim.landNavState->tables->BeforeOccupancyChange(x0, z0, x1, z1);
}
void LandNavBeforeTerrain(Sim& sim, int vx0, int vz0, int vx1, int vz1) {
  if (sim.landNavState && sim.landNavState->tables) sim.landNavState->tables->BeforeTerrainChange(vx0, vz0, vx1, vz1);
}

void LandNavTerrainChanged(Sim& sim, int vx0, int vz0, int vx1, int vz1) {
  FlowNoteAdd(sim, FlowNote::kDirtyTerrain);  // [flowfield] step S0d (statistics only)
  if (sim.landNavState && sim.landNavState->tables) sim.landNavState->tables->TerrainChanged(vx0, vz0, vx1, vz1);
  if (sim.landNavState && sim.landNavState->flow) {  // [flowfield]
    FlowTripwire(&sim, "LandNavTerrainChanged (the flow tables)");
    sim.landNavState->flow->DirtyVertices(vx0, vz0, vx1, vz1);
  }
}

void LandNavForget(Sim& sim) { sim.landNavState.reset(); }

// [flowfield] step S0d, the goal tag (landnav.h; DESIGN.md 4.1)
GoalTag LandNavTagOrder(Sim& sim, UnitCommand& c, uint8_t kind) {
  FlowTripwire(&sim, "LandNavTagOrder (an order's flow serial)");  // (serial only: the command stage, a Lua thread)
  if (sim.pathing == 1) {
    c.flowPeak = std::max(c.flowPeak, c.units.size());
    if (!c.flowSerial) c.flowSerial = ++LNS(sim).orderSerials;
  }
  return GoalTag{kind, &c};
}
void LandNavCountRegoal(Sim& sim, Unit* u, const Vec3& goal, const UnitCommand& c) {
  if (!FlowStatsOn() || !sim.landNavState) return;
  const LandNav* n = Nav(u);
  if (!n || n->active || !n->arrivedSerial || n->arrivedSerial != c.flowSerial) return;
  const PathCell gc = CellOf(u, goal.x, goal.z);
  if (n->asked[0] == gc.x && n->asked[1] == gc.z) FlowNoteAdd(sim, FlowNote::kPatrolRegoalArrived);
}
void LandNavSnapTag(Unit* u) {
  const LandNav* n = Nav(u);
  const bool on = n && n->active;
  u->snapGoalKind = on ? static_cast<uint8_t>(1 + n->goalKind) : 0;
  u->snapOrderSerial = on && n->goalKind != kGoalChild ? n->orderSerial : 0;
}

// [flowfield] step S0c (landnav.h)
void FlowNoteAdd(Sim& sim, FlowNote what, uint64_t n) {
  if (!FlowStatsOn() || !sim.landNavState) return;  // (never makes the state)
  sim.landNavState->stats.notes[static_cast<size_t>(what)].fetch_add(n, std::memory_order_relaxed);
}

bool LandNavBeatValues(const Sim& sim, LandNavBeat* out) {
  const LandNavState* ns = sim.landNavState.get();
  if (!ns || !ns->beatOn) return false;
  *out = ns->beat;
  return true;
}

namespace {
// FNV-1a 64 over the bytes of each value (the fingerprint's own hash is in fingerprint.cpp; this part is one number)
struct NavHash {
  uint64_t h = 1469598103934665603ull;
  void U64(uint64_t v) {
    for (int i = 0; i < 8; ++i) h = (h ^ ((v >> (8 * i)) & 0xffu)) * 1099511628211ull;
  }
  void I(int v) { U64(static_cast<uint32_t>(v)); }
  void B(bool v) { U64(v ? 1u : 0u); }
  void F(float v) {
    uint32_t b;
    std::memcpy(&b, &v, sizeof b);
    U64(b);
  }
  void V(const Vec3& v) { F(v.x), F(v.y), F(v.z); }
  void C(const PathCell& c) { I(c.x), I(c.z); }
};
}  // namespace

uint64_t LandNavHash(const Sim& sim) {
  NavHash h;
  std::vector<const Unit*> us;
  for (const Unit* u : sim.units())
    if (u->motion.nav) us.push_back(u);
  std::sort(us.begin(), us.end(), [](const Unit* a, const Unit* b) { return a->id < b->id; });
  h.U64(us.size());
  for (const Unit* u : us) {
    const LandNav& n = *u->motion.nav;
    h.U64(u->id);
    h.B(n.active), h.I(n.state);
    for (int v : n.goal) h.I(v);
    h.U64(n.path.size());
    for (const PathCell& c : n.path) h.C(c);
    h.C(n.cur), h.C(n.target), h.B(n.hasTarget), h.F(n.advanceDist);
    h.I(n.thinkDelay), h.I(n.wait), h.I(n.stuck), h.I(n.retries), h.I(n.replans), h.I(n.spliced);
    h.B(n.fits), h.B(n.poke), h.B(n.attackVariant), h.B(n.adjacent), h.B(n.hasDeadEnd), h.C(n.deadEnd);
    h.U64(n.lastAdvance), h.I(n.requestMode), h.I(n.pathLayer), h.B(n.speedThroughGoal), h.B(n.thinking);
    h.B(n.problem), h.B(n.startedThisTick), h.V(n.prevPos);
    h.B(n.inFormation), h.B(n.waiting), h.B(n.following), h.U64(n.cachedLeader), h.V(n.lastFollow), h.U64(n.lastFail);
    // the flow navigator's own (not goalTick / firstDue / statPos: the statistics')
    h.B(n.spread);
    for (int v : n.spreadFrom) h.I(v);
    h.B(n.flowMove), h.B(n.flowReached), h.I(n.patience), h.B(n.flowGroup);
    // [flowfield] step S0d, the data batch (not odo / statFrom / odoPos / statMode1Tick / contTick / contCause /
    // statEndTick / statLastWhy / statReclaimTick / statFlowPath / statOrderPos / statReach2 / statArrived: the statistics')
    h.I(n.goalKind), h.B(n.orderGroup), h.U64(n.orderSerial);
    for (int v : n.asked) h.I(v);
    h.U64(n.arrivedSerial), h.B(n.ffOut), h.I(n.hold), h.I(n.holds), h.U64(n.stoodBeats);
    h.U64(n.fh.map), h.U64(n.fh.field), h.U64(n.fh.gen), h.U64(n.fchange), h.I(n.ensured.first), h.U64(n.ensured.second);
    h.F(n.fdirX), h.F(n.fdirZ), h.F(n.handX), h.F(n.handZ), h.C(n.fcell), h.C(n.fvalid);
    h.V(n.watchPos), h.U64(n.watchTick), h.V(n.slowPos), h.U64(n.slowTick), h.U64(n.handTick);
    h.I(n.fmode), h.I(n.wobble), h.I(n.hug), h.I(n.arriveR);
    // (and the unit's motion fields of the batch, sim/motion.h)
    const UnitMotion& m = u->motion;
    h.I(m.pushBeats), h.F(m.followCap), h.U64(m.followUntil), h.I(m.yieldState), h.I(m.yieldTries), h.U64(m.yieldTick);
    h.V(m.yieldHome);
    // its path request (not the classic pre-pass's memory prep* / ahead*, which is the threads' cache)
    const PathTraveler& t = n.pf;
    h.C(t.anchor);
    for (int v : t.goal) h.I(v);
    for (int v : t.inner) h.I(v);
    h.B(t.goalReachable), h.B(t.startStandable), h.B(t.dropSub), h.B(t.ignoreStructures), h.I(t.mode), h.I(t.S);
    h.U64(t.boxes.size());
    for (const auto& b : t.boxes)
      for (int v : b) h.I(v);
    h.B(t.useWholeMap), h.B(t.insidePlayable), h.B(t.pending), h.I(t.armyIndex), h.B(t.queued), h.B(t.searching);
    h.U64(t.result.size());
    for (const PathCell& c : t.result) h.C(c);
    h.B(t.accepted), h.B(t.delivered), h.I(t.flowAt);
  }
  const LandNavState* ns = sim.landNavState.get();
  h.B(ns != nullptr);
  if (ns) {
    // the flow queue in its order (a cancelled request's slot: none)
    h.U64(ns->flowQ.size());
    for (const PathTraveler* t : ns->flowQ) h.U64(t && t->unit ? t->unit->id : 0xffffffffull);
    // the arrival spreads, by content (their map is keyed by the order's address: sorted hashes, never its order)
    std::vector<uint64_t> sp;
    sp.reserve(ns->spreads.size());
    for (const auto& [order, s] : ns->spreads) {
      NavHash e;
      e.U64(s.beat), e.C(s.centre), e.I(s.spacing), e.U64(s.slots.size());
      for (const PathCell& c : s.slots) e.C(c);
      for (uint8_t v : s.taken) e.U64(v);
      sp.push_back(e.h);
    }
    std::sort(sp.begin(), sp.end());
    h.U64(sp.size());
    for (uint64_t v : sp) h.U64(v);
    // the flow tables' sim records (never their caches' contents: FlowTables::StateHash)
    h.U64(ns->flow ? ns->flow->StateHash() : 0);
    // MOHO64_FLOW_PERTURB's hold (whether one is held and until when; the pointer is not followed)
    h.B(ns->perturbHeld != nullptr), h.B(ns->perturbDone), h.U64(ns->perturbUntil);
    h.U64(ns->orderSerials);  // [flowfield] step S0d
  }
  return h.h;
}

}  // namespace moho
