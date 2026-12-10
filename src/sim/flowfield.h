// [flowfield] Flow-field paths for Reforged (ours, 2026-12-09; archive/flowfield/PLAN.md, the design of Elijah
// Emerson's "Crowd Pathfinding and Steering Using Flow Field Tiles", Game AI Pro ch. 23, fitted to FA's grids).
//
// The lobby option ReforgedPathing = "flowfield" (Sim::pathing == 1). Classic games never make these tables.
//
// - Sectors of kSector x kSector cells. A sector's regions are its 4-connected passable parts (the original's search
//   steps diagonally only when both straight neighbours are free, so 4-connected is its connectivity). Passability is
//   the footprint's own grid (PathGrid::Passable: terrain, slope, water depth, structures), one set of tables per
//   footprint, as the original's cluster maps.
// - Windows: runs of border cells crossable between a region of a sector and one of its east / south neighbour.
//   Each window is two directed nodes (low -> high, high -> low).
// - Islands: regions joined through windows (union-find); a goal on another island is the original's search's to
//   answer (it finds the nearest point).
// - Goal fields: a Dijkstra from the goal backwards over the directed nodes (integer costs, 10 a straight step, 14 a
//   diagonal), lazy: expanded until the asking unit's exits are settled, and kept for the next unit with that goal.
// - Tiles: per exit node, a Dijkstra inside its sector from the window's cells on that side; goal tiles from the goal's
//   cells. Paths are read by walking down the tiles from the unit's cell, window to window.
// - Everything is a cache of the grids' state (stamps say when it is stale), made on the sim's thread in the order of
//   the requests: what a path is does not depend on what was cached before (Dijkstra with ties broken by index).
#pragma once
#include <array>
#include <cstdint>
#include <map>
#include <memory>
#include <string>
#include <unordered_map>
#include <vector>

#include "sim/blueprints.h"
#include "sim/hpath.h"  // PathCell

namespace moho {

class Navigation;
class PathGrid;
class Sim;

// [flowfield] The tripwire (archive/flowfield/design/DESIGN.md 5.1, step S0b): the flow tables are made and changed on
// the sim's thread outside the turns only. A call inside a turn (Sim::DeferringScripts: set by Sim::RunTurns and the
// entity pass's phases on both paths, so also at one thread) or inside any task of the worker pool (InParallelTask) is
// said once per site to stderr, as the other shared caches' are ("a shared cache was filled inside a parallel task",
// core/workers.h NoteLazyFillInTask; the gates' G5 search). It prints only and changes nothing.
void FlowTripwire(const Sim* sim, const char* what);

struct FlowCounters {
  uint64_t paths = 0, cells = 0;           // paths read, cells in them
  uint64_t noStart = 0, noGoal = 0, otherIsland = 0, failed = 0;
  uint64_t tilesMade = 0, goalTilesMade = 0, fieldsMade = 0, fieldNodes = 0, sectorsBuilt = 0, refreshes = 0;
  uint64_t distsMade = 0;
  uint64_t nearest = 0;  // goals another island holds: paths to the start island's cell nearest them
  uint64_t distTiles = 0;  // (step S0c) the window tiles EnsureDist makes with a sector's distances (tilesMade: TileOf's)
  // [flowfield] step S0d (design-measure.md 2.3; statistics only, never read by the game): goal fields found made and
  // current (a path served by a field that was there), found with an old stamp and seeded again, dropped at the cap of
  // kFieldCap; whole tile-cache clears at kTileCap; sectors labelled again (Refresh of a sector labelled before) and of
  // those, the ones whose labels came out the same (compared only under MOHO64_FLOW_STATS)
  uint64_t fieldHits = 0, fieldsStale = 0, fieldsEvicted = 0, tileClears = 0, sectorsAgain = 0, sectorsSame = 0;
};

// [flowfield] step S0d, the data batch (DESIGN.md 3.2, S24): a follower's handle on a goal field (the map's index, the
// field's id, the generation it was taken at). Declared only: nothing makes or reads one before S24.
struct FlowHandle {
  uint16_t map = 0xffff;
  uint32_t field = 0, gen = 0;
};

class FlowTables {
 public:
  static constexpr int kSector = 16;
  // (sim: the tripwire's, FlowTripwire; nothing else of it is read)
  FlowTables(Navigation* nav, int mapW, int mapH, const Sim* sim = nullptr);
  ~FlowTables();
  FlowTables(const FlowTables&) = delete;
  FlowTables& operator=(const FlowTables&) = delete;

  // Structures changed occupancy in cells [x0, x1) x [z0, z1) (LandNavDirty).
  void DirtyCells(int x0, int z0, int x1, int z1);
  // The heightfield vertices [vx0, vx1] x [vz0, vz1] changed (LandNavTerrainChanged).
  void DirtyVertices(int vx0, int vz0, int vx1, int vz1);

  enum Result { kFound = 0, kNoStart = 1, kNoGoal = 2, kOtherIsland = 3, kFailed = 4 };
  // The path of footprint origin cells for `fp` from `start` into the goal rect [g0, g2) x [g1, g3): every cell, start
  // first, each a step (straight or diagonal) from the one before, the last in the goal.
  Result FindPath(const NamedFootprint& fp, PathCell start, const int goal[4], std::vector<PathCell>* out);
  // a and b on one island: 1 yes, 0 no, -1 one of them is not passable for fp
  int SameIsland(const NamedFootprint& fp, PathCell a, PathCell b);

  // (step S0c, DESIGN.md 2.8, the cache gate) Every computed content dropped: each goal field's nodes, heap, goal tiles
  // and goal regions (it is seeded again at its next use), every tile, every sector's window distances, the nearest
  // cells. Kept: what is not a cache: the maps, their labels, borders, islands, dirty marks and change stamps, and each
  // goal field's identity (its key and last use, so the cap of kFieldCap evicts as without the drop). Under
  // MOHO64_FLOW_NOCACHE at the top of every FlowWork: a path must not change (flowfield.cpp Path, "strictly").
  void DropCaches();
  // (step S0c) A hash of the tables' sim records, for the navigators' fingerprint part: per map, in key order, its key,
  // change stamp, dirty marks, sector stamps, field clock and its goal fields' keys and last uses. Never the contents
  // DropCaches drops.
  uint64_t StateHash() const;
  // [flowfield] step S0d, statistics only: the footprint maps made; an estimate of the tables' bytes (labels, borders,
  // sector distances, tiles, goal fields, nearest cells); the grid of fp's map if that map is made (never makes one)
  size_t MapCount() const { return maps_.size(); }
  uint64_t BytesEstimate() const;
  const PathGrid* GridIfMade(const NamedFootprint& fp) const;

  FlowCounters counters;

  struct Map;  // (flowfield.cpp)

 private:
  Map& MapFor(const NamedFootprint& fp);
  Navigation* nav_;
  int w_, h_;
  const Sim* sim_ = nullptr;  // (the tripwire's)
  std::map<std::string, std::unique_ptr<Map>> maps_;
  std::vector<Map*> order_;  // (made order: dirty marks go to every map)
};

}  // namespace moho
