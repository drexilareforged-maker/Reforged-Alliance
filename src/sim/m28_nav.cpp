// M28AI's navigation mesh made in C++ (TODO 308): Remastered.M28NavGrids and Remastered.M28NavSections (and, further
// down, the labels M28NavUtils.lua reads from it: M28Labels; MOHO64_NO_M28_NAV=1: all of it by M28's Lua), which
// mods/M28AI-Reforged/lua/AI/LOUD/M28NavGenerator.lua calls. They do what that file's GenerateCompressionGrids +
// GenerateGraphs and ComputeTreeInformation do, and leave the same tables behind; the Lua code stays in the file for
// an engine without them, and as the check (MOHO64_VERIFY_M28=1 below).
//
// That Lua file is the navigational mesh generator by Willem 'Jip' Wijnia, as it is part of M28AI by maudlin27; this
// file follows it step by step. Its notice, as the file carries it, which applies to this file too:
//
//   Copyright (c) 2022  Willem 'Jip' Wijnia
//
//   Permission is hereby granted, free of charge, to any person obtaining a copy
//   of this software and associated documentation files (the "Software"), to deal
//   in the Software without restriction, including without limitation the rights
//   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//   copies of the Software, and to permit persons to whom the Software is
//   furnished to do so, subject to the following conditions:
//
//   The above copyright notice and this permission notice shall be included in all
//   copies or substantial portions of the Software.
//
//   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
//   SOFTWARE.
//
// "The same tables" is meant to the last detail, because every PC of a game must go on alike and because an old and a
// new game are compared bit by bit:
//   - every number is the VM's (lua_Number is float; the same operations in the same order; -ffp-contract=off);
//   - every table gets its keys in the Lua's order, so that lua_next walks it in the same order;
//   - tables hash as keys by their serial (third_party/lua/lobject.h), so every object has the serial the Lua would
//     have given it: what the Lua makes and drops (its caches, its stacks, its closures) is counted
//     (lua_gpg_skipserials) at the place where it would be made;
//   - what looks like a slip in the Lua is done as the Lua does it (marked "as the Lua" below).
// No clock, no random, no threads.
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

#include "core/log.h"
#include "script/lua.hpp"
#include "sim/sim.h"
#include "sim/terrain.h"

namespace moho {

namespace {

using Num = lua_Number;
constexpr int kPerAxis = 16;                  // LabelCompressionTreesPerAxis
constexpr Num kMaxHeightDifference = 0.75f;   // MaxHeightDifference
constexpr Num kMaxWaterDepthAmphibious = 25;  // MaxWaterDepthAmphibious
constexpr Num kMinWaterDepthNaval = 1.5f;     // MinWaterDepthNaval

enum Layer { kLand, kWater, kHover, kAmphibious, kAir, kLayers };
const char* const kLayerName[kLayers] = {"Land", "Water", "Hover", "Amphibious", "Air"};

struct Leaf {
  Num px = 0, pz = 0, size = 0;
  Num label = 0;
  int tree = 0;                 // z * 16 + x
  const void* table = nullptr;  // the Lua table (NavLeaves holds it)
  int first = 0, count = 0;     // its neighbours in Grid::links
};
struct Tree {
  // what the Lua tree holds at 1..n: a leaf (index >= 0) or the place of its four children (-place)
  std::vector<int> at;
  const void* table = nullptr;
};
struct Grid {
  Tree tree[kPerAxis * kPerAxis];
  std::vector<Leaf> leaves;  // in the order they are made: identifier = firstId + index
  std::vector<int> links;    // neighbours, as indices of leaves
  Num pathable = 0, unpathable = 0, subdivisions = 0, neighbours = 0;
};

// t[key] = the number (t at `t`, absolute)
void SetNum(lua_State* L, int t, const char* key, Num v) {
  lua_pushstring(L, key);
  lua_pushnumber(L, v);
  lua_rawset(L, t);
}

// t[key] = t[key] + v
void AddNum(lua_State* L, int t, const char* key, Num v) {
  lua_pushstring(L, key);
  lua_pushstring(L, key);
  lua_rawget(L, t);
  const Num old = lua_tonumber(L, -1);
  lua_pop(L, 1);
  lua_pushnumber(L, old + v);
  lua_rawset(L, t);
}

// Pushes {x, y, z}, as the VM makes the constructor.
void PushVector(lua_State* L, Num x, Num y, Num z) {
  lua_newtablesized(L, 3, 0);
  lua_gpg_setnum3(L, -1, x, y, z);
}

// ---- the first part: GenerateCompressionGrids and GenerateGraphs ----

struct Maker {
  lua_State* L = nullptr;
  // stack slots
  int grids = 0, navTrees = 0, navLeaves = 0, navLabels = 0, layerData = 0, treeClass = 0, warn = 0, terrainType = 0;
  int trees[kLayers] = {};    // NavGrids[layer].Trees
  int layerRow[kLayers] = {};  // NavLayerData[layer]
  int size = 0;                // a tree's cells a side
  Num threshold = 0;
  bool water = false;
  int cellId = 0, treeId = 0, labelId = 0;
  int firstId = 0;             // (the first leaf's identifier)
  Grid grid[kLayers];
  std::vector<std::pair<int, int>> byId;  // identifier - firstId: layer, index

  // the map's cells, row by row (n = 16 * size a side)
  int n = 0;
  std::vector<float> depth;      // daCache: the average depth
  std::vector<uint8_t> level;    // pCache: no edge of the cell is too steep
  std::vector<uint8_t> inside;   // the cell lies in the playable area
  std::vector<uint8_t> open;     // bCache: inside, and its ground does not block

  void ReadHeights(const TerrainMap& m) {
    n = kPerAxis * size;
    const int w = n + 1;
    std::vector<float> t(static_cast<size_t>(w) * w), d(static_cast<size_t>(w) * w);
    for (int z = 0; z < w; ++z)
      for (int x = 0; x < w; ++x) {
        const Num terrain = m.TerrainHeight(static_cast<float>(x), static_cast<float>(z));
        const Num surface = m.SurfaceHeight(static_cast<float>(x), static_cast<float>(z));
        t[static_cast<size_t>(z) * w + x] = terrain;
        d[static_cast<size_t>(z) * w + x] = surface - terrain;
      }
    depth.resize(static_cast<size_t>(n) * n);
    level.resize(static_cast<size_t>(n) * n);
    for (int z = 0; z < n; ++z)
      for (int x = 0; x < n; ++x) {
        const size_t a = static_cast<size_t>(z) * w + x, b = a + w;
        const auto flat = [&](size_t p, size_t q) { return std::fabs(t[p] - t[q]) < kMaxHeightDifference; };
        const size_t c = static_cast<size_t>(z) * n + x;
        level[c] = flat(a, a + 1) && flat(a, b) && flat(b, b + 1) && flat(a + 1, b + 1);
        depth[c] = (d[a] + d[b] + d[a + 1] + d[b + 1]) * 0.25f;
      }
  }

  int MakeLeaf(Grid& g, int layer, int tree, int treeSlot, int place, Num bx, Num bz, Num ox, Num oz, Num s, Num label) {
    if (label >= 0) g.pathable += 1;
    else g.unpathable += 1;
    const int id = ++cellId;
    Leaf f;
    f.px = bx + ox + 0.5f * s;
    f.pz = bz + oz + 0.5f * s;
    f.size = s;
    f.label = label;
    f.tree = tree;
    lua_newtablesized(L, 0, 3);  // { Root, Identifier, Size, Label, px, pz }: 6 names, 8 places
    const int t = lua_gettop(L);
    lua_pushstring(L, "Root");
    lua_pushvalue(L, treeSlot);
    lua_rawset(L, t);
    SetNum(L, t, "Identifier", static_cast<Num>(id));
    SetNum(L, t, "Size", f.size);
    SetNum(L, t, "Label", f.label);
    SetNum(L, t, "px", f.px);
    SetNum(L, t, "pz", f.pz);
    f.table = lua_topointer(L, t);
    lua_pushvalue(L, t);
    lua_rawseti(L, navLeaves, id);
    lua_rawseti(L, treeSlot, place);
    const int index = static_cast<int>(g.leaves.size());
    g.leaves.push_back(f);
    byId.emplace_back(layer, index);
    std::vector<int>& at = g.tree[tree].at;
    if (static_cast<int>(at.size()) < place) at.resize(place);
    at[place - 1] = index;
    return index;
  }

  // CompressedLabelTree(): leaves the tree on the stack.
  int NewTree(Grid& g, int tree) {
    lua_newtable(L);
    const int t = lua_gettop(L);
    lua_pushvalue(L, treeClass);
    lua_setmetatable(L, t);
    const int id = ++treeId;
    SetNum(L, t, "Identifier", static_cast<Num>(id));
    lua_pushvalue(L, t);
    lua_rawseti(L, navTrees, id);
    g.tree[tree].table = lua_topointer(L, t);
    return t;
  }

  // NavGrid.AddTree
  void AddTree(int layer, int z, int x, int t, const TerrainMap& m) {
    lua_rawgeti(L, trees[layer], z);
    lua_pushvalue(L, t);
    lua_rawseti(L, -2, x);
    lua_pop(L, 1);
    const Num cx = (static_cast<Num>(x) + 0.5f) * static_cast<Num>(size);
    const Num cz = (static_cast<Num>(z) + 0.5f) * static_cast<Num>(size);
    lua_pushstring(L, "Center");
    PushVector(L, cx, m.SurfaceHeight(cx, cz), cz);
    lua_rawset(L, t);
  }

  // One layer's tree over the cells `rc` (0 or -1, size * size): Flatten or Compress.
  void FillTree(int layer, int tree, int t, int bx, int bz, const std::vector<int8_t>& rc, bool allBlocked, bool allPathable, Num limit) {
    Grid& g = grid[layer];
    const Num fx = static_cast<Num>(bx), fz = static_cast<Num>(bz);
    if (allPathable || allBlocked) {
      MakeLeaf(g, layer, tree, t, 1, fx, fz, 0, 0, static_cast<Num>(size), allPathable ? 0.0f : -1.0f);
      return;
    }
    lua_gpg_skipserials(L, 4);  // (cox, coz, csize, cindex)
    struct Item {
      int x, z, s, place;
    };
    std::vector<Item> stack{{0, 0, size, 1}};
    int next = 2;
    const auto uniform = [&](int x, int z, int s, Num* value) {
      const int8_t v = rc[static_cast<size_t>(z) * size + x];
      for (int lz = z; lz < z + s; ++lz)
        for (int lx = x; lx < x + s; ++lx)
          if (rc[static_cast<size_t>(lz) * size + lx] != v) {
            *value = -2;
            return false;
          }
      *value = v;
      return true;
    };
    while (!stack.empty()) {
      const Item it = stack.back();
      stack.pop_back();
      const int h = it.s / 2;
      const int qx[4] = {it.x, it.x + h, it.x, it.x + h}, qz[4] = {it.z, it.z, it.z + h, it.z + h};
      Num label[4];
      bool same[4];
      for (int q = 0; q < 4; ++q) same[q] = uniform(qx[q], qz[q], h, &label[q]);
      if (same[0] && same[1] && same[2] && same[3] && label[0] == label[1] && label[0] == label[2] && label[0] == label[3]) {
        MakeLeaf(g, layer, tree, t, it.place, fx, fz, static_cast<Num>(it.x), static_cast<Num>(it.z), static_cast<Num>(it.s), label[0]);
        continue;
      }
      lua_pushnumber(L, static_cast<Num>(next));
      lua_rawseti(L, t, it.place);
      std::vector<int>& at = g.tree[tree].at;
      if (static_cast<int>(at.size()) < it.place) at.resize(it.place);
      at[it.place - 1] = -next;
      for (int q = 0; q < 4; ++q) {
        const Num hs = static_cast<Num>(h);
        if (same[q] || hs <= limit)
          MakeLeaf(g, layer, tree, t, next + q, fx, fz, static_cast<Num>(qx[q]), static_cast<Num>(qz[q]), hs, same[q] ? label[q] : -1.0f);
        else
          stack.push_back({qx[q], qz[q], h, next + q});
      }
      next += 4;
      g.subdivisions += 1;
    }
  }

  void MakeGrids(const TerrainMap& m, Num tlx, Num tlz, Num brx, Num brz) {
    ReadHeights(m);
    inside.assign(static_cast<size_t>(n) * n, 0);
    open.assign(static_cast<size_t>(n) * n, 0);
    signed char blocks[256];
    std::memset(blocks, -1, sizeof blocks);
    // InitCaches: 8 tables, 4 rows for each of size + 1, 4 for each of size
    lua_gpg_skipserials(L, 8u + 4u * static_cast<unsigned>(size + 1) + 4u * static_cast<unsigned>(size));
    std::vector<int8_t> rc(static_cast<size_t>(size) * size);
    const int base = lua_gettop(L);
    for (int z = 0; z < kPerAxis; ++z)
      for (int x = 0; x < kPerAxis; ++x) {
        const int bx = x * size, bz = z * size, tree = z * kPerAxis + x;
        // the air: one leaf
        int t = NewTree(grid[kAir], tree);
        MakeLeaf(grid[kAir], kAir, tree, t, 1, static_cast<Num>(bx), static_cast<Num>(bz), 0, 0, static_cast<Num>(size), 0);
        AddTree(kAir, z, x, t, m);
        lua_settop(L, base);
        // PopulateCaches' last part (the ground's kinds are asked for here, not before: the first question loads
        // their list, and that makes objects)
        for (int cz = bz; cz < bz + size; ++cz)
          for (int cx = bx; cx < bx + size; ++cx) {
            const Num ax = static_cast<Num>(cx + 1), az = static_cast<Num>(cz + 1);
            if (!(tlx <= ax && brx >= ax && tlz <= az && brz >= az)) continue;
            const uint8_t kind = m.TerrainType(cx + 1, cz + 1);
            if (blocks[kind] < 0) {
              lua_pushvalue(L, terrainType);
              lua_pushnumber(L, ax);
              lua_pushnumber(L, az);
              lua_call(L, 2, 1);
              lua_pushstring(L, "Blocking");
              lua_gettable(L, -2);
              blocks[kind] = lua_toboolean(L, -1) ? 1 : 0;
              lua_settop(L, base);
            }
            open[static_cast<size_t>(cz) * n + cx] = !blocks[kind];
          }
        for (int layer : {kLand, kWater, kHover, kAmphibious}) {
          if (!water && (layer == kHover || layer == kAmphibious)) continue;
          t = NewTree(grid[layer], tree);
          AddTree(layer, z, x, t, m);
          bool allBlocked = true, allPathable = true;
          for (int cz = 0; cz < size; ++cz)
            for (int cx = 0; cx < size; ++cx) {
              const size_t c = static_cast<size_t>(bz + cz) * n + (bx + cx);
              const Num d = depth[c];
              bool go = open[c] != 0;
              switch (layer) {
                case kLand: go = go && d <= 0 && level[c]; break;
                case kWater: go = go && d >= kMinWaterDepthNaval; break;
                case kHover: go = go && (d >= 1 || level[c]); break;
                default: go = go && d <= kMaxWaterDepthAmphibious && level[c]; break;
              }
              rc[static_cast<size_t>(cz) * size + cx] = go ? 0 : -1;
              if (go) allBlocked = false;
              else allPathable = false;
            }
          FillTree(layer, tree, t, bx, bz, rc, allBlocked, allPathable, layer == kWater ? 2 * threshold : threshold);
          lua_settop(L, base);
        }
      }
  }

  // NavGrid.FindLeafXZ and the tree's
  int Find(const Grid& g, Num x, Num z) const {
    if (!(x > 0 && z > 0)) return -1;
    const Num s = static_cast<Num>(size);
    const int bx = static_cast<int>(std::floor(x / s)), bz = static_cast<int>(std::floor(z / s));
    if (bx >= kPerAxis || bz >= kPerAxis) return -1;
    const std::vector<int>& at = g.tree[bz * kPerAxis + bx].at;
    Num iox = 0, ioz = 0, hc = s;
    const Num lx = x - static_cast<Num>(bx) * s, lz = z - static_cast<Num>(bz) * s;
    int v = at[0];
    while (v < 0) {
      hc = 0.5f * hc;
      const Num hx = iox + hc, hz = ioz + hc;
      int place = -v;
      if (!(lz < hz)) place += 2, ioz = hz;
      if (!(lx < hx)) place += 1, iox = hx;
      v = at[place - 1];
    }
    return v;
  }

  void MakeNeighbours(int layer) {
    Grid& g = grid[layer];
    std::vector<int> seen(g.leaves.size(), -1);
    for (int tree = 0; tree < kPerAxis * kPerAxis; ++tree)
      for (const int index : g.tree[tree].at) {
        if (index < 0) continue;
        const Num px = g.leaves[index].px, pz = g.leaves[index].pz, size = g.leaves[index].size;
        const Num x1 = px - 0.5f * size, z1 = pz - 0.5f * size, x2 = px + 0.5f * size, z2 = pz + 0.5f * size;
        const Num x1Out = x1 - 0.5f, z1Out = z1 - 0.5f, x2Out = x2 + 0.5f, z2Out = z2 + 0.5f;
        const int first = static_cast<int>(g.links.size());
        // one side: the loop's variable jumps over the neighbour found, wherever that one began (as the Lua)
        const auto side = [&](Num from, Num to, auto find) {
          for (Num k = from; k <= to; k = k + 1) {
            const int other = find(k + 0.5f);
            if (other < 0) break;
            k = k + g.leaves[other].size - 1;
            if (seen[other] != index) {
              seen[other] = index;
              g.links.push_back(other);
            }
          }
        };
        side(x1, x2 - 1, [&](Num x) { return Find(g, x, z1Out); });
        side(x1, x2 - 1, [&](Num x) { return Find(g, x, z2Out); });
        side(z1, z2 - 1, [&](Num z) { return Find(g, x1Out, z); });
        side(z1, z2 - 1, [&](Num z) { return Find(g, x2Out, z); });
        // a corner counts if one of the two cells beside it is open; it is not looked up among those seen (as the Lua)
        const auto corner = [&](Num x, Num z, Num ax, Num bz) {
          const int other = Find(g, x, z);
          if (other < 0) return;
          const int a = Find(g, ax, z), b = Find(g, x, bz);
          if (a >= 0 && b >= 0 && (g.leaves[a].label == 0 || g.leaves[b].label == 0)) g.links.push_back(other);
        };
        corner(x1Out, z1Out, x1Out + 1, z1Out + 1);
        corner(x2Out, z1Out, x2Out - 1, z1Out + 1);
        corner(x1Out, z2Out, x1Out + 1, z2Out - 1);
        corner(x2Out, z2Out, x2Out - 1, z2Out - 1);

        Leaf& leaf = g.leaves[index];
        leaf.first = first;
        leaf.count = static_cast<int>(g.links.size()) - first;
        g.neighbours = g.neighbours + static_cast<Num>(leaf.count);
        if (leaf.count == 0) continue;
        lua_gpg_pushgc(L, leaf.table, LUA_TTABLE);
        const int t = lua_gettop(L);
        for (int i = 0; i < leaf.count; ++i) {
          lua_pushnumber(L, static_cast<Num>(Id(layer, g.links[first + i])));
          lua_rawseti(L, t, i + 1);
        }
        luaL_setn(L, t, leaf.count);  // (table.insert's length)
        lua_pop(L, 1);
      }
  }

  std::vector<int> ids[kLayers];  // a layer's leaves: their identifiers
  int Id(int layer, int index) const { return ids[layer][index]; }

  void MakeLabels(int layer) {
    Grid& g = grid[layer];
    const int start = labelId;
    lua_gpg_skipserials(L, 1);  // (the stack)
    std::vector<int> stack;
    std::vector<Num> before(g.leaves.size());
    for (size_t i = 0; i < g.leaves.size(); ++i) before[i] = g.leaves[i].label;
    for (int tree = 0; tree < kPerAxis * kPerAxis; ++tree)
      for (const int index : g.tree[tree].at) {
        if (index < 0 || g.leaves[index].label != 0) continue;
        const int id = ++labelId;
        const Num label = static_cast<Num>(id);
        lua_newtablesized(L, 0, 3);  // the label's table: 7 names, 8 places
        const int t = lua_gettop(L);
        SetNum(L, t, "Area", 0);
        lua_pushstring(L, "Node");
        lua_gpg_pushgc(L, g.leaves[index].table, LUA_TTABLE);
        lua_rawset(L, t);
        lua_pushstring(L, "Layer");
        lua_pushstring(L, kLayerName[layer]);
        lua_rawset(L, t);
        SetNum(L, t, "NumberOfExtractors", 0);
        SetNum(L, t, "NumberOfHydrocarbons", 0);
        lua_pushstring(L, "ExtractorMarkers");
        lua_newtable(L);
        lua_rawset(L, t);
        lua_pushstring(L, "HydrocarbonMarkers");
        lua_newtable(L);
        lua_rawset(L, t);
        lua_pushvalue(L, t);
        lua_rawseti(L, navLabels, id);
        // (as the Lua: the tree gets the label here, the first leaf only when a neighbour hands it back)
        lua_gpg_pushgc(L, g.tree[tree].table, LUA_TTABLE);
        SetNum(L, lua_gettop(L), "Label", label);
        lua_pop(L, 1);
        const auto areaOf = [&](int i) { return (0.01f * g.leaves[i].size) * (0.01f * g.leaves[i].size); };
        Num area = 0 + areaOf(index);
        stack.clear();
        for (int k = 0; k < g.leaves[index].count; ++k) {
          const int other = g.links[g.leaves[index].first + k];
          if (g.leaves[other].label == 0) stack.push_back(other);
          if (g.leaves[other].label > 0) {
            lua_pushvalue(L, warn);
            lua_pushstring(L, "Something fishy happened");
            lua_call(L, 1, 0);
          }
        }
        while (!stack.empty()) {  // (a leaf can be in the stack more than once, and its area counts each time: as the Lua)
          const int other = stack.back();
          stack.pop_back();
          g.leaves[other].label = label;
          area = area + areaOf(other);
          for (int k = 0; k < g.leaves[other].count; ++k) {
            const int next = g.links[g.leaves[other].first + k];
            if (g.leaves[next].label == 0) stack.push_back(next);
          }
        }
        SetNum(L, t, "Area", area);
        lua_settop(L, t - 1);
      }
    for (size_t i = 0; i < g.leaves.size(); ++i) {
      if (g.leaves[i].label == before[i]) continue;
      lua_gpg_pushgc(L, g.leaves[i].table, LUA_TTABLE);
      SetNum(L, lua_gettop(L), "Label", g.leaves[i].label);
      lua_pop(L, 1);
    }
    SetNum(L, layerRow[layer], "Labels", static_cast<Num>(labelId - start));
  }
};

bool Off() {
  static const bool off = [] {
    const char* v = std::getenv("MOHO64_NO_M28_NAV");
    return v && v[0] == '1';
  }();
  return off;
}

// The playable rect as PopulateCaches takes it. False: not the shape it expects.
bool PlayableRect(lua_State* L, Num r[4], Num* sizeX) {
  const int top = lua_gettop(L);
  bool ok = false, have = false;
  lua_pushstring(L, "ScenarioInfo");
  lua_rawget(L, LUA_GLOBALSINDEX);
  const int info = lua_gettop(L);
  if (lua_istable(L, info)) {
    lua_getfield(L, info, "size");
    if (lua_istable(L, -1)) {
      lua_rawgeti(L, -1, 1);
      lua_rawgeti(L, -2, 2);
      if (lua_type(L, -1) == LUA_TNUMBER && lua_type(L, -2) == LUA_TNUMBER) {
        r[0] = r[1] = 0;
        r[2] = lua_tonumber(L, -2);
        r[3] = lua_tonumber(L, -1);
        *sizeX = r[2];
        ok = true;
      }
    }
    lua_settop(L, info);
    lua_getfield(L, info, "type");
    const char* type = lua_type(L, -1) == LUA_TSTRING ? lua_tostring(L, -1) : "";
    const bool skirmish = std::strcmp(type, "skirmish") == 0;
    lua_getfield(L, info, "MapData");
    if (skirmish && lua_istable(L, -1)) {
      lua_getfield(L, -1, "PlayableRect");
      if (lua_istable(L, -1)) {
        const int rect = lua_gettop(L);
        have = true;
        for (int i = 0; i < 4; ++i) {
          lua_rawgeti(L, rect, i + 1);
          if (lua_type(L, -1) != LUA_TNUMBER) ok = false;
          else r[i] = lua_tonumber(L, -1);
        }
      } else if (lua_toboolean(L, -1)) {
        ok = false;
      }
    }
  }
  (void)have;
  lua_settop(L, top);
  return ok;
}

// cells, trees, labels = Remastered.M28NavGrids(NavGrids, NavTrees, NavLeaves, NavLabels, NavLayerData,
//   CompressedLabelTree, treeSize, threshold, mapHasWater, CellIdentifier, TreeIdentifier, LabelIdentifier, WARN)
// The three identifiers as they stand afterwards. Nothing at all, and nothing done, where it does not know the case (a
// tree's size that is no power of 2, no map, tables of another shape): the caller then runs its Lua.
int l_M28NavGrids(lua_State* L) {
  if (Off() || lua_gettop(L) != 13) return 0;
  for (int i = 1; i <= 6; ++i)
    if (!lua_istable(L, i)) return 0;
  for (int i : {7, 8, 10, 11, 12})
    if (lua_type(L, i) != LUA_TNUMBER) return 0;
  if (!lua_isfunction(L, 13)) return 0;
  const TerrainMap* map = Sim::From(L)->map();
  const Num size = lua_tonumber(L, 7);
  if (!map || size < 2 || size > 512 || size != std::floor(size) || (static_cast<int>(size) & (static_cast<int>(size) - 1)) != 0) return 0;
  Num rect[4], sizeX;
  if (!PlayableRect(L, rect, &sizeX)) return 0;
  lua_checkstack(L, 60);
  Maker m;
  m.L = L;
  m.grids = 1, m.navTrees = 2, m.navLeaves = 3, m.navLabels = 4, m.layerData = 5, m.treeClass = 6, m.warn = 13;
  m.size = static_cast<int>(size);
  m.threshold = lua_tonumber(L, 8);
  m.water = lua_toboolean(L, 9) != 0;
  m.cellId = static_cast<int>(lua_tonumber(L, 10));
  m.treeId = static_cast<int>(lua_tonumber(L, 11));
  m.labelId = static_cast<int>(lua_tonumber(L, 12));
  m.firstId = m.cellId + 1;
  if (!(m.threshold >= 1)) return 0;
  lua_pushstring(L, "GetTerrainType");
  lua_rawget(L, LUA_GLOBALSINDEX);
  if (!lua_isfunction(L, -1)) return 0;
  m.terrainType = lua_gettop(L);
  for (int layer = 0; layer < kLayers; ++layer) {
    lua_pushstring(L, kLayerName[layer]);
    lua_rawget(L, m.grids);
    if (!lua_istable(L, -1)) return 0;
    lua_pushstring(L, "Trees");
    lua_rawget(L, -2);
    if (!lua_istable(L, -1)) return 0;
    m.trees[layer] = lua_gettop(L);
    for (int z = 0; z < kPerAxis; ++z) {
      lua_rawgeti(L, m.trees[layer], z);
      if (!lua_istable(L, -1)) return 0;
      lua_pop(L, 1);
    }
    lua_pushstring(L, kLayerName[layer]);
    lua_rawget(L, m.layerData);
    if (!lua_istable(L, -1)) return 0;
    m.layerRow[layer] = lua_gettop(L);
  }
  m.MakeGrids(*map, rect[0], rect[1], rect[2], rect[3]);
  for (int layer = 0; layer < kLayers; ++layer) m.ids[layer].resize(m.grid[layer].leaves.size());
  for (size_t i = 0; i < m.byId.size(); ++i) m.ids[m.byId[i].first][m.byId[i].second] = m.firstId + static_cast<int>(i);
  for (int layer : {kAir, kLand, kWater, kHover, kAmphibious}) {
    if (!m.water && (layer == kHover || layer == kAmphibious)) continue;
    m.MakeNeighbours(layer);
    m.MakeLabels(layer);
    AddNum(L, m.layerRow[layer], "PathableLeafs", m.grid[layer].pathable);
    AddNum(L, m.layerRow[layer], "UnpathableLeafs", m.grid[layer].unpathable);
    AddNum(L, m.layerRow[layer], "Subdivisions", m.grid[layer].subdivisions);
    AddNum(L, m.layerRow[layer], "Neighbors", m.grid[layer].neighbours);
  }
  lua_pushnumber(L, static_cast<Num>(m.cellId));
  lua_pushnumber(L, static_cast<Num>(m.treeId));
  lua_pushnumber(L, static_cast<Num>(m.labelId));
  return 3;
}

// ---- the second part: ComputeTreeInformation ----

// table.sort's quicksort (third_party/lua/ltablib.c auxsort) with SortLeaves' `a.Size > b.Size': equal sizes end in the
// order that routine leaves them in. a[1..] as the Lua table.
void SortLeaves(std::vector<int>& a, int l, int u, const std::vector<Leaf>& leaves) {
  const auto before = [&](int p, int q) { return leaves[p].size > leaves[q].size; };
  while (l < u) {
    int i, j;
    if (before(a[u], a[l])) std::swap(a[l], a[u]);
    if (u - l == 1) break;
    i = (l + u) / 2;
    if (before(a[i], a[l])) std::swap(a[i], a[l]);
    else if (before(a[u], a[i])) std::swap(a[i], a[u]);
    if (u - l == 2) break;
    const int pivot = a[i];
    std::swap(a[i], a[u - 1]);
    i = l, j = u - 1;
    for (;;) {
      while (before(a[++i], pivot)) {
      }
      while (before(pivot, a[--j])) {
      }
      if (j < i) break;
      std::swap(a[i], a[j]);
    }
    std::swap(a[u - 1], a[i]);
    if (i - l < u - i) {
      j = l, i = i - 1, l = i + 2;
    } else {
      j = i + 1, i = u, u = j - 2;
    }
    SortLeaves(a, j, i, leaves);
  }
}

struct Section {
  int id = 0;
  const void* table = nullptr;
  Num area = 0;
};

// {leaf} and then table.insert for the others: leaves the list on the stack.
void PushLeafList(lua_State* L, const std::vector<int>& list, const std::vector<Leaf>& leaves) {  // (list[0] unused)
  lua_newtablesized(L, 1, 0);
  const int t = lua_gettop(L);
  const int count = static_cast<int>(list.size()) - 1;
  for (int i = 1; i <= count; ++i) {
    lua_gpg_pushgc(L, leaves[list[i]].table, LUA_TTABLE);
    lua_rawseti(L, t, i);
  }
  if (count > 1) luaL_setn(L, t, count);
}

// sections = Remastered.M28NavSections(NavGrids, NavLeaves, NavSections, SectionIdentifier, mapHasWater, table.unhash)
// The section identifier as it stands afterwards; nothing, and nothing done, where the tables have another shape.
// table.unhash must be the port's own (KeysOfTrue in reforged/compat.lua, known by its environment): its work (the keys
// whose value is true, in lua_next's order, put in with table.insert) is done here.
int l_M28NavSections(lua_State* L) {
  if (Off() || lua_gettop(L) != 6 || !lua_isfunction(L, 6)) return 0;
  lua_getfenv(L, 6);
  lua_pushstring(L, "KeysOfTrue");
  lua_rawget(L, -2);
  const bool known = lua_rawequal(L, -1, 6) != 0;
  lua_settop(L, 6);
  if (!known) return 0;
  for (int i = 1; i <= 3; ++i)
    if (!lua_istable(L, i)) return 0;
  if (lua_type(L, 4) != LUA_TNUMBER) return 0;
  const TerrainMap* map = Sim::From(L)->map();
  Num rect[4], sizeX;
  if (!map || !PlayableRect(L, rect, &sizeX)) return 0;
  int sectionId = static_cast<int>(lua_tonumber(L, 4));
  const bool water = lua_toboolean(L, 5) != 0;
  lua_checkstack(L, 60);
  const int base = lua_gettop(L);

  // everything read first: every tree's leaves in its own order, every leaf's fields and neighbours
  struct TreeRow {
    const void* table = nullptr;
    int id = 0;
    std::vector<int> leaves;
  };
  std::vector<TreeRow> trees;
  std::vector<Leaf> leaves;
  std::vector<int> links, byId;  // links: identifiers first, then indices
  const auto number = [L](int t, const char* key, Num* v) {
    lua_pushstring(L, key);
    lua_rawget(L, t);
    const bool ok = lua_type(L, -1) == LUA_TNUMBER;
    *v = ok ? lua_tonumber(L, -1) : 0;
    lua_pop(L, 1);
    return ok;
  };
  std::vector<const char*> layers{"Land", "Water", "Air"};
  if (water) layers.push_back("Amphibious"), layers.push_back("Hover");
  for (const char* layer : layers) {
    lua_pushstring(L, layer);
    lua_rawget(L, 1);
    if (!lua_istable(L, -1)) return 0;
    lua_pushstring(L, "Trees");
    lua_rawget(L, -2);
    if (!lua_istable(L, -1)) return 0;
    const int rows = lua_gettop(L);
    for (int z = 0; z < kPerAxis; ++z) {
      lua_rawgeti(L, rows, z);
      if (!lua_istable(L, -1)) return 0;
      const int row = lua_gettop(L);
      for (int x = 0; x < kPerAxis; ++x) {
        lua_rawgeti(L, row, x);
        if (!lua_istable(L, -1)) return 0;
        const int tree = lua_gettop(L);
        TreeRow tr;
        tr.table = lua_topointer(L, tree);
        Num id;
        if (!number(tree, "Identifier", &id)) return 0;
        tr.id = static_cast<int>(id);
        const int treeIndex = static_cast<int>(trees.size());
        const int count = luaL_getn(L, tree);
        for (int k = 1; k <= count; ++k) {
          lua_rawgeti(L, tree, k);
          if (lua_type(L, -1) == LUA_TNUMBER) {
            lua_pop(L, 1);
            continue;
          }
          if (!lua_istable(L, -1)) return 0;
          const int leaf = lua_gettop(L);
          Leaf f;
          if (!number(leaf, "Identifier", &id) || !number(leaf, "Size", &f.size) || !number(leaf, "Label", &f.label) ||
              !number(leaf, "px", &f.px) || !number(leaf, "pz", &f.pz))
            return 0;
          Num section;
          if (number(leaf, "Section", &section)) return 0;  // (made already)
          f.table = lua_topointer(L, leaf);
          f.tree = treeIndex;
          f.first = static_cast<int>(links.size());
          f.count = luaL_getn(L, leaf);
          for (int i = 1; i <= f.count; ++i) {
            lua_rawgeti(L, leaf, i);
            if (lua_type(L, -1) != LUA_TNUMBER) return 0;
            links.push_back(static_cast<int>(lua_tonumber(L, -1)));
            lua_pop(L, 1);
          }
          const size_t at = static_cast<size_t>(id);
          if (id < 1 || id > 50000000) return 0;
          if (byId.size() <= at) byId.resize(at + at / 2 + 1024, -1);
          if (byId[at] >= 0) return 0;
          byId[at] = static_cast<int>(leaves.size());
          tr.leaves.push_back(static_cast<int>(leaves.size()));
          leaves.push_back(f);
          lua_pop(L, 1);
        }
        trees.push_back(std::move(tr));
        lua_pop(L, 1);
      }
      lua_pop(L, 1);
    }
    lua_settop(L, base);
  }
  for (int& v : links) {
    if (v < 1 || static_cast<size_t>(v) >= byId.size() || byId[v] < 0) return 0;
    v = byId[v];
  }

  // ComputeTreeInformation's own objects: cache, grids, SortLeaves, ComputeSections, ComputeLabelArea, ComputeNeighbors
  lua_gpg_skipserials(L, 6);
  const Num side = sizeX / kPerAxis;
  const Num whole = (0.01f * side) * (0.01f * side);
  std::vector<int> sectionOf(leaves.size(), -1);  // index into sections
  std::vector<Section> sections;
  struct SectionRow {
    std::vector<int> leaves;  // [0] unused
    int section;
  };
  std::vector<std::vector<SectionRow>> rowsOf(trees.size());  // a tree's sections in the order phase 2 goes through them
  const auto areaOf = [&](const std::vector<int>& list) {
    Num sum = 0;
    for (size_t k = 1; k < list.size(); ++k) sum = sum + (0.01f * leaves[list[k]].size) * (0.01f * leaves[list[k]].size);
    return sum;
  };

  // phase 1
  std::vector<int> stack;
  for (size_t ti = 0; ti < trees.size(); ++ti) {
    const TreeRow& tr = trees[ti];
    std::vector<std::pair<int, std::vector<int>>> lists;  // the labels' leaves, labels in the order they are met
    for (const int leaf : tr.leaves) {
      if (!(leaves[leaf].label > 0)) continue;
      const int label = static_cast<int>(leaves[leaf].label);
      size_t i = 0;
      while (i < lists.size() && lists[i].first != label) ++i;
      if (i == lists.size()) lists.emplace_back(label, std::vector<int>{0});
      lists[i].second.push_back(leaf);
    }
    lua_newtable(L);
    const int output = lua_gettop(L);
    for (auto& [label, list] : lists) {
      SortLeaves(list, 1, static_cast<int>(list.size()) - 1, leaves);
      PushLeafList(L, list, leaves);
      lua_rawseti(L, output, label);
    }
    lua_gpg_skipserials(L, 1);  // (stack)
    lua_newtable(L);
    const int byLabel = lua_gettop(L);
    std::vector<const std::vector<int>*> order;  // output's lists in lua_next's order
    std::vector<std::pair<int, std::vector<SectionRow>>> made;
    lua_pushnil(L);
    while (lua_next(L, output)) {
      lua_pop(L, 1);
      const int label = static_cast<int>(lua_tonumber(L, -1));
      const std::vector<int>* list = nullptr;
      for (const auto& l : lists)
        if (l.first == label) list = &l.second;
      order.push_back(list);
      made.emplace_back(label, std::vector<SectionRow>{});
      lua_newtable(L);
      const int ofLabel = lua_gettop(L);
      lua_pushvalue(L, ofLabel);
      lua_rawseti(L, byLabel, label);
      int head = 1;
      for (size_t k = 1; k < list->size(); ++k) {
        const int leaf = (*list)[k];
        if (sectionOf[leaf] >= 0) continue;
        const int id = ++sectionId, index = static_cast<int>(sections.size());
        lua_newtablesized(L, 0, 3);  // the section: 6 names, 8 places
        const int s = lua_gettop(L);
        sections.push_back({id, lua_topointer(L, s), 0});
        SetNum(L, s, "Identifier", static_cast<Num>(id));
        SetNum(L, s, "Label", leaves[leaf].label);
        lua_pushstring(L, "Neighbors");
        lua_newtable(L);
        lua_rawset(L, s);
        lua_newtable(L);  // Leaves
        const int own = lua_gettop(L);
        lua_pushstring(L, "Leaves");
        lua_pushvalue(L, own);
        lua_rawset(L, s);
        SetNum(L, s, "Tree", static_cast<Num>(tr.id));
        lua_pushstring(L, "Center");
        PushVector(L, 0, 0, 0);
        lua_rawset(L, s);
        lua_pushvalue(L, s);
        lua_rawseti(L, 3, id);
        SectionRow row;
        row.section = index;
        row.leaves.push_back(0);
        stack.assign(1, leaf);
        while (!stack.empty()) {
          const int other = stack.back();
          stack.pop_back();
          if (sectionOf[other] >= 0) continue;
          sectionOf[other] = index;
          row.leaves.push_back(other);
          for (int i = 0; i < leaves[other].count; ++i) {
            const int next = links[leaves[other].first + i];
            if (leaves[next].label == leaves[leaf].label && leaves[next].tree == static_cast<int>(ti) && sectionOf[next] < 0) stack.push_back(next);
          }
        }
        for (size_t i = 1; i < row.leaves.size(); ++i) {
          lua_gpg_pushgc(L, leaves[row.leaves[i]].table, LUA_TTABLE);
          SetNum(L, lua_gettop(L), "Section", static_cast<Num>(id));
          lua_pop(L, 1);
        }
        SortLeaves(row.leaves, 1, static_cast<int>(row.leaves.size()) - 1, leaves);
        for (size_t i = 1; i < row.leaves.size(); ++i) {
          lua_gpg_pushgc(L, leaves[row.leaves[i]].table, LUA_TTABLE);
          lua_rawseti(L, own, static_cast<int>(i));
        }
        luaL_setn(L, own, static_cast<int>(row.leaves.size()) - 1);
        const Leaf& c = leaves[row.leaves[1]];
        Num cx = c.px * c.size, cz = c.pz * c.size, av = c.size;
        for (int i = 0; i < c.count; ++i) {
          const int next = links[c.first + i];
          if (leaves[next].tree != static_cast<int>(ti) || sectionOf[next] != index) continue;
          cx = cx + leaves[next].px * leaves[next].size;
          cz = cz + leaves[next].pz * leaves[next].size;
          av = av + leaves[next].size;
        }
        cx = cx / av;
        cz = cz / av;
        lua_pushstring(L, "Center");
        PushVector(L, cx, map->SurfaceHeight(cx, cz), cz);
        lua_rawset(L, s);
        lua_pushvalue(L, s);
        lua_rawseti(L, ofLabel, head++);
        made.back().second.push_back(std::move(row));
        lua_settop(L, ofLabel);
      }
      lua_settop(L, ofLabel - 1);  // the key stays for lua_next
    }
    lua_gpg_pushgc(L, tr.table, LUA_TTABLE);
    const int tree = lua_gettop(L);
    lua_pushstring(L, "Sections");
    lua_pushvalue(L, byLabel);
    lua_rawset(L, tree);
    lua_pushstring(L, "Leaves");
    lua_pushvalue(L, output);
    lua_rawset(L, tree);
    // ComputeLabelArea
    lua_newtable(L);
    const int labels = lua_gettop(L);
    for (size_t i = 0; i < order.size(); ++i) {
      lua_pushnumber(L, areaOf(*order[i]) / whole);
      lua_rawseti(L, labels, made[i].first);
    }
    lua_pushstring(L, "Labels");
    lua_pushvalue(L, labels);
    lua_rawset(L, tree);
    lua_pushnil(L);
    while (lua_next(L, byLabel)) {  // (tree.Sections in lua_next's order, which phase 2 goes by as well)
      lua_pop(L, 1);
      const int label = static_cast<int>(lua_tonumber(L, -1));
      for (auto& m : made) {
        if (m.first != label) continue;
        for (SectionRow& row : m.second) {
          Section& s = sections[row.section];
          s.area = areaOf(row.leaves) / whole;
          lua_gpg_pushgc(L, s.table, LUA_TTABLE);
          SetNum(L, lua_gettop(L), "Area", s.area);
          lua_pop(L, 1);
          rowsOf[ti].push_back(std::move(row));
        }
      }
    }
    lua_settop(L, base);
  }

  // phase 2: ComputeNeighbors
  for (size_t ti = 0; ti < trees.size(); ++ti)
    for (const SectionRow& row : rowsOf[ti]) {
      lua_gpg_pushgc(L, sections[row.section].table, LUA_TTABLE);
      const int s = lua_gettop(L);
      lua_pushstring(L, "Neighbors");
      lua_rawget(L, s);
      const int near = lua_gettop(L);
      for (size_t l = 1; l < row.leaves.size(); ++l) {
        const Leaf& leaf = leaves[row.leaves[l]];
        for (int i = 0; i < leaf.count; ++i) {
          const int next = links[leaf.first + i];
          if (!(leaves[next].label > 0) || leaves[next].tree == static_cast<int>(ti) || !(sections[sectionOf[next]].area > 0.05f)) continue;
          lua_pushboolean(L, 1);
          lua_rawseti(L, near, sections[sectionOf[next]].id);
        }
      }
      lua_newtable(L);
      const int keys = lua_gettop(L);
      int count = 0;
      lua_pushnil(L);
      while (lua_next(L, near)) {
        lua_pop(L, 1);
        lua_pushvalue(L, -1);
        lua_rawseti(L, keys, ++count);
      }
      if (count > 0) luaL_setn(L, keys, count);
      lua_pushstring(L, "Neighbors");
      lua_pushvalue(L, keys);
      lua_rawset(L, s);
      lua_settop(L, base);
    }
  lua_pushnumber(L, static_cast<Num>(sectionId));
  return 1;
}

// ---- M28NavUtils.lua: GetTerrainLabelXZ, GetTerrainLabel, GetLabel ----

// The label closures. Upvalues: 1 M28NavGenerator's module, 2 the Lua function in whose place it stands, 3 the mesh is
// there (true for good once IsGenerated said so), 4..7 the names NavGrids, Trees, TreeSize, Label.
// Whatever is not the plain case (no mesh, another layer, no numbers, a place beyond the trees) goes to the Lua function.
int LabelByLua(lua_State* L, int args) {
  lua_settop(L, args);
  lua_pushvalue(L, lua_upvalueindex(2));
  lua_insert(L, 1);
  lua_call(L, args, LUA_MULTRET);
  return lua_gettop(L);
}

// FindLeaf's second half: the leaf at the top of the stack blocks; the label of the nearest open leaf beside it, if one is
// near enough. False: none is (or the tables are not as they should be: the Lua will say so).
bool OpenBeside(lua_State* L, Num x, Num z, Num* label) {
  const int leaf = lua_gettop(L);
  lua_pushstring(L, "NavLeaves");
  lua_gettable(L, lua_upvalueindex(1));
  bool found = false;
  if (lua_istable(L, -1)) {
    const int leaves = lua_gettop(L), count = luaL_getn(L, leaf);
    Num distance = 1048576;
    for (int k = 1; k <= count; ++k) {
      lua_rawgeti(L, leaf, k);
      lua_rawgeti(L, leaves, static_cast<int>(lua_tonumber(L, -1)));
      if (lua_istable(L, -1)) {
        const int beside = lua_gettop(L);
        lua_pushvalue(L, lua_upvalueindex(7));
        lua_rawget(L, beside);
        const Num l = lua_tonumber(L, -1);
        if (l > 0) {
          for (const char* name : {"Size", "px", "pz"}) {
            lua_pushstring(L, name);
            lua_rawget(L, beside);
          }
          Num size = 2 * lua_tonumber(L, -3);
          size = size * size;
          const Num dx = x - lua_tonumber(L, -2), dz = z - lua_tonumber(L, -1);
          const Num d = dx * dx + dz * dz;
          if (d < distance && d < size) distance = d, *label = l, found = true;
        }
      }
      lua_settop(L, leaves);
    }
  }
  lua_settop(L, leaf);
  return found;
}

// The label at x, z; layer at stack slot 1. `args': the arguments the Lua function takes. beside: GetLabel, which looks
// for an open neighbour of a leaf that blocks.
int LabelAt(lua_State* L, Num x, Num z, int args, bool beside = false) {
  if (!lua_toboolean(L, lua_upvalueindex(3))) {
    lua_pushstring(L, "IsGenerated");
    lua_gettable(L, lua_upvalueindex(1));
    lua_call(L, 0, 1);
    const bool made = lua_toboolean(L, -1) != 0;
    lua_pop(L, 1);
    if (!made) return LabelByLua(L, args);
    lua_pushboolean(L, 1);
    lua_replace(L, lua_upvalueindex(3));
  }
  lua_pushvalue(L, lua_upvalueindex(4));
  lua_gettable(L, lua_upvalueindex(1));
  if (!lua_istable(L, -1) || lua_type(L, 1) != LUA_TSTRING) return LabelByLua(L, args);
  lua_pushvalue(L, 1);
  lua_rawget(L, -2);  // the grid
  if (!lua_istable(L, -1)) return LabelByLua(L, args);
  const char* why = "OutsideMap";
  if (x > 0 && z > 0) {
    const int grid = lua_gettop(L);
    lua_pushvalue(L, lua_upvalueindex(6));
    lua_rawget(L, grid);
    lua_pushvalue(L, lua_upvalueindex(5));
    lua_rawget(L, grid);
    if (lua_type(L, grid + 1) != LUA_TNUMBER || !lua_istable(L, grid + 2)) return LabelByLua(L, args);
    const Num size = lua_tonumber(L, grid + 1);
    const Num bx = std::floor(x / size), bz = std::floor(z / size);
    if (!(bx < kPerAxis && bz < kPerAxis)) return LabelByLua(L, args);
    lua_rawgeti(L, grid + 2, static_cast<int>(bz));
    if (!lua_istable(L, -1)) return LabelByLua(L, args);
    lua_rawgeti(L, -1, static_cast<int>(bx));
    if (!lua_istable(L, -1)) return LabelByLua(L, args);
    const int tree = lua_gettop(L);
    const Num tx = bx * size, tz = bz * size;
    if (!(x < tx || tx + size < x || z < tz || tz + size < z)) {
      Num iox = 0, ioz = 0, hc = size;
      const Num lx = x - tx, lz = z - tz;
      lua_rawgeti(L, tree, 1);
      while (lua_type(L, -1) == LUA_TNUMBER) {
        int place = static_cast<int>(lua_tonumber(L, -1));
        lua_pop(L, 1);
        hc = 0.5f * hc;
        const Num hx = iox + hc, hz = ioz + hc;
        if (!(lz < hz)) place += 2, ioz = hz;
        if (!(lx < hx)) place += 1, iox = hx;
        lua_rawgeti(L, tree, place);
      }
      if (!lua_istable(L, -1)) return LabelByLua(L, args);
      lua_pushvalue(L, lua_upvalueindex(7));
      lua_rawget(L, -2);
      if (lua_type(L, -1) != LUA_TNUMBER) return LabelByLua(L, args);
      Num label = lua_tonumber(L, -1);
      lua_pop(L, 1);
      if (beside && label == -1) OpenBeside(L, x, z, &label);
      if (label != 0 && label != -1) {
        lua_pushnumber(L, label);
        lua_pushnil(L);
        return 2;
      }
      why = label == 0 ? "SystemError" : "Unpathable";
    }
  }
  lua_pushnil(L);
  lua_pushstring(L, why);
  return 2;
}

int l_LabelXZ(lua_State* L) {
  lua_settop(L, 3);
  if (lua_type(L, 2) != LUA_TNUMBER || lua_type(L, 3) != LUA_TNUMBER) return LabelByLua(L, 3);
  return LabelAt(L, lua_tonumber(L, 2), lua_tonumber(L, 3), 3);
}

int LabelOf(lua_State* L, bool beside) {
  lua_settop(L, 2);
  if (!lua_istable(L, 2)) return LabelByLua(L, 2);
  lua_pushnumber(L, 1);
  lua_gettable(L, 2);
  lua_pushnumber(L, 3);
  lua_gettable(L, 2);
  if (lua_type(L, 3) != LUA_TNUMBER || lua_type(L, 4) != LUA_TNUMBER) return LabelByLua(L, 2);
  const Num x = lua_tonumber(L, 3), z = lua_tonumber(L, 4);
  lua_settop(L, 2);
  return LabelAt(L, x, z, 2, beside);
}

int l_Label(lua_State* L) { return LabelOf(L, false); }
int l_LabelBeside(lua_State* L) { return LabelOf(L, true); }

// labelXZ, terrainLabel, label = Remastered.M28Labels(NavGenerator, GetTerrainLabelXZ, GetTerrainLabel, GetLabel): the
// three functions of M28NavUtils.lua (after Jip Wijnia's NavUtils.lua, the notice above) in C++; the three given, where
// that is switched off.
int l_M28Labels(lua_State* L) {
  luaL_checktype(L, 1, LUA_TTABLE);
  for (int i = 2; i <= 4; ++i) luaL_checktype(L, i, LUA_TFUNCTION);
  lua_settop(L, 4);
  const lua_CFunction own[3] = {l_LabelXZ, l_Label, l_LabelBeside};
  for (int i = 2; i <= 4; ++i) {
    lua_pushvalue(L, 1);
    lua_pushvalue(L, i);
    lua_pushboolean(L, 0);
    for (const char* name : {"NavGrids", "Trees", "TreeSize", "Label"}) lua_pushstring(L, name);
    lua_pushcclosure(L, own[i - 2], 7);  // (made in either case: the objects after it keep their serials)
  }
  if (Off()) lua_settop(L, 4);
  return 3;
}

// ---- the check (only with MOHO64_VERIFY_M28=1; tests) ----
// tables, text = Remastered.M28Same(a, b): are two tables the same, down to the order lua_next walks them in and the
// distance between their serials (functions are not looked into)? text: nil, or the first place where they differ.
int l_M28Same(lua_State* L) {
  struct Pair {
    const void *a, *b;
    int from;  // (the pair it was found in)
    std::string key;
  };
  std::vector<Pair> todo{{lua_topointer(L, 1), lua_topointer(L, 2), -1, ""}};
  std::unordered_map<const void*, const void*> known{{todo[0].a, todo[0].b}};
  long long shift = 0;
  bool haveShift = false;
  std::vector<lua_GpgPair> pa, pb;
  const auto say = [&](size_t at, const std::string& what) {
    std::string path = what;
    for (int i = static_cast<int>(at); i >= 0; i = todo[i].from) path = todo[i].key + "." + path;
    lua_pushnumber(L, static_cast<Num>(at));
    lua_pushstring(L, path.c_str());
    return 2;
  };
  for (size_t at = 0; at < todo.size(); ++at) {
    const void *a = todo[at].a, *b = todo[at].b;
    if (a == b) continue;  // (one table in both)
    unsigned sa, sb, w;
    lua_gpg_tablestamp(a, &sa, &w);
    lua_gpg_tablestamp(b, &sb, &w);
    const long long d = static_cast<long long>(sb) - static_cast<long long>(sa);
    if (at > 0) {  // (the two given are the caller's)
      if (!haveShift) shift = d, haveShift = true;
      if (d != shift) return say(at, "serial " + std::to_string(sa) + " / " + std::to_string(sb) + ", distance " + std::to_string(d) + " not " + std::to_string(shift));
    }
    lua_settop(L, 2);
    lua_gpg_pushgc(L, a, LUA_TTABLE);
    lua_gpg_pushgc(L, b, LUA_TTABLE);
    const int na = lua_gpg_tablepairs(L, 3, nullptr, 0), nb = lua_gpg_tablepairs(L, 4, nullptr, 0);
    if (na != nb) return say(at, "count " + std::to_string(na) + " / " + std::to_string(nb));
    if (luaL_getn(L, 3) != luaL_getn(L, 4)) return say(at, "getn");
    const bool ma = lua_getmetatable(L, 3) != 0;
    if (!ma) lua_pushnil(L);
    const bool mb = lua_getmetatable(L, 4) != 0;
    if (!mb) lua_pushnil(L);
    if (lua_type(L, 5) != lua_type(L, 6)) return say(at, "metatable");
    if (lua_istable(L, 5)) {  // (each loading of the script has classes of its own)
      const void *p = lua_topointer(L, 5), *q = lua_topointer(L, 6);
      const auto k = known.find(p);
      if (k == known.end()) {
        known.emplace(p, q);
        todo.push_back({p, q, static_cast<int>(at), "(metatable)"});
      } else if (k->second != q) {
        return say(at, "another metatable");
      }
    }
    lua_settop(L, 4);
    lua_pushnil(L);  // 5: key of a
    lua_pushnil(L);  // 6: key of b
    for (int i = 0; i < na; ++i) {
      lua_pushvalue(L, 5);
      lua_next(L, 3);  // 7 8
      lua_pushvalue(L, 6);
      lua_next(L, 4);  // 9 10
      std::string key = lua_type(L, 7) == LUA_TSTRING ? lua_tostring(L, 7) : lua_type(L, 7) == LUA_TNUMBER ? std::to_string(static_cast<long long>(lua_tonumber(L, 7))) : "?";
      if (lua_type(L, 7) == LUA_TTABLE) {
        const auto k = known.find(lua_topointer(L, 7));
        if (k == known.end() || k->second != lua_topointer(L, 9)) return say(at, "a table as key");
      } else if (!lua_rawequal(L, 7, 9)) {
        return say(at, "order: " + key + " at " + std::to_string(i));
      }
      if (lua_type(L, 8) != lua_type(L, 10)) return say(at, key + ": type");
      if (lua_type(L, 8) == LUA_TTABLE) {
        const void *p = lua_topointer(L, 8), *q = lua_topointer(L, 10);
        const auto k = known.find(p);
        if (k == known.end()) {
          known.emplace(p, q);
          todo.push_back({p, q, static_cast<int>(at), key});
        } else if (k->second != q) {
          return say(at, key + ": another table");
        }
      } else if (lua_type(L, 8) == LUA_TNUMBER) {
        const Num x = lua_tonumber(L, 8), y = lua_tonumber(L, 10);
        if (std::memcmp(&x, &y, sizeof x) != 0) return say(at, key + ": " + std::to_string(x) + " / " + std::to_string(y));
      } else if (lua_type(L, 8) != LUA_TFUNCTION && !lua_rawequal(L, 8, 10)) {
        return say(at, key + ": value");
      }
      lua_pushvalue(L, 7);
      lua_replace(L, 5);
      lua_pushvalue(L, 9);
      lua_replace(L, 6);
      lua_settop(L, 6);
    }
  }
  lua_pushnumber(L, static_cast<Num>(todo.size()));
  return 1;
}

}  // namespace

void RegisterM28Nav(lua_State* L) {
  lua_pushstring(L, "Remastered");
  lua_rawget(L, LUA_GLOBALSINDEX);
  if (lua_istable(L, -1)) {
    const auto add = [L](const char* name, lua_CFunction f) {
      lua_pushstring(L, name);
      lua_pushcfunction(L, f);
      lua_rawset(L, -3);
    };
    add("M28NavGrids", l_M28NavGrids);
    add("M28NavSections", l_M28NavSections);
    add("M28Labels", l_M28Labels);
    if (const char* v = std::getenv("MOHO64_VERIFY_M28"); v && v[0] == '1') add("M28Same", l_M28Same);
  }
  lua_pop(L, 1);
}

}  // namespace moho
