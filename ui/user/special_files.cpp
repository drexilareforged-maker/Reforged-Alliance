// The player's own files, as the game's scripts see them: replays and saved games ("special
// files" in the original, FA exe USER_GetSpecialFiles 0x8ca650 and the bindings at 0x844120..
// 0x846280), starting a replay (LaunchReplaySession 0x876e50) and a saved game (LoadSavedGame
// 0x880cc0).
//
// Where they are: in the original, <documents>/My Games/Gas Powered Games/Supreme Commander Forged
// Alliance/replays/<profile>/<name>.SCFAReplay (savegames/ and .SCFASaveGame for saved games). Here the
// same layout under the player's folder the host names (UserState::Config::userDir: the folder of
// the preferences file), so a lab's files stay in the lab.
#include <algorithm>
#include <cctype>
#include <cstdio>
#include <cstring>
#include <ctime>
#include <filesystem>
#include <optional>
#include <string>
#include <system_error>
#include <vector>

#include "core/hostfs.h"
#include "core/log.h"
#include "net/gpgnet.h"  // [supcom-fork]
#include "script/lua.hpp"
#include "sim/replay.h"  // [oldsave] (the build a saved game names)
#include "user/bindings.h"
#include "user/replay_timeline.h"
#include "user/user_state.h"

#ifdef _WIN32
#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shellapi.h>
#endif

namespace moho::ui {
const std::string& OwnBuild();  // [replaybuild] (machine_info.cpp)
namespace {

namespace fs = std::filesystem;

// (UTF-8 text and paths both ways; std::filesystem's own u8 forms are char8_t under C++20)
fs::path PathOf(const std::string& utf8) { return fs::path(std::u8string(utf8.begin(), utf8.end())); }
std::string TextOf(const fs::path& p) {
  const std::u8string s = p.u8string();
  return std::string(s.begin(), s.end());
}

// The folder and the extension of a kind of special file (the original's three: Replay,
// SaveGame, CampaignSave). READ 2026-10-18: an extension is "SCFA" (0xe4ddac, kept at 0xf5b9f8)
// and the kind's name, made at start-up: USER_GetReplayExt 0x8ca450 "Replay" (0xe164f4),
// USER_GetSaveGameExt 0x8ca380 "SaveGame" (0xe4e1ac), USER_GetCampaignSaveExt 0x8ca470
// "CampaignSave" (0xe4e1cc); USER_GetSpecialFiles 0x8ca650 puts a campaign save in the saved
// games' folder (USER_GetSaveGameDir 0x8ca2d0, "savegames" 0xe4e1a0). (The player's own saves of
// the original are so named: 1.SCFASaveGame, First expansion.SCFACampaignSave.)
bool KindOf(const std::string& type, const char** folder, const char** extension) {
  if (type == "Replay") return *folder = "replays", *extension = "SCFAReplay", true;
  if (type == "SaveGame") return *folder = "savegames", *extension = "SCFASaveGame", true;
  if (type == "CampaignSave") return *folder = "savegames", *extension = "SCFACampaignSave", true;
  return false;
}
// The kind's folder, with a slash at its end (the scripts add "<profile>/<name>.<ext>" to it);
// raises the original's error for an unknown kind.
std::string FolderOf(lua_State* L, const std::string& type, const char** extension) {
  const char* folder = nullptr;
  if (!KindOf(type, &folder, extension)) luaL_error(L, "Invalid special file type %s", type.c_str());
  std::string base = UserState::From(L)->config().userDir;
  if (base.empty()) base = ".";
  std::string dir = hostfs::CleanPath(base + "/" + folder);
  std::error_code ec;
  fs::create_directories(PathOf(dir), ec);
  return dir + "/";
}
std::string FileOf(lua_State* L, int first) {
  const std::string profile = luaL_checkstring(L, first), name = luaL_checkstring(L, first + 1), type = luaL_checkstring(L, first + 2);
  const char* extension = nullptr;
  const std::string dir = FolderOf(L, type, &extension);
  return dir + profile + "/" + name + "." + extension;
}
void SetField(lua_State* L, const char* key, lua_Number v) {
  lua_pushstring(L, key);
  lua_pushnumber(L, v);
  lua_rawset(L, -3);
}

// GetSpecialFolder(type) (FA exe 0x844cb0, read 2026-10-16): the folder of a kind of the player's
// files, a slash at its end: "SaveGame" and "CampaignSave" the saved games' (savegames/), "Replay"
// the replays' (replays/); "SFT_" before the name may be left out and the case does not count, or
// the kind's number is given; 2, by its number only, the screenshots' (screenshots/, made when it
// is not there). Under the player's folder (as FolderOf). Another kind: the original's error.
int l_GetSpecialFolder(lua_State* L) {
  if (lua_gettop(L) != 1)
    return luaL_error(L, "%s\n  expected %d args, but got %d", "string GetSpecialFolder(string type)", 1, lua_gettop(L));
  const std::string type = luaL_checkstring(L, 1);
  std::string name = type;
  for (char& c : name) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  if (name.rfind("sft_", 0) == 0) name = name.substr(4);
  int kind = -1;
  if (name == "savegame") kind = 0;
  else if (name == "replay") kind = 1;
  else if (name == "campaignsave") kind = 3;
  else if (!name.empty() && name.find_first_not_of("0123456789") == std::string::npos && name.size() < 4) kind = std::stoi(name);
  if (kind < 0 || kind > 3) return luaL_error(L, "Invalid special file type %s", type.c_str());
  std::string base = UserState::From(L)->config().userDir;
  if (base.empty()) base = ".";
  const char* folder = kind == 1 ? "replays" : kind == 2 ? "screenshots" : "savegames";
  const std::string dir = hostfs::CleanPath(base + "/" + folder);
  if (kind == 2) {
    std::error_code ec;
    fs::create_directories(PathOf(dir), ec);
    if (ec) return luaL_error(L, "Unable to create directory %s", dir.c_str());
  }
  lua_pushstring(L, (dir + "/").c_str());
  return 1;
}

// GetSpecialFiles(type) -> {directory = "<folder>/", extension = "<ext>", files = {[profile] =
// {name, ...}}}: every profile's folder and the files of the kind in it, names without the
// extension.
int l_GetSpecialFiles(lua_State* L) {
  const char* extension = nullptr;
  const std::string dir = FolderOf(L, luaL_checkstring(L, 1), &extension);
  const std::string suffix = hostfs::ToLower(std::string(".") + extension);
  lua_newtable(L);
  lua_pushstring(L, "files");
  lua_newtable(L);
  for (const std::string& profile : hostfs::ListDirectory(dir)) {
    if (!hostfs::IsDirectory(dir + profile)) continue;
    lua_pushstring(L, profile.c_str());
    lua_newtable(L);
    int n = 0;
    for (const std::string& name : hostfs::ListDirectory(dir + profile)) {
      if (name.size() <= suffix.size() || hostfs::ToLower(name.substr(name.size() - suffix.size())) != suffix) continue;
      lua_pushstring(L, name.substr(0, name.size() - suffix.size()).c_str());
      lua_rawseti(L, -2, ++n);
    }
    lua_rawset(L, -3);
  }
  lua_rawset(L, -3);
  lua_pushstring(L, "directory");
  lua_pushstring(L, dir.c_str());
  lua_rawset(L, -3);
  lua_pushstring(L, "extension");
  lua_pushstring(L, extension);
  lua_rawset(L, -3);
  return 1;
}

// GetSpecialFilePath(profile, name, type) -> the file's path.
int l_GetSpecialFilePath(lua_State* L) {
  lua_pushstring(L, FileOf(L, 1).c_str());
  return 1;
}

// GetSpecialFileInfo(profile, name, type) -> {IsFolder, ReadOnly, SizeBytes, TimeStamp (the
// file's write time as 16 hex digits of Windows' 100 ns count, so that it sorts as text),
// WriteTime = {year, month, mday, wday, hour, minute, second}} (FA exe 0x8455c0), or false when
// there is no such file. (The time's fields are local time: INFERRED.)
int l_GetSpecialFileInfo(lua_State* L) {
  const auto stat = hostfs::Stat(FileOf(L, 1));
  if (!stat) {
    lua_pushboolean(L, 0);
    return 1;
  }
  lua_newtable(L);
  lua_pushstring(L, "IsFolder");
  lua_pushboolean(L, stat->isFolder);
  lua_rawset(L, -3);
  lua_pushstring(L, "ReadOnly");
  lua_pushboolean(L, stat->isReadOnly);
  lua_rawset(L, -3);
  SetField(L, "SizeBytes", static_cast<lua_Number>(stat->size));
  char stamp[32];
  const unsigned long long ticks = (static_cast<unsigned long long>(stat->writeTime) + 11644473600ULL) * 10000000ULL;
  std::snprintf(stamp, sizeof stamp, "%016llx", ticks);
  lua_pushstring(L, "TimeStamp");
  lua_pushstring(L, stamp);
  lua_rawset(L, -3);
  const std::time_t t = static_cast<std::time_t>(stat->writeTime);
  std::tm local{};
#ifdef _WIN32
  localtime_s(&local, &t);
#else
  localtime_r(&t, &local);
#endif
  lua_pushstring(L, "WriteTime");
  lua_newtable(L);
  SetField(L, "year", local.tm_year + 1900);
  SetField(L, "month", local.tm_mon + 1);
  SetField(L, "mday", local.tm_mday);
  SetField(L, "wday", local.tm_wday);
  SetField(L, "hour", local.tm_hour);
  SetField(L, "minute", local.tm_min);
  SetField(L, "second", local.tm_sec);
  lua_rawset(L, -3);
  return 1;
}

// A file or folder of the player's to the recycle bin (Windows' own, where it can be put back: the
// original's DISK_Recycle 0x45a7a0, SHFileOperationW FO_DELETE with flags 0x454; elsewhere into
// `recycled`, a folder beside the kinds' folders, under the same name, a number added if taken).
void Recycle(const std::string& path, const char* who) {
#ifdef _WIN32
  std::wstring from = PathOf(path).wstring();
  std::replace(from.begin(), from.end(), L'/', L'\\');
  from.push_back(L'\0');  // (the list of names ends in two zeros)
  SHFILEOPSTRUCTW op{};
  op.wFunc = FO_DELETE;
  op.pFrom = from.c_str();
  op.fFlags = FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_SILENT | FOF_NOERRORUI;
  if (SHFileOperationW(&op) != 0) Logf(LogLevel::Warning, "moho64ui: %s: %s could not go to the recycle bin", who, path.c_str());
#else
  std::error_code ec;
  const fs::path p = PathOf(path);
  const fs::path to = p.parent_path().parent_path().parent_path() / "recycled";
  fs::create_directories(to, ec);
  fs::path target = to / p.filename();
  for (int i = 2; fs::exists(target, ec); ++i) target = to / (TextOf(p.filename()) + " " + std::to_string(i));
  fs::rename(p, target, ec);
  if (ec) Logf(LogLevel::Warning, "moho64ui: %s: %s could not go to %s", who, path.c_str(), TextOf(to).c_str());
#endif
}

// RemoveSpecialFile(profile, name, type): the player deleted it in the game's file dialog, which
// asks "Are you sure you want to move this file to the recycle bin?": so it goes to the recycle
// bin.
int l_RemoveSpecialFile(lua_State* L) {
  const std::string file = FileOf(L, 1);
  if (!hostfs::IsFile(file)) return 0;
  Recycle(file, "RemoveSpecialFile");
  // (ours: a replay's bookmarks beside it go with it, user/replay_timeline.h ReplayBookmarksFile)
  const std::string bookmarks = ReplayBookmarksFile(file);
  if (hostfs::IsFile(bookmarks)) Recycle(bookmarks, "RemoveSpecialFile");
  if (const std::string chat = ReplayChatFile(file); hostfs::IsFile(chat)) Recycle(chat, "RemoveSpecialFile");  // (and its chat)
  return 0;
}

// RemoveProfileDirectories(profile) (FA exe 0x845e70, read 2026-10-28): the profile dialog's "move all the save game
// and replay files associated with this profile to the recycle bin?": replays/<profile> and savegames/<profile> go
// there (the original makes each path twice and recycles all four, the second of each finding nothing). Ours: a name
// that is empty or holds a path's separator or "..", which the dialog's creation never lets through
// (filepicker.IsFilenameInvalid), recycles nothing, so that no other folder can go.
int l_RemoveProfileDirectories(lua_State* L) {
  if (lua_gettop(L) != 1)
    return luaL_error(L, "%s\n  expected %d args, but got %d", "RemoveProfileDirectories(string profile)", 1, lua_gettop(L));
  const std::string profile = luaL_checkstring(L, 1);
  if (profile.empty() || profile.find_first_of("/\\:") != std::string::npos || profile.find("..") != std::string::npos) {
    Logf(LogLevel::Warning, "moho64ui: RemoveProfileDirectories: \"%s\" is not a profile's folder name; nothing removed", profile.c_str());
    return 0;
  }
  const char* extension = nullptr;
  for (const char* type : {"Replay", "SaveGame"}) {
    const std::string dir = FolderOf(L, type, &extension) + profile;
    if (hostfs::IsDirectory(dir)) Recycle(dir, "RemoveProfileDirectories");
  }
  return 0;
}

// The replay of the game running or last played, written as the file `to` (its bookmarks with it);
// false and why when there is none or it cannot be written. `who` names the caller in the log.
bool KeepCurrentReplay(lua_State* L, const std::string& to, const char* who, std::string* why) {
  const auto& current = UserState::From(L)->config().currentReplay;
  const std::string from = current ? current() : std::string();
  auto data = from.empty() ? std::nullopt : hostfs::ReadFile(from);
  if (!data) {
    *why = "there is no replay of a game to keep";
    Logf(LogLevel::Warning, "moho64ui: %s: %s", who, why->c_str());
    return false;
  }
  std::error_code ec;
  fs::create_directories(PathOf(to).parent_path(), ec);
  if (!hostfs::WriteFile(to, *data)) {
    *why = "cannot write " + to;
    Logf(LogLevel::Warning, "moho64ui: %s: %s", who, why->c_str());
    return false;
  }
  Logf(LogLevel::Info, "moho64ui: the replay is kept as %s", to.c_str());
  // (ours: the player's bookmarks of that replay go with it, when the file beside it is that replay's:
  // user/replay_timeline.h ReplayBookmarksFile)
  const std::string digest = ReplayDigest(*data);
  std::vector<ReplayBookmark> bookmarks;
  std::string bookmarkWhy;
  if (LoadReplayBookmarks(from, digest, &bookmarks, &bookmarkWhy) && !bookmarks.empty() &&
      !SaveReplayBookmarks(to, digest, bookmarks, &bookmarkWhy))
    Logf(LogLevel::Warning, "moho64ui: %s: the bookmarks: %s", who, bookmarkWhy.c_str());
  // (and the players' chat; an older one under this name goes)
  const auto chat = hostfs::IsFile(ReplayChatFile(from)) ? hostfs::ReadFile(ReplayChatFile(from)) : std::nullopt;
  if (!chat) fs::remove(PathOf(ReplayChatFile(to)), ec);
  else if (!hostfs::WriteFile(ReplayChatFile(to), *chat)) Logf(LogLevel::Warning, "moho64ui: %s: the chat could not be written", who);
  return true;
}

// CopyCurrentReplay(profile, name): the replay of the game running or last played is kept under a
// name (the game's "Save Replay" dialog).
int l_CopyCurrentReplay(lua_State* L) {
  luaL_checkstring(L, 1);
  luaL_checkstring(L, 2);
  lua_settop(L, 2);
  lua_pushstring(L, "Replay");
  const std::string to = FileOf(L, 1);
  std::string why;
  KeepCurrentReplay(L, to, "CopyCurrentReplay", &why);
  return 0;
}

// [supcom-fork] InternalSaveGame(filename, friendlyName, callback) (FAF's saveload.lua DoSave and
// gamemain.lua QuickSave): the original writes a saved game and later calls callback(worked, errmsg);
// both dialogs show "Saving game..." until the callback runs. Upstream left it a stub (saved games are
// not built: docs/ui-roadmap.md), so the callback never ran and the "Saving game..." box stayed up for
// good (the player's game of 2026-11-27).
// Ours (SupCom 64, the replay route, 2026-11-29): a saved game is the game's replay so far, written as the save
// (savegames/<profile>/<name>.SCFASaveGame, the dialog having asked before one is overwritten); LoadSavedGame
// continues it live (ui/app/game_session.h ContinueSaved). Then callback(true). A network game is not saved (its
// other players could not continue it): callback(false, why), and every player keeps the game's replay anyway.
// (Before 2026-11-29 the game so far was kept as a replay, and the callback said saving wasn't built.)
int l_InternalSaveGame(lua_State* L) {
  const std::string file = luaL_checkstring(L, 1);
  std::string name = lua_isstring(L, 2) ? lua_tostring(L, 2) : std::string();
  // The profile is the save's folder (savegames/<profile>/<name>.SCFASaveGame: GetSpecialFilePath).
  std::string profile = TextOf(PathOf(file).parent_path().filename());
  const auto plain = [](const std::string& s) {
    return !s.empty() && s.size() < 200 && s.find_first_of("/\\:*?\"<>|") == std::string::npos && s.find("..") == std::string::npos;
  };
  if (!plain(profile)) profile = "Default";
  if (!plain(name)) name = "Saved game";
  const char* extension = nullptr;
  // (written only into the saved games' folder, whatever path the script gave)
  const std::string to = FolderOf(L, "SaveGame", &extension) + profile + "/" + name + "." + extension;
  bool network = false;
  lua_getglobal(L, "SessionIsMultiplayer");
  if (lua_isfunction(L, -1) && lua_pcall(L, 0, 1, 0) == 0) network = lua_toboolean(L, -1) != 0;
  lua_pop(L, 1);
  std::string why, text;
  bool worked = false;
  // [supcom-fork] (an online game of the launcher's lobby, task F, 2026-11-30: saved as any game, the replay so far; the
  // launcher, told, writes the seats beside it and resumes it in a lobby of its own. A LAN game of the game's own
  // lobby still isn't: nothing would resume it.)
  const bool online = network && net::GpgNetConnected();
  if (network && !online) {
    text = "A LAN game can't be saved: its other players couldn't continue it. Every player keeps its replay.";
  } else if (KeepCurrentReplay(L, to, "InternalSaveGame", &why)) {
    worked = true;
    if (online) {
      net::GpgNetMessage m;
      m.command = "SC64Saved";
      net::GpgNetArg path, label;
      path.s = to;
      label.s = name;
      m.args = {path, label};
      net::GpgNetSendMessage(m);
    }
  } else {
    text = "The game could not be saved: " + why + ".";
  }
  Logf(LogLevel::Info, "moho64ui: InternalSaveGame %s: %s", to.c_str(), worked ? "saved (the game's replay so far)" : text.c_str());
  if (lua_isfunction(L, 3)) {
    lua_pushvalue(L, 3);
    lua_pushboolean(L, worked ? 1 : 0);
    if (worked) lua_pushnil(L);
    else lua_pushstring(L, text.c_str());
    if (lua_pcall(L, 2, 0, 0) != 0) {
      Logf(LogLevel::Warning, "moho64ui: InternalSaveGame: the callback failed: %s", lua_isstring(L, -1) ? lua_tostring(L, -1) : "?");
      lua_pop(L, 1);
    }
  }
  return 0;
}

// LaunchReplaySession(file) -> true when the replay's session starts (the dialog then closes
// the front end as for a launched game), false otherwise.
int l_LaunchReplaySession(lua_State* L) {
  const std::string file = luaL_checkstring(L, 1);
  const auto& launch = UserState::From(L)->config().launchReplay;
  std::string why = "this host cannot start a replay here";
  const bool ok = launch && launch(L, file, &why);
  if (!ok) Logf(LogLevel::Warning, "moho64ui: LaunchReplaySession %s: %s", file.c_str(), why.c_str());
  lua_pushboolean(L, ok);
  return 1;
}

// moho64ui_WriteFileForTests(file, bytes) -> true: the bytes written as that host file, in a test run only
// (TestFileWritesAllowed: a run with --lua or --game-lua; elsewhere nothing is written and nil comes back). The host's
// own function for tests, not the original's: a script's own io.open cannot write (the engine blocks every write of a
// script, script/script_state.cpp), and replay_play.lua makes damaged copies of a replay to see them refused.
int l_WriteFileForTests(lua_State* L) {
  const std::string file = luaL_checkstring(L, 1);
  size_t n = 0;
  const char* bytes = luaL_checklstring(L, 2, &n);
  if (!TestFileWritesAllowed()) {
    Logf(LogLevel::Warning, "moho64ui_WriteFileForTests: a file is written only in a run with --lua or --game-lua");
    return 0;
  }
  if (!hostfs::WriteFile(file, std::string(bytes, n))) return 0;
  lua_pushboolean(L, 1);
  return 1;
}

// LoadSavedGame(filename) -> true, or false and why (FA exe 0x880cc0, read 2026-10-18): the game's
// load dialog (/lua/ui/dialogs/saveload.lua DoLoad) shows the why from its SaveErrors. The
// original makes a CSavedGame of the file (0x880330): it opens it (_wfopen "rb" of the name made
// wide), reads its fixed header of 0x2028 bytes in one piece and wants "RGMH" (0x484d4752), the
// number 1 and at +0x18 the game's GUID (0x10a647c, copied at start-up from 0xf8d68c; the
// original's own saves carry it, with the header's size 0x2028 at +8); then it reads the archive
// behind it, whose header's version must be 20 (0x8804fa), and starts the session from it
// (CreateSinglePlayerSessionInfo 0x8807f0, WLD_BeginSession 0x88d060). A SaveLoadError (0x87fdc0, its text "Save/Load error <code>") gives
// false and the code: "CantOpen" (not opened), "InvalidFormat" (a short or wrong header),
// "WrongVersion"; another exception false, "InternalError" and its text; both are logged as
// "Loading save game "<file>" failed: <text>".
// The original's own saves (that header) cannot be loaded here: false, "InternalError" and the reason (the engine
// cannot restore a simulation from the original's archive). [supcom-fork] Ours (InternalSaveGame: a replay, 2026-11-29)
// are continued: the host's continueSaved starts them (from the front end at once; from a game's menu after that game
// is left: user_state.h RequestSessionLoad) and true comes back; one that cannot start gives false, "InternalError"
// and why.
int l_LoadSavedGame(lua_State* L) {
  if (lua_gettop(L) != 1)
    return luaL_error(L, "%s\n  expected %d args, but got %d", "bool LoadSavedGame(filename)", 1, lua_gettop(L));
  const std::string file = luaL_checkstring(L, 1);
  const auto failed = [&](const char* code, const std::string& text) {
    Logf(LogLevel::Info, "Loading save game \"%s\" failed: %s", file.c_str(), text.c_str());
    lua_pushboolean(L, 0);
    lua_pushstring(L, code);
    if (std::strcmp(code, "InternalError") != 0) return 2;
    lua_pushstring(L, text.c_str());
    return 3;
  };
#ifdef _WIN32
  std::FILE* f = _wfopen(PathOf(file).wstring().c_str(), L"rb");
#else
  std::FILE* f = std::fopen(file.c_str(), "rb");
#endif
  if (!f) return failed("CantOpen", "Save/Load error CantOpen");
  std::vector<unsigned char> header(0x2028);
  const size_t got = std::fread(header.data(), 1, header.size(), f);
  std::fclose(f);
  static const unsigned char kGuid[16] = {0x3a, 0xb4, 0x42, 0xfa, 0x15, 0x1f, 0x70, 0x4f,
                                          0xb0, 0x8f, 0x3e, 0x7c, 0x02, 0x5b, 0xbc, 0x68};
  static const unsigned char kMagic[8] = {'R', 'G', 'M', 'H', 1, 0, 0, 0};  // "RGMH", then 1
  if (got >= sizeof kMagic && std::memcmp(header.data(), kMagic, sizeof kMagic) == 0) {
    if (got < header.size() || std::memcmp(header.data() + 0x18, kGuid, sizeof kGuid) != 0)
      return failed("InvalidFormat", "Save/Load error InvalidFormat");
    return failed("InternalError", "this is a save of the original game, which this engine cannot load");
  }
  const auto& go = UserState::From(L)->config().continueSaved;
  std::string why = "this host cannot load a saved game here";
  if (!go || !go(L, file, &why)) return failed("InternalError", why);
  Logf(LogLevel::Info, "moho64ui: LoadSavedGame %s: the saved game is continued", file.c_str());
  lua_pushboolean(L, 1);
  return 1;
}

// [oldsave] (ours, 2026-12-27, TODO 183; two players: a campaign saved before an update went another way after it, the commander
// dead while it loaded) A saved game is the game's record so far (InternalSaveGame) and loading it plays that record again, so it
// needs the rules it was played with. The record names its build ([replaybuild]); the builds whose rules are this one's stand in
// data/same_rules.txt of the game's folder, one a line (or "ui-101 without loud": the same but for games with an AI of that key,
// 2026-12-27, a repair of the LOUD AI's; "without m28*": of every key that begins so). A launcher that is still open can continue a save with the build that wrote
// it: it gives SC64_REOPEN, a file to write the save's name in, and SC64_LAUNCHER_PID.
std::string EnvText(const char* name) {
  const char* v = std::getenv(name);
  return v ? v : "";
}

bool LauncherOpen() {
  const long pid = std::atol(EnvText("SC64_LAUNCHER_PID").c_str());
  if (pid <= 0 || EnvText("SC64_REOPEN").empty()) return false;
#ifdef _WIN32
  HANDLE h = OpenProcess(SYNCHRONIZE, FALSE, static_cast<DWORD>(pid));
  if (!h) return false;
  const bool runs = WaitForSingleObject(h, 0) == WAIT_TIMEOUT;
  CloseHandle(h);
  return runs;
#else
  std::error_code ec;
  return std::filesystem::exists("/proc/" + std::to_string(pid), ec);
#endif
}

bool SameRules(const std::string& build, const ReplayHeader& game) {
  const auto text = hostfs::ReadFile(hostfs::ProgramFolder() + "/../data/same_rules.txt");
  if (!text) return false;
  size_t at = 0;
  while (at < text->size()) {
    size_t end = text->find('\n', at);
    if (end == std::string::npos) end = text->size();
    std::string line = text->substr(at, end - at);
    while (!line.empty() && (line.back() == '\r' || line.back() == ' ')) line.pop_back();
    if (line == build) return true;
    const std::string except = build + " without ";
    if (line.compare(0, except.size(), except) == 0) {
      const std::string key = line.substr(except.size());
      // ([m28] a star at the end, "ui-N without m28*": every key that begins so. A text is a byte 1, its letters and a zero.)
      if (!key.empty() && key.back() == '*') {
        const std::string begins = std::string("AIPersonality") + '\0' + '\1' + key.substr(0, key.size() - 1);
        for (const auto& army : game.armies)
          if (army.options.find(begins) != std::string::npos) return false;
        return true;
      }
      for (const auto& army : game.armies)  // (its options as serialized Lua: the key's text stands between zeros)
        if (army.options.find(std::string("AIPersonality")) != std::string::npos && army.options.find(key + '\0') != std::string::npos) return false;
      return true;
    }
    at = end + 1;
  }
  return false;
}

// moho64ui_SavedGameVersion(file) -> nil when the save goes on here as it was played (this build's, one with the same rules, one
// that names no build, or this program is in no release), else { save =, own =, launcher = can it be opened with its own build? }
int l_SavedGameVersion(lua_State* L) {
  const std::string own = OwnBuild();
  std::string build;
  bool same = false;
  if (const auto bytes = hostfs::ReadFile(luaL_checkstring(L, 1)))
    if (const auto h = ReadReplayHeader(*bytes, nullptr)) build = h->build, same = SameRules(build, *h);
  if (own.empty() || build.empty() || build == own || same) return 0;
  lua_newtable(L);
  const auto set = [&](const char* k, const std::string& v) {
    lua_pushstring(L, k);
    lua_pushstring(L, v.c_str());
    lua_settable(L, -3);
  };
  set("save", build);
  set("own", own);
  lua_pushstring(L, "launcher");
  lua_pushboolean(L, LauncherOpen() ? 1 : 0);
  lua_settable(L, -3);
  return 1;
}

// moho64ui_ReopenSavedGame(file) -> true: the launcher continues it with its own build once this program has closed
int l_ReopenSavedGame(lua_State* L) {
  const std::string file = luaL_checkstring(L, 1);
  bool ok = false;
  if (LauncherOpen()) {
    std::string text = "{ \"save\": \"";
    for (char c : file) {
      if (c == '"' || c == '\\') text += '\\';
      if (static_cast<unsigned char>(c) >= 32) text += c;
    }
    ok = hostfs::WriteFile(EnvText("SC64_REOPEN"), text + "\" }\n");
  }
  Logf(LogLevel::Info, "moho64ui: the launcher is asked to continue %s with the game version that saved it: %s", file.c_str(), ok ? "yes" : "no");
  lua_pushboolean(L, ok ? 1 : 0);
  return 1;
}

}  // namespace

void RegisterSpecialFileBindings(lua_State* L) {
  SetGlobal(L, "moho64ui_SavedGameVersion", l_SavedGameVersion);  // [oldsave]
  SetGlobal(L, "moho64ui_ReopenSavedGame", l_ReopenSavedGame);    // [oldsave]
  SetGlobal(L, "GetSpecialFiles", l_GetSpecialFiles);
  SetGlobal(L, "GetSpecialFolder", l_GetSpecialFolder);
  SetGlobal(L, "GetSpecialFilePath", l_GetSpecialFilePath);
  SetGlobal(L, "GetSpecialFileInfo", l_GetSpecialFileInfo);
  SetGlobal(L, "RemoveSpecialFile", l_RemoveSpecialFile);
  SetGlobal(L, "RemoveProfileDirectories", l_RemoveProfileDirectories);
  SetGlobal(L, "CopyCurrentReplay", l_CopyCurrentReplay);
  SetGlobal(L, "InternalSaveGame", l_InternalSaveGame);  // [supcom-fork]
  SetGlobal(L, "LaunchReplaySession", l_LaunchReplaySession);
  SetGlobal(L, "LoadSavedGame", l_LoadSavedGame);
  lua_register(L, "moho64ui_WriteFileForTests", l_WriteFileForTests);
}

}  // namespace moho::ui
