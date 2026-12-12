#include "script/mount.h"

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shlobj.h>
#endif

#include <cctype>
#include <filesystem>
#include <sstream>
#include <system_error>

#include "core/hostfs.h"
#include "core/log.h"
#include "core/vfs.h"
#include "script/script_state.h"

namespace moho {
namespace {

std::string SystemFolder(const std::string& name) {
#ifdef _WIN32
  static const std::map<std::string, int> ids = {
      {"LOCAL_APPDATA", CSIDL_LOCAL_APPDATA}, {"APPDATA", CSIDL_APPDATA}, {"PERSONAL", CSIDL_PERSONAL},
      {"COMMON_APPDATA", CSIDL_COMMON_APPDATA}, {"COMMON_DOCUMENTS", CSIDL_COMMON_DOCUMENTS}};
  auto it = ids.find(name);
  wchar_t buf[MAX_PATH];
  if (it != ids.end() && SUCCEEDED(SHGetFolderPathW(nullptr, it->second, nullptr, 0, buf))) {
    char out[MAX_PATH * 3];
    WideCharToMultiByte(CP_UTF8, 0, buf, -1, out, sizeof out, nullptr, nullptr);
    return out;
  }
#endif
  return "C:/Users/Player/" + name + "/";
}

// SHGetFolderPath(name); upvalue 1: the caller's answers (a std::map<std::string, std::string>*)
int l_SHGetFolderPath(lua_State* L) {
  std::string name = luaL_checkstring(L, 1);
  const auto* folders = static_cast<const std::map<std::string, std::string>*>(lua_touserdata(L, lua_upvalueindex(1)));
  auto it = folders->find(name);
  std::string v = it != folders->end() ? it->second : SystemFolder(name);
  if (!v.empty() && v.back() != '/' && v.back() != '\\') v += '\\';
  lua_pushstring(L, v.c_str());
  return 1;
}

// A host folder for comparing: made absolute (an init file may list it relative to the working folder), lower
// case, \ as /, no trailing /
std::string FolderKey(const std::string& folder) {
  std::error_code ec;
  std::filesystem::path abs = std::filesystem::absolute(std::filesystem::path(folder), ec);
  std::string d = ec ? folder : abs.lexically_normal().string();
  for (char& c : d) c = c == '\\' ? '/' : static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  while (d.size() > 1 && d.back() == '/') d.pop_back();
  return d;
}

// [reforged-units] (2026-12-11, builder bal) The build icons of Reforged's own units (the new units of a Reforged
// game, data/fixes-stock/rules/11-new-units.lua). The interface finds a unit's icon by its id, as the file
// /textures/ui/common/icons/units/<id>_icon.dds, in many places of the original's scripts; so each unit of the list gets
// that file in memory, its bytes those of the original game's own icon that the list names for it, read from the
// player's install here (nothing is copied to disk or shipped). The list, data/art/unit_icons.txt: "<our id> <the id
// whose icon it shows>" a line, '#' a comment. In a Vanilla game no unit has these ids, so nothing reads the files.
void MountUnitIcons(const std::string& list, Vfs& vfs) {
  auto text = hostfs::ReadFile(list);
  if (!text) return;
  const std::string dir = "/textures/ui/common/icons/units/";
  std::istringstream in(*text);
  std::string line;
  size_t n = 0;
  while (std::getline(in, line)) {
    std::istringstream words(line);
    std::string id, from;
    if (!(words >> id >> from) || id[0] == '#') continue;
    auto bytes = vfs.ReadFile(dir + from + "_icon.dds");
    if (!bytes) {
      Logf(LogLevel::Warning, "unit icons: no icon of %s for %s", from.c_str(), id.c_str());
      continue;
    }
    if (vfs.MountMemoryFile(dir + id + "_icon.dds", std::move(*bytes))) ++n;
  }
  if (n) Logf(LogLevel::Info, "moho64: %zu build icon(s) of Reforged's own units", n);
}

}  // namespace

bool MountFromInitFile(const std::string& initFile, const std::map<std::string, std::string>& folders, Vfs& vfs,
                       std::vector<std::string>& hookDirs, const std::vector<std::string>* skip,
                       std::vector<std::string>* protocols) {
  auto skipped = [&](const std::string& d) {
    if (!skip) return false;
    const std::string k = FolderKey(d);
    for (const std::string& s : *skip)
      if (FolderKey(s) == k) return true;
    return false;
  };
  ScriptState init(ScriptState::Kind::Init, &vfs);
  lua_State* L = init.L();
  std::string dir = initFile;
  size_t s = dir.find_last_of("/\\");
  dir = s == std::string::npos ? "." : dir.substr(0, s);
  lua_pushstring(L, dir.c_str());
  lua_setglobal(L, "InitFileDir");
  lua_pushlightuserdata(L, const_cast<std::map<std::string, std::string>*>(&folders));
  lua_pushcclosure(L, l_SHGetFolderPath, 1);
  lua_setglobal(L, "SHGetFolderPath");
  auto src = hostfs::ReadFile(initFile);
  if (!src) {
    Logf(LogLevel::Error, "cannot read init file %s", initFile.c_str());
    return false;
  }
  if (!init.DoString(*src, "@" + hostfs::DisplayPath(initFile))) return false;

  // [reforged-art] (2026-12-08) Reforged's own art, made for the project (the Fatboy's community-made model first,
  // data/art/units/uel0401). [fatboychoice] (2026-12-09, game ui-51: each player's own choice) Mounted at
  // /reforged-art, where it shadows none of the game's files: the simulation reads the original game's own Fatboy again
  // (its skeleton, its build animation), for every player and every replay alike, and only the renderer reads these
  // files, for a player who chooses them (the Options' Fatboy Model; data/art/display_models.bp names each unit drawn
  // from a folder here, render/display_models.h). Until ui-51 it was mounted at / before the init file's folders, so the
  // simulation posed the community skeleton. Here, so every program that mounts the game mounts it the same way.
  // Beside the program (a build: <build>/../data/art) or in its source tree; none there, nothing mounted.
  std::string artDir;  // ([reforged-units] its unit_icons.txt, once the game's files are mounted)
  {
    std::string programDir = hostfs::ProgramFolder();
    if (programDir.empty()) programDir = ".";
    for (const std::string& art : {programDir + "/../data/art", programDir + "/data/art"}) {
      if (!hostfs::IsDirectory(art)) continue;
      if (!skipped(art)) {
        vfs.Mount(art, "/reforged-art");
        artDir = art;
      }
      break;
    }
  }

  lua_getglobal(L, "path");
  if (!lua_istable(L, -1)) {
    Logf(LogLevel::Error, "init file did not define `path'");
    return false;
  }
  for (int i = 1;; ++i) {
    lua_rawgeti(L, -1, i);
    if (lua_isnil(L, -1)) {
      lua_pop(L, 1);
      break;
    }
    lua_getfield(L, -1, "dir");
    lua_getfield(L, -2, "mountpoint");
    std::string mdir = lua_isstring(L, -2) ? lua_tostring(L, -2) : "";
    std::string mp = lua_isstring(L, -1) ? lua_tostring(L, -1) : "/";
    lua_pop(L, 3);
    if (mdir.find('*') != std::string::npos) {  // "gamedata\*.scd": mount every match
      std::string clean = mdir;
      size_t sl = clean.find_last_of("/\\");
      std::string base = clean.substr(0, sl);
      for (const auto& n : hostfs::Glob(clean)) {
        if (n == "." || n == "..") continue;
        if (!skipped(base + "/" + n)) vfs.Mount(base + "/" + n, mp);
      }
    } else if (skipped(mdir)) {
      Logf(LogLevel::Info, "init file: %s left out", hostfs::DisplayPath(mdir).c_str());
    } else {
      vfs.Mount(mdir, mp);
    }
  }
  lua_pop(L, 1);
  if (!artDir.empty()) MountUnitIcons(artDir + "/unit_icons.txt", vfs);  // [reforged-units]
  lua_getglobal(L, "hook");
  if (lua_istable(L, -1)) {
    for (int i = 1;; ++i) {
      lua_rawgeti(L, -1, i);
      if (!lua_isstring(L, -1)) {
        lua_pop(L, 1);
        break;
      }
      hookDirs.push_back(lua_tostring(L, -1));
      lua_pop(L, 1);
    }
  }
  lua_pop(L, 1);
  if (protocols) {  // every value of the table, as the original's table iterator takes them
    lua_getglobal(L, "protocols");
    if (lua_istable(L, -1)) {
      lua_pushnil(L);
      while (lua_next(L, -2) != 0) {
        if (lua_type(L, -1) == LUA_TSTRING) protocols->push_back(lua_tostring(L, -1));
        lua_pop(L, 1);
      }
    }
    lua_pop(L, 1);
  }
  return true;
}

}  // namespace moho
