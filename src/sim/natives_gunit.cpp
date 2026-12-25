// Engine calls of the original game's own script callbacks that would do nothing are not made.
//
// AIBrain.OnIntelChange. The engine tells an army's brain of every change of what it sees of a blip
// (brain:OnIntelChange(blip, kind, value), sim/intel.cpp: about 45 calls a beat in a large game). The original's function
// (/lua/aibrain.lua) only looks through self.IntelTriggerList, the triggers a mission's or an AI's script has set up, and
// calls those that fit: with no list, or an empty one, it does nothing at all. Reforged's own wrapper around it (the hook
// reforged-hook/fixes/lua/aibrain.lua, which gives its function and the one it wraps to Remastered.IntelChangeWrapper)
// does something of its own only for the loss (value false) of 'LOSNow' or 'Omni' of a blip whose unit is a jammer, and
// calls the wrapped function at its end: every other call of it is the wrapped function's.
//
// Sim::CallMethod (sim/entities.cpp) asks ScriptCallbackNative with the function it found for the brain, so what counts
// is the function this brain's class has now. The call is left out only when
//   * that function is the original's, or Reforged's wrapper (the very function the hook named) around the original's
//     in a call where the wrapper does nothing of its own: not such a loss, or what the wrapper's lines ask says so
//     (WrapperOwnIdle: asked here as those lines ask it, in their order, and only where asking runs the engine's own
//     functions and no script). "The original's": a Lua function of the game's own file by
//     its chunk, its first line and the text of its lines, read where the loader reads the file, and without upvalues
//     (a function of another text, or one a hook or a mod defines or wraps, is another function and is called);
//   * and self.IntelTriggerList is nil, false or a table without an entry, found out without running anything (the
//     brain is a table; the field is in it or in its class, the __index table of its metatable, whose own metatable has
//     no __index; anything else: the call is made). For an empty table the script's `for in` would call the global
//     `next` once, so it counts only while that global is Lua's own function.
// The call that is left out would have made one Lua object, the error handler's closure of CallMethod: its serial is
// taken (lua_gpg_skipserials), so every later object has the serial it had.
// MOHO64_NO_GUNIT=1: every call is made as before. MOHO64_GUNIT_NO_JAMMER=1: the wrapper's lines are not asked here (a
// loss of 'LOSNow' or 'Omni' is always called). MOHO64_GUNIT_LOG=1: the counts at the program's end.
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <optional>
#include <string>
#include <utility>

#include "core/vfs.h"
#include "script/lua.hpp"
#include "script/script_state.h"
#include "sim/script_object.h"

namespace moho {
namespace {

bool g_on = false, g_jammer = false;
// The registry's key of the table below (a fixed string: an address would hash differently each run).
const char kKey[] = "moho64.gunit";
lua_CFunction g_nextFn = nullptr, g_sourceFn = nullptr, g_blipFn = nullptr, g_armyFn = nullptr, g_blueprintFn = nullptr;
uint64_t g_idle = 0, g_called = 0, g_ownIdle = 0;

void PrintCounts() {
  std::fprintf(stderr, "gunit: OnIntelChange not called %llu (%llu of them after asking the wrapper's lines), called %llu\n",
               static_cast<unsigned long long>(g_idle), static_cast<unsigned long long>(g_ownIdle), static_cast<unsigned long long>(g_called));
}

// The registry's table (kKey): [1] Reforged's wrapper, [2] the function it wraps, then the strings of kNames; a function
// looked at -> its kind (so it stays alive and its address names no other function).
enum : int { tWrapper = 1, tWrapped, tIndex, tList, tNext, tGetSource, tDead, tGetBlip, tGetArmyIndex, tGetBlueprint, tIntel, tJammerBlips, tEq };
const char* const kNames[] = {"__index", "IntelTriggerList", "next", "GetSource", "Dead", "GetBlip", "GetArmyIndex", "GetBlueprint", "Intel", "JammerBlips", "__eq"};

// ---- which script function is the original's ---------------------------------------------------------------------------
enum : int { kOther = 0, kIntelChange };
struct Original {
  const char* file;
  int first, last;  // its lines in the file
  uint64_t text;    // FNV-1a of those lines, each ended by one '\n', carriage returns left out
  int kind;
};
const Original kOriginals[] = {
    {"/lua/aibrain.lua", 688, 704, 0xb5ef116e9b22a103ull, kIntelChange},
};

uint64_t LinesHash(const std::string& s, int first, int last) {
  uint64_t h = 0xcbf29ce484222325ull;
  int line = 1;
  for (size_t i = 0; i < s.size() && line <= last; ++i) {
    const unsigned char c = static_cast<unsigned char>(s[i]);
    if (line >= first && c != '\r') h = (h ^ c) * 0x100000001b3ull;
    if (c == '\n') ++line;
  }
  return line > last ? h : 0;  // (0: the file ends before)
}

// The kind of the Lua function on top of the stack (left there), found out from its source.
int Examine(lua_State* L) {
  lua_Debug ar;
  lua_pushvalue(L, -1);
  if (!lua_getinfo(L, ">Su", &ar)) return kOther;
  const ScriptState* st = ScriptState::From(L);
  if (ar.nups != 0 || !ar.source || !st || !st->vfs()) return kOther;
  for (const Original& f : kOriginals) {
    if (ar.linedefined != f.first || st->vfs()->ChunkName(f.file) != ar.source) continue;
    const std::optional<std::string> text = st->vfs()->ReadFile(f.file);
    return text && LinesHash(*text, f.first, f.last) == f.text ? f.kind : kOther;
  }
  return kOther;
}

// The kind of the value on top of the stack (left there); `known` is the stack place of the registry's table.
int Kind(lua_State* L, int known) {
  if (!lua_isfunction(L, -1) || lua_iscfunction(L, -1)) return kOther;
  lua_pushvalue(L, -1);
  lua_rawget(L, known);
  if (lua_isnumber(L, -1)) {
    const int k = static_cast<int>(lua_tonumber(L, -1));
    lua_pop(L, 1);
    return k;
  }
  lua_pop(L, 1);
  const int k = Examine(L);
  ScriptState* st = ScriptState::From(L);
  if (st && st->callbacksExamined < 20000) {  // (a script that makes such functions without end is asked each time)
    ++st->callbacksExamined;
    lua_pushvalue(L, -1);
    lua_pushnumber(L, static_cast<lua_Number>(k));
    lua_rawset(L, known);
  }
  return k;
}

// Pushes obj.<name> as the interpreter reads it, where reading runs nothing: obj is a table, and the name is in it or in
// its class (the __index table of its metatable, whose own metatable has no __index). False, nothing pushed: anything
// else. `obj`, `index` and `name` are stack places, the last two of the strings "__index" and the name.
bool PlainField(lua_State* L, int obj, int index, int name) {
  if (!lua_istable(L, obj)) return false;
  lua_pushvalue(L, name);
  lua_rawget(L, obj);
  if (!lua_isnil(L, -1) || !lua_getmetatable(L, obj)) return true;
  lua_pushvalue(L, index);
  lua_rawget(L, -2);  // nil, metatable, class
  if (!lua_istable(L, -1)) {
    const bool none = lua_isnil(L, -1);
    lua_pop(L, none ? 2 : 3);
    return none;
  }
  lua_pushvalue(L, name);
  lua_rawget(L, -2);  // nil, metatable, class, value
  if (lua_isnil(L, -1)) {
    bool none = true;
    if (lua_getmetatable(L, -2)) {
      lua_pushvalue(L, index);
      lua_rawget(L, -2);
      none = lua_isnil(L, -1);
      lua_pop(L, 2);
    }
    lua_pop(L, none ? 3 : 4);
    return none;
  }
  lua_replace(L, -4);
  lua_pop(L, 2);
  return true;
}

// Whether the value on top (left there) is a table without a metatable: reading it runs nothing.
bool PlainTable(lua_State* L) {
  if (!lua_istable(L, -1)) return false;
  if (!lua_getmetatable(L, -1)) return true;
  lua_pop(L, 1);
  return false;
}

// Whether self.IntelTriggerList is nil, false or a table without an entry, found out without running anything. An
// empty table counts only while the global `next` is Lua's own (the script's `for in` over it calls that global once).
bool ListIdle(lua_State* L, int known, int self) {
  const int top = lua_gettop(L);
  lua_rawgeti(L, known, tIndex);
  lua_rawgeti(L, known, tList);
  bool idle = false;
  if (PlainField(L, self, top + 1, top + 2)) {
    if (!lua_toboolean(L, -1)) {
      idle = true;
    } else if (lua_istable(L, -1)) {
      lua_pushnil(L);
      if (!lua_next(L, -2)) {
        lua_rawgeti(L, known, tNext);
        lua_rawget(L, LUA_GLOBALSINDEX);
        idle = g_nextFn && lua_tocfunction(L, -1) == g_nextFn;
      }
    }
  }
  lua_settop(L, top);
  return idle;
}

// Pushes obj.<the name at `slot`> when it is found without running anything and is the engine's function `engines`.
bool EngineMethod(lua_State* L, int known, int obj, int index, int slot, lua_CFunction engines) {
  lua_rawgeti(L, known, slot);
  const int name = lua_gettop(L);
  if (!PlainField(L, obj, index, name)) {
    lua_pop(L, 1);
    return false;
  }
  lua_remove(L, name);
  if (engines && lua_tocfunction(L, -1) == engines) return true;
  lua_pop(L, 1);
  return false;
}

// Reforged's wrapper, in a call for the loss of 'LOSNow' or 'Omni' of a blip. Its lines:
//   local u = blip:GetSource()
//   if u and not u.Dead and blip == u:GetBlip(self:GetArmyIndex()) then
//       local intel = u:GetBlueprint().Intel
//       if intel and (intel.JammerBlips or 0) > 0 then (its work) end
//   end
// True: they would do nothing. Asked here as they ask it and in their order, while each method found is the engine's own
// function (they only read the engine's state, so the script asking again changes nothing), each field is read where
// reading runs nothing, and nothing raises an error; anything else: false, and the script is called.
bool WrapperOwnIdle(lua_State* L, int known, int blip, int self) {
  const int top = lua_gettop(L);
  lua_rawgeti(L, known, tIndex);
  const int index = top + 1;
  bool idle = false;
  do {
    if (!EngineMethod(L, known, blip, index, tGetSource, g_sourceFn)) break;
    lua_pushvalue(L, blip);
    if (lua_pcall(L, 1, 1, 0) != 0) break;
    const int u = lua_gettop(L);
    if (!lua_toboolean(L, u)) {
      idle = true;
      break;
    }
    lua_rawgeti(L, known, tDead);
    if (!PlainField(L, u, index, u + 1)) break;
    if (lua_toboolean(L, -1)) {
      idle = true;
      break;
    }
    lua_settop(L, u);
    if (!EngineMethod(L, known, u, index, tGetBlip, g_blipFn)) break;
    lua_pushvalue(L, u);
    if (!EngineMethod(L, known, self, index, tGetArmyIndex, g_armyFn)) break;
    lua_pushvalue(L, self);
    if (lua_pcall(L, 1, 1, 0) != 0) break;  // GetBlip, u, the army's index
    if (lua_pcall(L, 2, 1, 0) != 0) break;  // the unit's blip for that army
    if (!lua_rawequal(L, -1, blip)) {
      // (`==` of two different objects asks a script only through an __eq of two tables: the blip's class has none)
      if (lua_istable(L, -1) && lua_getmetatable(L, blip)) {
        lua_rawgeti(L, known, tEq);
        lua_rawget(L, -2);
        if (!lua_isnil(L, -1)) break;
      }
      idle = true;
      break;
    }
    lua_settop(L, u);
    if (!EngineMethod(L, known, u, index, tGetBlueprint, g_blueprintFn)) break;
    lua_pushvalue(L, u);
    if (lua_pcall(L, 1, 1, 0) != 0 || !PlainTable(L)) break;
    lua_rawgeti(L, known, tIntel);
    lua_rawget(L, -2);
    if (!lua_toboolean(L, -1)) {
      idle = true;
      break;
    }
    if (!PlainTable(L)) break;
    lua_rawgeti(L, known, tJammerBlips);
    lua_rawget(L, -2);
    if (!lua_toboolean(L, -1)) idle = true;  // (nil or false: 0 > 0)
    else if (lua_type(L, -1) == LUA_TNUMBER) idle = !(lua_tonumber(L, -1) > 0);
  } while (false);
  lua_settop(L, top);
  return idle;
}

// Sim::CallMethod is about to call brain:OnIntelChange: the stack holds the three arguments above `base`, then the
// brain, then the function found. True: that call would do nothing.
bool IntelChangeIdle(lua_State* L, int base) {
  const int fn = lua_gettop(L), self = fn - 1;
  if (self - base != 4 || !lua_checkstack(L, 24)) return false;  // (three arguments, then the brain)
  lua_pushstring(L, kKey);
  lua_rawget(L, LUA_REGISTRYINDEX);
  if (!lua_istable(L, -1)) {
    lua_pop(L, 1);
    return false;
  }
  const int known = lua_gettop(L);
  lua_pushvalue(L, fn);
  int kind = Kind(L, known);
  lua_pop(L, 1);
  bool asked = false;
  if (kind != kIntelChange) {
    lua_rawgeti(L, known, tWrapper);
    const bool ours = lua_isfunction(L, -1) && lua_rawequal(L, -1, fn);
    lua_pop(L, 1);
    if (ours) {
      // (the wrapper's own part: `not val and (reconType == 'LOSNow' or reconType == 'Omni') and blip`)
      const char* type = lua_type(L, base + 2) == LUA_TSTRING ? lua_tostring(L, base + 2) : nullptr;
      const bool own = !lua_toboolean(L, base + 3) && type && (!std::strcmp(type, "LOSNow") || !std::strcmp(type, "Omni")) &&
                       lua_toboolean(L, base + 1);
      const bool ownIdle = own && g_jammer && WrapperOwnIdle(L, known, base + 1, self);
      asked = ownIdle;
      if (!own || ownIdle) {
        lua_rawgeti(L, known, tWrapped);
        kind = Kind(L, known);
        lua_pop(L, 1);
      }
    }
  }
  const bool idle = kind == kIntelChange && ListIdle(L, known, self);
  lua_settop(L, known - 1);
  ++(idle ? g_idle : g_called);
  if (idle && asked) ++g_ownIdle;
  return idle;
}

// Remastered.IntelChangeWrapper(wrapper, wrapped): Reforged's hook names its OnIntelChange and the function it wraps.
int l_IntelChangeWrapper(lua_State* L) {
  lua_settop(L, 2);
  lua_pushstring(L, kKey);
  lua_rawget(L, LUA_REGISTRYINDEX);
  if (lua_istable(L, -1) && lua_isfunction(L, 1) && lua_isfunction(L, 2)) {
    lua_pushvalue(L, 1);
    lua_rawseti(L, -2, tWrapper);
    lua_pushvalue(L, 2);
    lua_rawseti(L, -2, tWrapped);
  }
  return 0;
}

}  // namespace

// Sim::CallMethod, with the function it found for `method` on top of the stack, the object below it and the arguments
// above `base`. True: the call would do nothing and is not to be made (the caller empties the stack).
bool ScriptCallbackNative(lua_State* L, const char* method, int base) {
  if (!g_on || std::strcmp(method, "OnIntelChange") != 0 || !IntelChangeIdle(L, base)) return false;
  lua_gpg_skipserials(L, 1);  // (the error handler's closure, which the call would have made)
  return true;
}

// Beside RegisterScriptNatives (sim/sim.cpp), only where the global `Remastered` is (not with MOHO64_NO_REMASTERED=1,
// not in a playback of the original's replays): the registry's table and Remastered.IntelChangeWrapper.
void RegisterCallbackNatives(lua_State* L) {
  lua_pushstring(L, "Remastered");
  lua_rawget(L, LUA_GLOBALSINDEX);
  if (!lua_istable(L, -1)) {
    lua_pop(L, 1);
    return;
  }
  lua_pushstring(L, "IntelChangeWrapper");
  lua_pushcfunction(L, l_IntelChangeWrapper);
  lua_rawset(L, -3);
  lua_pop(L, 1);
  lua_pushstring(L, "next");
  lua_rawget(L, LUA_GLOBALSINDEX);
  g_nextFn = lua_tocfunction(L, -1);  // (Lua's own: no script has run yet)
  lua_pop(L, 1);
  const std::pair<const char*, const char*> engines[] = {{"ReconBlip", "GetSource"}, {"Unit", "GetBlip"}, {"CAiBrain", "GetArmyIndex"}, {"Entity", "GetBlueprint"}};
  lua_CFunction found[4] = {};
  for (int i = 0; i < 4; ++i) {  // (the engine's own functions of these methods, as it has just registered them)
    PushClassTable(L, engines[i].first);
    lua_pushstring(L, engines[i].second);
    lua_rawget(L, -2);
    found[i] = lua_tocfunction(L, -1);
    lua_pop(L, 2);
  }
  g_sourceFn = found[0];
  g_blipFn = found[1];
  g_armyFn = found[2];
  g_blueprintFn = found[3];
  lua_newtable(L);
  int at = tIndex;
  for (const char* s : kNames) {
    lua_pushstring(L, s);
    lua_rawseti(L, -2, at++);
  }
  lua_pushstring(L, kKey);
  lua_insert(L, -2);
  lua_rawset(L, LUA_REGISTRYINDEX);
  g_on = !std::getenv("MOHO64_NO_GUNIT");
  g_jammer = !std::getenv("MOHO64_GUNIT_NO_JAMMER");
  static bool counted = false;
  if (!counted && std::getenv("MOHO64_GUNIT_LOG")) {
    counted = true;
    std::atexit(PrintCounts);
  }
}

}  // namespace moho
