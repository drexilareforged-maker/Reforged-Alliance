// [supcom-fork] This copy of the game, as one set of numbers: see identity.h.
#include "user/identity.h"

#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <map>
#include <mutex>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include "core/hostfs.h"
#include "core/interface_only.h"
#include "core/log.h"
#include "core/vfs.h"
#include "script/script_state.h"
#include "user/bindings.h"
#include "user/user_state.h"

namespace moho::ui {
namespace {

// what the simulation reads (textures, sounds and movies do not change a game)
const std::vector<std::string> kSimExts = {".lua", ".bp", ".scm", ".sca"};
// (PR-81) the most sources one identity lists: a copy with more (a game folder full of loose archives) lists the first
// ones by name and its code hash still says that something else differs
constexpr size_t kMaxSources = 64;
const std::vector<std::string> kContentExts = {".lua", ".bp", ".scm", ".sca", ".scmap"};

struct Made {
  std::string program, code, ours;
  std::vector<Vfs::Identity::Source> sources;  // (PR-81: `code` by archive and top folder; at most kMaxSources)
  size_t files = 0;
  double seconds = 0;
};

std::mutex g_lock;
bool g_started = false, g_ready = false;
Made g_made;
std::string g_cacheFile;  // (SetIdentityCacheFile: beside the preferences; "" keeps none)
std::map<std::string, std::string> g_override;  // (moho64ui_IdentityForTests)
std::atomic<bool> g_stop{false};
std::thread g_thread;
// (at the program's end: the thread is told to stop and waited for; it says nothing after it is told)
struct JoinAtExit {
  ~JoinAtExit() {
    g_stop = true;
    if (g_thread.joinable()) g_thread.join();
  }
} g_joinAtExit;

std::string Hex(uint64_t v) {
  char b[17];
  std::snprintf(b, sizeof b, "%016llx", static_cast<unsigned long long>(v));
  return b;
}

// one of our folders beside the program, as the sim finds it (src/sim/sim.cpp FixesHookFolder, src/ai/scripts.cpp):
// named by `env`, else beside the program, else one folder up
std::string OurFolder(const char* env, const std::string& rel) {
  if (const char* d = std::getenv(env); d && *d) return hostfs::Resolve(d);
  const std::string exe = hostfs::ProgramFolder();
  if (exe.empty()) return {};
  for (const std::string& c : {exe + "/" + rel, exe + "/../" + rel})
    if (hostfs::IsDirectory(c)) return hostfs::Resolve(c);
  return {};
}

// The cache file: one line a file, "<hash> <size> <write time> <host path>" (hex, then decimal; the path last, as it
// may hold spaces)
Vfs::HashCache LoadCache(const std::string& file) {
  Vfs::HashCache cache;
  if (file.empty()) return cache;
  auto text = hostfs::ReadFile(file);
  if (!text) return cache;
  size_t at = 0;
  while (at < text->size()) {
    size_t end = text->find('\n', at);
    if (end == std::string::npos) end = text->size();
    const std::string line = text->substr(at, end - at);
    at = end + 1;
    unsigned long long hash = 0, size = 0;
    long long when = 0;
    int used = 0;
    if (std::sscanf(line.c_str(), "%llx %llu %lld %n", &hash, &size, &when, &used) == 3 && used > 0 &&
        static_cast<size_t>(used) < line.size())
      cache.entries[line.substr(used)] = {size, when, hash};
  }
  return cache;
}

void SaveCache(const std::string& file, const Vfs::HashCache& cache) {
  if (file.empty()) return;
  std::string text;
  text.reserve(cache.entries.size() * 96);
  char head[64];
  for (const auto& [path, e] : cache.entries) {
    std::snprintf(head, sizeof head, "%016llx %llu %lld ", static_cast<unsigned long long>(e.hash),
                  static_cast<unsigned long long>(e.size), static_cast<long long>(e.writeTime));
    text += head + path + "\n";
  }
  const std::string part = file + ".part";  // (written whole, then put in place: a crash leaves the old one)
  if (hostfs::WriteFile(part, text)) {
    std::error_code ec;
    std::filesystem::rename(std::filesystem::u8path(part), std::filesystem::u8path(file), ec);
  }
}

void Make(std::vector<std::pair<std::string, std::string>> mounts, std::string cacheFile) {
  const auto t0 = std::chrono::steady_clock::now();
  Made m;
  Vfs::HashCache cache = LoadCache(cacheFile);
  const size_t before = cache.entries.size();
  if (auto bytes = hostfs::ReadFile(hostfs::ProgramFile())) m.program = Hex(Vfs::HashBytes(*bytes));
  Vfs copy;
  for (const auto& [host, mp] : mounts) copy.Mount(host, mp, true);
  // ([fatboychoice] /reforged-art/: Reforged's own art, which only the renderer reads since ui-51: src/script/mount.cpp)
  // [uifiles] The files only the interface reads are left out with the original's scripts. LOUD's own (LOUD mode) are counted
  // whole: its simulation reads some of them (/lua/ui/maputil.lua, /lua/options/optionslogic.lua), and so are FAF's.
  const bool originals = !copy.Exists("/lua/loudutilities.lua") && !copy.Exists("/lua/version.lua");
  const Vfs::Identity code = copy.Identify("/", kSimExts, {"/maps/", "/mods/", "/loc/", "/moho64ui/", "/reforged-art/"}, &g_stop, &cache,
                                           originals ? InterfaceOnly : nullptr);
  Vfs own;
  // [supcom-fork] (the fixes of the game's own scripts where the files are the original's: src/sim/sim.cpp FixesHookFolder)
  const std::string fixes = OurFolder("MOHO64_FIXES_DIR", copy.Exists("/lua/version.lua") ? "data/fixes" : "data/fixes-stock"),
                    ai = OurFolder("MOHO64_AI_DIR", "data/ai");
  if (!fixes.empty()) own.Mount(fixes, "/fixes/", true);
  if (!ai.empty()) own.Mount(ai, "/ai/", true);
  const Vfs::Identity parts[] = {
      own.Identify("/", {}, {}, &g_stop, &cache),
      copy.Identify("/moho64ui/", {}, {}, &g_stop, &cache),
#ifndef REFORGED_RELEASE  // (a test mod's folder: never in the release build)
      copy.Identify("/mods/m28-variant/", kSimExts, {}, &g_stop, &cache),
#endif
      copy.Identify("/mods/ultra-shields-fix/", kSimExts, {}, &g_stop, &cache),
      copy.Identify("/mods/m28ai-reforged/", kSimExts, {}, &g_stop, &cache),  // ([m28] built in, never in a player's mod list)
  };
  std::string joined;
  size_t files = code.files, cached = code.cached;
  uint64_t read = code.bytesHashed;
  for (const auto& p : parts) {
    joined += Hex(p.id) + "/" + std::to_string(p.files) + ";";
    files += p.files, cached += p.cached, read += p.bytesHashed;
  }
  m.code = Hex(code.id);
  m.sources = code.sources;
  if (m.sources.size() > kMaxSources) m.sources.resize(kMaxSources);
  m.ours = Hex(Vfs::HashBytes(joined));
  m.files = files;
  m.seconds = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
  if (g_stop) return;
  if (cache.entries.size() != before || cached != files) SaveCache(cacheFile, cache);
  {
    std::lock_guard<std::mutex> hold(g_lock);
    g_made = m;
    g_ready = true;
  }
  Logf(LogLevel::Info, "moho64ui: this copy's identity, for the lobby's version check: program %s, code %s, ours %s "
       "(%zu files, %zu of them from the cache, %.1f MB read, %.2f s)", m.program.c_str(), m.code.c_str(),
       m.ours.c_str(), m.files, cached, static_cast<double>(read) / 1048576.0, m.seconds);
  {  // (PR-81: the code's sources, once, so that a player's report says which archive differs from the host's)
    std::string list;
    for (const auto& s : m.sources) {
      char one[48];
      std::snprintf(one, sizeof one, "=%.8s/%zu", Hex(s.id).c_str(), s.files);
      list += (list.empty() ? "" : "; ") + s.name + one;
    }
    Logf(LogLevel::Info, "moho64ui: the code's %zu sources (name=hash/files): %s", m.sources.size(), list.c_str());
  }
}

void StartLocked(lua_State* L) {  // (g_lock held)
  if (g_started) return;
  g_started = true;
  const Vfs* vfs = ScriptState::From(L)->vfs();
  g_thread = std::thread(Make, vfs ? vfs->MountList() : std::vector<std::pair<std::string, std::string>>{}, g_cacheFile);
}

std::string Part(const std::string& name, const std::string& value) {  // (g_lock held)
  auto it = g_override.find(name);
  return it == g_override.end() ? value : it->second;
}

int l_GameIdentity(lua_State* L) {
  std::lock_guard<std::mutex> hold(g_lock);
  StartLocked(L);
  if (!g_ready) return lua_pushnil(L), 1;
  lua_newtable(L);
  const std::pair<const char*, std::string> fields[] = {
      {"program", Part("program", g_made.program)}, {"code", Part("code", g_made.code)}, {"ours", Part("ours", g_made.ours)}};
  for (const auto& [k, v] : fields) {
    lua_pushstring(L, k);
    lua_pushstring(L, v.c_str());
    lua_rawset(L, -3);
  }
  lua_pushstring(L, "files");
  lua_pushnumber(L, static_cast<lua_Number>(g_made.files));
  lua_rawset(L, -3);
  lua_pushstring(L, "seconds");
  lua_pushnumber(L, g_made.seconds);
  lua_rawset(L, -3);
  // (PR-81) sources = { { name = "gamedata/lua.scd", id = hex, files = n }, ... }: what `code` is made of, so that the
  // lobby can say which archive differs (ui/data/lua/identity_diff.lua)
  lua_pushstring(L, "sources");
  lua_newtable(L);
  int n = 0;
  for (const auto& s : g_made.sources) {
    lua_newtable(L);
    lua_pushstring(L, "name");
    lua_pushstring(L, s.name.c_str());
    lua_rawset(L, -3);
    lua_pushstring(L, "id");
    lua_pushstring(L, Hex(s.id).c_str());
    lua_rawset(L, -3);
    lua_pushstring(L, "files");
    lua_pushnumber(L, static_cast<lua_Number>(s.files));
    lua_rawset(L, -3);
    lua_rawseti(L, -2, ++n);
  }
  lua_rawset(L, -3);
  return 1;
}

int l_ContentId(lua_State* L) {
  const std::string dir = luaL_checkstring(L, 1);
  const Vfs* vfs = ScriptState::From(L)->vfs();
  if (!vfs) return lua_pushnil(L), 1;
  const Vfs::Identity id = vfs->Identify(dir, kContentExts, {});
  if (id.files == 0) return lua_pushnil(L), 1;
  std::string hex = Hex(id.id);
  {
    std::lock_guard<std::mutex> hold(g_lock);
    hex = Part("content", hex);
  }
  lua_pushstring(L, hex.c_str());
  lua_pushnumber(L, static_cast<lua_Number>(id.files));
  return 2;
}

int l_IdentityForTests(lua_State* L) {
  if (!TestFileWritesAllowed()) return luaL_error(L, "moho64ui_IdentityForTests: only in a run with a test script");
  std::lock_guard<std::mutex> hold(g_lock);
  g_override[luaL_checkstring(L, 1)] = luaL_checkstring(L, 2);
  return 0;
}

}  // namespace

void SetIdentityCacheFile(const std::string& file) {
  std::lock_guard<std::mutex> hold(g_lock);
  g_cacheFile = file;
}

void StartGameIdentity(lua_State* L) {
  std::lock_guard<std::mutex> hold(g_lock);
  StartLocked(L);
}

void RegisterIdentityBindings(lua_State* L) {
  SetGlobal(L, "moho64ui_GameIdentity", l_GameIdentity);
  SetGlobal(L, "moho64ui_ContentId", l_ContentId);
  SetGlobal(L, "moho64ui_IdentityForTests", l_IdentityForTests);
}

}  // namespace moho::ui
