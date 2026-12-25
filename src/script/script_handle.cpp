#include "script/script_handle.h"

#include <cstdlib>

#include "script/script_state.h"

namespace moho {
namespace {

const char* kBoxMeta = "moho64.cobject";

}  // namespace

void RegisterObjectHandle(lua_State* L) {
  luaL_newmetatable(L, kBoxMeta);
  // (the registry keeps the table for the state's life, so its address stays good; host pointer 3 is free: 0 the
  // ScriptState, 1 the Sim, 2 the SimBlueprints)
  lua_setextra(L, 3, const_cast<void*>(lua_topointer(L, -1)));
  lua_pop(L, 1);
}

bool IsObjectHandleMeta(lua_State* L, int idx) {
  const void* meta = lua_getextra(L, 3);
  if (meta) return lua_type(L, idx) == LUA_TTABLE && lua_topointer(L, idx) == meta;
  // a state whose host made the metatable by hand (luaL_newmetatable, no RegisterObjectHandle): looked up by name,
  // as before 5397f39 (the interface's states had every destroyed control answer IsDestroyed false, ui 2026-10-25)
  if (idx < 0 && idx > LUA_REGISTRYINDEX) idx = lua_gettop(L) + idx + 1;
  luaL_getmetatable(L, kBoxMeta);
  const bool same = lua_rawequal(L, idx, -1) != 0;
  lua_pop(L, 1);
  return same;
}

ScriptObject::~ScriptObject() { UnbindLua(); }

void ScriptObject::UnbindLua() {
  if (box_) *box_ = nullptr;
  box_ = nullptr;
  if (L_ && ref_ != LUA_NOREF) luaL_unref(L_, LUA_REGISTRYINDEX, ref_);
  ref_ = LUA_NOREF;
  tab_ = nullptr;
}

namespace {
uint32_t g_rebinds = 0;  // (ObjectRebinds)
}  // namespace
uint32_t ObjectRebinds() { return g_rebinds; }

void BindObject(lua_State* L, int idx, ScriptObject* obj) {
  if (idx < 0) idx = lua_gettop(L) + idx + 1;
  obj->UnbindLua();
  lua_rawgetcobject(L, idx);  // (a table that already has a box: the scheduler's kept boxes are looked up again)
  if (!lua_isnil(L, -1)) ++g_rebinds;
  lua_pop(L, 1);
  void** box = static_cast<void**>(lua_newuserdata(L, sizeof(void*)));
  *box = obj;
  lua_gpg_checkgc(L);  // luaL_getmetatable(L, kBoxMeta): the name's push (its collector check), then the raw get
  lua_gpg_rawgetstr(L, LUA_REGISTRYINDEX, kBoxMeta);
  lua_setmetatable(L, -2);
  lua_pushcobjectkey(L);
  lua_insert(L, -2);
  lua_rawset(L, idx);
  lua_pushvalue(L, idx);
  // Keep the reference with the main state (L may be a coroutine that goes away).
  obj->L_ = ScriptState::From(L)->L();
  obj->tab_ = lua_topointer(L, -1);
  obj->ref_ = luaL_ref(L, LUA_REGISTRYINDEX);
  obj->box_ = box;
}

void PushObject(lua_State* L, ScriptObject* obj) {
  if (!obj || obj->ref_ == LUA_NOREF) {
    lua_pushnil(L);
    return;
  }
  // The registry's slot ref_ holds the object's table from BindObject to UnbindLua (only luaL_unref gives the slot
  // back, and the registry keeps the table alive), so its kept address is what lua_rawgeti would read there: the
  // push without the read of a slot of the registry's array, a cache miss for an object not used lately.
  // MOHO64_NO_ITAB_PUSH: the read.
  static const bool kept = getenv("MOHO64_NO_ITAB_PUSH") == nullptr;
  if (kept)
    lua_gpg_pushtableat(L, obj->tab_);
  else
    lua_rawgeti(L, LUA_REGISTRYINDEX, obj->ref_);
}

ScriptObject* GetObject(lua_State* L, int idx) {
  void* box;
  if (!lua_gpg_objectbox(L, idx, &box) || !box) return nullptr;
  return static_cast<ScriptObject*>(*static_cast<void**>(box));
}

ScriptObject* OptAnyObject(lua_State* L, int idx) {
  void* at;
  if (!lua_gpg_objectbox(L, idx, &at) || !at) luaL_error(L, "Expected a game object. (Did you call with '.' instead of ':'?)");
  void** const box = static_cast<void**>(at);
  return static_cast<ScriptObject*>(*box);
}

ScriptObject* CheckAnyObject(lua_State* L, int idx) {
  void* at;
  if (!lua_gpg_objectbox(L, idx, &at) || !at) luaL_error(L, "Expected a game object. (Did you call with '.' instead of ':'?)");
  void** const box = static_cast<void**>(at);
  if (!*box) {
    static const bool dbg = getenv("MOHO64_DEBUG_DESTROY") != nullptr;
    if (dbg) {  // which object (sim.cpp tags destroyed units)
      lua_pushstring(L, "_moho64_destroyed");
      lua_rawget(L, idx);
      const char* why = lua_tostring(L, -1);
      if (why) luaL_error(L, "Game object has been destroyed (%s)", why);
      lua_pop(L, 1);
    }
    luaL_error(L, "Game object has been destroyed");
  }
  return static_cast<ScriptObject*>(*box);
}

}  // namespace moho
