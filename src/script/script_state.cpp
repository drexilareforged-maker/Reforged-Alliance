#include "script/script_state.h"

#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <set>
#include <string>

#include "core/hostfs.h"
#include "core/interface_only.h"
#include "core/log.h"
#include "core/sim_heap.h"
#include "core/vfs.h"

extern "C" {
extern FILE* (*lua_gpg_fopen_hook)(const char* filename, const char* mode);
extern int (*lua_gpg_remove_hook)(const char* filename);
extern int (*lua_gpg_rename_hook)(const char* from, const char* to);
}

namespace moho {
namespace {

// Scripts name files the Windows way; reads go through the host mapping. Scripts may not
// modify files outside the engine's own data folder (none is configured yet), so the
// original game's files (shader cache, preferences) are never touched by our engine.
FILE* ScriptFopen(const char* filename, const char* mode) {
  bool write = std::strpbrk(mode, "wa+") != nullptr;
  if (write) {
    Logf(LogLevel::Debug, "script file write blocked: %s", filename);
    return nullptr;
  }
  std::string host = hostfs::Resolve(filename);
  return host.empty() ? nullptr : std::fopen(host.c_str(), mode);
}
int ScriptRemove(const char* filename) {
  Logf(LogLevel::Debug, "script file remove blocked: %s", filename);
  return -1;
}
int ScriptRename(const char* from, const char*) {
  Logf(LogLevel::Debug, "script file rename blocked: %s", from);
  return -1;
}
// A Lua error with no pcall around it (a host call into the state outside a protected call) ends the program in
// luaD_throw right after this; without it the exit said nothing (ui 2026-11-09: a lua_getglobal of a scenario global
// tripping FAF's unknown-global guard gave exit code 1 and an empty log). Only writes the message; changes nothing
// in a run that has no such error.
int ScriptPanic(lua_State* L) {
  const char* msg = lua_tostring(L, -1);
  Logf(LogLevel::Error, "unprotected script error (the program ends): %s", msg ? msg : "(error object is not a string)");
  return 0;
}

// [supcom-fork] The scripts' sandbox (2026-12-05, before open sign-up: maps and mods are scripts, and the launcher
// hands a lobby's map and mods to every player who joins it). Lua 5.0's luaopen_io opens the os library too
// (third_party/lua/liolib.c): left in, any map or mod could run a program, delete or rename a file, open any file or
// read the environment on a player's computer. Taken out of every state's io and os tables: os.execute, remove,
// rename, exit, getenv, tmpname, setlocale; io.open, popen, lines, input, output, tmpfile. Kept: os.clock, date,
// time, difftime; io.write/read on the standard streams, io.stdout and our io.dir (core_bindings.cpp). What the game's
// own scripts use in play is io.dir, io.stdout and os.date (its io.open and os.getenv are only in its developer test
// files, lua/tests). A test build may keep the whole library for this repository's own test scripts with
// MOHO64_LUA_FULL_IO=1; the release build (REFORGED_RELEASE) never does.
void ClearFields(lua_State* L, const char* lib, const char* const* names) {
  lua_pushstring(L, lib);
  lua_rawget(L, LUA_GLOBALSINDEX);
  if (lua_istable(L, -1)) {
    for (const char* const* n = names; *n; ++n) {
      lua_pushstring(L, *n);
      lua_pushnil(L);
      lua_rawset(L, -3);
    }
  }
  lua_pop(L, 1);
}
void SandboxScripts(lua_State* L) {
#ifndef REFORGED_RELEASE
  if (const char* e = std::getenv("MOHO64_LUA_FULL_IO"); e && e[0] == '1') return;
#endif
  static const char* const kOs[] = {"execute", "remove", "rename", "exit", "getenv", "tmpname", "setlocale", nullptr};
  static const char* const kIo[] = {"open", "popen", "lines", "input", "output", "tmpfile", nullptr};
  ClearFields(L, "os", kOs);
  ClearFields(L, "io", kIo);
}
}  // namespace

ScriptState::ScriptState(Kind kind, Vfs* vfs) : kind_(kind), vfs_(vfs) {
  // set once for the process (states are made on more than one thread)
  static const bool hooked = [] {
    lua_gpg_fopen_hook = ScriptFopen;
    lua_gpg_remove_hook = ScriptRemove;
    lua_gpg_rename_hook = ScriptRename;
    InstallCrashLuaReader();
    return true;
  }();
  (void)hooked;
  L_ = lua_open();
  lua_atpanic(L_, ScriptPanic);
  luaopen_base(L_);
  luaopen_table(L_);
  luaopen_io(L_);
  luaopen_string(L_);
  luaopen_math(L_);
  luaopen_debug(L_);
  SandboxScripts(L_);
  lua_settop(L_, 0);
  lua_pushstring(L_, "moho64.state");  // (a fixed string, not &kStateKey: an address key hashes differently each run)
  lua_pushlightuserdata(L_, this);
  lua_rawset(L_, LUA_REGISTRYINDEX);
  lua_setextra(L_, 0, this);
  RegisterCoreBindings(*this);
}

ScriptState::~ScriptState() {
  if (L_) lua_close(L_);
}

ScriptState* ScriptState::From(lua_State* L) { return static_cast<ScriptState*>(lua_getextra(L, 0)); }

int ScriptTraceback(lua_State* L) {
  // msg -> msg .. "\n" .. debug.traceback()
  const char* msg = lua_tostring(L, 1);
  lua_getglobal(L, "debug");
  if (!lua_istable(L, -1)) {
    lua_pop(L, 1);
    return 1;
  }
  lua_pushstring(L, "traceback");
  lua_rawget(L, -2);
  if (!lua_isfunction(L, -1)) {
    lua_pop(L, 2);
    return 1;
  }
  lua_pushstring(L, msg ? msg : "(error object is not a string)");
  lua_call(L, 1, 1);
  return 1;
}

void LogScriptError(const std::string& message) { LogWrite(LogLevel::Warning, message); }

bool GetTableProtected(lua_State* L, int idx) {
  if (lua_gpg_pgettable(L, idx) == 0) return true;
  LogScriptError(std::string("Error running lua script: ") +
                 (lua_isstring(L, -1) ? lua_tostring(L, -1) : "(error object is not a string)") +
                 " (in a table read of the engine's; the value counts as nil)");
  lua_pop(L, 1);
  lua_pushnil(L);
  return false;
}

void ScriptState::AddExtraHooks(const std::map<std::string, ExtraHook>& hooks) {
  for (const auto& [path, h] : hooks) {
    auto it = extraHooks_.find(path);
    if (it == extraHooks_.end()) {
      extraHooks_.emplace(path, h);
      continue;
    }
    ExtraHook& e = it->second;
    if (!e.source.empty() && e.source.back() != '\n') e.source += '\n';
    e.source += h.source;
    e.where += " + " + h.where;
  }
}

const ScriptState::ExtraHook* ScriptState::OwnFile(std::string_view vpath) const {
  if (ownFiles_.empty()) return nullptr;
  auto it = ownFiles_.find(Vfs::Normalize(vpath));
  return it == ownFiles_.end() ? nullptr : &it->second;
}

namespace {
// [uifiles] (core/interface_only.h) The version check leaves the interface's files out, so a battle must not read one: said in
// the log, once a file (a map's or a mod's script could), so that games that part after it can be explained.
void SayInterfaceRead(const ScriptState* state, const std::string& name) {
  if (state->kind() == ScriptState::Kind::User || state->kind() == ScriptState::Kind::Init) return;
  std::string path = name;
  for (char& c : path) c = c == '\\' ? '/' : static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  if (!InterfaceOnly(path) || state->vfs()->Exists("/lua/loudutilities.lua") || state->vfs()->Exists("/lua/version.lua")) return;  // (LOUD's and FAF's are counted)
  static std::mutex lock;
  static std::set<std::string> said;
  std::lock_guard<std::mutex> hold(lock);
  simheap::Scope off(false);  // (the process's list: not in a replay sim's block, which goes with the replay; TODO 281)
  if (said.insert(path).second) Logf(LogLevel::Warning, "the battle reads an interface file: %s (the online version check does not compare it)", path.c_str());
}
}  // namespace

int LoadScriptWithHooks(lua_State* L, const std::string& name) {
  ScriptState* st = ScriptState::From(L);
  SayInterfaceRead(st, name);  // [uifiles]
  Vfs* vfs = st->vfs();
  // A script of the state's own (SetOwnFiles) where the file system has none of that path.
  const ScriptState::ExtraHook* own = vfs->Exists(name) ? nullptr : st->OwnFile(name);
  if (!own && (!vfs->Exists(name) || vfs->IsFolder(name))) {
    lua_pushfstring(L, "Unable to find file %s", name.c_str());
    return LUA_ERRFILE;
  }
  std::vector<std::string> parts{name};
  // Engine-wide hook folders (the init file's `hook` table, e.g. /schook).
  for (const auto& dir : st->HookDirs()) {
    std::string h = dir + name;
    if (vfs->Exists(h)) {
      Logf(LogLevel::Info, "Hooked %s with %s", name.c_str(), h.c_str());
      parts.push_back(h);
    }
  }
  // The engine's own script fixes, when the state has them (ScriptState::SetExtraHooks): after those folders.
  const std::string* extra = nullptr;
  if (!st->ExtraHooks().empty()) {
    auto it = st->ExtraHooks().find(Vfs::Normalize(name));
    if (it != st->ExtraHooks().end()) {
      Logf(LogLevel::Info, "Hooked %s with %s", name.c_str(), it->second.where.c_str());
      extra = &it->second.source;
    }
  }
  const size_t extraAt = parts.size();
  // Each active mod's /hook folder, in __active_mods order.
  lua_pushstring(L, "__active_mods");
  lua_rawget(L, LUA_GLOBALSINDEX);
  if (lua_istable(L, -1)) {
    for (int i = 1;; ++i) {
      lua_rawgeti(L, -1, i);
      if (lua_isnil(L, -1)) {
        lua_pop(L, 1);
        break;
      }
      if (lua_istable(L, -1)) {
        lua_pushstring(L, "location");
        lua_gettable(L, -2);
        if (lua_isstring(L, -1)) {
          std::string h = std::string(lua_tostring(L, -1)) + "/hook" + name;
          const bool out = !st->leftOutMods.empty() && st->leftOutMods.count(hostfs::ToLower(lua_tostring(L, -1)));  // [brokenmod]
          if (!out && vfs->Exists(h)) {
            Logf(LogLevel::Info, "Hooked %s with %s", name.c_str(), h.c_str());
            parts.push_back(h);
          }
        }
        lua_pop(L, 1);
      }
      lua_pop(L, 1);
    }
  }
  lua_pop(L, 1);
  // The original concatenates the script and its hooks into one chunk, so hooks see the
  // script's file-level locals.
  std::string source;
  // Parts are joined as they are; a newline is added only where a file lacks one (so line
  // numbers in the hooked chunk match the original's).
  auto join = [&](const std::string& data) {
    source += data;
    if (!data.empty() && data.back() != '\n') source += '\n';
  };
  for (size_t i = 0; i < parts.size(); ++i) {
    if (i == extraAt && extra) join(*extra);
    if (i == 0 && own) {
      join(own->source);
      continue;
    }
    auto data = vfs->ReadFile(parts[i]);
    if (!data) {
      lua_pushfstring(L, "Unable to read file %s", parts[i].c_str());
      return LUA_ERRFILE;
    }
    join(*data);
  }
  if (extraAt == parts.size() && extra) join(*extra);
  std::string chunk = own ? "@" + own->where : vfs->ChunkName(name);
  return luaL_loadbuffer(L, source.data(), source.size(), chunk.c_str());
}

// [brokenmod] (script_state.h) The same order and the same joining as LoadScriptWithHooks above.
std::vector<ScriptState::ModPart> ScriptState::ModParts(const std::string& script) const {
  std::vector<ModPart> parts;
  long at = 0;  // the lines before
  auto lines = [](const std::string& t) {
    return static_cast<long>(std::count(t.begin(), t.end(), '\n')) + (!t.empty() && t.back() != '\n' ? 1 : 0);
  };
  auto file = [&](const std::string& path) {
    const std::optional<std::string> t = vfs_->Exists(path) ? vfs_->ReadFile(path) : std::nullopt;
    return t ? lines(*t) : 0L;
  };
  const int top = lua_gettop(L_);
  lua_pushstring(L_, "__active_mods");
  lua_rawget(L_, LUA_GLOBALSINDEX);
  for (int i = 1; lua_istable(L_, top + 1); ++i) {
    lua_rawgeti(L_, top + 1, i);
    if (!lua_istable(L_, -1)) break;
    auto field = [&](const char* k) {
      lua_pushstring(L_, k);
      lua_rawget(L_, -2);
      std::string v = lua_isstring(L_, -1) ? lua_tostring(L_, -1) : "";
      lua_pop(L_, 1);
      return v;
    };
    ModPart p;
    p.location = field("location");
    p.name = field("name");
    lua_settop(L_, top + 1);
    if (p.location.empty() || leftOutMods.count(hostfs::ToLower(p.location)) || !vfs_->Exists(p.location + "/hook" + script)) continue;
    if (p.name.empty()) p.name = p.location;
    parts.push_back(p);
  }
  lua_settop(L_, top);
  if (parts.empty()) return parts;  // (nearly every script: nothing is read for it)
  at += file(script);
  if (at == 0)
    if (const ExtraHook* own = OwnFile(script)) at += lines(own->source);
  for (const auto& dir : hookDirs_) at += file(dir + script);
  if (auto it = extraHooks_.find(Vfs::Normalize(script)); it != extraHooks_.end()) at += lines(it->second.source);
  for (ModPart& p : parts) {
    p.from = at + 1;
    p.lines = file(p.location + "/hook" + script);
    at += p.lines;
  }
  return parts;
}

bool ScriptState::DoScript(const std::string& vpath) {
  int top = lua_gettop(L_);
  lua_pushcfunction(L_, ScriptTraceback);
  int rc = LoadScriptWithHooks(L_, vpath);
  if (rc == 0) rc = lua_pcall(L_, 0, 0, top + 1);
  bool ok = rc == 0;
  scriptError = ok ? "" : lua_isstring(L_, -1) ? lua_tostring(L_, -1) : "(error object is not a string)";  // [supcom-fork]
  if (!ok) LogScriptError(scriptError);
  lua_settop(L_, top);
  return ok;
}

bool ScriptState::DoString(const std::string& source, const std::string& chunkName) {
  int top = lua_gettop(L_);
  lua_pushcfunction(L_, ScriptTraceback);
  int rc = luaL_loadbuffer(L_, source.data(), source.size(), chunkName.c_str());
  if (rc == 0) rc = lua_pcall(L_, 0, 0, top + 1);
  bool ok = rc == 0;
  if (!ok) LogScriptError(lua_isstring(L_, -1) ? lua_tostring(L_, -1) : "(error object is not a string)");
  lua_settop(L_, top);
  return ok;
}

}  // namespace moho
