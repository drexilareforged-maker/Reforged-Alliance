// Hot helpers of our own scripts (the LOUD AI's, ui/data/loud, and the Reforged hooks', data/fixes-stock) in C++, in the global table `Remastered` (script/fastlib.h).
//
// Each does what a few lines of those scripts do, described here in words, with the same answer bit for bit: float
// arithmetic in the script's order, table entries written in the script's order (so that a later `for in` walks them the
// same way), no Random, no script called. The script keeps its own lines and runs them when a native is missing or
// DECLINES (it answers nothing: a value that is not of the plain kind expected, which the script handles, error or not).
// They are the scripts' own choice at each place: a mod that replaces the script function never meets them, and each
// answers (or waits) only while the functions its lines would call are the engine's own ("is it still the engine's
// own?" below). A native that answers also takes the numbers of the Lua objects its lines would have made
// (lua_gpg_skipserials), so that every later table and function is numbered as it is with the lines.
#include <cmath>
#include <cstdio>
#include <algorithm>
#include <cstdlib>
#include <initializer_list>
#include <memory>
#include <string>
#include <utility>
#include <vector>

#include "core/log.h"
#include "script/lua.hpp"
#include "script/script_handle.h"
#include "script/threads.h"
#include "sim/ai_brain.h"
#include "sim/blueprints.h"
#include "sim/combat.h"
#include "sim/commands.h"
#include "sim/economy.h"
#include "sim/entity_grid.h"
#include "sim/enum_arg.h"
#include "sim/sim.h"
#include "sim/terrain.h"
#include "sim/units.h"

namespace moho {
namespace {

Sim* S(lua_State* L) { return Sim::From(L); }

// ---- is it still the engine's own? ----------------------------------------------------------------------------------
// A native stands for script lines, so it is right only while every function those lines would call is the one the
// engine registered: a mod may put its own in a global, in moho.*_methods, in a class or in one object, at any moment.
// The engine's functions are kept here as they are at start-up, before any script has run (held in the registry, so
// that an address never becomes another function's). A script that holds one in a local hands it to the native, which
// compares; where the lines would look one up (a global, an object's method), the native looks it up the same way
// (PlainGet) and compares. Anything else, and the native answers nothing, or its wait hands the turn back to the script.
enum Own : int { kYield, kSort, kAbs, kMin, kFloor, kVDist2, kVDist3, kUnitsInRect, kIsEnemy, kTerrainHeight, kSurfaceHeight,
                 kStoredRatio, kRequested, kStored, kIncome, kPlatoonExists, kUnitDestroyed, kGetAIBrain, kIsPaused,
                 kSetUsedMass, kResourceConsumed, kSetMadeMass, kFuelRatio, kSliderDestroyed, kNext, kOwnCount };
const char* const kOwnPath[kOwnCount] = {
    "coroutine.yield", "table.sort", "math.abs", "math.min", "math.floor", "VDist2", "VDist3", "GetUnitsInRect", "IsEnemy",
    "GetTerrainHeight", "GetSurfaceHeight", "moho.aibrain_methods.GetEconomyStoredRatio", "moho.aibrain_methods.GetEconomyRequested",
    "moho.aibrain_methods.GetEconomyStored", "moho.aibrain_methods.GetEconomyIncome", "moho.aibrain_methods.PlatoonExists",
    "moho.entity_methods.BeenDestroyed", "moho.entity_methods.GetAIBrain",
    "moho.unit_methods.IsPaused", "moho.unit_methods.SetConsumptionPerSecondMass", "moho.unit_methods.GetResourceConsumed",
    "moho.unit_methods.SetProductionPerSecondMass", "moho.unit_methods.GetFuelRatio", "moho.SlideManipulator.BeenDestroyed", "next"};
struct Originals {
  const void* fn[kOwnCount];    // the function (its address)
  const void* leaf[kOwnCount];  // the string of its last name (a method's key)
  const void *index, *dead, *math, *waitTicks, *upgradeEnergy;  // the strings "__index", "Dead", "math", "WaitTicks", "ReforgedUpgradeEnergy"
};
const Originals* Originals_(lua_State* L) { return static_cast<const Originals*>(lua_touserdata(L, lua_upvalueindex(2))); }

// t[key] as the interpreter finds it while every __index on the way is a table: pushed, true. False, nothing pushed: a
// function (or a value that is no table) stands on the way, which the script's own lines must call. t and key are stack
// places that do not move with the top. Nothing is called here, so nothing raises an error and no script runs.
bool PlainGet(lua_State* L, const Originals* o, int t, int key) {
  lua_pushvalue(L, t);
  for (int hops = 0; hops < 100 && lua_type(L, -1) == LUA_TTABLE; ++hops) {
    lua_pushvalue(L, key);
    lua_rawget(L, -2);
    if (!lua_isnil(L, -1)) {
      lua_remove(L, -2);
      return true;
    }
    lua_pop(L, 1);
    if (!lua_getmetatable(L, -1)) {
      lua_pop(L, 1);
      lua_pushnil(L);
      return true;
    }
    lua_gpg_pushgc(L, o->index, LUA_TSTRING);
    lua_rawget(L, -2);
    lua_remove(L, -2);
    lua_remove(L, -2);
    if (lua_isnil(L, -1)) return true;  // (no __index: nil)
  }
  lua_pop(L, 1);
  return false;
}
// The same for the table at stack place t (or on top of the stack) and the string at that address; the value is pushed.
bool PlainAt(lua_State* L, const Originals* o, int t, const void* name) {
  lua_gpg_pushgc(L, name, LUA_TSTRING);
  const int key = lua_gettop(L);
  const bool plain = PlainGet(L, o, t, key);
  lua_remove(L, key);
  return plain;
}
bool PlainField(lua_State* L, const Originals* o, const void* name) { return PlainAt(L, o, lua_gettop(L), name); }
// Whether the value at stack place i is the engine's own function k.
bool IsOwn(lua_State* L, const Originals* o, int i, Own k) { return o->fn[k] && lua_isfunction(L, i) && lua_topointer(L, i) == o->fn[k]; }
// Whether `object:Method()` would call the engine's own function k (the object's table on top of the stack).
bool OwnMethod(lua_State* L, const Originals* o, Own k) {
  if (!PlainField(L, o, o->leaf[k])) return false;
  const bool own = IsOwn(L, o, -1, k);
  lua_pop(L, 1);
  return own;
}
// Whether a line of a script function whose globals are the table at `env` finds the engine's own function k in the
// global `name`, or (in) in the global table `in` under k's last name (math.abs). (A file read through import() has a
// table of its own for its globals, which hands on to the game's: a name a mod's hook defines in that file is found first.)
bool OwnGlobal(lua_State* L, const Originals* o, const void* env, Own k, const void* name, const void* in = nullptr) {
  if (!env) return false;
  const int top = lua_gettop(L);
  lua_gpg_pushgc(L, env, LUA_TTABLE);
  bool own = PlainField(L, o, in ? in : name);
  if (own && in) own = lua_type(L, -1) == LUA_TTABLE && PlainField(L, o, o->leaf[k]);
  own = own && IsOwn(L, o, -1, k);
  lua_settop(L, top);
  return own;
}
// Whether a `for in` over a table, as script lines have it, would call Lua's own `next`: the interpreter reads that name
// raw from the thread's globals when the loop starts (third_party/lua/lvm.c OP_TFORPREP), so a mod's `next` is called there.
bool OwnNext(lua_State* L, const Originals* o) {
  lua_gpg_pushgc(L, o->leaf[kNext], LUA_TSTRING);
  lua_rawget(L, LUA_GLOBALSINDEX);
  const bool own = IsOwn(L, o, -1, kNext);
  lua_pop(L, 1);
  return own;
}
// The table of globals of the script function that called the running native (its lines' globals are looked up there);
// the waiting coroutine's frame holds that function, and the function its table.
const void* CallerGlobals(lua_State* L) {
  lua_Debug ar;
  if (!lua_getstack(L, 1, &ar) || !lua_getinfo(L, "f", &ar)) return nullptr;
  const void* env = nullptr;
  if (lua_isfunction(L, -1)) {
    lua_getfenv(L, -1);
    if (lua_type(L, -1) == LUA_TTABLE) env = lua_topointer(L, -1);
    lua_pop(L, 1);
  }
  lua_pop(L, 1);
  return env;
}
// The start-up state: the functions of kOwnPath and the strings, kept in the registry. Returns the block.
Originals* KeepOriginals(lua_State* L) {
  lua_pushstring(L, "moho64.natives.own");
  lua_newtable(L);
  auto* o = static_cast<Originals*>(lua_newuserdata(L, sizeof(Originals)));
  *o = Originals{};
  int kept = 0;
  lua_rawseti(L, -2, ++kept);
  const auto keep = [&](const std::string& s) {  // the string's address; the table holds it
    lua_pushlstring(L, s.data(), s.size());
    const void* at = lua_gpg_strat(L, -1);
    lua_rawseti(L, -2, ++kept);
    return at;
  };
  o->index = keep("__index");
  o->dead = keep("Dead");
  o->math = keep("math");
  o->waitTicks = keep("WaitTicks");
  o->upgradeEnergy = keep("ReforgedUpgradeEnergy");
  for (int k = 0; k < kOwnCount; ++k) {
    const std::string path = kOwnPath[k];
    const int top = lua_gettop(L);
    lua_pushvalue(L, LUA_GLOBALSINDEX);
    bool found = true;
    for (size_t at = 0; found && at <= path.size();) {
      const size_t dot = std::min(path.find('.', at), path.size());
      const std::string part = path.substr(at, dot - at);
      lua_pushvalue(L, top);  // (the keeping table)
      o->leaf[k] = keep(part);
      lua_pop(L, 1);
      found = lua_type(L, -1) == LUA_TTABLE && PlainField(L, o, o->leaf[k]);
      at = dot + 1;
    }
    if (found && lua_isfunction(L, -1)) {
      o->fn[k] = lua_topointer(L, -1);
      lua_pushvalue(L, -1);
      lua_rawseti(L, top, ++kept);
    } else {
      Logf(LogLevel::Warning, "script natives: no function %s at start-up; what stands for it is off", kOwnPath[k]);
    }
    lua_settop(L, top);
  }
  lua_rawset(L, LUA_REGISTRYINDEX);
  return o;
}

// ---- sorts ------------------------------------------------------------------------------------------------------------
// table.sort's quicksort (third_party/lua/ltablib.c auxsort: the same comparisons, the same swaps, so ties end up in the
// same places) over (key, place) pairs: a script's comparison reads its keys again at each of its n log n calls, this
// reads each once.
struct Item {
  float key;
  int from;  // its index in the table before the sort
};
template <class Less>
void QuickSort(Item* a, int l, int u, Less less) {  // a[1..n]
  while (l < u) {
    if (less(a[u], a[l])) std::swap(a[l], a[u]);
    if (u - l == 1) break;
    int i = (l + u) / 2;
    if (less(a[i], a[l])) std::swap(a[i], a[l]);
    else if (less(a[u], a[i])) std::swap(a[i], a[u]);
    if (u - l == 2) break;
    const Item pivot = a[i];
    std::swap(a[i], a[u - 1]);
    i = l;
    int j = u - 1;
    for (;;) {  // (a[l] <= pivot <= a[u] stops both walks: no key is NaN)
      while (less(a[++i], pivot)) {}
      while (less(pivot, a[--j])) {}
      if (j < i) break;
      std::swap(a[i], a[j]);
    }
    std::swap(a[u - 1], a[i]);
    if (i - l < u - i) {
      j = l;
      i = i - 1;
      l = i + 2;
    } else {
      j = i + 1;
      i = u;
      u = j - 2;
    }
    QuickSort(a, j, i, less);
  }
}

// Sorts the array at stack index 1 by a key of each element (keyOf: the element is on top of the stack; false: not a
// plain number). False, with the table as it was, when an element is no table or has no such key.
template <class KeyOf>
bool SortTable(lua_State* L, bool descending, KeyOf keyOf) {
  if (lua_type(L, 1) != LUA_TTABLE) return false;
  const int n = luaL_getn(L, 1);
  std::vector<Item> items(static_cast<size_t>(n) + 1);
  std::vector<const void*> tables(static_cast<size_t>(n) + 1);
  for (int i = 1; i <= n; ++i) {
    lua_rawgeti(L, 1, i);
    float k = 0;
    if (lua_type(L, -1) != LUA_TTABLE || !keyOf(&k) || k != k) return false;
    items[i] = {k, i};
    tables[i] = lua_topointer(L, -1);
    lua_pop(L, 1);
  }
  if (descending) QuickSort(items.data(), 1, n, [](const Item& a, const Item& b) { return a.key > b.key; });
  else QuickSort(items.data(), 1, n, [](const Item& a, const Item& b) { return a.key < b.key; });
  // (an element overwritten here is still held: nothing is made between the writes, so no collection runs)
  for (int i = 1; i <= n; ++i)
    if (items[i].from != i) {
      lua_gpg_pushgc(L, tables[items[i].from], LUA_TTABLE);
      lua_rawseti(L, 1, i);
    }
  return true;
}

// The number t[k] of the table on top of the stack.
bool RawNumber(lua_State* L, int k, float* v) {
  lua_rawgeti(L, -1, k);
  const bool ok = lua_type(L, -1) == LUA_TNUMBER;
  if (ok) *v = lua_tonumber(L, -1);
  lua_pop(L, 1);
  return ok;
}
bool RawVector(lua_State* L, float v[3]) { return RawNumber(L, 1, v) && RawNumber(L, 2, v + 1) && RawNumber(L, 3, v + 2); }

int Done(lua_State* L, bool ok) {
  lua_settop(L, 0);
  if (!ok) return 0;
  lua_pushboolean(L, 1);
  return 1;
}

// The sorts stand for `LOUDSORT(t, function(a, b) ... end)`: each is handed the line's LOUDSORT (and VDist3) and answers
// only while that is the engine's table.sort (VDist3). The keys are the entries' own fields (lua_rawget: an entry that
// has none of its own is left to the line). The line makes its comparing function anew at every call, and a native that
// has answered takes that object's place in the count (`made`: the objects the line makes), so that every later table
// and function has the number it has with the line.
int Sorted(lua_State* L, bool ok, unsigned made) {
  if (ok) lua_gpg_skipserials(L, made);
  return Done(L, ok);
}

// Remastered.SortByField(t, field, descending, LOUDSORT): sort(t, a[field] < b[field]), descending: a[field] > b[field].
int l_SortByField(lua_State* L) {
  lua_settop(L, 4);
  if (!IsOwn(L, Originals_(L), 4, kSort)) return 0;
  return Sorted(L, SortTable(L, lua_toboolean(L, 3) != 0, [L](float* k) {
    lua_pushvalue(L, 2);
    lua_rawget(L, -2);
    const bool ok = lua_type(L, -1) == LUA_TNUMBER;
    if (ok) *k = lua_tonumber(L, -1);
    lua_pop(L, 1);
    return ok;
  }), 1);
}

// Remastered.SortByDistance(t, field, pos, LOUDSORT, VDist3, made): sort(t, VDist3(a[field], pos) < VDist3(b[field], pos)).
int l_SortByDistance(lua_State* L) {
  lua_settop(L, 6);
  const Originals* o = Originals_(L);
  float p[3];
  if (!IsOwn(L, o, 4, kSort) || !IsOwn(L, o, 5, kVDist3) || lua_type(L, 6) != LUA_TNUMBER) return 0;
  const unsigned made = static_cast<unsigned>(lua_tonumber(L, 6));
  lua_settop(L, 3);
  if (lua_type(L, 3) != LUA_TTABLE || !RawVector(L, p)) return Done(L, false);
  return Sorted(L, SortTable(L, false, [L, &p](float* k) {
    lua_pushvalue(L, 2);
    lua_rawget(L, -2);
    float v[3];
    const bool ok = lua_type(L, -1) == LUA_TTABLE && RawVector(L, v);
    lua_pop(L, 1);
    if (!ok) return false;
    const float dx = v[0] - p[0], dy = v[1] - p[1], dz = v[2] - p[2];
    *k = std::sqrt(dx * dx + dy * dy + dz * dz);
    return true;
  }), made);
}

// Remastered.SortPathNodes(t, safest, LOUDSORT): the choice of a path's first marker, t's entries { threat, node, position,
// distance to it, distance from it to the goal }: by the two distances' sum, or by the threat plus .05 of that sum.
int l_SortPathNodes(lua_State* L) {
  lua_settop(L, 3);
  if (!IsOwn(L, Originals_(L), 3, kSort)) return 0;
  const bool safest = lua_toboolean(L, 2) != 0;
  return Sorted(L, SortTable(L, false, [L, safest](float* k) {
    float threat = 0, to = 0, from = 0;
    if (!RawNumber(L, 1, &threat) || !RawNumber(L, 4, &to) || !RawNumber(L, 5, &from)) return false;
    *k = safest ? threat + (to + from) * .05f : to + from;
    return true;
  }), 1);
}

// ---- ground -----------------------------------------------------------------------------------------------------------
// Remastered.TerrainBlocked(from, to, deviation, surface, waterBlocks, allowed): whether the straight line between two
// places crosses broken ground. It is walked in steps of about 8 (the whole number below the distance / 8, plus one);
// a step is bad when the height changes by more than `deviation` over it, or (waterBlocks) when it begins more than 1
// under the water's surface; the height is the ground's, or with `surface` the higher of ground and water. Blocked: more
// than `allowed` bad steps.
// Arguments 7..11 are what the lines would call: LOUDFLOOR, VDist2, the height function they chose, GetSurfaceHeight,
// LOUDABS; it answers only while each is the engine's own (math.floor, VDist2, GetSurfaceHeight with `surface` and
// GetTerrainHeight without, GetSurfaceHeight, math.abs). The lines make two tables; an answer takes their numbers.
int l_TerrainBlocked(lua_State* L) {
  const Originals* o = Originals_(L);
  lua_settop(L, 11);
  if (!IsOwn(L, o, 7, kFloor) || !IsOwn(L, o, 8, kVDist2) || !IsOwn(L, o, 9, lua_toboolean(L, 4) ? kSurfaceHeight : kTerrainHeight) ||
      !IsOwn(L, o, 10, kSurfaceHeight) || !IsOwn(L, o, 11, kAbs))
    return 0;
  const TerrainMap* m = S(L)->map();
  float from[2], to[2];
  for (int i = 0; i < 2; ++i) {
    if (lua_type(L, i + 1) != LUA_TTABLE) return 0;
    lua_pushvalue(L, i + 1);
    float* p = i ? to : from;
    if (!RawNumber(L, 1, p) || !RawNumber(L, 3, p + 1)) return 0;
    lua_pop(L, 1);
  }
  if (!m || lua_type(L, 3) != LUA_TNUMBER || lua_type(L, 6) != LUA_TNUMBER) return 0;
  const float deviation = lua_tonumber(L, 3);
  const bool surface = lua_toboolean(L, 4) != 0, waterBlocks = lua_toboolean(L, 5) != 0;
  const int allowed = static_cast<int>(lua_tonumber(L, 6));
  const auto height = [&](float x, float z) { return surface ? m->SurfaceHeight(x, z) : m->TerrainHeight(x, z); };
  const float dx = from[0] - to[0], dz = from[1] - to[1];
  const float steps = static_cast<float>(std::floor(std::sqrt(dx * dx + dz * dz) / 8.0f)) + 1.0f;
  if (!(steps < 100000.0f)) return 0;
  const float sx = dx / steps, sz = dz / steps;
  float x = from[0], z = from[1], h = height(x, z);
  int bad = 0;
  for (float i = 1; i <= steps; i += 1.0f) {
    const bool inWater = waterBlocks && h < m->SurfaceHeight(x, z) - 1.0f;
    x = from[0] - sx * i;
    z = from[1] - sz * i;
    const float next = height(x, z);
    if ((std::fabs(h - next) > deviation || inWater) && ++bad > allowed) {
      lua_gpg_skipserials(L, 2);
      lua_pushboolean(L, 1);
      return 1;
    }
    h = next;
  }
  lua_gpg_skipserials(L, 2);
  lua_pushboolean(L, 0);
  return 1;
}

// ---- enemy units ------------------------------------------------------------------------------------------------------
// The units LOUD's GetEnemyUnitsInRect lists for the army at stack place `at` in the rectangle at the four places after
// it, in its order: of those GetUnitsInRect finds, the ones that are not Dead, have an ArmyIndex and whose army is an
// enemy (IsEnemy) of that army. Dead and ArmyIndex are read from every unit's table as the lines read them (PlainGet);
// the armies are compared here, so a unit's ArmyIndex must be its army's number (the unit scripts set it so, once).
// *any: GetUnitsInRect found a unit (it makes its list only then). Upvalue 1: "ArmyIndex". False: something
// is not of that plain kind; nothing has been made or written.
bool EnemiesInRect(lua_State* L, const Originals* o, int at, std::vector<Unit*>* enemies, bool* any) {
  float r[4];
  if (lua_type(L, at) != LUA_TNUMBER) return false;
  for (int i = 0; i < 4; ++i) {
    if (lua_type(L, at + 1 + i) != LUA_TNUMBER) return false;
    r[i] = lua_tonumber(L, at + 1 + i);
  }
  Sim* sim = S(L);
  const Army* own = sim->GetArmy(L, at);
  if (!own) return false;
  std::vector<Entity*> found;
  sim->entityGrid().Gather(r[0], r[1], r[2], r[3], 1, &found);
  *any = !found.empty();
  const void* armyIndex = lua_gpg_strat(L, lua_upvalueindex(1));
  const Army* last = nullptr;
  bool enemy = false;
  const int top = lua_gettop(L);
  for (Entity* e : found) {
    Unit* u = static_cast<Unit*>(e);
    PushObject(L, u);
    if (lua_type(L, top + 1) != LUA_TTABLE || !PlainAt(L, o, top + 1, o->dead)) return false;
    if (!lua_toboolean(L, -1)) {
      if (!PlainAt(L, o, top + 1, armyIndex)) return false;
      if (lua_toboolean(L, -1)) {
        if (!u->army || lua_type(L, -1) != LUA_TNUMBER || lua_tonumber(L, -1) != static_cast<lua_Number>(u->army->index)) return false;
        if (u->army != last) {
          last = u->army;
          enemy = last != own && last->alliance[own->index - 1] == 0;
        }
        if (enemy) enemies->push_back(u);
      }
    }
    lua_settop(L, top);
  }
  return true;
}

// Remastered.EnemyUnitsInRect(own army, x0, z0, x1, z1, GetUnitsInRect, IsEnemy): those units in a list and their number,
// or false, 0; only while the two functions, which the lines would call, are the engine's own, and the global `next`,
// which the lines' `for in` over the units calls, is Lua's own. Where GetUnitsInRect
// finds a unit it makes a list, whose number is taken before the answer's list is made, as with the lines.
int l_EnemyUnitsInRect(lua_State* L) {
  lua_settop(L, 7);
  const Originals* o = Originals_(L);
  std::vector<Unit*> enemies;
  bool any = false;
  if (!IsOwn(L, o, 6, kUnitsInRect) || !IsOwn(L, o, 7, kIsEnemy) || !OwnNext(L, o) || !EnemiesInRect(L, o, 1, &enemies, &any)) return 0;
  if (any) {
    lua_gpg_skipserials(L, 1);
    lua_newtable(L);
  }
  if (enemies.empty()) {
    lua_pushboolean(L, 0);
    lua_pushnumber(L, 0);
    return 2;
  }
  int n = 0;
  for (Unit* u : enemies) {
    PushObject(L, u);
    lua_rawseti(L, -2, ++n);
  }
  lua_pushnumber(L, static_cast<lua_Number>(n));
  return 2;
}

// ---- polls ------------------------------------------------------------------------------------------------------------
// The waits of loops that look every few beats whether there is something to do (script/threads.h ThreadPoll). Each is
// called where the loop had its WaitTicks(n).
int WaitOn(lua_State* L, std::unique_ptr<ThreadPoll> poll) {
  ThreadScheduler* s = ThreadScheduler::From(L);
  const int ticks = poll->ticks;
  // The poll is hung on the thread only when the yield below will happen: inside a pcall it raises an error instead, the
  // script goes on, and a poll left on the thread would answer its next, unrelated wait.
  if (s && s->Current() == L && lua_gpg_canyield(L)) {
    s->PollCurrent(std::move(poll));
    // What the poll reads by address (the tables and strings among the arguments, and the caller's globals where a wait
    // has pushed them behind) is yielded behind the number of ticks: it stays on the coroutine's stack for as long as
    // the poll lives (ThreadScheduler::Step leaves it there), so the collector keeps it, whoever else holds it. The
    // resume takes none of it (lua_resume with no values). No Lua object is made.
    lua_pushnumber(L, static_cast<lua_Number>(ticks));
    lua_insert(L, 1);
    return lua_yield(L, lua_gettop(L));
  }
  // No poll (a coroutine of the script's own, which its resumer must see yield the one number WaitTicks(n) yields; or
  // the error lua_yield raises): the plain wait.
  lua_settop(L, 0);
  lua_pushnumber(L, static_cast<lua_Number>(ticks));
  return lua_yield(L, 1);
}

// A poll's `globals` (CallerGlobals) pushed behind its wait's arguments, for WaitOn to keep with them: the caller's
// function holds that table only until some script gives the function another (setfenv from another thread).
void KeepGlobals(lua_State* L, const void* globals) {
  if (globals) lua_gpg_pushgc(L, globals, LUA_TTABLE);
}

// The truth of t[name] (PlainGet) for the table and the string at those addresses. False: not to be had without a call.
bool PlainTruth(lua_State* L, const Originals* o, const void* t, const void* name, bool* is) {
  lua_gpg_pushgc(L, t, LUA_TTABLE);
  const bool plain = PlainField(L, o, name);
  if (plain) *is = lua_toboolean(L, -1) != 0;
  lua_pop(L, plain ? 2 : 1);
  return plain;
}
ScriptObject* ObjectAt(lua_State* L, const void* t) {
  lua_gpg_pushgc(L, t, LUA_TTABLE);
  ScriptObject* o = GetObject(L, -1);
  lua_pop(L, 1);
  return o;
}
// A wait's first form, Wait...(WaitTicks, ...): the functions the loop holds in locals; true when each given is the
// engine's own (`ks` in the arguments' order; nil or false: not used by that loop). The script asks before every wait.
bool AskedOwn(lua_State* L, std::initializer_list<Own> ks) {
  int i = 0;
  for (Own k : ks)
    if (++i == 1 ? !IsOwn(L, Originals_(L), i, k) : lua_toboolean(L, i) && !IsOwn(L, Originals_(L), i, k)) return false;
  return true;
}

// Remastered.WaitWhile(n, t, object, flier, count, names...): goes on waiting while the first `count` of t's fields named
// are true and the others false, `object` (or false) is not destroyed, and `flier` (or false) is a unit in need of fuel (a
// fuel ratio below 1 that is not the -1 of a unit without fuel). The fields are read as the loop's lines read them; one
// that only a call can give (a mod's __index function) ends the wait and the lines read it themselves.
// Remastered.WaitWhile(WaitTicks, PlatoonExists, GetFuelRatio): whether those locals of the loop are the engine's own
// (the loop's lines call them at every turn; the second and third only where `object` and `flier` are given).
struct FieldPoll : ThreadPoll {
  const Originals* own = nullptr;
  const void* t = nullptr;
  const void* object = nullptr;
  const void* flier = nullptr;
  int count = 0, wanted = 0;
  const void* names[4] = {};
  bool Step(lua_State* L) override {
    for (int i = 0; i < count; ++i) {
      bool is = false;
      if (!PlainTruth(L, own, t, names[i], &is) || is != (i < wanted)) return false;
    }
    if (object && !ObjectAt(L, object)) return false;
    if (flier) {
      const Unit* u = AsObject<Unit>(ObjectAt(L, flier));
      if (!u || !(u->fuelRatio < 1.0f) || u->fuelRatio == -1.0f) return false;
    }
    return true;
  }
  std::string State(lua_State*) const override {
    char b[160];
    std::snprintf(b, sizeof b, "WaitWhile %d %p %p %p %d %d %p %p", ticks, t, object, flier, count, wanted, names[0], names[1]);
    return b;
  }
};
int l_WaitWhile(lua_State* L) {
  if (lua_type(L, 1) != LUA_TNUMBER) {
    lua_pushboolean(L, AskedOwn(L, {kYield, kPlatoonExists, kFuelRatio}));
    return 1;
  }
  auto p = std::make_unique<FieldPoll>();
  p->own = Originals_(L);
  p->ticks = static_cast<int>(luaL_checknumber(L, 1));
  luaL_checktype(L, 2, LUA_TTABLE);
  p->t = lua_topointer(L, 2);
  if (lua_type(L, 3) == LUA_TTABLE) p->object = lua_topointer(L, 3);
  if (lua_type(L, 4) == LUA_TTABLE) p->flier = lua_topointer(L, 4);
  p->wanted = static_cast<int>(luaL_checknumber(L, 5));
  for (int i = 6; i <= lua_gettop(L) && p->count < 4; ++i) {
    luaL_checktype(L, i, LUA_TSTRING);
    p->names[p->count++] = lua_gpg_strat(L, i);
  }
  return WaitOn(L, std::move(p));
}

// Remastered.WaitStorage(n, unit, slider, brain, resource, last): the storage buildings' level bars. Goes on waiting while
// the unit is not Dead, its slider lives and brain:GetEconomyStoredRatio(resource), held to 0..1, is within .01 of `last`.
// At every turn it first looks up what the loop's lines would call in that turn (slider:BeenDestroyed,
// brain:GetEconomyStoredRatio, math.abs, WaitTicks) as they look it up; if one is not the engine's own, the lines run.
// Remastered.WaitStorage(WaitTicks): whether the wait the loop is about to make is the engine's own.
struct StoragePoll : ThreadPoll {
  const Originals* own = nullptr;
  const void *unit = nullptr, *slider = nullptr, *brain = nullptr, *globals = nullptr;
  int resource = 0;
  float last = 0;
  bool Step(lua_State* L) override {
    bool dead = true;
    if (!PlainTruth(L, own, unit, own->dead, &dead) || dead) return false;
    lua_gpg_pushgc(L, slider, LUA_TTABLE);
    const auto* m = dynamic_cast<const SlideManipulator*>(GetObject(L, -1));
    bool plain = OwnMethod(L, own, kSliderDestroyed);
    lua_pop(L, 1);
    lua_gpg_pushgc(L, brain, LUA_TTABLE);
    const AiBrain* b = AsObject<AiBrain>(GetObject(L, -1));
    plain = plain && OwnMethod(L, own, kStoredRatio);
    lua_pop(L, 1);
    if (!plain || !OwnGlobal(L, own, globals, kAbs, nullptr, own->math) || !OwnGlobal(L, own, globals, kYield, own->waitTicks)) return false;
    if (!m || !m->alive || !b) return false;
    const ArmyEconomy& e = b->army->econ;
    const float max = static_cast<float>(e.MaxStorage(resource, S(L)->ReforgedRules()));
    float ratio = max > 0 ? e.stored[resource] / max : 0.0f;
    if (ratio < 0) ratio = 0;
    else if (ratio > 1) ratio = 1;
    return !(std::fabs(ratio - last) > 0.01f);
  }
  std::string State(lua_State*) const override {
    char b[160];
    std::snprintf(b, sizeof b, "WaitStorage %d %p %p %p %d %a", ticks, unit, slider, brain, resource, last);
    return b;
  }
};
int l_WaitStorage(lua_State* L) {
  if (lua_gettop(L) == 1) {
    lua_pushboolean(L, AskedOwn(L, {kYield}));
    return 1;
  }
  auto p = std::make_unique<StoragePoll>();
  p->own = Originals_(L);
  p->globals = CallerGlobals(L);
  p->ticks = static_cast<int>(luaL_checknumber(L, 1));
  for (int i = 2; i <= 4; ++i) luaL_checktype(L, i, LUA_TTABLE);
  p->unit = lua_topointer(L, 2);
  p->slider = lua_topointer(L, 3);
  p->brain = lua_topointer(L, 4);
  p->resource = EnumArgAt(L, 5, kEnumEcon) == 1 ? kMass : kEnergy;
  p->last = luaL_checknumber(L, 6);
  KeepGlobals(L, p->globals);
  return WaitOn(L, std::move(p));
}

// Remastered.WaitUpgradeConsumption(unit, mass used, mass made): an upgrading extractor's economy, each beat (the
// extractors hook's WatchUpgradeConsumption). The mass it makes follows the energy its army has: all of it while the
// store covers the last beat's requests, else the income's share of them, kept in the unit's ReforgedUpgradeEnergy; more
// by as much as the grant holds production back; the mass it uses is 0 while paused. The script is resumed when the
// unit is Dead or destroyed, and at any turn in which one of the functions its lines would call (the unit's six methods,
// the brain's three getters, math.min, WaitTicks; each looked up as the lines look it up) is not the engine's own, or
// the unit's table has no ReforgedUpgradeEnergy of its own to write: the lines then make that turn. Nothing is written
// before all of that is known. Remastered.WaitUpgradeConsumption(WaitTicks): as WaitStorage's.
struct UpgradePoll : ThreadPoll {
  const Originals* own = nullptr;
  const void *unit = nullptr, *globals = nullptr;
  float used = 0, made = 0;
  bool Step(lua_State* L) override {
    bool dead = true;
    if (!PlainTruth(L, own, unit, own->dead, &dead) || dead) return false;
    lua_gpg_pushgc(L, unit, LUA_TTABLE);
    Unit* u = AsObject<Unit>(GetObject(L, -1));
    bool plain = u && !u->destroyQueued && u->army && u->army->brain;
    for (Own k : {kUnitDestroyed, kGetAIBrain, kIsPaused, kSetUsedMass, kResourceConsumed, kSetMadeMass}) plain = plain && OwnMethod(L, own, k);
    if (plain) {
      lua_gpg_pushgc(L, own->upgradeEnergy, LUA_TSTRING);
      lua_rawget(L, -2);
      plain = !lua_isnil(L, -1);
      lua_pop(L, 1);
    }
    lua_pop(L, 1);
    if (plain) {
      PushObject(L, u->army->brain);  // (what self:GetAIBrain() gives)
      plain = lua_type(L, -1) == LUA_TTABLE;
      for (Own k : {kRequested, kStored, kIncome}) plain = plain && OwnMethod(L, own, k);
      lua_pop(L, 1);
    }
    if (!plain || !OwnGlobal(L, own, globals, kMin, nullptr, own->math) || !OwnGlobal(L, own, globals, kYield, own->waitTicks)) return false;
    const ArmyEconomy& e = u->army->econ;
    const float need = e.requested[kEnergy];
    float share = 1;
    if (!(need <= 0) && !(e.stored[kEnergy] >= need)) {
      share = e.incomeStat[kEnergy] / need;
      if (!(share < 1)) share = 1;
    }
    lua_gpg_pushgc(L, unit, LUA_TTABLE);
    lua_gpg_pushgc(L, own->upgradeEnergy, LUA_TSTRING);
    lua_pushnumber(L, share);
    lua_rawset(L, -3);  // (the field is the table's own: the write the line makes)
    lua_pop(L, 1);
    SetUnitRate(u, kMass, false, u->paused ? 0.0f : used);
    const float granted = u->resourceConsumed;
    float out = made * share;
    if (granted > 0.01f && granted < 1) out = out / granted;
    SetUnitRate(u, kMass, true, out);
    return true;
  }
  std::string State(lua_State* L) const override {
    const Unit* u = AsObject<Unit>(ObjectAt(L, unit));
    if (!u) return "WaitUpgradeConsumption: no unit";
    lua_gpg_pushgc(L, unit, LUA_TTABLE);
    lua_gpg_pushgc(L, own->upgradeEnergy, LUA_TSTRING);
    lua_rawget(L, -2);
    const float share = lua_tonumber(L, -1);
    lua_pop(L, 2);
    char b[240];
    std::snprintf(b, sizeof b, "WaitUpgradeConsumption %p %a %a: %a %a %a %a", unit, used, made, share, u->consumption[kMass],
                  u->production[kMass], u->request ? u->request->requested[kMass] : 0.0f);
    return b;
  }
};
int l_WaitUpgradeConsumption(lua_State* L) {
  if (lua_gettop(L) == 1) {
    lua_pushboolean(L, AskedOwn(L, {kYield}));
    return 1;
  }
  auto p = std::make_unique<UpgradePoll>();
  p->own = Originals_(L);
  p->globals = CallerGlobals(L);
  luaL_checktype(L, 1, LUA_TTABLE);
  p->unit = lua_topointer(L, 1);
  p->used = luaL_checknumber(L, 2);
  p->made = luaL_checknumber(L, 3);
  KeepGlobals(L, p->globals);
  return WaitOn(L, std::move(p));
}

}  // namespace

// MOHO64_NO_NATIVES=WaitWhile,SortByField leaves those out, MOHO64_NO_NATIVES=all every one (each script then runs its own
// lines): to measure one, and for the mod-safety test. A function left out still takes its place in the count of Lua
// objects, so that the two games number their objects alike.
void RegisterScriptNatives(lua_State* L) {
  lua_pushstring(L, "Remastered");
  lua_rawget(L, LUA_GLOBALSINDEX);
  if (lua_istable(L, -1)) {  // (absent with MOHO64_NO_REMASTERED=1)
    const std::pair<const char*, lua_CFunction> fns[] = {
        {"SortByField", l_SortByField},           {"SortByDistance", l_SortByDistance},
        {"SortPathNodes", l_SortPathNodes},       {"TerrainBlocked", l_TerrainBlocked},
        {"EnemyUnitsInRect", l_EnemyUnitsInRect}, {"WaitWhile", l_WaitWhile},
        {"WaitStorage", l_WaitStorage},           {"WaitUpgradeConsumption", l_WaitUpgradeConsumption}};
    const char* off = std::getenv("MOHO64_NO_NATIVES");
    const std::string without = off ? std::string(",") + off + "," : std::string();
    Originals* own = KeepOriginals(L);
    for (const auto& [name, fn] : fns) {
      if (without == ",all," || without.find(std::string(",") + name + ",") != std::string::npos) {
        lua_gpg_skipserials(L, 1);
        continue;
      }
      lua_pushstring(L, name);
      lua_pushstring(L, "ArmyIndex");
      lua_pushlightuserdata(L, own);
      lua_pushcclosure(L, fn, 2);  // (a key's string, made once, and the start-up state)
      lua_rawset(L, -3);
    }
  }
  lua_pop(L, 1);
}

}  // namespace moho
