// AI path-marker generator ("LMG v1", loudmarkers, 2026-12-21): Remastered.GenerateMarkers(input) -> table of markers.
//
// Part of Supreme Commander Reforged's engine, MIT licence. Our own design and code, written from scratch; no other project's marker
// generator was read. The method is specified in work/handoff/loudmarkers.md ("Algorithm spec"), so that the map editor can
// compute the same markers from a map's files: everything below is a function of
//   - the heightfield's raw samples (uint16, 1/128 world unit) and the water elevation (when the map has water),
//   - the map size and the playable rect,
//   - the start positions, the mass and hydrocarbon positions, and which marker types the map already has (and its own
//     expansion / naval areas, which the later steps then use).
// Nothing else: no clock, no random, no unordered container, no floating point except one compare against the water level
// (an exact product of a float and 128). Every position it makes is an integer (the centre of a 4 x 4 cell), every loop has a
// fixed order, so two machines make the same markers, byte for byte.
//
// Lua side: /moho64ui/loud/markers.lua builds the input, calls this and puts the markers into the scenario's marker table.
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#include "core/log.h"
#include "sim/sim.h"
#include "sim/terrain.h"
#include "script/lua.hpp"

namespace moho {
namespace {

constexpr int kCell = 4;  // units per coarse cell
// thresholds in raw height units (1/128 world unit)
constexpr int kLandStepMax = 76;       // 0.59375 per unit between neighbouring vertices (the engine's land limit is 0.75)
constexpr int kLandWaterMax = 6;       // land: deepest water under the cell (the engine's Vehicle footprint: 0.05)
constexpr int kAmphWaterMax = 3200;    // amphibious: 25 (the engine's Amphibious footprint)
constexpr int kWaterMinDepth = 192;    // ships: 1.5 of water over the highest vertex of the cell

struct Pt {
  int x = 0, z = 0;
};

struct Marker {
  std::string name, type, graph;
  int x = 0, z = 0;
  int raw = 0;                // raw height at (x, z)
  std::vector<int> adj;       // indices into the same list (path nodes of one graph)
  bool path = false;
};

int FloorDiv(int a, int b) {  // b > 0
  int q = a / b;
  if ((a % b) != 0 && a < 0) --q;
  return q;
}

struct Grid {
  int w = 0, h = 0;  // coarse cells
  std::vector<uint8_t> v;
  uint8_t at(int i, int j) const { return (i < 0 || j < 0 || i >= w || j >= h) ? 0 : v[static_cast<size_t>(j) * w + i]; }
};

// all cells within Chebyshev distance r are set (cells off the grid count as not set)
Grid Erode(const Grid& g, int r) {
  Grid out;
  out.w = g.w;
  out.h = g.h;
  out.v.assign(g.v.size(), 0);
  if (g.w == 0 || g.h == 0) return out;
  // rows: count of unset cells in [i - r, i + r] (off-grid unset) through prefix sums
  std::vector<uint8_t> tmp(g.v.size(), 0);
  std::vector<int> pre(static_cast<size_t>(g.w) + 1);
  for (int j = 0; j < g.h; ++j) {
    pre[0] = 0;
    for (int i = 0; i < g.w; ++i) pre[i + 1] = pre[i] + (g.v[static_cast<size_t>(j) * g.w + i] ? 0 : 1);
    for (int i = 0; i < g.w; ++i) {
      if (i - r < 0 || i + r >= g.w) continue;
      tmp[static_cast<size_t>(j) * g.w + i] = (pre[i + r + 1] - pre[i - r] == 0) ? 1 : 0;
    }
  }
  std::vector<int> col(static_cast<size_t>(g.h) + 1);
  for (int i = 0; i < g.w; ++i) {
    col[0] = 0;
    for (int j = 0; j < g.h; ++j) col[j + 1] = col[j] + (tmp[static_cast<size_t>(j) * g.w + i] ? 0 : 1);
    for (int j = 0; j < g.h; ++j) {
      if (j - r < 0 || j + r >= g.h) continue;
      out.v[static_cast<size_t>(j) * g.w + i] = (col[j + r + 1] - col[j - r] == 0) ? 1 : 0;
    }
  }
  return out;
}

Grid And(const Grid& a, const Grid& b) {
  Grid o = a;
  for (size_t i = 0; i < o.v.size(); ++i) o.v[i] = (a.v[i] && b.v[i]) ? 1 : 0;
  return o;
}

// 4-connected components of the set cells: label (0: not set), sizes
struct Components {
  std::vector<int> label;
  std::vector<int> size;  // [0] unused
  int count = 0;
};

Components Label(const Grid& g) {
  Components c;
  c.label.assign(g.v.size(), 0);
  c.size.push_back(0);
  std::vector<int> stack;
  for (int j = 0; j < g.h; ++j)
    for (int i = 0; i < g.w; ++i) {
      const size_t k = static_cast<size_t>(j) * g.w + i;
      if (!g.v[k] || c.label[k]) continue;
      const int id = ++c.count;
      int n = 0;
      stack.clear();
      stack.push_back(static_cast<int>(k));
      c.label[k] = id;
      while (!stack.empty()) {
        const int cur = stack.back();
        stack.pop_back();
        ++n;
        const int ci = cur % g.w, cj = cur / g.w;
        static const int di[4] = {1, -1, 0, 0}, dj[4] = {0, 0, 1, -1};
        for (int d = 0; d < 4; ++d) {
          const int ni = ci + di[d], nj = cj + dj[d];
          if (ni < 0 || nj < 0 || ni >= g.w || nj >= g.h) continue;
          const size_t nk = static_cast<size_t>(nj) * g.w + ni;
          if (g.v[nk] && !c.label[nk]) {
            c.label[nk] = id;
            stack.push_back(static_cast<int>(nk));
          }
        }
      }
      c.size.push_back(n);
    }
  return c;
}

// One layer's masks. ok: the cell can be crossed; clear1: it and its 8 neighbours can; use: clear1 and in a component
// the layer uses.
struct Layer {
  Grid ok, clear1, clear2, clear3, use1, use2, use3;
};

struct Gen {
  int W = 0, H = 0;           // map size in units
  int cw = 0, ch = 0;         // coarse cells
  int px0 = 0, pz0 = 0, px1 = 0, pz1 = 0;
  bool hasWater = false;
  double waterRaw = 0;
  const TerrainMap* map = nullptr;
  Layer land, amph, water;
  std::vector<Marker> out;
  std::vector<Pt> starts, mass, hydro;
  int S = 64;  // lattice spacing
  struct { bool land, amph, water, air, exp, dp, rally, narea, ndp, nrally; } need{};
  std::vector<Pt> expSites, navalSites;
  std::vector<Pt> existExp, existNaval;
  int capExp = 8;
  struct Stats {
    int landCells = 0, waterCells = 0, waterQual = 0;
    int clusters = 0, clustersSnapped = 0;
    // per path graph: nodes, components, starts that have a node within 12 units, how many components those starts are in
    struct G {
      const char* name = "";
      int nodes = 0, comps = 0, startsIn = 0, startComps = 0, edges = 0;
    };
    std::vector<G> graphs;
  } st;

  int Raw(int vx, int vz) const { return map->heightRow(vz)[vx]; }
  Pt CellCentre(int i, int j) const { return Pt{kCell * i + 2, kCell * j + 2}; }
  int CellOf(int v) const { return v / kCell; }

  // ---- step 1: the masks -------------------------------------------------------------------------------------------
  void Masks() {
    cw = W / kCell;
    ch = H / kCell;
    for (Layer* l : {&land, &amph, &water}) {
      l->ok.w = cw;
      l->ok.h = ch;
      l->ok.v.assign(static_cast<size_t>(cw) * ch, 0);
    }
    for (int j = 0; j < ch; ++j) {
      const int z0 = j * kCell;
      for (int i = 0; i < cw; ++i) {
        const int x0 = i * kCell;
        if (x0 < px0 || x0 + kCell > px1 || z0 < pz0 || z0 + kCell > pz1) continue;
        int lo = 65535, hi = 0, step = 0;
        for (int vz = z0; vz <= z0 + kCell; ++vz) {
          const uint16_t* row = map->heightRow(vz);
          const uint16_t* nxt = vz < z0 + kCell ? map->heightRow(vz + 1) : nullptr;
          for (int vx = x0; vx <= x0 + kCell; ++vx) {
            const int hv = row[vx];
            lo = std::min(lo, hv);
            hi = std::max(hi, hv);
            if (vx < x0 + kCell) step = std::max(step, std::abs(static_cast<int>(row[vx + 1]) - hv));
            if (nxt) step = std::max(step, std::abs(static_cast<int>(nxt[vx]) - hv));
          }
        }
        const size_t k = static_cast<size_t>(j) * cw + i;
        const bool slopeOk = step <= kLandStepMax;
        land.ok.v[k] = (slopeOk && (!hasWater || waterRaw - lo <= kLandWaterMax)) ? 1 : 0;
        amph.ok.v[k] = (slopeOk && (!hasWater || waterRaw - lo <= kAmphWaterMax)) ? 1 : 0;
        water.ok.v[k] = (hasWater && waterRaw - hi >= kWaterMinDepth) ? 1 : 0;
      }
    }
    for (Layer* l : {&land, &amph, &water}) {
      l->clear1 = Erode(l->ok, 1);
      l->clear2 = Erode(l->ok, 2);
      l->clear3 = Erode(l->ok, 3);
    }
  }

  // ---- snapping --------------------------------------------------------------------------------------------------
  // the nearest set cell of `g` to the point (x, z): rings of growing Chebyshev radius from the point's cell, the first
  // ring with a set cell wins, in it the least squared distance from the point to the cell's centre, a tie to the first in
  // the order rows (z) then columns (x). maxR in cells.
  bool Snap(const Grid& g, int x, int z, int maxR, Pt* out_) const {
    const int ci = std::max(0, std::min(g.w - 1, x / kCell)), cj = std::max(0, std::min(g.h - 1, z / kCell));
    for (int r = 0; r <= maxR; ++r) {
      long long best = -1;
      Pt bp;
      for (int dj = -r; dj <= r; ++dj)
        for (int di = -r; di <= r; ++di) {
          if (std::max(std::abs(di), std::abs(dj)) != r) continue;
          const int i = ci + di, j = cj + dj;
          if (!g.at(i, j)) continue;
          const Pt c = CellCentre(i, j);
          const long long d = static_cast<long long>(c.x - x) * (c.x - x) + static_cast<long long>(c.z - z) * (c.z - z);
          if (best < 0 || d < best) {
            best = d;
            bp = c;
          }
        }
      if (best >= 0) {
        *out_ = bp;
        return true;
      }
    }
    return false;
  }

  // every sample point (step <= 2 units, integer arithmetic) of the segment lies in a set cell of `g`
  bool Los(const Grid& g, Pt a, Pt b) const {
    const int dx = b.x - a.x, dz = b.z - a.z;
    const int n = std::max(1, (std::max(std::abs(dx), std::abs(dz)) + 1) / 2);
    for (int k = 0; k <= n; ++k) {
      const int x = a.x + FloorDiv(dx * k, n), z = a.z + FloorDiv(dz * k, n);
      if (!g.at(x / kCell, z / kCell)) return false;
    }
    return true;
  }

  static long long D2(Pt a, Pt b) {
    return static_cast<long long>(a.x - b.x) * (a.x - b.x) + static_cast<long long>(a.z - b.z) * (a.z - b.z);
  }

  // ---- step 2: which parts of each layer count ----------------------------------------------------------------------
  // land and amphibious: the components (of the clear cells) that hold a start (or, when no start is on one, the biggest);
  // water: the components with at least max(300, 2 percent of the playable cells) clear cells.
  void Use() {
    const int playable = std::max(1, ((px1 - px0) / kCell) * ((pz1 - pz0) / kCell));
    auto pick = [&](Layer& l, bool byStart) {
      Components c = Label(l.clear1);
      std::vector<uint8_t> use(static_cast<size_t>(c.count) + 1, 0);
      if (byStart) {
        bool any = false;
        for (const Pt& s : starts) {
          Pt p;
          if (Snap(l.clear1, s.x, s.z, 6, &p)) {
            use[c.label[static_cast<size_t>(p.z / kCell) * cw + p.x / kCell]] = 1;
            any = true;
          }
        }
        if (!any) {
          int best = 0;
          for (int id = 1; id <= c.count; ++id)
            if (best == 0 || c.size[id] > c.size[best]) best = id;
          if (best) use[best] = 1;
        }
      } else {
        const int need = std::max(300, playable / 50);
        for (int id = 1; id <= c.count; ++id)
          if (c.size[id] >= need) use[id] = 1;
      }
      l.use1 = l.clear1;
      l.use2 = l.clear2;
      l.use3 = l.clear3;
      for (size_t k = 0; k < l.clear1.v.size(); ++k) {
        const bool u = c.label[k] && use[c.label[k]];
        l.use1.v[k] = (l.clear1.v[k] && u) ? 1 : 0;
        l.use2.v[k] = (l.clear2.v[k] && u) ? 1 : 0;
        l.use3.v[k] = (l.clear3.v[k] && u) ? 1 : 0;
      }
    };
    pick(land, true);
    pick(amph, true);
    pick(water, false);
    for (uint8_t v : land.use1.v) st.landCells += v;
    for (uint8_t v : water.use1.v) st.waterCells += v;
  }

  // ---- path graphs -----------------------------------------------------------------------------------------------
  std::vector<int> uf;
  int Find(int a) {
    while (uf[a] != a) {
      uf[a] = uf[uf[a]];
      a = uf[a];
    }
    return a;
  }
  static void Link(std::vector<Marker>& g, int a, int b) {
    if (a == b) return;
    if (std::find(g[a].adj.begin(), g[a].adj.end(), b) == g[a].adj.end()) g[a].adj.push_back(b);
    if (std::find(g[b].adj.begin(), g[b].adj.end(), a) == g[b].adj.end()) g[b].adj.push_back(a);
  }

  // A lattice of S units over the playable rect, each point snapped to a clear cell of the layer's use1 mask within S / 2
  // units (S / 8 cells); neighbours (1,0) (0,1) (1,1) (1,-1) linked when the segment between the two nodes lies on cells
  // that can be crossed; then a bridging pass joins pieces that are still apart through lattice offsets of 2; then the
  // anchors (starts, expansions) are added and linked to their nearest nodes.
  void Graph(const Layer& L, const char* type, const char* graph, const char* prefix, const std::vector<Pt>& anchors) {
    std::vector<Marker> g;
    const int na = (W + S - 1) / S, nb = (H + S - 1) / S;
    std::vector<int> at(static_cast<size_t>(na) * nb, -1);
    for (int b = 0; b < nb; ++b)
      for (int a = 0; a < na; ++a) {
        const int px = a * S + S / 2, pz = b * S + S / 2;
        if (px < px0 || px > px1 || pz < pz0 || pz > pz1) continue;
        Pt c;
        if (!Snap(L.use1, px, pz, S / 8, &c)) continue;
        bool dup = false;
        for (int da = -1; da <= 1 && !dup; ++da)
          for (int db = -1; db <= 0 && !dup; ++db) {
            const int aa = a + da, bb = b + db;
            if (aa < 0 || bb < 0 || aa >= na || bb >= nb || (bb == b && aa >= a)) continue;
            const int o = at[static_cast<size_t>(bb) * na + aa];
            if (o >= 0 && g[o].x == c.x && g[o].z == c.z) dup = true;
          }
        if (dup) continue;
        Marker m;
        m.type = type;
        m.graph = graph;
        m.path = true;
        m.x = c.x;
        m.z = c.z;
        at[static_cast<size_t>(b) * na + a] = static_cast<int>(g.size());
        g.push_back(m);
      }
    const int lattice = static_cast<int>(g.size());
    uf.resize(g.size());
    for (size_t k = 0; k < uf.size(); ++k) uf[k] = static_cast<int>(k);
    auto node = [&](int a, int b) -> int { return (a < 0 || b < 0 || a >= na || b >= nb) ? -1 : at[static_cast<size_t>(b) * na + a]; };
    static const int o1[4][2] = {{1, 0}, {0, 1}, {1, 1}, {1, -1}};
    for (int b = 0; b < nb; ++b)
      for (int a = 0; a < na; ++a) {
        const int n1 = node(a, b);
        if (n1 < 0) continue;
        for (const auto& o : o1) {
          const int n2 = node(a + o[0], b + o[1]);
          if (n2 < 0) continue;
          if (!Los(L.ok, Pt{g[n1].x, g[n1].z}, Pt{g[n2].x, g[n2].z})) continue;
          Link(g, n1, n2);
          uf[Find(n1)] = Find(n2);
        }
      }
    static const int o2[8][2] = {{2, 0}, {0, 2}, {2, 1}, {1, 2}, {2, 2}, {2, -1}, {1, -2}, {2, -2}};
    for (int b = 0; b < nb; ++b)
      for (int a = 0; a < na; ++a) {
        const int n1 = node(a, b);
        if (n1 < 0) continue;
        for (const auto& o : o2) {
          const int n2 = node(a + o[0], b + o[1]);
          if (n2 < 0 || Find(n1) == Find(n2)) continue;
          if (!Los(L.ok, Pt{g[n1].x, g[n1].z}, Pt{g[n2].x, g[n2].z})) continue;
          Link(g, n1, n2);
          uf[Find(n1)] = Find(n2);
        }
      }
    // anchors
    for (const Pt& p : anchors) {
      Pt c;
      if (!Snap(L.use1, p.x, p.z, 6, &c)) continue;
      int same = -1;
      for (int k = 0; k < static_cast<int>(g.size()); ++k)
        if (std::abs(g[k].x - c.x) <= 12 && std::abs(g[k].z - c.z) <= 12) {
          same = k;
          break;
        }
      if (same >= 0) continue;
      Marker m;
      m.type = type;
      m.graph = graph;
      m.path = true;
      m.x = c.x;
      m.z = c.z;
      const int idx = static_cast<int>(g.size());
      // up to 4 nearest nodes within 2.5 S that it sees
      std::vector<std::pair<long long, int>> cand;
      for (int k = 0; k < idx; ++k) {
        const long long d = D2(c, Pt{g[k].x, g[k].z});
        if (d <= static_cast<long long>(5 * S / 2) * (5 * S / 2)) cand.push_back({d, k});
      }
      std::sort(cand.begin(), cand.end());
      g.push_back(m);
      int linked = 0;
      for (const auto& e : cand) {
        if (linked >= 4) break;
        if (!Los(L.ok, c, Pt{g[e.second].x, g[e.second].z})) continue;
        Link(g, idx, e.second);
        ++linked;
      }
    }
    (void)lattice;
    // names and heights
    char buf[64];
    for (size_t k = 0; k < g.size(); ++k) {
      std::snprintf(buf, sizeof buf, "%s%03d", prefix, static_cast<int>(k) + 1);
      g[k].name = buf;
      g[k].raw = Raw(g[k].x, g[k].z);
      std::sort(g[k].adj.begin(), g[k].adj.end());
    }
    {
      Stats::G gs;
      gs.name = type;
      gs.nodes = static_cast<int>(g.size());
      std::vector<int> p(g.size());
      for (size_t k = 0; k < p.size(); ++k) p[k] = static_cast<int>(k);
      auto fd = [&](int a) {
        while (p[a] != a) a = p[a] = p[p[a]];
        return a;
      };
      for (size_t k = 0; k < g.size(); ++k)
        for (int o : g[k].adj) {
          if (static_cast<int>(k) < o) ++gs.edges;
          p[fd(static_cast<int>(k))] = fd(o);
        }
      for (size_t k = 0; k < g.size(); ++k)
        if (fd(static_cast<int>(k)) == static_cast<int>(k)) ++gs.comps;
      std::vector<int> roots;
      for (const Pt& s0 : starts) {
        Pt c;
        if (!Snap(L.use1, s0.x, s0.z, 6, &c)) continue;
        int best = -1;
        for (size_t k = 0; k < g.size(); ++k)
          if (std::abs(g[k].x - c.x) <= 12 && std::abs(g[k].z - c.z) <= 12) {
            best = static_cast<int>(k);
            break;
          }
        if (best < 0) continue;
        ++gs.startsIn;
        const int r = fd(best);
        if (std::find(roots.begin(), roots.end(), r) == roots.end()) roots.push_back(r);
      }
      gs.startComps = static_cast<int>(roots.size());
      st.graphs.push_back(gs);
    }
    // append with the adjacency re-indexed into `out`
    const int base = static_cast<int>(out.size());
    for (auto& m : g)
      for (int& a : m.adj) a += base;
    for (auto& m : g) out.push_back(std::move(m));
  }

  void AirGraph() {
    std::vector<Marker> g;
    const int na = (W + S - 1) / S, nb = (H + S - 1) / S;
    std::vector<int> at(static_cast<size_t>(na) * nb, -1);
    for (int b = 0; b < nb; ++b)
      for (int a = 0; a < na; ++a) {
        const int px = a * S + S / 2, pz = b * S + S / 2;
        if (px < px0 + 8 || px > px1 - 8 || pz < pz0 + 8 || pz > pz1 - 8 || px > W || pz > H) continue;
        Marker m;
        m.type = "Air Path Node";
        m.graph = "DefaultAir";
        m.path = true;
        m.x = px - (px % kCell) + 2;
        m.z = pz - (pz % kCell) + 2;
        at[static_cast<size_t>(b) * na + a] = static_cast<int>(g.size());
        g.push_back(m);
      }
    auto node = [&](int a, int b) -> int { return (a < 0 || b < 0 || a >= na || b >= nb) ? -1 : at[static_cast<size_t>(b) * na + a]; };
    static const int o1[4][2] = {{1, 0}, {0, 1}, {1, 1}, {1, -1}};
    for (int b = 0; b < nb; ++b)
      for (int a = 0; a < na; ++a) {
        const int n1 = node(a, b);
        if (n1 < 0) continue;
        for (const auto& o : o1) {
          const int n2 = node(a + o[0], b + o[1]);
          if (n2 >= 0) Link(g, n1, n2);
        }
      }
    char buf[64];
    for (size_t k = 0; k < g.size(); ++k) {
      std::snprintf(buf, sizeof buf, "GenAirPN%03d", static_cast<int>(k) + 1);
      g[k].name = buf;
      g[k].raw = Raw(g[k].x, g[k].z);
      std::sort(g[k].adj.begin(), g[k].adj.end());
    }
    const int base = static_cast<int>(out.size());
    for (auto& m : g)
      for (int& a : m.adj) a += base;
    for (auto& m : g) out.push_back(std::move(m));
  }

  // ---- point markers ---------------------------------------------------------------------------------------------
  int pointCount[16] = {};
  void Add(const char* type, const char* prefix, int idx, Pt p) {
    Marker m;
    m.type = type;
    char buf[64];
    std::snprintf(buf, sizeof buf, "%s%02d", prefix, idx);
    m.name = buf;
    m.x = p.x;
    m.z = p.z;
    m.raw = Raw(p.x, p.z);
    out.push_back(std::move(m));
  }

  bool FarFrom(const std::vector<Pt>& list, Pt p, long long d) const {
    for (const Pt& q : list)
      if (D2(p, q) < d * d) return false;
    return true;
  }

  // Expansion Area / Large Expansion Area from the mass and hydrocarbon points.
  void Expansions() {
    struct Src {
      int x, z, hydro;
    };
    std::vector<Src> pts;
    for (const Pt& m : mass)
      if (FarFrom(starts, m, 60)) pts.push_back({m.x, m.z, 0});
    for (const Pt& m : hydro)
      if (FarFrom(starts, m, 60)) pts.push_back({m.x, m.z, 1});
    std::sort(pts.begin(), pts.end(), [](const Src& a, const Src& b) {
      if (a.x != b.x) return a.x < b.x;
      if (a.z != b.z) return a.z < b.z;
      return a.hydro < b.hydro;
    });
    struct Cl {
      int n = 0, h = 0, w = 0;
      Pt site;
    };
    std::vector<Cl> cls;
    std::vector<uint8_t> used(pts.size(), 0);
    for (size_t s = 0; s < pts.size(); ++s) {
      if (used[s]) continue;
      long long sx = 0, sz = 0;
      Cl c;
      for (size_t k = s; k < pts.size(); ++k) {
        if (used[k]) continue;
        const long long dx = pts[k].x - pts[s].x, dz = pts[k].z - pts[s].z;
        if (dx * dx + dz * dz > 2500) continue;
        used[k] = 1;
        ++c.n;
        c.h += pts[k].hydro;
        sx += pts[k].x;
        sz += pts[k].z;
      }
      c.w = c.n + c.h;  // (a hydrocarbon point counts twice)
      ++st.clusters;
      if (c.w < 2) continue;
      Pt site;
      if (!Snap(land.use2, static_cast<int>(sx / c.n), static_cast<int>(sz / c.n), 12, &site)) continue;
      c.site = site;
      ++st.clustersSnapped;
      cls.push_back(c);
    }
    std::stable_sort(cls.begin(), cls.end(), [](const Cl& a, const Cl& b) {
      if (a.w != b.w) return a.w > b.w;
      if (a.site.x != b.site.x) return a.site.x < b.site.x;
      return a.site.z < b.site.z;
    });
    std::vector<Pt> taken;
    int nl = 0, ne = 0;
    for (const Cl& c : cls) {
      if (static_cast<int>(taken.size()) >= capExp) break;
      if (!FarFrom(starts, c.site, 100) || !FarFrom(taken, c.site, 100)) continue;
      taken.push_back(c.site);
      if (c.w >= 3) {
        ++nl;
        Add("Large Expansion Area", "GenLargeExpansion", nl, c.site);
      } else {
        ++ne;
        Add("Expansion Area", "GenExpansion", ne, c.site);
      }
    }
    expSites = taken;
  }

  void Ring(const char* type, const char* prefix, const Grid& g, const std::vector<Pt>& centres, const int (*offs)[2], int nOff, int maxR,
            int minGap) {
    std::vector<Pt> have;
    int n = 0;
    for (const Pt& c : centres)
      for (int k = 0; k < nOff; ++k) {
        const int x = c.x + offs[k][0], z = c.z + offs[k][1];
        if (x < px0 || x > px1 || z < pz0 || z > pz1) continue;
        Pt p;
        if (!Snap(g, x, z, maxR, &p)) continue;
        if (!FarFrom(have, p, minGap)) continue;
        have.push_back(p);
        Add(type, prefix, ++n, p);
      }
  }

  void Naval() {
    // sites on a lattice of 3 S, each snapped to a deep cell (7 x 7 clear) within S / 2 of the lattice point, with land that
    // can be crossed within 64 units; at most 24, at least 0.75 of the lattice spacing apart
    const int NS = 3 * S;
    std::vector<Pt> sites;
    const int na = (W + NS - 1) / NS, nb = (H + NS - 1) / NS;
    for (int b = 0; b < nb; ++b)
      for (int a = 0; a < na; ++a) {
        if (static_cast<int>(sites.size()) >= 24) return FinishNaval(sites);
        const int px = a * NS + NS / 2, pz = b * NS + NS / 2;
        if (px < px0 || px > px1 || pz < pz0 || pz > pz1) continue;
        Pt c;
        if (!Snap(water.use3, px, pz, NS / 8, &c)) continue;
        bool shore = false;
        const int ci = c.x / kCell, cj = c.z / kCell;
        for (int dj = -16; dj <= 16 && !shore; ++dj)
          for (int di = -16; di <= 16 && !shore; ++di)
            if (land.use1.at(ci + di, cj + dj)) shore = true;
        if (!shore) continue;
        if (!FarFrom(sites, c, NS * 3 / 4)) continue;
        sites.push_back(c);
      }
    FinishNaval(sites);
  }
  void FinishNaval(const std::vector<Pt>& sites) {
    if (need.narea) {
      int n = 0;
      for (const Pt& p : sites) Add("Naval Area", "GenNavalArea", ++n, p);
      navalSites = sites;
    }
  }

  void Run() {
    Masks();
    Use();
    // existing expansion / naval sites are used as they are
    if (!need.exp) expSites = existExp;
    if (!need.narea) navalSites = existNaval;
    if (need.exp) Expansions();
    std::vector<Pt> anchors = starts;
    for (const Pt& p : expSites) anchors.push_back(p);
    const bool waterQualifies = [&] {
      for (uint8_t v : water.use1.v)
        if (v) return true;
      return false;
    }();
    st.waterQual = waterQualifies ? 1 : 0;
    if (need.land) Graph(land, "Land Path Node", "DefaultLand", "GenLandPN", anchors);
    if (need.amph && waterQualifies) Graph(amph, "Amphibious Path Node", "DefaultAmphibious", "GenAmphPN", starts);
    if (need.water && waterQualifies) Graph(water, "Water Path Node", "DefaultWater", "GenWaterPN", std::vector<Pt>());
    if (need.air) AirGraph();
    if (need.dp) {
      static const int a[4][2] = {{70, 70}, {-70, 70}, {-70, -70}, {70, -70}};
      static const int b[2][2] = {{50, 50}, {-50, -50}};
      // starts first, then the expansion sites: one numbering
      std::vector<Pt> have;
      int n = 0;
      for (int pass = 0; pass < 2; ++pass) {
        const std::vector<Pt>& cs = pass == 0 ? starts : expSites;
        const int (*offs)[2] = pass == 0 ? a : b;
        const int no = pass == 0 ? 4 : 2;
        for (const Pt& c : cs)
          for (int k = 0; k < no; ++k) {
            const int x = c.x + offs[k][0], z = c.z + offs[k][1];
            if (x < px0 || x > px1 || z < pz0 || z > pz1) continue;
            Pt p;
            if (!Snap(land.use1, x, z, 10, &p) || !FarFrom(have, p, 30)) continue;
            have.push_back(p);
            Add("Defensive Point", "GenDefensivePoint", ++n, p);
          }
      }
    }
    if (need.rally) {
      static const int a[4][2] = {{40, 0}, {0, 40}, {-40, 0}, {0, -40}};
      static const int b[2][2] = {{36, 0}, {-36, 0}};
      std::vector<Pt> have;
      int n = 0;
      for (int pass = 0; pass < 2; ++pass) {
        const std::vector<Pt>& cs = pass == 0 ? starts : expSites;
        const int (*offs)[2] = pass == 0 ? a : b;
        const int no = pass == 0 ? 4 : 2;
        for (const Pt& c : cs)
          for (int k = 0; k < no; ++k) {
            const int x = c.x + offs[k][0], z = c.z + offs[k][1];
            if (x < px0 || x > px1 || z < pz0 || z > pz1) continue;
            Pt p;
            if (!Snap(land.use1, x, z, 6, &p) || !FarFrom(have, p, 12)) continue;
            have.push_back(p);
            Add("Rally Point", "GenRallyPoint", ++n, p);
          }
      }
    }
    if (waterQualifies && (need.narea || need.ndp || need.nrally)) {
      if (need.narea) Naval();
      if (need.ndp) {
        static const int a[2][2] = {{40, 0}, {-40, 0}};
        Ring("Naval Defensive Point", "GenNavalDP", water.use1, navalSites, a, 2, 4, 12);
      }
      if (need.nrally) {
        static const int a[2][2] = {{0, 30}, {0, -30}};
        Ring("Naval Rally Point", "GenNavalRally", water.use1, navalSites, a, 2, 4, 12);
      }
    }
  }
};

// ---- Lua glue -----------------------------------------------------------------------------------------------------

bool GetNum(lua_State* L, int idx, const char* key, double* v) {
  lua_pushstring(L, key);
  lua_rawget(L, idx);
  const bool ok = lua_type(L, -1) == LUA_TNUMBER;
  if (ok) *v = lua_tonumber(L, -1);
  lua_pop(L, 1);
  return ok;
}

bool GetFlag(lua_State* L, int idx, const char* key) {
  lua_pushstring(L, key);
  lua_rawget(L, idx);
  const bool b = lua_toboolean(L, -1) != 0;
  lua_pop(L, 1);
  return b;
}

// a table of {x, z} pairs (array part) under `key`; positions are rounded to the nearest integer (floor(v + 0.5))
void GetPoints(lua_State* L, int idx, const char* key, std::vector<Pt>* out) {
  lua_pushstring(L, key);
  lua_rawget(L, idx);
  if (lua_istable(L, -1)) {
    const int n = static_cast<int>(luaL_getn(L, -1));
    for (int k = 1; k <= n; ++k) {
      lua_rawgeti(L, -1, k);
      if (lua_istable(L, -1)) {
        lua_rawgeti(L, -1, 1);
        lua_rawgeti(L, -2, 2);
        if (lua_type(L, -2) == LUA_TNUMBER && lua_type(L, -1) == LUA_TNUMBER)
          out->push_back(Pt{static_cast<int>(std::floor(lua_tonumber(L, -2) + 0.5)), static_cast<int>(std::floor(lua_tonumber(L, -1) + 0.5))});
        lua_pop(L, 2);
      }
      lua_pop(L, 1);
    }
  }
  lua_pop(L, 1);
}

uint64_t Fnv(uint64_t h, const std::string& s) {
  for (unsigned char c : s) {
    h ^= c;
    h *= 1099511628211ull;
  }
  return h;
}

// Remastered.GenerateMarkers{ starts = {{x, z}, ...}, mass = {...}, hydro = {...}, playable = {x0, z0, x1, z1} (optional), exp = {...} (the map's own expansion
// areas), naval = {...} (its own naval areas), need = { Land = true, ... } } -> array of markers
// { name, type, graph, x, y, z, adj = "name name ..." }, then n (count), hash, ms as the fields n, hash, ms of a second
// result table.
int l_GenerateMarkers(lua_State* L) {
  luaL_checktype(L, 1, LUA_TTABLE);
  const auto t0 = std::chrono::steady_clock::now();
  Sim* sim = Sim::From(L);
  const TerrainMap* map = sim->map();
  Gen g;
  if (!map) {
    lua_newtable(L);
    lua_newtable(L);
    return 2;
  }
  g.map = map;
  g.W = map->width();
  g.H = map->height();
  g.px0 = sim->playableRect[0];
  g.pz0 = sim->playableRect[1];
  g.px1 = sim->playableRect[2];
  g.pz1 = sim->playableRect[3];
  // the rectangle the map's script will make the playable area (the input's `playable` = {x0, z0, x1, z1}, from the map's
  // AREA_1; the script's SetPlayableArea runs after the AIs are made, so the sim still has the whole map): rounded to
  // integers, clipped to the map; unusable values keep the sim's rectangle
  {
    lua_pushstring(L, "playable");
    lua_rawget(L, 1);
    if (lua_istable(L, -1) && luaL_getn(L, -1) >= 4) {
      int v[4];
      bool ok = true;
      for (int k = 0; k < 4; ++k) {
        lua_rawgeti(L, -1, k + 1);
        if (lua_type(L, -1) == LUA_TNUMBER) v[k] = static_cast<int>(std::floor(lua_tonumber(L, -1) + 0.5));
        else ok = false;
        lua_pop(L, 1);
      }
      if (ok) {
        v[0] = std::max(0, std::min(g.W, v[0]));
        v[2] = std::max(0, std::min(g.W, v[2]));
        v[1] = std::max(0, std::min(g.H, v[1]));
        v[3] = std::max(0, std::min(g.H, v[3]));
        if (v[2] > v[0] && v[3] > v[1]) {
          g.px0 = v[0];
          g.pz0 = v[1];
          g.px1 = v[2];
          g.pz1 = v[3];
        }
      }
    }
    lua_pop(L, 1);
  }
  if (!(g.px1 > g.px0 && g.pz1 > g.pz0)) {
    g.px0 = 0;
    g.pz0 = 0;
    g.px1 = g.W;
    g.pz1 = g.H;
  }
  g.hasWater = map->hasWater;
  g.waterRaw = static_cast<double>(map->waterElevation) * 128.0;
  GetPoints(L, 1, "starts", &g.starts);
  GetPoints(L, 1, "mass", &g.mass);
  GetPoints(L, 1, "hydro", &g.hydro);
  GetPoints(L, 1, "exp", &g.existExp);
  GetPoints(L, 1, "naval", &g.existNaval);
  lua_pushstring(L, "need");
  lua_rawget(L, 1);
  if (lua_istable(L, -1)) {
    const int t = lua_gettop(L);
    g.need.land = GetFlag(L, t, "Land");
    g.need.amph = GetFlag(L, t, "Amphibious");
    g.need.water = GetFlag(L, t, "Water");
    g.need.air = GetFlag(L, t, "Air");
    g.need.exp = GetFlag(L, t, "Expansion");
    g.need.dp = GetFlag(L, t, "Defensive");
    g.need.rally = GetFlag(L, t, "Rally");
    g.need.narea = GetFlag(L, t, "NavalArea");
    g.need.ndp = GetFlag(L, t, "NavalDefensive");
    g.need.nrally = GetFlag(L, t, "NavalRally");
  }
  lua_pop(L, 1);
  // the lattice spacing: 64 units, doubled while the map would hold more than 1536 lattice points
  g.S = 64;
  while (static_cast<long long>(g.W) * g.H / (static_cast<long long>(g.S) * g.S) > 1536) g.S *= 2;
  {
    const long long area = static_cast<long long>(g.W) * g.H;
    g.capExp = static_cast<int>(std::max<long long>(8, std::min<long long>(40, area / (180 * 180))));
  }
  g.Run();
  uint64_t hash = 1469598103934665603ull;
  lua_newtable(L);
  int n = 0;
  for (const Marker& m : g.out) {
    lua_newtable(L);
    auto setS = [&](const char* k, const std::string& v) {
      lua_pushstring(L, k);
      lua_pushstring(L, v.c_str());
      lua_rawset(L, -3);
    };
    auto setN = [&](const char* k, double v) {
      lua_pushstring(L, k);
      lua_pushnumber(L, v);
      lua_rawset(L, -3);
    };
    setS("name", m.name);
    setS("type", m.type);
    if (m.path) setS("graph", m.graph);
    setN("x", m.x);
    setN("y", m.raw / 128.0);
    setN("z", m.z);
    std::string adj;
    for (size_t k = 0; k < m.adj.size(); ++k) {
      if (k) adj += ' ';
      adj += g.out[m.adj[k]].name;
    }
    if (m.path) setS("adj", adj);
    hash = Fnv(hash, m.name + "|" + m.type + "|" + std::to_string(m.x) + "|" + std::to_string(m.raw) + "|" + std::to_string(m.z) + "|" + adj + "\n");
    lua_rawseti(L, -2, ++n);
  }
  const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
  lua_newtable(L);
  lua_pushstring(L, "n");
  lua_pushnumber(L, n);
  lua_rawset(L, -3);
  char hb[32];
  std::snprintf(hb, sizeof hb, "%016llx", static_cast<unsigned long long>(hash));
  lua_pushstring(L, "hash");
  lua_pushstring(L, hb);
  lua_rawset(L, -3);
  lua_pushstring(L, "ms");
  lua_pushnumber(L, ms);
  lua_rawset(L, -3);
  lua_pushstring(L, "step");
  lua_pushnumber(L, g.S);
  lua_rawset(L, -3);
  lua_pushstring(L, "landCells");
  lua_pushnumber(L, g.st.landCells);
  lua_rawset(L, -3);
  lua_pushstring(L, "waterCells");
  lua_pushnumber(L, g.st.waterCells);
  lua_rawset(L, -3);
  Logf(LogLevel::Info, "LOUD markers: generated %d markers on a %dx%d map in %.1f ms (hash %s); playable %d,%d to %d,%d; lattice %d, land cells %d, water cells %d, mass clusters %d (%d with room)",
       n, g.W, g.H, ms, hb, g.px0, g.pz0, g.px1, g.pz1, g.S, g.st.landCells, g.st.waterCells, g.st.clusters, g.st.clustersSnapped);
  for (const auto& gr : g.st.graphs)
    Logf(LogLevel::Info, "LOUD markers: %s: %d nodes, %d links, %d separate pieces; %d of %d starts on a node, in %d pieces", gr.name, gr.nodes, gr.edges,
         gr.comps, gr.startsIn, static_cast<int>(g.starts.size()), gr.startComps);
  return 2;
}

}  // namespace

void RegisterMarkerGen(lua_State* L) {
  lua_pushstring(L, "Remastered");
  lua_rawget(L, LUA_GLOBALSINDEX);
  if (lua_istable(L, -1)) {
    lua_pushstring(L, "GenerateMarkers");
    lua_pushcfunction(L, l_GenerateMarkers);
    lua_rawset(L, -3);
  }
  lua_pop(L, 1);
}

}  // namespace moho
