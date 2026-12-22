// [flowfield] Flow-field paths (see flowfield.h; archive/flowfield/PLAN.md).
#include "core/sim_heap.h"
#include "sim/flowfield.h"

#include <algorithm>
#include <climits>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <queue>

#include "core/workers.h"
#include "sim/navigation.h"
#include "sim/sim.h"

namespace moho {

void FlowTripwire(const Sim* sim, const char* what) {
  if ((sim && sim->DeferringScripts()) || InParallelTask()) NoteLazyFillInTask(what);
}

namespace {

// [flowfield] step S0d: MOHO64_FLOW_STATS, read here as landnav.cpp's FlowStatsOn (the label comparison of Refresh is
// made only then; the plain counts always, as the other FlowCounters)
bool FlowTablesStatsOn() {
  static const bool on = FLOW_TEST_GETENV("MOHO64_FLOW_STATS") != nullptr;  // ([flowfield rel51] never in a release build)
  return on;
}

constexpr int S = FlowTables::kSector;
constexpr int kMaxWin = 8;          // windows on one border of 16 cells: runs parted by a blocked cell, at most 8
constexpr uint16_t kNone = 0xffff;  // a tile's value where it does not reach
constexpr uint32_t kInf = 0xffffffffu;
constexpr int kStraight = 10, kDiag = 14;
constexpr size_t kTileCap = 24576;   // tiles kept per map (512 bytes each); more: the cache starts again
constexpr size_t kFieldCap = 256;    // goal fields kept per map; more: the least used goes
constexpr int kNoNext = -1;          // a goal field's seed: the goal's own sector is next

std::string Key(const NamedFootprint& fp) {
  return fp.name + '/' + std::to_string(fp.sizeX) + 'x' + std::to_string(fp.sizeZ) + '/' + std::to_string(fp.caps) +
         '/' + std::to_string(fp.flags & 1);
}

inline int NodeOf(int b, int k, int d) { return ((b * kMaxWin) + k) * 2 + d; }
inline void Decode(int node, int* b, int* k, int* d) {
  *d = node & 1;
  const int q = node >> 1;
  *k = q % kMaxWin;
  *b = q / kMaxWin;
}

// The eight steps in a fixed order (straight first): the order breaks ties when a path is read off a tile.
constexpr int kDX[8] = {0, 1, 0, -1, 1, 1, -1, -1};
constexpr int kDZ[8] = {-1, 0, 1, 0, -1, 1, 1, -1};

}  // namespace

struct FlowTables::Map {
  const PathGrid* grid = nullptr;
  NamedFootprint fp;
  int w = 0, h = 0, sw = 0, sh = 0, fsx = 1, fsz = 1;
  std::vector<uint8_t> reg;  // w * h: the cell's region in its sector, 1..; 0 = not passable

  struct Window {
    uint16_t first = 0, len = 0;
    uint8_t ra = 0, rb = 0;  // the low side's region, the high side's
  };
  std::vector<std::vector<Window>> borders;  // sw * sh * 2: [s * 2] east of s, [s * 2 + 1] south of s

  struct SecWin {
    int exitNode = 0, entryNode = 0, border = 0, k = 0;
    uint8_t region = 0;  // this side's region
    bool low = false;    // this sector is the border's low side
  };
  struct Sector {
    uint8_t nreg = 0;
    bool dirty = true;
    uint32_t stamp = 1;      // its regions or a border's windows changed
    uint32_t distStamp = 0;  // == stamp: win / wdist are made
    std::vector<SecWin> win;
    std::vector<uint16_t> wdist;  // win.size()^2: from window j's cells to window i's ([j * n + i])
  };
  std::vector<Sector> sectors;
  std::vector<uint32_t> regBase;  // per sector: its first global region
  std::vector<int> island;        // per global region
  uint32_t stamp = 1;
  bool anyDirty = true;

  struct Tile {
    uint32_t stamp = 0;
    std::vector<uint16_t> v;
  };
  std::unordered_map<int, Tile> tiles;  // exit node -> its sector's tile

  struct NodeState {
    uint32_t dist = kInf;
    int next = -2;
    bool settled = false;
  };
  struct GoalField {
    uint32_t stamp = 0;
    uint64_t used = 0;
    bool any = false;                     // some goal cell is passable
    std::vector<uint32_t> goalRegions;    // global regions holding goal cells (sorted)
    std::vector<std::pair<int, std::vector<uint16_t>>> goalTiles;  // goal sectors (ascending) and their tiles
    std::unordered_map<int, NodeState> nodes;
    std::vector<std::pair<uint32_t, int>> heap;  // a min-heap of (dist, node)
  };
  std::map<std::array<int, 4>, GoalField> fields;
  uint64_t clock = 0;
  // a goal the start's island can't reach: the island's cell nearest it, by (goal rect, island); dropped when the
  // tables change (stamp)
  std::map<std::array<int, 5>, PathCell> nearest;
  uint32_t nearestStamp = 0;

  FlowCounters* counters = nullptr;
  const Sim* sim = nullptr;  // (the tripwire's: FlowTripwire)

  // ---- geometry ----
  void Bounds(int s, int* x0, int* z0, int* x1, int* z1) const {
    const int sx = s % sw, sy = s / sw;
    *x0 = sx * S;
    *z0 = sy * S;
    *x1 = std::min(w, *x0 + S);
    *z1 = std::min(h, *z0 + S);
  }
  int SectorOf(int x, int z) const { return (z / S) * sw + (x / S); }
  bool HasEast(int s) const { return (s % sw) + 1 < sw; }
  bool HasSouth(int s) const { return (s / sw) + 1 < sh; }
  int BorderLen(int b) const {
    const int s = b >> 1;
    return (b & 1) == 0 ? std::min(S, h - (s / sw) * S) : std::min(S, w - (s % sw) * S);
  }
  void BorderCell(int b, int i, bool lowSide, int* x, int* z) const {
    const int s = b >> 1, sx = s % sw, sy = s / sw;
    if ((b & 1) == 0) {
      *x = sx * S + S - 1 + (lowSide ? 0 : 1);
      *z = sy * S + i;
    } else {
      *x = sx * S + i;
      *z = sy * S + S - 1 + (lowSide ? 0 : 1);
    }
  }
  int HighSector(int b) const { return (b & 1) == 0 ? (b >> 1) + 1 : (b >> 1) + sw; }
  // The sector on a node's "from" side, and whether that is the border's low side
  int FromSector(int node, bool* low) const {
    int b, k, d;
    Decode(node, &b, &k, &d);
    *low = d == 0;
    return d == 0 ? (b >> 1) : HighSector(b);
  }
  uint32_t GlobalRegion(int x, int z) const {
    const uint8_t r = reg[static_cast<size_t>(z) * w + x];
    return r ? regBase[static_cast<size_t>(SectorOf(x, z))] + r - 1 : kInf;
  }

  // ---- building ----
  void Init(const PathGrid* g, const NamedFootprint& f, int mw, int mh) {
    grid = g;
    fp = f;
    w = mw;
    h = mh;
    fsx = std::max<int>(1, f.sizeX);
    fsz = std::max<int>(1, f.sizeZ);
    sw = (w + S - 1) / S;
    sh = (h + S - 1) / S;
    reg.assign(static_cast<size_t>(w) * h, 0);
    borders.assign(static_cast<size_t>(sw) * sh * 2, {});
    sectors.assign(static_cast<size_t>(sw) * sh, {});
    regBase.assign(sectors.size(), 0);
    anyDirty = true;
  }

  void Label(int s) {
    int x0, z0, x1, z1;
    Bounds(s, &x0, &z0, &x1, &z1);
    for (int z = z0; z < z1; ++z)
      for (int x = x0; x < x1; ++x) reg[static_cast<size_t>(z) * w + x] = grid->Passable(x, z) ? 0xff : 0;
    // (0xff marks a passable cell not labelled yet; labels go 1.. in scan order. 16 x 16 cells, 4-connected: at most
    //  128 regions)
    uint8_t next = 0;
    static thread_local simheap::Scratch<std::vector<int>> stack;
    for (int z = z0; z < z1; ++z)
      for (int x = x0; x < x1; ++x) {
        if (reg[static_cast<size_t>(z) * w + x] != 0xff) continue;
        ++next;
        stack.clear();
        stack.push_back(z * w + x);
        reg[static_cast<size_t>(z) * w + x] = next;
        while (!stack.empty()) {
          const int c = stack.back();
          stack.pop_back();
          const int cx = c % w, cz = c / w;
          for (int d = 0; d < 4; ++d) {
            const int nx = cx + kDX[d], nz = cz + kDZ[d];
            if (nx < x0 || nz < z0 || nx >= x1 || nz >= z1) continue;
            uint8_t& r = reg[static_cast<size_t>(nz) * w + nx];
            if (r != 0xff) continue;
            r = next;
            stack.push_back(nz * w + nx);
          }
        }
      }
    sectors[static_cast<size_t>(s)].nreg = next;
  }

  void BuildBorder(int b) {
    std::vector<Window>& out = borders[static_cast<size_t>(b)];
    out.clear();
    const int s = b >> 1;
    if ((b & 1) == 0 ? !HasEast(s) : !HasSouth(s)) return;
    const int n = BorderLen(b);
    int i = 0;
    while (i < n) {
      int ax, az, bx, bz;
      BorderCell(b, i, true, &ax, &az);
      BorderCell(b, i, false, &bx, &bz);
      const uint8_t ra = reg[static_cast<size_t>(az) * w + ax], rb = reg[static_cast<size_t>(bz) * w + bx];
      if (!ra || !rb) {
        ++i;
        continue;
      }
      // (a run of crossable cells: both sides' cells next to each other along the border, so each side's are one
      //  region)
      Window win;
      win.first = static_cast<uint16_t>(i);
      win.ra = ra;
      win.rb = rb;
      while (i < n) {
        BorderCell(b, i, true, &ax, &az);
        BorderCell(b, i, false, &bx, &bz);
        if (!reg[static_cast<size_t>(az) * w + ax] || !reg[static_cast<size_t>(bz) * w + bx]) break;
        ++i;
      }
      win.len = static_cast<uint16_t>(i - win.first);
      if (out.size() < static_cast<size_t>(kMaxWin)) out.push_back(win);
    }
  }

  int Find(std::vector<int>& p, int a) {
    while (p[static_cast<size_t>(a)] != a) {
      p[static_cast<size_t>(a)] = p[static_cast<size_t>(p[static_cast<size_t>(a)])];
      a = p[static_cast<size_t>(a)];
    }
    return a;
  }

  // The dirty sectors labelled again, the borders around them rebuilt, the islands taken again.
  void Refresh() {
    if (!anyDirty) return;
    FlowTripwire(sim, "FlowTables::Refresh");
    const size_t ns = sectors.size();
    std::vector<uint8_t> bump(ns, 0), bmark(borders.size(), 0);
    const bool st = FlowTablesStatsOn();  // [flowfield] (step S0d)
    std::vector<uint8_t> before;
    for (size_t s = 0; s < ns; ++s) {
      if (!sectors[s].dirty) continue;
      // [flowfield] step S0d, statistics only: a sector labelled before (every sector is labelled at the first Refresh,
      // which bumps its stamp from 1) labelled again; its labels and region count compared with what they were
      const bool again = sectors[s].stamp >= 2;
      uint8_t nregBefore = 0;
      if (again) {
        ++counters->sectorsAgain;
        if (st) {
          int x0, z0, x1, z1;
          Bounds(static_cast<int>(s), &x0, &z0, &x1, &z1);
          before.clear();
          for (int z = z0; z < z1; ++z)
            before.insert(before.end(), reg.begin() + static_cast<ptrdiff_t>(static_cast<size_t>(z) * w + x0),
                          reg.begin() + static_cast<ptrdiff_t>(static_cast<size_t>(z) * w + x1));
          nregBefore = sectors[s].nreg;
        }
      }
      Label(static_cast<int>(s));
      if (again && st) {
        int x0, z0, x1, z1;
        Bounds(static_cast<int>(s), &x0, &z0, &x1, &z1);
        bool same = sectors[s].nreg == nregBefore;
        size_t at = 0;
        for (int z = z0; z < z1 && same; ++z)
          for (int x = x0; x < x1; ++x, ++at)
            if (reg[static_cast<size_t>(z) * w + x] != before[at]) {
              same = false;
              break;
            }
        if (same) ++counters->sectorsSame;
      }
      sectors[s].dirty = false;
      bump[s] = 1;
      ++counters->sectorsBuilt;
      const int si = static_cast<int>(s);
      bmark[s * 2] = 1;
      bmark[s * 2 + 1] = 1;
      if (si % sw > 0) bmark[static_cast<size_t>(si - 1) * 2] = 1;
      if (si / sw > 0) bmark[static_cast<size_t>(si - sw) * 2 + 1] = 1;
    }
    for (size_t b = 0; b < borders.size(); ++b) {
      if (!bmark[b]) continue;
      BuildBorder(static_cast<int>(b));
      const int s = static_cast<int>(b >> 1);
      bump[static_cast<size_t>(s)] = 1;
      if ((b & 1) == 0 ? HasEast(s) : HasSouth(s)) bump[static_cast<size_t>(HighSector(static_cast<int>(b)))] = 1;
    }
    for (size_t s = 0; s < ns; ++s)
      if (bump[s]) ++sectors[s].stamp;
    // islands
    uint32_t total = 0;
    for (size_t s = 0; s < ns; ++s) {
      regBase[s] = total;
      total += sectors[s].nreg;
    }
    std::vector<int> parent(total);
    for (uint32_t i = 0; i < total; ++i) parent[i] = static_cast<int>(i);
    for (size_t b = 0; b < borders.size(); ++b) {
      if (borders[b].empty()) continue;
      const int lo = static_cast<int>(b >> 1), hi = HighSector(static_cast<int>(b));
      for (const Window& win : borders[b]) {
        int a = Find(parent, static_cast<int>(regBase[static_cast<size_t>(lo)] + win.ra - 1));
        int c = Find(parent, static_cast<int>(regBase[static_cast<size_t>(hi)] + win.rb - 1));
        if (a != c) parent[static_cast<size_t>(std::max(a, c))] = std::min(a, c);
      }
    }
    island.assign(total, 0);
    for (uint32_t i = 0; i < total; ++i) island[i] = Find(parent, static_cast<int>(i));
    ++stamp;
    anyDirty = false;
    ++counters->refreshes;
  }

  void MarkDirty(int x0, int z0, int x1, int z1) {  // cells [x0, x1] x [z0, z1], inclusive, clipped here
    x0 = std::max(0, x0);
    z0 = std::max(0, z0);
    x1 = std::min(w - 1, x1);
    z1 = std::min(h - 1, z1);
    if (x0 > x1 || z0 > z1) return;
    for (int sy = z0 / S; sy <= z1 / S; ++sy)
      for (int sx = x0 / S; sx <= x1 / S; ++sx) sectors[static_cast<size_t>(sy) * sw + sx].dirty = true;
    anyDirty = true;
  }

  // A Dijkstra inside sector s (8 steps, no corner cut) from the seed cells (global indices, value 0). out: S * S.
  void SectorDijkstra(int s, const std::vector<int>& seeds, std::vector<uint16_t>* out) const {
    int x0, z0, x1, z1;
    Bounds(s, &x0, &z0, &x1, &z1);
    out->assign(static_cast<size_t>(S) * S, kNone);
    std::vector<uint16_t>& v = *out;
    std::priority_queue<uint32_t, std::vector<uint32_t>, std::greater<uint32_t>> q;
    for (int c : seeds) {
      const int x = c % w, z = c / w;
      const int l = (z - z0) * S + (x - x0);
      if (v[static_cast<size_t>(l)] == 0) continue;
      v[static_cast<size_t>(l)] = 0;
      q.push(static_cast<uint32_t>(l));
    }
    auto pass = [&](int x, int z) {
      return x >= x0 && z >= z0 && x < x1 && z < z1 && reg[static_cast<size_t>(z) * w + x] != 0;
    };
    while (!q.empty()) {
      const uint32_t top = q.top();
      q.pop();
      const int l = static_cast<int>(top & 1023u);
      const uint32_t d = top >> 10;
      if (d != v[static_cast<size_t>(l)]) continue;
      const int x = x0 + l % S, z = z0 + l / S;
      for (int k = 0; k < 8; ++k) {
        const int nx = x + kDX[k], nz = z + kDZ[k];
        if (!pass(nx, nz)) continue;
        if (k >= 4 && (!pass(nx, z) || !pass(x, nz))) continue;  // (no corner cut)
        const uint32_t nd = d + (k >= 4 ? kDiag : kStraight);
        const int nl = (nz - z0) * S + (nx - x0);
        if (nd < v[static_cast<size_t>(nl)]) {
          v[static_cast<size_t>(nl)] = static_cast<uint16_t>(nd);
          q.push((nd << 10) | static_cast<uint32_t>(nl));
        }
      }
    }
  }

  void WindowCells(int b, int k, bool lowSide, std::vector<int>* out) const {
    out->clear();
    const Window& win = borders[static_cast<size_t>(b)][static_cast<size_t>(k)];
    for (int i = win.first; i < win.first + win.len; ++i) {
      int x, z;
      BorderCell(b, i, lowSide, &x, &z);
      out->push_back(z * w + x);
    }
  }

  // The sector's windows (this side's view) and the distances between them.
  Sector& EnsureDist(int s) {
    Sector& sec = sectors[static_cast<size_t>(s)];
    if (sec.distStamp == sec.stamp) return sec;
    ++counters->distsMade;
    sec.win.clear();
    auto add = [&](int b, bool low) {
      const auto& ws = borders[static_cast<size_t>(b)];
      for (int k = 0; k < static_cast<int>(ws.size()); ++k) {
        SecWin x;
        x.border = b;
        x.k = k;
        x.low = low;
        x.region = low ? ws[static_cast<size_t>(k)].ra : ws[static_cast<size_t>(k)].rb;
        x.exitNode = NodeOf(b, k, low ? 0 : 1);
        x.entryNode = NodeOf(b, k, low ? 1 : 0);
        sec.win.push_back(x);
      }
    };
    if (HasEast(s)) add(s * 2, true);
    if (HasSouth(s)) add(s * 2 + 1, true);
    if (s % sw > 0) add((s - 1) * 2, false);
    if (s / sw > 0) add((s - sw) * 2 + 1, false);
    const size_t n = sec.win.size();
    sec.wdist.assign(n * n, kNone);
    int x0, z0, x1, z1;
    Bounds(s, &x0, &z0, &x1, &z1);
    std::vector<std::vector<int>> cells(n);
    for (size_t i = 0; i < n; ++i) WindowCells(sec.win[i].border, sec.win[i].k, sec.win[i].low, &cells[i]);
    std::vector<uint16_t> t;
    counters->distTiles += n;  // (step S0c: the flow work's count)
    for (size_t i = 0; i < n; ++i) {
      SectorDijkstra(s, cells[i], &t);
      for (size_t j = 0; j < n; ++j) {
        if (sec.win[j].region != sec.win[i].region) continue;
        uint16_t m = kNone;
        for (int c : cells[j]) m = std::min(m, t[static_cast<size_t>(((c / w) - z0) * S + ((c % w) - x0))]);
        sec.wdist[j * n + i] = m;
      }
      // (the window's own tile, made anyway: kept for the paths that leave by it)
      PutTile(sec.win[i].exitNode, sec.stamp, t);
    }
    sec.distStamp = sec.stamp;
    return sec;
  }

  void PutTile(int node, uint32_t st, const std::vector<uint16_t>& v) {
    if (tiles.size() >= kTileCap && !tiles.count(node)) {
      tiles.clear();
      ++counters->tileClears;  // [flowfield] (step S0d)
    }
    Tile& t = tiles[node];
    t.stamp = st;
    t.v = v;
  }

  // The tile of an exit node (valid until the next Tile / EnsureDist call)
  const std::vector<uint16_t>& TileOf(int node) {
    bool low;
    const int s = FromSector(node, &low);
    const uint32_t st = sectors[static_cast<size_t>(s)].stamp;
    auto it = tiles.find(node);
    if (it != tiles.end() && it->second.stamp == st) return it->second.v;
    FlowTripwire(sim, "FlowTables::TileOf");
    int b, k, d;
    Decode(node, &b, &k, &d);
    std::vector<int> seeds;
    WindowCells(b, k, low, &seeds);
    std::vector<uint16_t> v;
    SectorDijkstra(s, seeds, &v);
    ++counters->tilesMade;
    PutTile(node, st, v);
    return tiles[node].v;
  }

  int LocalOf(int x, int z) const { return (z % S) * S + (x % S); }

  // ---- goal fields ----
  GoalField& Field(const int goal[4]) {
    const std::array<int, 4> key{goal[0], goal[1], goal[2], goal[3]};
    auto it = fields.find(key);
    const bool found = it != fields.end();  // [flowfield] (step S0d)
    if (it == fields.end()) {
      if (fields.size() >= kFieldCap) {
        auto old = fields.begin();
        for (auto j = fields.begin(); j != fields.end(); ++j)
          if (j->second.used < old->second.used) old = j;
        fields.erase(old);
        ++counters->fieldsEvicted;  // [flowfield] (step S0d)
      }
      it = fields.emplace(key, GoalField{}).first;
    }
    GoalField& f = it->second;
    f.used = ++clock;
    // [flowfield] step S0d: a field found current (a hit), or found with an old stamp (made again; under the cache gate
    // MOHO64_FLOW_NOCACHE every dropped field counts here, as DropCaches zeroes its stamp)
    if (found) ++(f.stamp == stamp ? counters->fieldHits : counters->fieldsStale);
    if (f.stamp != stamp) Seed(f, goal);
    return f;
  }

  void Push(GoalField& f, int node, uint32_t d, int next) {
    NodeState& st = f.nodes[node];
    if (st.settled || d >= st.dist) return;
    st.dist = d;
    st.next = next;
    f.heap.emplace_back(d, node);
    std::push_heap(f.heap.begin(), f.heap.end(), std::greater<std::pair<uint32_t, int>>());
  }

  void Seed(GoalField& f, const int goal[4]) {
    ++counters->fieldsMade;
    f.stamp = stamp;
    f.nodes.clear();
    f.heap.clear();
    f.goalTiles.clear();
    f.goalRegions.clear();
    f.any = false;
    const int gx0 = std::max(0, goal[0]), gz0 = std::max(0, goal[1]);
    const int gx1 = std::min(w, goal[2]), gz1 = std::min(h, goal[3]);
    std::map<int, std::vector<int>> bySector;
    for (int z = gz0; z < gz1; ++z)
      for (int x = gx0; x < gx1; ++x) {
        if (!reg[static_cast<size_t>(z) * w + x]) continue;
        bySector[SectorOf(x, z)].push_back(z * w + x);
        f.goalRegions.push_back(GlobalRegion(x, z));
      }
    if (bySector.empty()) return;
    f.any = true;
    std::sort(f.goalRegions.begin(), f.goalRegions.end());
    f.goalRegions.erase(std::unique(f.goalRegions.begin(), f.goalRegions.end()), f.goalRegions.end());
    for (auto& [s, cells] : bySector) {
      std::vector<uint16_t> t;
      SectorDijkstra(s, cells, &t);
      ++counters->goalTilesMade;
      Sector& sec = EnsureDist(s);
      int x0, z0, x1, z1;
      Bounds(s, &x0, &z0, &x1, &z1);
      std::vector<int> wc;
      for (const SecWin& sw2 : sec.win) {
        WindowCells(sw2.border, sw2.k, sw2.low, &wc);
        uint16_t m = kNone;
        for (int c : wc) m = std::min(m, t[static_cast<size_t>(((c / w) - z0) * S + ((c % w) - x0))]);
        if (m != kNone) Push(f, sw2.entryNode, static_cast<uint32_t>(kStraight) + m, kNoNext);
      }
      f.goalTiles.emplace_back(s, std::move(t));
    }
  }

  // One node of the field settled and its predecessors relaxed. False: nothing left.
  bool ExpandOne(GoalField& f) {
    while (!f.heap.empty()) {
      std::pop_heap(f.heap.begin(), f.heap.end(), std::greater<std::pair<uint32_t, int>>());
      const auto [d, node] = f.heap.back();
      f.heap.pop_back();
      NodeState& st = f.nodes[node];
      if (st.settled || d != st.dist) continue;
      st.settled = true;
      ++counters->fieldNodes;
      bool low;
      const int s = FromSector(node, &low);
      Sector& sec = EnsureDist(s);
      int b, k, dd;
      Decode(node, &b, &k, &dd);
      const size_t n = sec.win.size();
      size_t i = n;
      for (size_t j = 0; j < n; ++j)
        if (sec.win[j].border == b && sec.win[j].k == k) {
          i = j;
          break;
        }
      if (i == n) return true;
      for (size_t j = 0; j < n; ++j) {
        if (j == i) continue;
        const uint16_t wd = sec.wdist[j * n + i];
        if (wd == kNone) continue;
        Push(f, sec.win[j].entryNode, d + static_cast<uint32_t>(kStraight) + wd, node);
      }
      return true;
    }
    return false;
  }

  const std::vector<uint16_t>* GoalTileOf(const GoalField& f, int s) const {
    for (const auto& [gs, t] : f.goalTiles)
      if (gs == s) return &t;
    return nullptr;
  }

  // Walks down a tile of sector s from the last cell of out to a cell of value 0, every step appended.
  bool Descend(int s, const std::vector<uint16_t>& t, std::vector<PathCell>* out) const {
    int x0, z0, x1, z1;
    Bounds(s, &x0, &z0, &x1, &z1);
    auto pass = [&](int x, int z) {
      return x >= x0 && z >= z0 && x < x1 && z < z1 && reg[static_cast<size_t>(z) * w + x] != 0;
    };
    PathCell c = out->back();
    if (c.x < x0 || c.z < z0 || c.x >= x1 || c.z >= z1) return false;
    uint32_t v = t[static_cast<size_t>((c.z - z0) * S + (c.x - x0))];
    if (v == kNone) return false;
    for (int guard = 0; v != 0; ++guard) {
      if (guard > S * S) return false;
      int best = -1;
      uint32_t bv = kInf;
      for (int k = 0; k < 8; ++k) {
        const int nx = c.x + kDX[k], nz = c.z + kDZ[k];
        if (!pass(nx, nz)) continue;
        if (k >= 4 && (!pass(nx, c.z) || !pass(c.x, nz))) continue;
        const uint16_t nv = t[static_cast<size_t>((nz - z0) * S + (nx - x0))];
        if (nv == kNone) continue;
        const uint32_t cost = nv + static_cast<uint32_t>(k >= 4 ? kDiag : kStraight);
        if (cost < bv) {
          bv = cost;
          best = k;
        }
      }
      if (best < 0) return false;
      c = {c.x + kDX[best], c.z + kDZ[best]};
      v = t[static_cast<size_t>((c.z - z0) * S + (c.x - x0))];
      out->push_back(c);
    }
    return true;
  }

  // ---- the cache gate and the fingerprint (step S0c; FlowTables::DropCaches, FlowTables::StateHash) ----
  void DropCaches() {
    tiles.clear();
    for (auto& [key, f] : fields) {  // (the identity stays: its key and `used`)
      f.stamp = 0;                    // (no map stamp is 0: seeded again at its next use)
      f.any = false;
      f.goalRegions.clear();
      f.goalTiles.clear();
      f.nodes.clear();
      f.heap.clear();
    }
    for (Sector& sec : sectors) {
      sec.distStamp = 0;  // (no sector stamp is 0: EnsureDist makes them again)
      sec.win.clear();
      sec.wdist.clear();
    }
    nearest.clear();
    nearestStamp = 0;
  }
  // [flowfield] step S0d, statistics only: an estimate of this map's bytes (the vectors' and maps' payloads, a fixed
  // overhead per hash or tree node)
  uint64_t Bytes() const {
    uint64_t b = reg.size() + regBase.size() * sizeof(uint32_t) + island.size() * sizeof(int);
    for (const auto& ws : borders) b += sizeof(ws) + ws.size() * sizeof(Window);
    for (const Sector& sec : sectors) b += sizeof(Sector) + sec.win.size() * sizeof(SecWin) + sec.wdist.size() * sizeof(uint16_t);
    for (const auto& [node, t] : tiles) b += 48 + t.v.size() * sizeof(uint16_t);
    for (const auto& [key, f] : fields) {
      b += 64 + f.goalRegions.size() * sizeof(uint32_t) + f.heap.size() * sizeof(std::pair<uint32_t, int>) +
           f.nodes.size() * (sizeof(NodeState) + 32);
      for (const auto& [s, v] : f.goalTiles) b += 32 + v.size() * sizeof(uint16_t);
    }
    b += nearest.size() * 64;
    return b;
  }
  void HashInto(uint64_t* h) const {
    auto mix = [h](uint64_t v) {
      for (int i = 0; i < 8; ++i) *h = (*h ^ ((v >> (8 * i)) & 0xffu)) * 1099511628211ull;
    };
    mix(stamp);
    mix(anyDirty ? 1 : 0);
    mix(sectors.size());
    for (const Sector& sec : sectors) mix((static_cast<uint64_t>(sec.stamp) << 1) | (sec.dirty ? 1u : 0u));
    mix(clock);
    mix(fields.size());
    for (const auto& [key, f] : fields) {
      for (int v : key) mix(static_cast<uint32_t>(v));
      mix(f.used);
    }
  }

  // ---- a path ----
  // The cell of island `si` nearest the goal rect's centre (Euclidean; ties: lower z, then lower x): square rings
  // around the centre until no nearer cell can come. False when the island has no cell at all (it can't happen for
  // a start's island, but the search stops at the map's edge in any case).
  bool NearestOnIsland(const int goal[4], int si, PathCell* out) {
    if (nearestStamp != stamp) nearest.clear(), nearestStamp = stamp;
    const std::array<int, 5> key{goal[0], goal[1], goal[2], goal[3], si};
    if (auto it = nearest.find(key); it != nearest.end()) {
      if (it->second.x < 0) return false;
      *out = it->second;
      return true;
    }
    const int cx = std::clamp((goal[0] + goal[2]) / 2, 0, w - 1), cz = std::clamp((goal[1] + goal[3]) / 2, 0, h - 1);
    const int maxR = std::max({cx, w - 1 - cx, cz, h - 1 - cz});
    long long bestD2 = -1;
    PathCell best{-1, -1};
    auto test = [&](int x, int z) {
      if (x < 0 || z < 0 || x >= w || z >= h || !reg[static_cast<size_t>(z) * w + x]) return;
      if (island[GlobalRegion(x, z)] != si) return;
      const long long dx = x - cx, dz = z - cz, d2 = dx * dx + dz * dz;
      if (bestD2 < 0 || d2 < bestD2 || (d2 == bestD2 && (z < best.z || (z == best.z && x < best.x)))) bestD2 = d2, best = {x, z};
    };
    for (int r = 0; r <= maxR; ++r) {
      if (bestD2 >= 0 && static_cast<long long>(r) * r > bestD2) break;  // (ring r's cells are r or more away)
      if (r == 0) {
        test(cx, cz);
        continue;
      }
      for (int i = -r; i <= r; ++i) {
        test(cx + i, cz - r);
        test(cx + i, cz + r);
      }
      for (int i = -r + 1; i <= r - 1; ++i) {
        test(cx - r, cz + i);
        test(cx + r, cz + i);
      }
    }
    nearest[key] = best;
    if (best.x < 0) return false;
    *out = best;
    return true;
  }

  Result Path(PathCell start, const int goal[4], std::vector<PathCell>* out) {
    Refresh();
    out->clear();
    if (start.x < 0 || start.z < 0 || start.x >= w || start.z >= h ||
        !reg[static_cast<size_t>(start.z) * w + start.x])
      return kNoStart;
    GoalField& f = Field(goal);
    if (!f.any) return kNoGoal;
    const uint32_t sr = GlobalRegion(start.x, start.z);
    const int si = island[sr];
    bool sameIsland = false, inGoal = false;
    for (uint32_t g : f.goalRegions) {
      if (island[g] == si) sameIsland = true;
      if (g == sr) inGoal = true;
    }
    if (!sameIsland) {
      // The original's search, given a goal it can't reach, ends at the reachable point nearest it (its best node).
      // Here: the start island's cell nearest the goal rect's centre, and the path to it. The navigator sees a path
      // that ends outside its goal, as after such a search (OnPath: ProblemGettingToGoal).
      PathCell n;
      if (!NearestOnIsland(goal, si, &n)) return kOtherIsland;
      ++counters->nearest;
      const int g2[4] = {n.x, n.z, n.x + 1, n.z + 1};
      return Path(start, g2, out);
    }
    const int s0 = SectorOf(start.x, start.z);
    out->push_back(start);
    if (inGoal) {
      const std::vector<uint16_t>* t = GoalTileOf(f, s0);
      if (!t || !Descend(s0, *t, out)) return kFailed;
      return kFound;
    }
    // the exits of the start's region, each with its tile's value at the start
    Sector& sec = EnsureDist(s0);
    const uint8_t r0 = reg[static_cast<size_t>(start.z) * w + start.x];
    struct Cand {
      int node;
      uint32_t t;
    };
    std::vector<Cand> cands;
    std::vector<int> exits;
    for (const SecWin& x : sec.win)
      if (x.region == r0) exits.push_back(x.exitNode);
    for (int e : exits) {
      const std::vector<uint16_t>& t = TileOf(e);
      const uint16_t v = t[static_cast<size_t>(LocalOf(start.x, start.z))];
      if (v != kNone) cands.push_back({e, v});
    }
    if (cands.empty()) return kFailed;
    // the field expanded until no unsettled exit could do better than the best settled one (strictly: so the
    // answer does not depend on how far an earlier unit had it expanded)
    int bestNode = -1;
    uint64_t best = UINT64_MAX;
    for (;;) {
      best = UINT64_MAX;
      bestNode = -1;
      uint64_t minOpen = UINT64_MAX;
      for (const Cand& c : cands) {
        auto it = f.nodes.find(c.node);
        if (it != f.nodes.end() && it->second.settled) {
          const uint64_t tot = static_cast<uint64_t>(c.t) + it->second.dist;
          if (tot < best) {
            best = tot;
            bestNode = c.node;
          }
        } else {
          minOpen = std::min<uint64_t>(minOpen, c.t);
        }
      }
      if (minOpen == UINT64_MAX || f.heap.empty()) break;
      if (bestNode >= 0 && static_cast<uint64_t>(f.heap.front().first) + minOpen > best) break;
      ExpandOne(f);
    }
    if (bestNode < 0) return kFailed;
    // window to window
    int node = bestNode;
    const size_t limit = static_cast<size_t>(w + h) * 8 + 64;
    for (;;) {
      bool low;
      const int s = FromSector(node, &low);
      {
        const std::vector<uint16_t>& t = TileOf(node);
        if (!Descend(s, t, out)) return kFailed;
      }
      // across the window
      int b, k, d;
      Decode(node, &b, &k, &d);
      PathCell c = out->back();
      if ((b & 1) == 0) c.x += d == 0 ? 1 : -1;
      else c.z += d == 0 ? 1 : -1;
      if (c.x < 0 || c.z < 0 || c.x >= w || c.z >= h || !reg[static_cast<size_t>(c.z) * w + c.x]) return kFailed;
      out->push_back(c);
      if (out->size() > limit) return kFailed;
      auto it = f.nodes.find(node);
      if (it == f.nodes.end()) return kFailed;
      const int nx = it->second.next;
      if (nx == kNoNext) {
        const int sg = SectorOf(c.x, c.z);
        const std::vector<uint16_t>* t = GoalTileOf(f, sg);
        if (!t || !Descend(sg, *t, out)) return kFailed;
        return kFound;
      }
      if (nx < 0) return kFailed;
      node = nx;
    }
  }
};

FlowTables::FlowTables(Navigation* nav, int mapW, int mapH, const Sim* sim) : nav_(nav), w_(mapW), h_(mapH), sim_(sim) {}
FlowTables::~FlowTables() = default;

FlowTables::Map& FlowTables::MapFor(const NamedFootprint& fp) {
  const std::string key = Key(fp);
  auto it = maps_.find(key);
  if (it != maps_.end()) return *it->second;
  FlowTripwire(sim_, "FlowTables::MapFor");
  auto m = std::make_unique<Map>();
  m->counters = &counters;
  m->sim = sim_;
  m->Init(nav_->Grid(fp), fp, w_, h_);
  Map* r = m.get();
  maps_[key] = std::move(m);
  order_.push_back(r);
  return *r;
}

void FlowTables::DirtyCells(int x0, int z0, int x1, int z1) {
  // (an origin is held when its footprint overlaps the cells: origins from x0 - sizeX + 1 to x1 - 1; one more on
  //  each side, as the clusters' DirtyRect)
  for (Map* m : order_) m->MarkDirty(x0 - m->fsx - 1, z0 - m->fsz - 1, x1 + 1, z1 + 1);
}

void FlowTables::DirtyVertices(int vx0, int vz0, int vx1, int vz1) {
  // (an origin's caps read the vertices x..x + sizeX: origins from vx0 - sizeX to vx1, and one more each side)
  for (Map* m : order_) m->MarkDirty(vx0 - m->fsx - 1, vz0 - m->fsz - 1, vx1 + 1, vz1 + 1);
}

FlowTables::Result FlowTables::FindPath(const NamedFootprint& fp, PathCell start, const int goal[4],
                                        std::vector<PathCell>* out) {
  FlowTripwire(sim_, "FlowTables::FindPath");
  if (w_ <= 0 || h_ <= 0) return kFailed;
  Map& m = MapFor(fp);
  if (!m.grid) return kFailed;
  const Result r = m.Path(start, goal, out);
  switch (r) {
    case kFound:
      ++counters.paths;
      counters.cells += out->size();
      break;
    case kNoStart: ++counters.noStart; break;
    case kNoGoal: ++counters.noGoal; break;
    case kOtherIsland: ++counters.otherIsland; break;
    default: ++counters.failed; break;
  }
  return r;
}

void FlowTables::DropCaches() {
  FlowTripwire(sim_, "FlowTables::DropCaches");
  for (Map* m : order_) m->DropCaches();
}

uint64_t FlowTables::StateHash() const {
  uint64_t h = 1469598103934665603ull;  // (FNV-1a 64)
  auto bytes = [&h](const std::string& s) {
    for (unsigned char c : s) h = (h ^ c) * 1099511628211ull;
    h = (h ^ 0xffu) * 1099511628211ull;  // (a separator: no key runs into the next)
  };
  for (const auto& [key, m] : maps_) {  // (std::map: in key order)
    bytes(key);
    m->HashInto(&h);
  }
  return h;
}

// [flowfield] step S0d, statistics only (flowfield.h)
uint64_t FlowTables::BytesEstimate() const {
  uint64_t b = 0;
  for (const Map* m : order_) b += m->Bytes();
  return b;
}
const PathGrid* FlowTables::GridIfMade(const NamedFootprint& fp) const {
  auto it = maps_.find(Key(fp));
  return it == maps_.end() ? nullptr : it->second->grid;
}

int FlowTables::SameIsland(const NamedFootprint& fp, PathCell a, PathCell b) {
  FlowTripwire(sim_, "FlowTables::SameIsland");
  if (w_ <= 0 || h_ <= 0) return -1;
  Map& m = MapFor(fp);
  if (!m.grid) return -1;
  m.Refresh();
  auto ok = [&](const PathCell& c) {
    return c.x >= 0 && c.z >= 0 && c.x < m.w && c.z < m.h && m.reg[static_cast<size_t>(c.z) * m.w + c.x] != 0;
  };
  if (!ok(a) || !ok(b)) return -1;
  return m.island[m.GlobalRegion(a.x, a.z)] == m.island[m.GlobalRegion(b.x, b.z)] ? 1 : 0;
}

}  // namespace moho
