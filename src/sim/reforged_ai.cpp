// The Reforged AI's slow parts in C++ (ours, written for this project, 2026-12-02; requested: the slow parts in C++, a mix
// of the two languages). The AI's decisions stay in its Lua (ui/data/reforged/ai.lua, command.lua, threat.lua); what
// is here does the counting those files did in loops, the same arithmetic in the same order, so that a game plays out
// the same with or without it (the scripts keep their Lua for an engine without this table).
//
// Measured before (MOHO64_PROFILE_LUATOTAL, Advanced against Advanced, Seton's Clutch, seed 777, 40 minutes, the
// original's scripts, this PC): the AI's scripts were 78% of the simulation's time; the reclaim search (TryReclaim
// and its PropMass, every rock and tree near an idle engineer weighed in Lua) 231 s of the 376 s of the AI's Lua, the
// threat map's Sum and Along 55 s.
//
// The global table `ReforgedFast`, made only with the engine's script fixes (as `Remastered`, script/fastlib.h):
//   ReforgedFast.Props(x0, z0, x1, z1, minMass)
//       the props (trees, rocks, wrecks) GetReclaimablesInRect(x0, z0, x1, z1) gives, in its order, that are not
//       being destroyed and hold at least minMass: a flat table { prop, mass, x, z, prop, mass, x, z, ... } (nil when
//       none) and its length. The mass as ai.lua's PropMass: (p.MaxMassReclaim or p.MassReclaim or 0), when a number above 0,
//       times the prop's fraction left (GetFractionComplete, or p.ReclaimLeft when that is a number and smaller).
//   ReforgedFast.Props(x0, z0, x1, z1, minMass, homeX, homeZ, enemies)
//       the same, less the props deeper into an enemy's ground than into ours: those nearer some enemy's start
//       ({ {x = , z = }, ... }) than 0.8 of their distance from (homeX, homeZ), as ai.lua's TryReclaim weighed them
//       (VDist2's arithmetic, script/fastlib.h).
//   ReforgedFast.ThreatSum(T, layers, x, z, r)
//       threat.lua's Sum: the sum of a layer (a name, or a list of names) of the map T over the cells whose centre
//       lies within r of (x, z) (and half a cell).
//   ReforgedFast.ThreatAlong(T, layers, x0, z0, x1, z1, r)
//       threat.lua's Along: the most ThreatSum met on the way from (x0, z0) to (x1, z1), looked at every cell's
//       length.
// T is threat.lua's map: T.nx, T.nz, T.cell, and a table per layer, cell index -> number (absent: 0).
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <utility>
#include <vector>

#include "core/log.h"
#include "core/profile.h"  // [r17-perf] (prof::NowMs: the Battle A/B)
#include "script/fastlib.h"
#include "script/script_handle.h"
#include "script/script_state.h"
#include "sim/ai_brain.h"
#include "sim/build.h"
#include "sim/commands.h"
#include "sim/economy.h"
#include "sim/entity.h"
#include "sim/entity_grid.h"
#include "sim/sim.h"
#include "sim/units.h"
#include "sim/reforged_b3.h"

namespace moho {
namespace {

Sim* S(lua_State* L) { return Sim::From(L); }

// obj[key] as Lua reads `obj.key` (metatables honoured), left on the stack
void GetField(lua_State* L, int obj, const char* key) {
  lua_pushstring(L, key);
  lua_gettable(L, obj);
}

bool Truthy(lua_State* L, int idx) { return !lua_isnil(L, idx) && !(lua_isboolean(L, idx) && !lua_toboolean(L, idx)); }

// ai.lua's PropMass of the prop object at idx
lua_Number PropMass(lua_State* L, int idx, const Entity* e) {
  const int top = lua_gettop(L);
  GetField(L, idx, "MaxMassReclaim");
  if (!Truthy(L, -1)) {
    lua_pop(L, 1);
    GetField(L, idx, "MassReclaim");
  }
  lua_Number m = 0;
  if (lua_type(L, -1) == LUA_TNUMBER) m = lua_tonumber(L, -1);
  if (!(m > 0)) {
    lua_settop(L, top);
    return 0;
  }
  lua_Number left = e->fractionComplete;
  GetField(L, idx, "ReclaimLeft");
  if (lua_type(L, -1) == LUA_TNUMBER) left = std::min(left, static_cast<lua_Number>(lua_tonumber(L, -1)));
  lua_settop(L, top);
  return m * left;
}

int l_Props(lua_State* L) {
  const float x0 = static_cast<float>(luaL_checknumber(L, 1));
  const float z0 = static_cast<float>(luaL_checknumber(L, 2));
  const float x1 = static_cast<float>(luaL_checknumber(L, 3));
  const float z1 = static_cast<float>(luaL_checknumber(L, 4));
  const lua_Number minMass = static_cast<lua_Number>(luaL_optnumber(L, 5, 8));
  // (the enemies' starts, when asked: kept as numbers, in the list's order)
  const bool sides = lua_gettop(L) >= 8 && lua_istable(L, 8);
  lua_Number homeX = 0, homeZ = 0;
  std::vector<std::pair<lua_Number, lua_Number>> enemies;
  if (sides) {
    homeX = static_cast<lua_Number>(luaL_checknumber(L, 6));
    homeZ = static_cast<lua_Number>(luaL_checknumber(L, 7));
    for (int i = 1;; ++i) {
      lua_rawgeti(L, 8, i);
      if (!lua_istable(L, -1)) {
        lua_pop(L, 1);
        break;
      }
      const int t = lua_gettop(L);
      lua_pushstring(L, "x");
      lua_rawget(L, t);
      lua_pushstring(L, "z");
      lua_rawget(L, t);
      enemies.emplace_back(lua_tonumber(L, -2), lua_tonumber(L, -1));
      lua_settop(L, t - 1);
    }
  }
  std::vector<Entity*> found;
  S(L)->entityGrid().Gather(x0, z0, x1, z1, 3, &found);  // (as GetReclaimablesInRect: entities.cpp)
  lua_settop(L, 5);
  lua_newtable(L);  // 6: the result
  int n = 0;
  for (Entity* e : found) {
    if (e->kind != Entity::Kind::Prop || e->destroyQueued) continue;  // (IsProp(p) and not p:BeenDestroyed())
    PushObject(L, e);                                                   // 7
    const lua_Number m = PropMass(L, 7, e);
    const Vec3& p = e->shapeHeld ? e->shapePos : e->position;  // (GetPositionXYZ: entities.cpp ScriptPos)
    bool ours = true;
    if (m >= minMass && sides) {
      const lua_Number home = VDist2Of(p.x, p.z, homeX, homeZ);
      const lua_Number limit = home * 0.8f;
      for (const auto& [ex, ez] : enemies) {
        if (VDist2Of(p.x, p.z, ex, ez) < limit) {
          ours = false;
          break;
        }
      }
    }
    if (m >= minMass && ours) {
      lua_pushvalue(L, 7);
      lua_rawseti(L, 6, ++n);
      lua_pushnumber(L, m);
      lua_rawseti(L, 6, ++n);
      lua_pushnumber(L, p.x);
      lua_rawseti(L, 6, ++n);
      lua_pushnumber(L, p.z);
      lua_rawseti(L, 6, ++n);
    }
    lua_settop(L, 6);
  }
  if (n == 0) lua_pushnil(L);
  lua_pushnumber(L, static_cast<lua_Number>(n));  // (its length: the AI's loops go by it)
  return 2;
}

// The map's numbers and its layers' tables, read once per call.
struct Map {
  lua_Number nx = 0, nz = 0, cell = 32;
  std::vector<int> layers;  // stack slots of the layers' tables (a layer the map lacks: skipped, as nil errors in Lua)
};

lua_Number RawNumber(lua_State* L, int t, const char* key, lua_Number def) {
  lua_pushstring(L, key);
  lua_rawget(L, t);
  const lua_Number v = lua_type(L, -1) == LUA_TNUMBER ? lua_tonumber(L, -1) : def;
  lua_pop(L, 1);
  return v;
}

// T at slot t, the layers (a name or a list of names) at slot l: the layers' tables pushed, their slots in m
bool ReadMap(lua_State* L, int t, int l, Map* m) {
  if (!lua_istable(L, t)) return false;
  m->nx = RawNumber(L, t, "nx", 0);
  m->nz = RawNumber(L, t, "nz", 0);
  m->cell = RawNumber(L, t, "cell", 32);
  // (the name on top is replaced by T[name]: kept when a table)
  auto take = [&]() {
    lua_rawget(L, t);
    if (lua_istable(L, -1)) m->layers.push_back(lua_gettop(L));
    else lua_pop(L, 1);
  };
  if (lua_isstring(L, l)) {
    lua_pushvalue(L, l);
    take();
  } else if (lua_istable(L, l)) {
    for (int i = 1;; ++i) {  // (in the list's order, as Lua's `for _, l in layers` goes)
      lua_rawgeti(L, l, i);
      if (lua_isnil(L, -1)) {
        lua_pop(L, 1);
        break;
      }
      take();
    }
  } else {
    return false;
  }
  return true;
}

// threat.lua's Sum, its float arithmetic step by step
lua_Number Sum(lua_State* L, const Map& m, lua_Number x, lua_Number z, lua_Number r) {
  const lua_Number kCell = m.cell;
  lua_Number s = 0;
  const lua_Number reach = r + kCell * static_cast<lua_Number>(0.5);
  const lua_Number i0 = std::max(static_cast<lua_Number>(0), std::floor((x - reach) / kCell));
  const lua_Number i1 = std::min(m.nx - 1, std::floor((x + reach) / kCell));
  const lua_Number k0 = std::max(static_cast<lua_Number>(0), std::floor((z - reach) / kCell));
  const lua_Number k1 = std::min(m.nz - 1, std::floor((z + reach) / kCell));
  const lua_Number reach2 = reach * reach;
  for (lua_Number i = i0; i <= i1; i = i + 1) {
    for (lua_Number k = k0; k <= k1; k = k + 1) {
      const lua_Number px = (i + static_cast<lua_Number>(0.5)) * kCell;
      const lua_Number pz = (k + static_cast<lua_Number>(0.5)) * kCell;
      const lua_Number dx = px - x;
      const lua_Number dz = pz - z;
      const lua_Number dx2 = dx * dx;
      const lua_Number dz2 = dz * dz;
      if (dx2 + dz2 <= reach2) {
        const lua_Number idx = i * m.nz + k + 1;
        for (int t : m.layers) {
          lua_rawgeti(L, t, static_cast<int>(idx));
          if (lua_type(L, -1) == LUA_TNUMBER) s = s + lua_tonumber(L, -1);
          lua_pop(L, 1);
        }
      }
    }
  }
  return s;
}

int l_ThreatSum(lua_State* L) {
  const lua_Number x = static_cast<lua_Number>(luaL_checknumber(L, 3));
  const lua_Number z = static_cast<lua_Number>(luaL_checknumber(L, 4));
  const lua_Number r = static_cast<lua_Number>(luaL_checknumber(L, 5));
  lua_settop(L, 5);
  Map m;
  if (!ReadMap(L, 1, 2, &m)) luaL_error(L, "ReforgedFast.ThreatSum: expected the map and a layer or a list of them");
  lua_pushnumber(L, Sum(L, m, x, z, r));
  return 1;
}

int l_ThreatAlong(lua_State* L) {
  const lua_Number x0 = static_cast<lua_Number>(luaL_checknumber(L, 3));
  const lua_Number z0 = static_cast<lua_Number>(luaL_checknumber(L, 4));
  const lua_Number x1 = static_cast<lua_Number>(luaL_checknumber(L, 5));
  const lua_Number z1 = static_cast<lua_Number>(luaL_checknumber(L, 6));
  const lua_Number r = static_cast<lua_Number>(luaL_checknumber(L, 7));
  lua_settop(L, 7);
  Map m;
  if (!ReadMap(L, 1, 2, &m)) luaL_error(L, "ReforgedFast.ThreatAlong: expected the map and a layer or a list of them");
  const lua_Number dx = x1 - x0;
  const lua_Number dz = z1 - z0;
  const lua_Number dx2 = dx * dx;
  const lua_Number dz2 = dz * dz;
  const lua_Number d = std::sqrt(dx2 + dz2);
  const lua_Number steps = std::max(static_cast<lua_Number>(1), std::ceil(d / m.cell));
  lua_Number most = 0;
  for (lua_Number s = 0; s <= steps; s = s + 1) {
    const lua_Number f = s / steps;
    const lua_Number ox = dx * f;
    const lua_Number oz = dz * f;
    const lua_Number v = Sum(L, m, x0 + ox, z0 + oz, r);
    if (v > most) most = v;
  }
  lua_pushnumber(L, most);
  return 1;
}

// ---- ReforgedFast.Battle (round 2, plan step 3) --------------------------------------------------------
// A fight foretold, in one dimension: two forces a gap apart, steps of half a second for up to `seconds` (90).
//   - The advancing side (1 ours, 2 theirs, 3 both) closes the gap at its slowest moving unit's speed, until every
//     armed unit of it reaches (the gap at its shortest reach).
//   - A side that kites (`kite`: 1 ours, 2 theirs, 3 both; units on plain attack-move do not), outreaches the other
//     and is no slower holds the gap at its own reach (it steps back as the other comes on); statics never move.
//   - Every armed unit in reach fires its damage a second times its accuracy; a fifth of it at the weakest enemy left,
//     none given more than kills it (the rest to the next weakest), the other four fifths spread over all the enemy
//     left standing (units on attack-move shoot what is nearest, not the weakest); both sides fire at once; the dead
//     stop firing. The fifth and the artillery's accuracy against movers (a fifth: command.lua's Accuracy) were
//     fitted to the arena's twelve attack-move fights (tools/ai_ladder/arena_suite.ps1): within 30% in 9 of 12, the
//     three off being the point defence the control's tanks walked away from.
// Returns the mass each side loses (the dead in full, the hurt by the share of health lost), ours first, then the
// mass each has left standing. Floats in a fixed order and no threads: the same on every machine.
struct BUnit {
  float mass, hp, hp0, dps, range, speed, acc;
};

bool ReadForce(lua_State* L, int t, std::vector<BUnit>* out) {
  if (!lua_istable(L, t)) return false;
  float v[6];
  for (int i = 1;; i += 6) {
    bool any = false;
    for (int k = 0; k < 6; ++k) {
      lua_rawgeti(L, t, i + k);
      if (lua_type(L, -1) == LUA_TNUMBER) {
        v[k] = static_cast<float>(lua_tonumber(L, -1));
        any = true;
      } else {
        v[k] = (k == 5) ? 1.0f : 0.0f;
      }
      lua_pop(L, 1);
      if (k == 0 && !any) break;
    }
    if (!any) break;
    BUnit u{v[0], std::max(1.0f, v[1]), std::max(1.0f, v[1]), v[2], v[3], v[4], v[5]};
    out->push_back(u);
  }
  return true;
}

struct SideInfo {
  float reach = 0, shortest = 0, slowest = 0;
  bool armed = false, moves = false;
};

SideInfo Info(const std::vector<BUnit>& s) {
  SideInfo f;
  bool first = true;
  for (const BUnit& u : s) {
    if (u.hp <= 0) continue;
    if (u.dps > 0) {
      f.reach = std::max(f.reach, u.range);
      f.shortest = first ? u.range : std::min(f.shortest, u.range);
      first = false;
      f.armed = true;
    }
    if (u.speed > 0) {
      f.slowest = f.moves ? std::min(f.slowest, u.speed) : u.speed;
      f.moves = true;
    }
  }
  return f;
}

// the damage each target of `targets` takes this step from `shooters` at `gap`
const float kFocus = 0.2f;
void Fire(const std::vector<BUnit>& shooters, const std::vector<BUnit>& targets, float gap, float dt, std::vector<float>* dmg) {
  dmg->assign(targets.size(), 0.0f);
  float spread = 0;
  std::vector<int> order;
  for (int i = 0; i < static_cast<int>(targets.size()); ++i)
    if (targets[i].hp > 0) order.push_back(i);
  if (order.empty()) return;
  std::stable_sort(order.begin(), order.end(), [&](int a, int b) { return targets[a].hp < targets[b].hp; });
  size_t at = 0;
  for (const BUnit& u : shooters) {
    if (u.hp <= 0 || u.dps <= 0 || u.range < gap) continue;
    const float shot = u.dps * u.acc * dt;
    spread = spread + shot * (1.0f - kFocus);
    float left = shot * kFocus;
    while (left > 0 && at < order.size()) {
      const int t = order[at];
      const float need = targets[t].hp - (*dmg)[t];
      if (left < need) {
        (*dmg)[t] += left;
        left = 0;
      } else {
        (*dmg)[t] += need;
        left -= need;
        ++at;
      }
    }
  }
  int standing = 0;
  for (int t : order)
    if (targets[t].hp - (*dmg)[t] > 0) ++standing;
  if (standing > 0) {
    const float each = spread / static_cast<float>(standing);
    for (int t : order)
      if (targets[t].hp - (*dmg)[t] > 0) (*dmg)[t] += each;
  }
}

void RunBattleOld(std::vector<BUnit>* a, std::vector<BUnit>* b, int advancing, int kite, float gap, float seconds) {
  const float dt = 0.5f;
  std::vector<float> dmgA, dmgB;
  for (float t = 0; t < seconds; t = t + dt) {
    const SideInfo ia = Info(*a), ib = Info(*b);
    if (!ia.armed && !ib.armed) break;
    bool aliveA = false, aliveB = false;
    for (const BUnit& u : *a) aliveA = aliveA || u.hp > 0;
    for (const BUnit& u : *b) aliveB = aliveB || u.hp > 0;
    if (!aliveA || !aliveB) break;
    // the way the gap goes
    float closing = 0, opening = 0;
    const bool aKites = (kite & 1) && ia.moves && ia.reach > ib.reach && ia.slowest >= ib.slowest;
    const bool bKites = (kite & 2) && ib.moves && ib.reach > ia.reach && ib.slowest >= ia.slowest;
    if ((advancing & 1) && ia.moves && ia.armed && gap > ia.shortest && !aKites) closing += ia.slowest * dt;
    if ((advancing & 1) && ia.moves && ia.armed && aKites && gap > ia.reach) closing += ia.slowest * dt;
    if ((advancing & 2) && ib.moves && ib.armed && gap > ib.shortest && !bKites) closing += ib.slowest * dt;
    if ((advancing & 2) && ib.moves && ib.armed && bKites && gap > ib.reach) closing += ib.slowest * dt;
    if (aKites && gap < ia.reach) opening += ia.slowest * dt;
    if (bKites && gap < ib.reach) opening += ib.slowest * dt;
    const float before = gap;
    gap = std::max(0.0f, gap - closing + opening);
    if (aKites && opening > 0 && gap > ia.reach && before <= ia.reach) gap = ia.reach;
    if (bKites && opening > 0 && gap > ib.reach && before <= ib.reach) gap = ib.reach;
    // fire, both at once
    Fire(*a, *b, gap, dt, &dmgB);
    Fire(*b, *a, gap, dt, &dmgA);
    bool hit = false;
    for (size_t i = 0; i < a->size(); ++i) {
      if (dmgA[i] > 0) hit = true;
      (*a)[i].hp -= dmgA[i];
    }
    for (size_t i = 0; i < b->size(); ++i) {
      if (dmgB[i] > 0) hit = true;
      (*b)[i].hp -= dmgB[i];
    }
    if (!hit && closing == 0 && opening == 0) break;  // (nothing can reach and nothing moves: a standoff)
  }
}

// [r17-perf] Round 17 fix 2 (archive/ai-plans/round-17-perf.md): RunBattleOld's steps with the same floats in the same
// order, without its per-step work: each side keeps the units not yet dead (hp <= 0 never comes back: a dead unit takes
// no damage) in index order, so every loop over "all units, the dead skipped" reads the same units in the same order;
// Fire's list of targets by health is kept from step to step and put in order again by insertion (the order
// std::stable_sort gives a list in index order is the one by health, then index: one order, whichever way it is made);
// nothing is allocated after the first step. A side whose reach is short of the gap fires nothing (every shooter that
// fires has its range at the gap or beyond, so the reach does; a range that is not a number is waited for: such a unit
// fires at any gap), so the other side's damage is 0 and its health stays: no Fire. A side whose health did not change
// keeps its Info (it reads only health, damage, range and speed).
struct BSide {
  std::vector<BUnit>* u = nullptr;
  std::vector<int> live;   // the units with !(hp <= 0), by index
  std::vector<int> order;  // those with hp > 0, by health then index (Fire's stable sort)
  std::vector<float> dmg;  // the damage taken this step, by index (0 for every unit not in order)
};

SideInfo InfoOf(const BSide& s, bool* alive, bool* oddRange) {
  SideInfo f;
  bool first = true;
  *alive = false;
  *oddRange = false;
  for (int i : s.live) {
    const BUnit& u = (*s.u)[static_cast<size_t>(i)];
    *alive = *alive || u.hp > 0;
    if (u.hp <= 0) continue;
    if (u.dps > 0 && u.range != u.range) *oddRange = true;
    if (u.dps > 0) {
      f.reach = std::max(f.reach, u.range);
      f.shortest = first ? u.range : std::min(f.shortest, u.range);
      first = false;
      f.armed = true;
    }
    if (u.speed > 0) {
      f.slowest = f.moves ? std::min(f.slowest, u.speed) : u.speed;
      f.moves = true;
    }
  }
  return f;
}

void FireFast(const BSide& sh, BSide* tg, float gap, float dt) {
  const std::vector<BUnit>& shooters = *sh.u;
  const std::vector<BUnit>& targets = *tg->u;
  std::vector<float>& dmg = tg->dmg;
  for (int i : tg->live) dmg[static_cast<size_t>(i)] = 0.0f;
  std::vector<int>& order = tg->order;
  order.erase(std::remove_if(order.begin(), order.end(), [&](int i) { return !(targets[static_cast<size_t>(i)].hp > 0); }),
              order.end());
  for (size_t k = 1; k < order.size(); ++k) {  // (by health, then index)
    const int v = order[k];
    const float hv = targets[static_cast<size_t>(v)].hp;
    size_t j = k;
    while (j > 0) {
      const int w = order[j - 1];
      const float hw = targets[static_cast<size_t>(w)].hp;
      if (hv < hw || (hv == hw && v < w)) {
        order[j] = w;
        --j;
      } else {
        break;
      }
    }
    order[j] = v;
  }
  if (order.empty()) return;
  float spread = 0;
  size_t at = 0;
  for (int si : sh.live) {
    const BUnit& u = shooters[static_cast<size_t>(si)];
    if (u.hp <= 0 || u.dps <= 0 || u.range < gap) continue;
    const float shot = u.dps * u.acc * dt;
    spread = spread + shot * (1.0f - kFocus);
    float left = shot * kFocus;
    while (left > 0 && at < order.size()) {
      const size_t t = static_cast<size_t>(order[at]);
      const float need = targets[t].hp - dmg[t];
      if (left < need) {
        dmg[t] += left;
        left = 0;
      } else {
        dmg[t] += need;
        left -= need;
        ++at;
      }
    }
  }
  int standing = 0;
  for (int t : order)
    if (targets[static_cast<size_t>(t)].hp - dmg[static_cast<size_t>(t)] > 0) ++standing;
  if (standing > 0) {
    const float each = spread / static_cast<float>(standing);
    for (int t : order)
      if (targets[static_cast<size_t>(t)].hp - dmg[static_cast<size_t>(t)] > 0) dmg[static_cast<size_t>(t)] += each;
  }
}

void RunBattleFast(std::vector<BUnit>* a, std::vector<BUnit>* b, int advancing, int kite, float gap, float seconds) {
  const float dt = 0.5f;
  BSide A, B;
  for (BSide* sd : {&A, &B}) {
    sd->u = sd == &A ? a : b;
    sd->dmg.assign(sd->u->size(), 0.0f);
    for (int i = 0; i < static_cast<int>(sd->u->size()); ++i) {
      const float hp = (*sd->u)[static_cast<size_t>(i)].hp;
      if (!(hp <= 0)) sd->live.push_back(i);
      if (hp > 0) sd->order.push_back(i);
    }
  }
  SideInfo ia, ib;
  bool aliveA = false, aliveB = false, oddA = false, oddB = false, changedA = true, changedB = true;
  for (float t = 0; t < seconds; t = t + dt) {
    if (changedA) ia = InfoOf(A, &aliveA, &oddA);
    if (changedB) ib = InfoOf(B, &aliveB, &oddB);
    changedA = changedB = false;
    if (!ia.armed && !ib.armed) break;
    if (!aliveA || !aliveB) break;
    float closing = 0, opening = 0;
    const bool aKites = (kite & 1) && ia.moves && ia.reach > ib.reach && ia.slowest >= ib.slowest;
    const bool bKites = (kite & 2) && ib.moves && ib.reach > ia.reach && ib.slowest >= ia.slowest;
    if ((advancing & 1) && ia.moves && ia.armed && gap > ia.shortest && !aKites) closing += ia.slowest * dt;
    if ((advancing & 1) && ia.moves && ia.armed && aKites && gap > ia.reach) closing += ia.slowest * dt;
    if ((advancing & 2) && ib.moves && ib.armed && gap > ib.shortest && !bKites) closing += ib.slowest * dt;
    if ((advancing & 2) && ib.moves && ib.armed && bKites && gap > ib.reach) closing += ib.slowest * dt;
    if (aKites && gap < ia.reach) opening += ia.slowest * dt;
    if (bKites && gap < ib.reach) opening += ib.slowest * dt;
    const float before = gap;
    gap = std::max(0.0f, gap - closing + opening);
    if (aKites && opening > 0 && gap > ia.reach && before <= ia.reach) gap = ia.reach;
    if (bKites && opening > 0 && gap > ib.reach && before <= ib.reach) gap = ib.reach;
    const bool fireA = ia.armed && (oddA || !(ia.reach < gap)), fireB = ib.armed && (oddB || !(ib.reach < gap));
    if (fireA) FireFast(A, &B, gap, dt);
    if (fireB) FireFast(B, &A, gap, dt);
    bool hit = false;
    for (BSide* sd : {&A, &B}) {
      if (!(sd == &A ? fireB : fireA)) continue;  // (no damage taken: health as it was)
      bool& changed = sd == &A ? changedA : changedB;
      for (int i : sd->live) {
        const float d = sd->dmg[static_cast<size_t>(i)];
        if (d > 0) hit = true;
        if (!(d == 0.0f)) changed = true;
        (*sd->u)[static_cast<size_t>(i)].hp -= d;
      }
      if (changed)
        sd->live.erase(std::remove_if(sd->live.begin(), sd->live.end(),
                                      [&](int i) { return (*sd->u)[static_cast<size_t>(i)].hp <= 0; }),
                       sd->live.end());
    }
    if (!hit && closing == 0 && opening == 0) break;  // (nothing can reach and nothing moves: a standoff)
  }
}

// MOHO64_R17_BATTLE=old: RunBattleOld; =ab: both, on copies, every unit's health compared bit for bit (the
// differences logged, the counts every 20,000 calls); else RunBattleFast.
void RunBattle(std::vector<BUnit>* a, std::vector<BUnit>* b, int advancing, int kite, float gap, float seconds) {
  static const int mode = [] {
    const char* v = std::getenv("MOHO64_R17_BATTLE");
    return !v ? 0 : std::strcmp(v, "old") == 0 ? 1 : std::strcmp(v, "ab") == 0 ? 2 : 0;
  }();
  if (mode == 0) return RunBattleFast(a, b, advancing, kite, gap, seconds);
  if (mode == 1) return RunBattleOld(a, b, advancing, kite, gap, seconds);
  static uint64_t calls = 0, differ = 0;
  static double oldMs = 0, newMs = 0;
  std::vector<BUnit> a2 = *a, b2 = *b;
  const double t0 = prof::NowMs();
  RunBattleOld(a, b, advancing, kite, gap, seconds);
  const double t1 = prof::NowMs();
  RunBattleFast(&a2, &b2, advancing, kite, gap, seconds);
  newMs += prof::NowMs() - t1;
  oldMs += t1 - t0;
  ++calls;
  bool same = a2.size() == a->size() && b2.size() == b->size();
  for (size_t i = 0; same && i < a->size(); ++i) same = std::memcmp(&(*a)[i].hp, &a2[i].hp, sizeof(float)) == 0;
  for (size_t i = 0; same && i < b->size(); ++i) same = std::memcmp(&(*b)[i].hp, &b2[i].hp, sizeof(float)) == 0;
  if (!same && ++differ <= 50)
    Logf(LogLevel::Warning, "r17 battle ab DIFFER call %llu: %zu v %zu units, advancing %d kite %d gap %.3f seconds %.1f",
         static_cast<unsigned long long>(calls), a->size(), b->size(), advancing, kite, gap, seconds);
  if (!same || calls % 20000 == 0)
    Logf(LogLevel::Info, "r17 battle ab: calls %llu differ %llu; old %.1f ms new %.1f ms",
         static_cast<unsigned long long>(calls), static_cast<unsigned long long>(differ), oldMs, newMs);
}

void Losses(const std::vector<BUnit>& s, float* lost, float* left) {
  *lost = 0;
  *left = 0;
  for (const BUnit& u : s) {
    if (u.hp <= 0) {
      *lost = *lost + u.mass;
    } else {
      const float share = (u.hp0 - u.hp) / u.hp0;
      *lost = *lost + u.mass * share;
      *left = *left + u.mass * (1.0f - share);
    }
  }
}

int l_Battle(lua_State* L) {
  std::vector<BUnit> a, b;
  if (!ReadForce(L, 1, &a) || !ReadForce(L, 2, &b)) luaL_error(L, "ReforgedFast.Battle: expected two forces");
  const int advancing = static_cast<int>(luaL_optnumber(L, 3, 3));
  const float gap = static_cast<float>(luaL_optnumber(L, 4, 0));
  const float seconds = static_cast<float>(luaL_optnumber(L, 5, 90));
  const int kite = static_cast<int>(luaL_optnumber(L, 6, 0));
  RunBattle(&a, &b, advancing, kite, gap, seconds);
  float lostA, leftA, lostB, leftB;
  Losses(a, &lostA, &leftA);
  Losses(b, &lostB, &leftB);
  lua_pushnumber(L, lostA);
  lua_pushnumber(L, lostB);
  lua_pushnumber(L, leftA);
  lua_pushnumber(L, leftB);
  return 4;
}

// ReforgedFast.BattleTest(): fixed cases, a line of results for a test's log
int l_BattleTest(lua_State* L) {
  auto force = [](int n, float mass, float hp, float dps, float range, float speed) {
    std::vector<BUnit> s;
    for (int i = 0; i < n; ++i) s.push_back(BUnit{mass, hp, hp, dps, range, speed, 1.0f});
    return s;
  };
  std::string out;
  char buf[160];
  auto run = [&](const char* name, std::vector<BUnit> a, std::vector<BUnit> b, int adv, float gap, int kite) {
    RunBattle(&a, &b, adv, kite, gap, 90);
    float la, fa, lb, fb;
    Losses(a, &la, &fa);
    Losses(b, &lb, &fb);
    std::snprintf(buf, sizeof buf, "%s: lost %.0f / %.0f, left %.0f / %.0f; ", name, la, lb, fa, fb);
    out += buf;
  };
  run("even 10v10", force(10, 50, 300, 10, 20, 3), force(10, 50, 300, 10, 20, 3), 3, 60, 0);
  run("10v5", force(10, 50, 300, 10, 20, 3), force(5, 50, 300, 10, 20, 3), 3, 60, 0);
  run("kiter 26 v 18 coming", force(6, 50, 300, 10, 26, 3), force(6, 50, 300, 10, 18, 3), 2, 60, 1);
  run("26 v 18, no kiting", force(6, 50, 300, 10, 26, 3), force(6, 50, 300, 10, 18, 3), 2, 60, 0);
  run("slower kiter", force(6, 50, 300, 10, 26, 2), force(6, 50, 300, 10, 18, 3), 2, 60, 1);
  run("3 PD v 6 tanks coming", force(3, 100, 1500, 20, 26, 0), force(6, 50, 300, 10, 18, 3), 2, 60, 0);
  lua_pushstring(L, out.c_str());
  return 1;
}

// ---- ReforgedFast.Battle2 (round 3, plan step 3) -------------------------------------------------------
// The predictor that counts what reaches us. Our force stands at one place (0); each of theirs has its own distance
// from it. Their units come on (`theirsAdvance`) each at its own speed until its own reach covers us, else stand where
// they are (artillery and ships shelling, guns). Ours either stand (mode 0, hold), or come on at our slowest speed
// until the nearest of theirs is in our shortest reach (mode 1, meet), or go in to 15 of the nearest before firing
// (mode 2, assault). Every armed unit fires at what is in its reach, its damage spread evenly over those targets;
// indirect fire counts at `standAcc` against a side standing still and at 0.2 against one moving. The dead stop
// firing. Returns the mass each side loses (the dead in full, the hurt by the share of health lost), ours first,
// then the mass each has left. Floats in a fixed order, no threads.
//   ReforgedFast.Battle2(ours, theirs, mode, theirsAdvance, seconds, standAcc)
//     ours: { mass, hp, dps, range, speed, indirect (0/1), ... } (six a unit)
//     theirs: { mass, hp, dps, range, speed, indirect, distance, ... } (seven a unit)
struct B2Unit {
  float mass, hp, hp0, dps, range, speed;
  bool indirect;
  float dist;
};

bool ReadForce2(lua_State* L, int t, int per, std::vector<B2Unit>* out) {
  if (!lua_istable(L, t)) return false;
  float v[7];
  for (int i = 1;; i += per) {
    lua_rawgeti(L, t, i);
    const bool any = lua_type(L, -1) == LUA_TNUMBER;
    lua_pop(L, 1);
    if (!any) break;
    for (int k = 0; k < per; ++k) {
      lua_rawgeti(L, t, i + k);
      v[k] = lua_type(L, -1) == LUA_TNUMBER ? static_cast<float>(lua_tonumber(L, -1)) : 0.0f;
      lua_pop(L, 1);
    }
    B2Unit u{v[0], std::max(1.0f, v[1]), std::max(1.0f, v[1]), v[2], v[3], v[4], v[5] > 0.5f, per > 6 ? v[6] : 0.0f};
    out->push_back(u);
  }
  return true;
}

void RunBattle2(std::vector<B2Unit>* ours, std::vector<B2Unit>* theirs, int mode, bool theirsAdvance, float seconds, float standAcc) {
  const float dt = 0.5f;
  float shift = 0;  // how far our force has come on towards theirs
  std::vector<float> dmgO(ours->size()), dmgT(theirs->size());
  for (float t = 0; t < seconds; t = t + dt) {
    // ours: their slowest speed, their shortest reach, alive and armed
    float slow = 0, shortest = 0;
    bool anyO = false, moves = false, armedO = false;
    for (const B2Unit& u : *ours) {
      if (u.hp <= 0) continue;
      anyO = true;
      if (u.speed > 0) {
        slow = moves ? std::min(slow, u.speed) : u.speed;
        moves = true;
      }
      if (u.dps > 0) {
        shortest = armedO ? std::min(shortest, u.range) : u.range;
        armedO = true;
      }
    }
    float nearest = -1;
    bool anyT = false;
    for (const B2Unit& u : *theirs) {
      if (u.hp <= 0) continue;
      anyT = true;
      const float d = std::max(0.0f, u.dist - shift);
      if (nearest < 0 || d < nearest) nearest = d;
    }
    if (!anyO || !anyT) break;
    // movement
    bool oursMoving = false;
    if (mode == 1 && moves && armedO && nearest > shortest) {
      shift = shift + slow * dt;
      oursMoving = true;
    } else if (mode == 2 && moves && nearest > 15.0f) {
      shift = shift + slow * dt;
      oursMoving = true;
    }
    bool theirsMoving = false;
    if (theirsAdvance) {
      for (B2Unit& u : *theirs) {
        if (u.hp <= 0 || u.speed <= 0 || u.dps <= 0) continue;
        const float d = u.dist - shift;
        if (d > u.range) {
          u.dist = std::max(shift + u.range, u.dist - u.speed * dt);
          theirsMoving = true;
        }
      }
    }
    // fire: ours at theirs in reach, spread. Theirs sorted by distance (index the tie-break); a shooter of reach r
    // hits the first k of them, k by binary search; its share goes into a difference array over the order
    std::fill(dmgO.begin(), dmgO.end(), 0.0f);
    std::fill(dmgT.begin(), dmgT.end(), 0.0f);
    bool hit = false;
    std::vector<int> order;
    for (int j = 0; j < static_cast<int>(theirs->size()); ++j)
      if ((*theirs)[j].hp > 0) order.push_back(j);
    std::vector<float> dist(order.size());
    std::stable_sort(order.begin(), order.end(), [&](int x, int y) { return (*theirs)[x].dist < (*theirs)[y].dist; });
    for (size_t k = 0; k < order.size(); ++k) dist[k] = std::max(0.0f, (*theirs)[order[k]].dist - shift);
    std::vector<float> diff(order.size() + 1, 0.0f);
    for (const B2Unit& sh : *ours) {
      if (sh.hp <= 0 || sh.dps <= 0) continue;
      const size_t k = static_cast<size_t>(std::upper_bound(dist.begin(), dist.end(), sh.range) - dist.begin());
      if (k == 0) continue;
      const float acc = sh.indirect ? (theirsMoving ? 0.2f : standAcc) : 1.0f;
      const float each = sh.dps * acc * dt / static_cast<float>(k);
      diff[0] += each;
      diff[k] -= each;
      hit = true;
    }
    float run = 0;
    for (size_t k = 0; k < order.size(); ++k) {
      run = run + diff[k];
      dmgT[order[k]] += run;
    }
    int aliveO = 0;
    for (const B2Unit& u : *ours)
      if (u.hp > 0) ++aliveO;
    float onOurs = 0;
    for (const B2Unit& sh : *theirs) {
      if (sh.hp <= 0 || sh.dps <= 0) continue;
      if (std::max(0.0f, sh.dist - shift) > sh.range) continue;
      const float acc = sh.indirect ? (oursMoving ? 0.2f : standAcc) : 1.0f;
      onOurs = onOurs + sh.dps * acc * dt;
      hit = true;
    }
    if (aliveO > 0) {
      const float each = onOurs / static_cast<float>(aliveO);
      for (size_t i = 0; i < ours->size(); ++i)
        if ((*ours)[i].hp > 0) dmgO[i] += each;
    }
    for (size_t i = 0; i < ours->size(); ++i) (*ours)[i].hp -= dmgO[i];
    for (size_t j = 0; j < theirs->size(); ++j) (*theirs)[j].hp -= dmgT[j];
    if (!hit && !oursMoving && !theirsMoving) break;  // (out of each other's reach and nothing coming on)
  }
}

void Losses2(const std::vector<B2Unit>& s, float* lost, float* left) {
  *lost = 0;
  *left = 0;
  for (const B2Unit& u : s) {
    if (u.hp <= 0) {
      *lost = *lost + u.mass;
    } else {
      const float share = (u.hp0 - u.hp) / u.hp0;
      *lost = *lost + u.mass * share;
      *left = *left + u.mass * (1.0f - share);
    }
  }
}

int l_Battle2(lua_State* L) {
  std::vector<B2Unit> a, b;
  if (!ReadForce2(L, 1, 6, &a) || !ReadForce2(L, 2, 7, &b)) luaL_error(L, "ReforgedFast.Battle2: expected two forces");
  const int mode = static_cast<int>(luaL_optnumber(L, 3, 0));
  const bool adv = lua_toboolean(L, 4) != 0;
  const float seconds = static_cast<float>(luaL_optnumber(L, 5, 90));
  const float standAcc = static_cast<float>(luaL_optnumber(L, 6, 1));
  RunBattle2(&a, &b, mode, adv, seconds, standAcc);
  float lostA, leftA, lostB, leftB;
  Losses2(a, &lostA, &leftA);
  Losses2(b, &lostB, &leftB);
  lua_pushnumber(L, lostA);
  lua_pushnumber(L, lostB);
  lua_pushnumber(L, leftA);
  lua_pushnumber(L, leftB);
  return 4;
}

// ---- ReforgedFast.EcoForecast (round 6, task R, plan item 5a) ----------------------------------------------------
// The economy ahead, tick by tick, by the rules the calculator measured in the engine (tools/eco_calc/calc.js): a
// shortage gives every build the same share, the lower of mass's and energy's (stored plus this tick's income over
// what is asked); producers with upkeep produce at the energy share; a build progresses on the last tick's share and
// is charged at this tick's; a finished build adds what it produces, its upkeep and its storage. Single precision,
// a fixed order, no clock: the same answer on every machine.
//   ReforgedFast.EcoForecast(s, ticks)
//     s = { m, e (stored), cm, ce (capacities), pm (mass a second, not cut by energy), pmu (mass a second of producers
//           with upkeep), pe (energy a second), up (upkeep a second),
//           jobs = { { m, e (asked a second at the full share), dF (progress a tick at the full share), left
//                      (fraction to go), at (the tick it begins, 0 now), ym, ye, yu, ycm, yce (what it adds when it
//                      stands: mass, energy, upkeep a second; storage), again (ticks: when it stands its builder begins
//                      the like again after that long, drawing as before and adding nothing more; 0: once) }, ... } }
//     (finish: each build's first standing)
//     returns { finish = { tick or -1, ... }, stallE, firstE, stallM, firstM, capM, m, e }: ticks short of energy and
//     the first (-1: none), the same for mass, ticks with mass at its cap and more coming in, what is stored at the end
//     [r18] and in s, each left out: rec = { mass a second by bucket of recT ticks (100), ... } (the reclaim ahead as it
//     comes in), floorM (jobs with flex = 1 ask nothing while the mass store is under it: the units the AI holds back);
//     returned too: lowM, lowMAt, lowE, lowEAt (the lowest stores and their ticks), lostM (mass over the cap, lost)
namespace {
struct EcoJob {
  float m = 0, e = 0, dF = 0, left = 1, ym = 0, ye = 0, yu = 0, ycm = 0, yce = 0;
  int at = 0, finish = -1, again = 0;
  bool flex = false;
  bool over = false;
};
float Field(lua_State* L, int t, const char* k, float def) {
  GetField(L, t, k);
  const float v = lua_type(L, -1) == LUA_TNUMBER ? static_cast<float>(lua_tonumber(L, -1)) : def;
  lua_pop(L, 1);
  return v;
}
void SetNum(lua_State* L, const char* k, float v) {
  lua_pushstring(L, k);
  lua_pushnumber(L, v);
  lua_rawset(L, -3);
}
}  // namespace

int l_EcoForecast(lua_State* L) {
  luaL_checktype(L, 1, LUA_TTABLE);
  const int ticks = static_cast<int>(luaL_optnumber(L, 2, 900));
  float m = Field(L, 1, "m", 0), e = Field(L, 1, "e", 0), cm = Field(L, 1, "cm", 650), ce = Field(L, 1, "ce", 4000);
  float pm = Field(L, 1, "pm", 0), pmu = Field(L, 1, "pmu", 0), pe = Field(L, 1, "pe", 0), up = Field(L, 1, "up", 0);
  std::vector<EcoJob> jobs;
  GetField(L, 1, "jobs");
  if (lua_istable(L, -1)) {
    const int jt = lua_gettop(L);
    for (int i = 1;; ++i) {
      lua_rawgeti(L, jt, i);
      if (!lua_istable(L, -1)) { lua_pop(L, 1); break; }
      const int j = lua_gettop(L);
      EcoJob b;
      b.m = Field(L, j, "m", 0); b.e = Field(L, j, "e", 0); b.dF = Field(L, j, "dF", 0); b.left = Field(L, j, "left", 1);
      b.ym = Field(L, j, "ym", 0); b.ye = Field(L, j, "ye", 0); b.yu = Field(L, j, "yu", 0);
      b.ycm = Field(L, j, "ycm", 0); b.yce = Field(L, j, "yce", 0);
      b.at = static_cast<int>(Field(L, j, "at", 0));
      b.again = static_cast<int>(Field(L, j, "again", 0));
      b.flex = Field(L, j, "flex", 0) > 0;
      jobs.push_back(b);
      lua_pop(L, 1);
    }
  }
  lua_pop(L, 1);
  // [r18] the reclaim ahead by the time it comes in, and the store under which the flex jobs wait
  const float floorM = Field(L, 1, "floorM", -1.0f);
  const int recT = std::max(1, static_cast<int>(Field(L, 1, "recT", 100)));
  std::vector<float> rec;
  GetField(L, 1, "rec");
  if (lua_istable(L, -1)) {
    const int rt = lua_gettop(L);
    for (int i = 1;; ++i) {
      lua_rawgeti(L, rt, i);
      if (lua_type(L, -1) != LUA_TNUMBER) { lua_pop(L, 1); break; }
      rec.push_back(static_cast<float>(lua_tonumber(L, -1)));
      lua_pop(L, 1);
    }
  }
  lua_pop(L, 1);
  float lowM = m, lowE = e, lostM = 0;
  int lowMAt = 0, lowEAt = 0;
  int stallE = 0, firstE = -1, stallM = 0, firstM = -1, capM = 0;
  float sPrev = 1.0f;
  const float tenth = 0.1f;
  for (int t = 1; t <= ticks; ++t) {
    float reqM = 0, reqE = up * tenth;
    const bool flexOn = !(m < floorM);
    for (const EcoJob& b : jobs) if (!b.over && t >= b.at && (flexOn || !b.flex)) { reqM += b.m * tenth; reqE += b.e * tenth; }
    const float inE = pe * tenth;
    const float effE = reqE > 0 ? std::min(1.0f, (e + inE) / reqE) : 1.0f;
    float inM = pm * tenth + pmu * effE * tenth;
    if (const size_t rb = static_cast<size_t>((t - 1) / recT); rb < rec.size()) inM += rec[rb] * tenth;
    const float effM = reqM > 0 ? std::min(1.0f, (m + inM) / reqM) : 1.0f;
    const float s = std::min(effM, effE);
    float spendM = 0, spendE = up * tenth * effE;
    for (EcoJob& b : jobs) {
      if (b.over || t < b.at || (b.flex && !flexOn)) continue;
      spendM += b.m * tenth * s;
      spendE += b.e * tenth * s;
      b.left -= b.dF * (t == b.at ? 1.0f : sPrev);
      if (b.left <= 0) {
        if (b.finish < 0) {
          b.finish = t;
          pe += b.ye;
          if (b.yu > 0) { pmu += b.ym; up += b.yu; } else pm += b.ym;
          cm += b.ycm;
          ce += b.yce;
        }
        if (b.again > 0) { b.left = 1; b.at = t + b.again; } else b.over = true;
      }
    }
    sPrev = s;
    if (effE < 0.999f) { ++stallE; if (firstE < 0) firstE = t; }
    if (effM < 0.999f) { ++stallM; if (firstM < 0) firstM = t; }
    m = m + inM - spendM;
    e = e + inE - spendE;
    if (m >= cm) { if (inM > spendM) { ++capM; lostM += m - cm; } m = cm; }
    if (e > ce) e = ce;
    if (m < 0) m = 0;
    if (e < 0) e = 0;
    if (m < lowM) { lowM = m; lowMAt = t; }
    if (e < lowE) { lowE = e; lowEAt = t; }
  }
  lua_newtable(L);
  lua_pushstring(L, "finish");
  lua_newtable(L);
  for (size_t i = 0; i < jobs.size(); ++i) {
    lua_pushnumber(L, static_cast<lua_Number>(jobs[i].finish));
    lua_rawseti(L, -2, static_cast<int>(i + 1));
  }
  lua_rawset(L, -3);
  SetNum(L, "stallE", static_cast<float>(stallE));
  SetNum(L, "firstE", static_cast<float>(firstE));
  SetNum(L, "stallM", static_cast<float>(stallM));
  SetNum(L, "firstM", static_cast<float>(firstM));
  SetNum(L, "capM", static_cast<float>(capM));
  SetNum(L, "m", m);
  SetNum(L, "e", e);
  SetNum(L, "lowM", lowM);
  SetNum(L, "lowMAt", static_cast<float>(lowMAt));
  SetNum(L, "lowE", lowE);
  SetNum(L, "lowEAt", static_cast<float>(lowEAt));
  SetNum(L, "lostM", lostM);
  return 1;
}


// ---- [r18] ReforgedFast.Reclaimers, ReclaimAhead, EcoUnits (round 18, 2026-12-28: the Reforged AI's economy) --------
// What the calculator reads of the AI's OWN army, from the engine itself (exact: adjacency, the commander's upgrades and
// the Paragon included), in the units' order (entity id). No clock, no dice, single precision: the same on every machine.
//   ReforgedFast.Reclaimers(army)
//     one row of six for each unit with a Reclaim order in its queue or reclaiming now:
//     { unit, mass taken so far, energy taken so far, 1 while it reclaims (0 on its way), Reclaim orders queued, ... }
//     (five a unit), n
//   ReforgedFast.ReclaimAhead(army, buckets, bucketTicks [, maxItems])
//     each of those units carried through its own queued orders second by second: the walk (straight, at its speed), then
//     the work at the time GetReclaimCosts gives; a prop two of them take is taken once. Returns rows of seven a unit
//     { unit, 1 working / 0 walking, seconds to its next item, mass in its queue, seconds to its queue's end (inside the
//       time asked, else -1), mass from the item it works on now by bucket { ... }, mass from later items by bucket { ... } }
//   ReforgedFast.EcoUnits(army)
//     five a unit for each finished unit that makes or asks something: { unit, mass made, energy made, mass asked, energy
//     asked (a second, as the scripts set them; 0 while switched off), ... }
namespace {
Army* ArmyArg(lua_State* L, int i) {
  const int a = static_cast<int>(luaL_checknumber(L, i));
  Sim* sim = S(L);
  if (!sim || a < 1 || a > static_cast<int>(sim->armies().size())) return nullptr;
  return sim->armies()[static_cast<size_t>(a - 1)].get();
}

int ReclaimOrders(const Unit* u) {
  int n = 0;
  for (const auto& c : u->commands) if (c && c->type == CommandType::Reclaim) ++n;
  return n;
}

bool AliveOwn(const Unit* u) { return u && !u->dead && !u->destroyQueued && !u->beingBuilt; }

float TopSpeed(const Unit* u) {
  const auto& m = u->motion;
  const float v = m.maxSpeedU594 > 0 ? m.maxSpeedU594 : (m.bp ? m.bp->maxSpeed * m.speedMult : 0.0f);
  return v > 0.1f ? v : 0.1f;
}
}  // namespace

int l_Reclaimers(lua_State* L) {
  Army* army = ArmyArg(L, 1);
  lua_settop(L, 0);
  lua_newtable(L);
  int n = 0;
  if (army) {
    for (Unit* u : army->units) {
      if (!AliveOwn(u)) continue;
      const bool now = u->unitStates.Has(US("Reclaiming"));
      const int q = ReclaimOrders(u);
      if (!now && q == 0) continue;
      PushObject(L, u);
      lua_rawseti(L, 1, ++n);
      lua_pushnumber(L, u->reclaimTaken[kMass]);
      lua_rawseti(L, 1, ++n);
      lua_pushnumber(L, u->reclaimTaken[kEnergy]);
      lua_rawseti(L, 1, ++n);
      lua_pushnumber(L, now ? 1 : 0);
      lua_rawseti(L, 1, ++n);
      lua_pushnumber(L, static_cast<lua_Number>(q));
      lua_rawseti(L, 1, ++n);
    }
  }
  lua_pushnumber(L, static_cast<lua_Number>(n / 5));
  return 2;
}

int l_ReclaimAhead(lua_State* L) {
  Army* army = ArmyArg(L, 1);
  const int nb = std::clamp(static_cast<int>(luaL_optnumber(L, 2, 18)), 1, 60);
  const int bt = std::clamp(static_cast<int>(luaL_optnumber(L, 3, 100)), 10, 600);
  const int maxItems = std::clamp(static_cast<int>(luaL_optnumber(L, 4, 24)), 1, 64);
  lua_settop(L, 0);
  lua_newtable(L);
  if (!army) return 1;
  Sim& sim = *S(L);
  struct Item { size_t prop; float x, z, reach, secs, mass; };  // (secs, mass: for the whole prop)
  struct Prop { uint32_t id; float left; };
  struct Eng { Unit* u; bool working; float x, z, speed, reach; std::vector<Item> items; size_t at = 0; float walk = 0; bool begun = false;
               float next = 0, queue = 0, end = -1; std::vector<float> now, later; };
  std::vector<Eng> engs;
  std::vector<Prop> props;
  const auto propOf = [&](uint32_t id, float left) {
    for (size_t i = 0; i < props.size(); ++i) if (props[i].id == id) return i;
    props.push_back({id, left});
    return props.size() - 1;
  };
  for (Unit* u : army->units) {
    if (!AliveOwn(u) || !u->bpData) continue;
    const bool now = u->unitStates.Has(US("Reclaiming"));
    if (!now && ReclaimOrders(u) == 0) continue;
    Eng g;
    g.u = u;
    g.working = now;
    g.x = u->position.x;
    g.z = u->position.z;
    g.speed = TopSpeed(u);
    g.reach = u->bpData->maxBuildDistance;
    std::vector<uint32_t> ids;
    if (now && u->focusId) ids.push_back(u->focusId);
    for (const auto& c : u->commands) {
      if (static_cast<int>(ids.size()) >= maxItems) break;
      if (c && c->type == CommandType::Reclaim && c->targetId && std::find(ids.begin(), ids.end(), c->targetId) == ids.end()) ids.push_back(c->targetId);
    }
    for (const uint32_t id : ids) {
      Entity* e = sim.FindEntity(id);
      if (!e || e->destroyQueued || e->dead) continue;
      float secs = 0, energy = 0, mass = 0;
      if (!ReclaimCostsOf(sim, L, u, e, &secs, &energy, &mass)) continue;
      if (!(secs >= 0.1f)) secs = 0.1f;
      const float health = e->maxHealth > 0 ? e->health / e->maxHealth : 1.0f;
      const float left = std::clamp(std::min(e->fractionComplete, health), 0.0f, 1.0f);
      if (left <= 0) continue;
      g.items.push_back({propOf(id, left), e->position.x, e->position.z, g.reach, secs, mass > 0 ? mass : 0.0f});
      g.queue += (mass > 0 ? mass : 0.0f) * left;
    }
    g.now.assign(static_cast<size_t>(nb), 0.0f);
    g.later.assign(static_cast<size_t>(nb), 0.0f);
    engs.push_back(std::move(g));
  }
  // (second by second, the engineers in turn: who comes to a prop later finds what is left of it)
  const int seconds = nb * bt / 10;
  const auto dist = [](float ax, float az, float bx, float bz) {
    const float dx = ax - bx, dz = az - bz;
    return std::sqrt(dx * dx + dz * dz);
  };
  for (Eng& g : engs) {
    if (!g.items.empty() && !g.working) g.walk = std::max(0.0f, dist(g.x, g.z, g.items[0].x, g.items[0].z) - g.reach) / g.speed;
    g.next = g.walk;
  }
  for (int s = 0; s < seconds; ++s) {
    const size_t b = static_cast<size_t>(s * 10 / bt);
    for (Eng& g : engs) {
      float time = 1.0f;
      while (time > 0 && g.at < g.items.size()) {
        if (g.walk > 0) {
          // (each step ends the walk or the second: no remainder that rounding could keep for ever)
          if (g.walk >= time) { g.walk -= time; time = 0; break; }
          time -= g.walk;
          g.walk = 0;
          continue;
        }
        const Item& it = g.items[g.at];
        Prop& p = props[it.prop];
        if (p.left > 0) {
          float& got = (g.at == 0 && g.working ? g.now : g.later)[b];
          const float need = p.left * it.secs;
          if (need > time) {
            const float share = std::min(p.left, time / it.secs);
            p.left -= share;
            got += share * it.mass;
            time = 0;
            break;
          }
          got += p.left * it.mass;
          p.left = 0;
          time -= need;
        }
        // (the next one: from where it stood, in reach of this one)
        const Item* last = &it;
        ++g.at;
        if (g.at < g.items.size()) {
          const Item& nx = g.items[g.at];
          g.walk = 0.4f + std::max(0.0f, dist(last->x, last->z, nx.x, nx.z) - g.reach) / g.speed;
        } else {
          g.end = static_cast<float>(s) + 1.0f - time;
        }
      }
    }
  }
  int n = 0;
  const auto put = [&](lua_Number v) { lua_pushnumber(L, v); lua_rawseti(L, 1, ++n); };
  const auto putList = [&](const std::vector<float>& v) {
    lua_newtable(L);
    for (size_t i = 0; i < v.size(); ++i) {
      lua_pushnumber(L, v[i]);
      lua_rawseti(L, -2, static_cast<int>(i + 1));
    }
    lua_rawseti(L, 1, ++n);
  };
  for (Eng& g : engs) {
    PushObject(L, g.u);
    lua_rawseti(L, 1, ++n);
    put(g.working ? 1 : 0);
    put(g.next);
    put(g.queue);
    put(g.items.empty() ? 0.0f : g.end);
    putList(g.now);
    putList(g.later);
  }
  lua_pushnumber(L, static_cast<lua_Number>(n / 7));
  return 2;
}

int l_EcoUnits(lua_State* L) {
  Army* army = ArmyArg(L, 1);
  lua_settop(L, 0);
  lua_newtable(L);
  int n = 0;
  if (army) {
    for (Unit* u : army->units) {
      if (!AliveOwn(u)) continue;
      const float pm = u->productionActive ? u->production[kMass] : 0.0f, pe = u->productionActive ? u->production[kEnergy] : 0.0f;
      const float cm = u->consumptionActive ? u->consumption[kMass] : 0.0f, ce = u->consumptionActive ? u->consumption[kEnergy] : 0.0f;
      if (pm == 0 && pe == 0 && cm == 0 && ce == 0) continue;
      PushObject(L, u);
      lua_rawseti(L, 1, ++n);
      lua_pushnumber(L, pm);
      lua_rawseti(L, 1, ++n);
      lua_pushnumber(L, pe);
      lua_rawseti(L, 1, ++n);
      lua_pushnumber(L, cm);
      lua_rawseti(L, 1, ++n);
      lua_pushnumber(L, ce);
      lua_rawseti(L, 1, ++n);
    }
  }
  lua_pushnumber(L, static_cast<lua_Number>(n / 5));
  return 2;
}

// ---- ReforgedFast.Battle3 (round 6, the fight work, review 9) ------------------------------------------
// The fight simulator measured against the game (tools/fight/sim.py is its reference, line for line): every unit at
// its own place; each walks at its speed to the nearest enemy, firing as it goes, and stops once the nearest enemy is
// within its kind's measured share of its reach (unarmed escorts at `unarmedStop`); each weapon takes the nearest
// enemy in its reach (counted to the target's edge, `pad` x its half size) and fires on its own cycle; a firing's
// shots land after their flight (distance / speed, 1.6 x for arcs); whole hits come from the measured share of the
// shooter's kind against the target's kind, moving or standing, spread evenly over the shots (no dice); shots at the
// dying are wasted; shields take damage first; health and shields regenerate; units keep out of each other. Doubles
// in a fixed order, no clock, no dice: the same answer on every machine.
//   ReforgedFast.Battle3(units, kinds, shares, opts)
//     units: { side (0 ours, 1 theirs), kind (1-based), x, z, health, shield, ... } (six a unit)
//     kinds: { { mass, maxHealth, regen, shieldMax, shieldRegen, speed, accel, radius, stopShare,
//                w = { maxR, minR, damage, salvo, hits, salvoDelay, cycle, shotSpeed, indirect (0/1), ... } (nine a
//                weapon) }, ... }
//     shares: { ... } K x K x 2: the share for shooter kind s at target kind t, standing then moving, at
//             ((s - 1) * K + (t - 1)) * 2 + 1 (+1 moving)
//     opts: { seconds = 180, dt = 0.1, aim = 0.5, pad = 1, sep = 1, unarmedStop = 25 }
//     (round 12: kinds[i].splash = { [weapon] = radius, ... }, optional: that weapon's shots hurt every unit of the
//     target's side within the radius; kinds[i][10], optional: the kind kites at that share of its reach;
//     reforged_b3.h)
//   returns lostOurs, lostTheirs (mass: the dead whole, the hurt by the share of health lost), deadOurs, deadTheirs,
//   seconds
namespace {
double NumAt(lua_State* L, int t, int i, double def) {
  lua_rawgeti(L, t, i);
  const double v = lua_type(L, -1) == LUA_TNUMBER ? static_cast<double>(lua_tonumber(L, -1)) : def;
  lua_pop(L, 1);
  return v;
}
}  // namespace

int l_Battle3(lua_State* L) {
  if (!lua_istable(L, 1) || !lua_istable(L, 2) || !lua_istable(L, 3)) luaL_error(L, "ReforgedFast.Battle3: expected units, kinds, shares");
  const bool hasOpts = lua_istable(L, 4);
  b3::Opts o;
  o.seconds = hasOpts ? Field(L, 4, "seconds", 180) : 180;
  o.dt = hasOpts ? Field(L, 4, "dt", 0.1f) : 0.1;
  o.aim = hasOpts ? Field(L, 4, "aim", 0.5f) : 0.5;
  o.pad = hasOpts ? Field(L, 4, "pad", 1) : 1;
  o.sep = hasOpts ? Field(L, 4, "sep", 1) : 1;
  o.unarmedStop = hasOpts ? Field(L, 4, "unarmedStop", 25) : 25;
  // kinds
  std::vector<b3::Kind> kinds;
  for (int i = 1;; ++i) {
    lua_rawgeti(L, 2, i);
    if (!lua_istable(L, -1)) {
      lua_pop(L, 1);
      break;
    }
    const int kt = lua_gettop(L);
    b3::Kind k;
    k.mass = NumAt(L, kt, 1, 0);
    k.maxhp = std::max(1.0, NumAt(L, kt, 2, 1));
    k.regen = NumAt(L, kt, 3, 0);
    k.shmax = NumAt(L, kt, 4, 0);
    k.shregen = NumAt(L, kt, 5, 0);
    k.speed = NumAt(L, kt, 6, 0);
    k.accel = NumAt(L, kt, 7, 10);
    k.r = NumAt(L, kt, 8, 0.5);
    k.stop = NumAt(L, kt, 9, 0.68);
    k.kite = std::max(0.0, NumAt(L, kt, 10, 0));
    GetField(L, kt, "w");
    if (lua_istable(L, -1)) {
      const int wt = lua_gettop(L);
      for (int j = 1;; j += 9) {
        lua_rawgeti(L, wt, j);
        const bool any = lua_type(L, -1) == LUA_TNUMBER;
        lua_pop(L, 1);
        if (!any) break;
        b3::Weapon w;
        w.maxR = NumAt(L, wt, j, 0);
        w.minR = NumAt(L, wt, j + 1, 0);
        w.dmg = NumAt(L, wt, j + 2, 0);
        w.salvo = std::max(1, static_cast<int>(NumAt(L, wt, j + 3, 1) + 0.5));
        w.hits = std::max(1, static_cast<int>(NumAt(L, wt, j + 4, 1) + 0.5));
        w.salvoDelay = NumAt(L, wt, j + 5, 0);
        w.cool = std::max(0.01, NumAt(L, wt, j + 6, 1));
        w.speed = NumAt(L, wt, j + 7, 0);
        w.indirect = NumAt(L, wt, j + 8, 0) > 0.5;
        k.ws.push_back(w);
        k.reach = std::max(k.reach, w.maxR);
      }
    }
    lua_pop(L, 1);
    // (round 12) the splashes, by weapon (1-based)
    GetField(L, kt, "splash");
    if (lua_istable(L, -1)) {
      const int st = lua_gettop(L);
      for (size_t j = 0; j < k.ws.size(); ++j) k.ws[j].splash = std::max(0.0, NumAt(L, st, static_cast<int>(j) + 1, 0));
    }
    lua_pop(L, 2);
    kinds.push_back(k);
  }
  const int K = static_cast<int>(kinds.size());
  std::vector<double> shares(static_cast<size_t>(K) * K * 2, 1.0);
  for (size_t i = 0; i < shares.size(); ++i) shares[i] = NumAt(L, 3, static_cast<int>(i) + 1, 1.0);
  // units
  std::vector<b3::Unit> us;
  for (int i = 1;; i += 6) {
    lua_rawgeti(L, 1, i);
    const bool any = lua_type(L, -1) == LUA_TNUMBER;
    lua_pop(L, 1);
    if (!any) break;
    b3::Unit u;
    u.side = NumAt(L, 1, i, 0) > 0.5 ? 1 : 0;
    u.kind = static_cast<int>(NumAt(L, 1, i + 1, 1) + 0.5) - 1;
    if (u.kind < 0 || u.kind >= K) continue;
    u.x = NumAt(L, 1, i + 2, 0);
    u.y = NumAt(L, 1, i + 3, 0);
    u.hp = NumAt(L, 1, i + 4, kinds[u.kind].maxhp);
    u.shield = NumAt(L, 1, i + 5, 0);
    u.guns.resize(kinds[u.kind].ws.size());
    us.push_back(u);
  }
  const b3::Result r = b3::Run(kinds, us, shares, o);
  lua_pushnumber(L, static_cast<lua_Number>(r.lost[0]));
  lua_pushnumber(L, static_cast<lua_Number>(r.lost[1]));
  lua_pushnumber(L, static_cast<lua_Number>(r.dead[0]));
  lua_pushnumber(L, static_cast<lua_Number>(r.dead[1]));
  lua_pushnumber(L, static_cast<lua_Number>(r.seconds));
  return 5;
}

// ---- ReforgedFast.Battle4 (round 14 F1, 2026-12-04): Battle3 with layers, bubble shields and missile defence -----
// reforged_b3.h's b4 loop (C2's round-13 extended model, fitted on 108 arena fights; archive/ai-plans/
// round-13-mix-table.md). Battle3 stays as it is. Called by shadow.lua's Fight (the kinds, shares and stances built
// there from the blueprints and fightdata.lua's R14 corrections); nothing calls it in a flag-off game.
//   ReforgedFast.Battle4(units, kinds, shares, opts)
//     units, shares, opts: as Battle3's
//     kinds: { { mass, maxHealth, regen, shieldMax, shieldRegen, speed, accel, radius, stopShare, kite,
//                w = { maxR, minR, damage, salvo, hits, salvoDelay, cycle, shotSpeed, indirect (0/1), splash,
//                      mask (1 ground, 2 air, 3 both), missile (0/1), ... } (twelve a weapon),
//                air = 0/1, bubble = radius, recharge = seconds, tmd = { reach, seconds },
//                vision = radius, spotter = 0/1, structure = 0/1 (round 15, used only with opts.vision /
//                opts.spotFirst* / opts.known*) }, ... }
//     opts: Battle3's, and (round 15) vision = 0/1, spotFirstOurs = 0/1, spotFirstTheirs = 0/1, knownOurs = 0/1 (our
//     buildings known to the enemy without sight), knownTheirs = 0/1, visionMin = reach (with vision, only weapons
//     reaching farther need sight)
//       (speed 0 holds: a held unit; kite > 0: backs off from the nearest enemy it can hit nearer than that share
//       of its reach, firing)
//   returns lostOurs, lostTheirs, deadOurs, deadTheirs, seconds, { mass lost by kind (1-based) }
int l_Battle4(lua_State* L) {
  if (!lua_istable(L, 1) || !lua_istable(L, 2) || !lua_istable(L, 3)) luaL_error(L, "ReforgedFast.Battle4: expected units, kinds, shares");
  const bool hasOpts = lua_istable(L, 4);
  b4::Opts o;
  o.seconds = hasOpts ? Field(L, 4, "seconds", 180) : 180;
  o.dt = hasOpts ? Field(L, 4, "dt", 0.1f) : 0.1;
  o.aim = hasOpts ? Field(L, 4, "aim", 0.5f) : 0.5;
  o.pad = hasOpts ? Field(L, 4, "pad", 1) : 1;
  o.sep = hasOpts ? Field(L, 4, "sep", 1) : 1;
  o.unarmedStop = hasOpts ? Field(L, 4, "unarmedStop", 25) : 25;
  // (round 15) optional: opts.vision = 1 (weapons take only what their side sees), opts.spotFirstOurs / spotFirstTheirs
  // = 1 (that side shoots spotters first)
  o.vision = hasOpts && Field(L, 4, "vision", 0) > 0.5f;
  o.spotFirst[0] = hasOpts && Field(L, 4, "spotFirstOurs", 0) > 0.5f;
  o.spotFirst[1] = hasOpts && Field(L, 4, "spotFirstTheirs", 0) > 0.5f;
  o.known[0] = hasOpts && Field(L, 4, "knownOurs", 0) > 0.5f;
  o.known[1] = hasOpts && Field(L, 4, "knownTheirs", 0) > 0.5f;
  o.visionMin = hasOpts ? std::max(0.0f, Field(L, 4, "visionMin", 0)) : 0;
  std::vector<b4::Kind> kinds;
  for (int i = 1;; ++i) {
    lua_rawgeti(L, 2, i);
    if (!lua_istable(L, -1)) {
      lua_pop(L, 1);
      break;
    }
    const int kt = lua_gettop(L);
    b4::Kind k;
    k.mass = NumAt(L, kt, 1, 0);
    k.maxhp = std::max(1.0, NumAt(L, kt, 2, 1));
    k.regen = NumAt(L, kt, 3, 0);
    k.shmax = NumAt(L, kt, 4, 0);
    k.shregen = NumAt(L, kt, 5, 0);
    k.speed = NumAt(L, kt, 6, 0);
    k.accel = NumAt(L, kt, 7, 10);
    k.r = NumAt(L, kt, 8, 0.5);
    k.stop = NumAt(L, kt, 9, 0.68);
    k.kite = std::max(0.0, NumAt(L, kt, 10, 0));
    k.air = Field(L, kt, "air", 0) > 0.5f;
    k.bubble = std::max(0.0, static_cast<double>(Field(L, kt, "bubble", 0)));
    k.recharge = std::max(0.0, static_cast<double>(Field(L, kt, "recharge", 0)));
    k.vision = std::max(0.0, static_cast<double>(Field(L, kt, "vision", 0)));
    k.spotter = Field(L, kt, "spotter", 0) > 0.5f;
    k.structure = Field(L, kt, "structure", 0) > 0.5f;
    GetField(L, kt, "tmd");
    if (lua_istable(L, -1)) {
      const int tt = lua_gettop(L);
      k.tmdReach = std::max(0.0, NumAt(L, tt, 1, 0));
      k.tmdCool = std::max(0.0, NumAt(L, tt, 2, 0));
    }
    lua_pop(L, 1);
    GetField(L, kt, "w");
    if (lua_istable(L, -1)) {
      const int wt = lua_gettop(L);
      for (int j = 1;; j += 12) {
        lua_rawgeti(L, wt, j);
        const bool any = lua_type(L, -1) == LUA_TNUMBER;
        lua_pop(L, 1);
        if (!any) break;
        b4::Weapon w;
        w.maxR = NumAt(L, wt, j, 0);
        w.minR = NumAt(L, wt, j + 1, 0);
        w.dmg = NumAt(L, wt, j + 2, 0);
        w.salvo = std::max(1, static_cast<int>(NumAt(L, wt, j + 3, 1) + 0.5));
        w.hits = std::max(1, static_cast<int>(NumAt(L, wt, j + 4, 1) + 0.5));
        w.salvoDelay = NumAt(L, wt, j + 5, 0);
        w.cool = std::max(0.01, NumAt(L, wt, j + 6, 1));
        w.speed = NumAt(L, wt, j + 7, 0);
        w.indirect = NumAt(L, wt, j + 8, 0) > 0.5;
        w.splash = std::max(0.0, NumAt(L, wt, j + 9, 0));
        w.mask = static_cast<int>(NumAt(L, wt, j + 10, 3) + 0.5);
        w.missile = NumAt(L, wt, j + 11, 0) > 0.5;
        k.ws.push_back(w);
        k.reach = std::max(k.reach, w.maxR);
        k.mask |= w.mask;
      }
    }
    lua_pop(L, 2);
    kinds.push_back(k);
  }
  const int K = static_cast<int>(kinds.size());
  std::vector<double> shares(static_cast<size_t>(K) * K * 2, 1.0);
  for (size_t i = 0; i < shares.size(); ++i) shares[i] = NumAt(L, 3, static_cast<int>(i) + 1, 1.0);
  std::vector<b4::Unit> us;
  for (int i = 1;; i += 6) {
    lua_rawgeti(L, 1, i);
    const bool any = lua_type(L, -1) == LUA_TNUMBER;
    lua_pop(L, 1);
    if (!any) break;
    b4::Unit u;
    u.side = NumAt(L, 1, i, 0) > 0.5 ? 1 : 0;
    u.kind = static_cast<int>(NumAt(L, 1, i + 1, 1) + 0.5) - 1;
    if (u.kind < 0 || u.kind >= K) continue;
    u.x = NumAt(L, 1, i + 2, 0);
    u.y = NumAt(L, 1, i + 3, 0);
    u.hp = NumAt(L, 1, i + 4, kinds[u.kind].maxhp);
    u.shield = NumAt(L, 1, i + 5, 0);
    u.guns.resize(kinds[u.kind].ws.size());
    us.push_back(u);
  }
  const b4::Result r = b4::Run(kinds, us, shares, o);
  lua_pushnumber(L, static_cast<lua_Number>(r.lost[0]));
  lua_pushnumber(L, static_cast<lua_Number>(r.lost[1]));
  lua_pushnumber(L, static_cast<lua_Number>(r.dead[0]));
  lua_pushnumber(L, static_cast<lua_Number>(r.dead[1]));
  lua_pushnumber(L, static_cast<lua_Number>(r.seconds));
  lua_newtable(L);
  for (int i = 0; i < K; ++i) {
    lua_pushnumber(L, static_cast<lua_Number>(r.byKind[i]));
    lua_rawseti(L, -2, i + 1);
  }
  return 6;
}

}  // namespace

void RegisterReforgedFast(lua_State* L) {
  lua_pushstring(L, "ReforgedFast");
  lua_newtable(L);
  lua_pushstring(L, "Props");
  lua_pushcfunction(L, l_Props);
  lua_rawset(L, -3);
  lua_pushstring(L, "ThreatSum");
  lua_pushcfunction(L, l_ThreatSum);
  lua_rawset(L, -3);
  lua_pushstring(L, "ThreatAlong");
  lua_pushcfunction(L, l_ThreatAlong);
  lua_rawset(L, -3);
  lua_pushstring(L, "Battle");
  lua_pushcfunction(L, l_Battle);
  lua_rawset(L, -3);
  lua_pushstring(L, "BattleTest");
  lua_pushcfunction(L, l_BattleTest);
  lua_rawset(L, -3);
  lua_pushstring(L, "Battle2");
  lua_pushcfunction(L, l_Battle2);
  lua_rawset(L, -3);
  lua_pushstring(L, "EcoForecast");
  lua_pushcfunction(L, l_EcoForecast);
  lua_rawset(L, -3);
  lua_pushstring(L, "Reclaimers");
  lua_pushcfunction(L, l_Reclaimers);
  lua_rawset(L, -3);
  lua_pushstring(L, "ReclaimAhead");
  lua_pushcfunction(L, l_ReclaimAhead);
  lua_rawset(L, -3);
  lua_pushstring(L, "EcoUnits");
  lua_pushcfunction(L, l_EcoUnits);
  lua_rawset(L, -3);
  lua_pushstring(L, "Battle3");
  lua_pushcfunction(L, l_Battle3);
  lua_rawset(L, -3);
  lua_pushstring(L, "Battle4");
  lua_pushcfunction(L, l_Battle4);
  lua_rawset(L, -3);
  lua_rawset(L, LUA_GLOBALSINDEX);
}

}  // namespace moho
