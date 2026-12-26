// Preferences: GetPreference(key, default), SetPreference(key, value), SavePreferences().
//
// The original keeps the preferences on the engine side and hands scripts copies: a key is a
// dotted path ("profile.profiles.1.options"), a value is a number, string, boolean or a table of
// those. Its file (Game.prefs) is a Lua file of top-level assignments. We keep that form but never
// write the original game's file: ours is the file the host names, or memory only. The original's
// file is read once, read-only, when ours does not exist yet: its profiles' names, options and key
// bindings are taken over (ImportPreferences, below).
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <ctime>
#include <filesystem>
#include <optional>
#include <string>
#include <thread>
#include <vector>

#include "core/hostfs.h"
#include "core/log.h"
#include "script/script_state.h"
#include "user/bindings.h"
#include "user/notices.h"
#include "user/user_state.h"

namespace moho::ui {
namespace {

const char* kPrefsKey = "moho64ui.prefs";
// [prefs38] Beside a state's preferences: the file's text they came from, or the state's own text at its last save
// (what "changed since" is measured against, MergePrefsText); and whether the file was there but could not be read.
const char* kPrefsBaseKey = "moho64ui.prefs.base";
const char* kPrefsUnreadKey = "moho64ui.prefs.unread";

void SetPrefsBase(lua_State* L, const std::string& text) {
  lua_pushstring(L, kPrefsBaseKey);
  lua_pushlstring(L, text.data(), text.size());
  lua_rawset(L, LUA_REGISTRYINDEX);
}

std::string PrefsBase(lua_State* L) {
  lua_pushstring(L, kPrefsBaseKey);
  lua_rawget(L, LUA_REGISTRYINDEX);
  std::string text = lua_type(L, -1) == LUA_TSTRING ? std::string(lua_tostring(L, -1), lua_strlen(L, -1)) : std::string();
  lua_pop(L, 1);
  return text;
}

void SetPrefsUnread(lua_State* L, bool unread) {
  lua_pushstring(L, kPrefsUnreadKey);
  lua_pushboolean(L, unread);
  lua_rawset(L, LUA_REGISTRYINDEX);
}

bool PrefsUnread(lua_State* L) {
  lua_pushstring(L, kPrefsUnreadKey);
  lua_rawget(L, LUA_REGISTRYINDEX);
  const bool unread = lua_toboolean(L, -1) != 0;
  lua_pop(L, 1);
  return unread;
}

void PushPrefs(lua_State* L) {
  lua_pushstring(L, kPrefsKey);
  lua_rawget(L, LUA_REGISTRYINDEX);
  if (lua_istable(L, -1)) return;
  lua_pop(L, 1);
  lua_newtable(L);
  lua_pushstring(L, kPrefsKey);
  lua_pushvalue(L, -2);
  lua_rawset(L, LUA_REGISTRYINDEX);
}

// Push a copy of the value at idx: tables are copied through, everything else is pushed as it is.
// (each level takes four slots of the Lua stack, which a C function has only LUA_MINSTACK = 20 of unasked: a table
// five deep in the preferences overran a script thread's stack into the next heap block, the main menu's Skirmish
// crashing later in mimalloc, 2026-10-27; so each level asks for its room)
void PushCopy(lua_State* L, int idx, int depth = 0) {
  if (idx < 0) idx = lua_gettop(L) + idx + 1;
  if (!lua_istable(L, idx) || depth > 32 || !lua_checkstack(L, 6)) {
    lua_pushvalue(L, idx);
    return;
  }
  lua_newtable(L);
  lua_pushnil(L);
  while (lua_next(L, idx)) {
    lua_pushvalue(L, -2);       // key
    PushCopy(L, -2, depth + 1);  // value copy
    lua_rawset(L, -5);
    lua_pop(L, 1);
  }
}

std::vector<std::string> SplitKey(const std::string& key) {
  std::vector<std::string> parts;
  size_t a = 0;
  for (;;) {
    size_t b = key.find('.', a);
    parts.push_back(key.substr(a, b == std::string::npos ? b : b - a));
    if (b == std::string::npos) break;
    a = b + 1;
  }
  return parts;
}

// A path segment made of digits names an array slot ("profile.profiles.1").
void PushSegment(lua_State* L, const std::string& s) {
  if (!s.empty() && s.find_first_not_of("0123456789") == std::string::npos)
    lua_pushnumber(L, static_cast<lua_Number>(std::atoi(s.c_str())));
  else
    lua_pushstring(L, s.c_str());
}

int l_GetPreference(lua_State* L) {
  std::string key = luaL_checkstring(L, 1);
  lua_settop(L, 2);
  PushPrefs(L);
  for (const auto& seg : SplitKey(key)) {
    if (!lua_istable(L, -1)) {
      lua_pop(L, 1);
      lua_pushnil(L);
      break;
    }
    PushSegment(L, seg);
    lua_rawget(L, -2);
    lua_remove(L, -2);
  }
  if (lua_isnil(L, -1)) {
    lua_pushvalue(L, 2);  // the default
    return 1;
  }
  PushCopy(L, -1);
  return 1;
}

// GetOptions() (FA exe 0x8c9490): the current profile's options table; nil without a profile.
// GetOptions(key): one option of it. Not in the original: FAF's patched game takes the key, and
// its preferences script asks every option this way (falling back to the option's default when
// the answer is nil).
int l_GetOptions(lua_State* L) {
  bool one = lua_isstring(L, 1) != 0;
  std::string key = one ? lua_tostring(L, 1) : "";
  lua_settop(L, 0);
  PushPrefs(L);
  // profile.current names the profile: an index into profile.profiles
  lua_pushstring(L, "profile");
  lua_rawget(L, -2);
  if (!lua_istable(L, -1)) return 0;
  lua_pushstring(L, "current");
  lua_rawget(L, -2);
  lua_pushstring(L, "profiles");
  lua_rawget(L, -3);
  if (!lua_istable(L, -1) || lua_isnil(L, -2)) return 0;
  lua_pushvalue(L, -2);
  lua_rawget(L, -2);
  if (!lua_istable(L, -1)) return 0;
  lua_pushstring(L, "options");
  lua_rawget(L, -2);
  if (!lua_istable(L, -1)) return 0;
  if (!one) {
    PushCopy(L, lua_gettop(L));
    return 1;
  }
  lua_pushstring(L, key.c_str());
  lua_rawget(L, -2);
  if (lua_isnil(L, -1)) return 0;
  PushCopy(L, lua_gettop(L));
  return 1;
}

int l_SetPreference(lua_State* L) {
  std::string key = luaL_checkstring(L, 1);
  lua_settop(L, 2);
  auto parts = SplitKey(key);
  PushPrefs(L);
  for (size_t i = 0; i + 1 < parts.size(); ++i) {
    PushSegment(L, parts[i]);
    lua_rawget(L, -2);
    if (!lua_istable(L, -1)) {  // make the tables on the way
      lua_pop(L, 1);
      lua_newtable(L);
      PushSegment(L, parts[i]);
      lua_pushvalue(L, -2);
      lua_rawset(L, -4);
    }
    lua_remove(L, -2);
  }
  PushSegment(L, parts.back());
  PushCopy(L, 2);
  lua_rawset(L, -3);
  return 0;
}

// --- writing the file ---

std::string Quote(const std::string& s) {
  std::string out = "\"";
  for (char c : s) {
    if (c == '"' || c == '\\') out += '\\', out += c;
    else if (c == '\n') out += "\\n";
    else if (c == '\r') out += "\\r";
    else if (c == '\0') out += "\\0";
    else out += c;
  }
  return out + "\"";
}

std::string Number(lua_Number v) {
  char buf[40];
  if (v == std::floor(v) && std::fabs(v) < 1e9) std::snprintf(buf, sizeof buf, "%d", static_cast<int>(v));
  else std::snprintf(buf, sizeof buf, "%.9g", static_cast<double>(v));
  return buf;
}

bool IsIdentifier(const std::string& s) {
  static const char* const kWords[] = {"and", "break", "continue", "do", "else", "elseif", "end", "false", "for",
                                       "function", "if", "in", "local", "nil", "not", "or", "repeat", "return",
                                       "then", "true", "until", "while"};
  if (s.empty() || (s[0] >= '0' && s[0] <= '9')) return false;
  for (char c : s)
    if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_')) return false;
  for (const char* w : kWords)
    if (s == w) return false;
  return true;
}

void WriteValue(lua_State* L, int idx, int indent, std::string& out);

// The table at idx: array slots first, then the other keys in a fixed order, so the file is stable.
void WriteFields(lua_State* L, int idx, int indent, bool topLevel, std::string& out) {
  if (idx < 0) idx = lua_gettop(L) + idx + 1;
  lua_checkstack(L, 4);  // (each level its room on the stack: PushCopy)
  std::string pad(static_cast<size_t>(indent) * 4, ' ');
  int n = topLevel ? 0 : luaL_getn(L, idx);
  for (int i = 1; i <= n; ++i) {
    lua_rawgeti(L, idx, i);
    out += pad;
    WriteValue(L, -1, indent, out);
    out += ",\n";
    lua_pop(L, 1);
  }
  struct Key {
    bool isNumber;
    lua_Number num;
    std::string str;
  };
  std::vector<Key> keys;
  lua_pushnil(L);
  while (lua_next(L, idx)) {
    lua_pop(L, 1);
    if (lua_type(L, -1) == LUA_TNUMBER) {
      lua_Number k = lua_tonumber(L, -1);
      if (!(k == std::floor(k) && k >= 1 && k <= n)) keys.push_back({true, k, ""});
    } else if (lua_type(L, -1) == LUA_TSTRING) {
      keys.push_back({false, 0, lua_tostring(L, -1)});
    }
  }
  std::sort(keys.begin(), keys.end(), [](const Key& a, const Key& b) {
    if (a.isNumber != b.isNumber) return a.isNumber;
    return a.isNumber ? a.num < b.num : a.str < b.str;
  });
  for (const auto& k : keys) {
    if (k.isNumber) lua_pushnumber(L, k.num);
    else lua_pushstring(L, k.str.c_str());
    lua_rawget(L, idx);
    int t = lua_type(L, -1);
    if (t == LUA_TNUMBER || t == LUA_TSTRING || t == LUA_TBOOLEAN || t == LUA_TTABLE) {
      out += pad;
      if (k.isNumber) out += "[" + Number(k.num) + "]";
      else if (IsIdentifier(k.str)) out += k.str;
      else if (topLevel) out += "_G[" + Quote(k.str) + "]";
      else out += "[" + Quote(k.str) + "]";
      out += " = ";
      WriteValue(L, -1, indent, out);
      out += topLevel ? "\n" : ",\n";
    }
    lua_pop(L, 1);
  }
}

void WriteValue(lua_State* L, int idx, int indent, std::string& out) {
  switch (lua_type(L, idx)) {
    case LUA_TNUMBER: out += Number(lua_tonumber(L, idx)); break;
    case LUA_TBOOLEAN: out += lua_toboolean(L, idx) ? "true" : "false"; break;
    case LUA_TSTRING: out += Quote(std::string(lua_tostring(L, idx), lua_strlen(L, idx))); break;
    case LUA_TTABLE:
      if (indent > 32) {
        out += "{}";
        break;
      }
      out += "{\n";
      WriteFields(L, idx, indent + 1, false, out);
      out += std::string(static_cast<size_t>(indent) * 4, ' ') + "}";
      break;
    default: out += "nil"; break;
  }
}

int l_SavePreferences(lua_State* L) {
  SavePreferencesOf(L);
  return 0;
}

// Run a preferences file's text as a chunk of top-level assignments with a new table as its
// environment: true with that table pushed, false with the reason. The chunk can reach nothing
// else (no globals).
std::filesystem::path FsPath(const std::string& utf8) { return std::filesystem::path(std::u8string(utf8.begin(), utf8.end())); }

bool RunPrefsChunk(lua_State* L, const std::string& src, const std::string& chunkName, std::string* why) {
  const int top = lua_gettop(L);
  if (luaL_loadbuffer(L, src.data(), src.size(), chunkName.c_str()) != 0) {
    *why = lua_isstring(L, -1) ? lua_tostring(L, -1) : "?";
    lua_settop(L, top);
    return false;
  }
  lua_newtable(L);
  lua_pushstring(L, "_G");  // keys that are not identifiers are written as _G["key"]
  lua_pushvalue(L, -2);
  lua_rawset(L, -3);
  lua_pushvalue(L, -1);
  lua_setfenv(L, -3);
  lua_insert(L, -2);  // env, chunk
  if (lua_pcall(L, 0, 0, 0) != 0) {
    *why = lua_isstring(L, -1) ? lua_tostring(L, -1) : "?";
    lua_settop(L, top);
    return false;
  }
  lua_pushstring(L, "_G");
  lua_pushnil(L);
  lua_rawset(L, -3);
  return true;
}

// What is taken over of each of the original's profiles: its name, its options (the Options
// dialog's values) and its key bindings. The keys as the game's scripts use them: Name and
// options (/lua/user/prefs.lua: CreateProfile, GetOption; the original's exe itself looks for
// "profile.profiles" and each one's "Name", FA exe 0x8c8760, its /profile option), UserKeyMap and
// UserDebugKeyMap (the bindings the player changed), UserKeyMapName (the preset they start from)
// and UserKeyActions (actions of his own) (/lua/keymap/keymapper.lua).
struct ProfileField {
  const char* key;
  int type;
};
const ProfileField kProfileFields[] = {{"Name", LUA_TSTRING},          {"options", LUA_TTABLE},
                                       {"UserKeyMap", LUA_TTABLE},     {"UserDebugKeyMap", LUA_TTABLE},
                                       {"UserKeyMapName", LUA_TSTRING}, {"UserKeyActions", LUA_TTABLE}};

// [prefs38] The file's text; when it is there but another program holds it (a virus scanner, a backup, a sync
// folder), asked again for up to waitMs.
std::optional<std::string> ReadHeldFile(const std::string& file, int waitMs) {
  for (int waited = 0;; waited += 50) {
    auto src = hostfs::ReadFile(file);
    if (src) return src;
    std::error_code ec;
    if (waited >= waitMs || !std::filesystem::is_regular_file(FsPath(file), ec)) return std::nullopt;
    std::this_thread::sleep_for(std::chrono::milliseconds(50));
  }
}

bool RenameHeldFile(const std::string& from, const std::string& to) {
  for (int i = 0;; ++i) {
    if (hostfs::RenameOver(from, to)) return true;
    if (i == 5) return false;
    std::this_thread::sleep_for(std::chrono::milliseconds(40));
  }
}

// --- two programs, one file ([prefs38], TODO 38) ---
// Each program holds all the preferences in memory and writes all of them, so the one that saved last put its older
// copy over what the other had saved. Now a save looks at the file first. When its text is not the one this state
// came from, the three are laid side by side: what this state changed since is its own, everything else is the file's.

bool SameValue(lua_State* S, int a, int b) {
  if (lua_type(S, a) != lua_type(S, b)) return false;
  if (!lua_istable(S, a)) return lua_rawequal(S, a, b) != 0;
  if (!lua_checkstack(S, 8)) return false;
  const int top = lua_gettop(S);
  int left = 0;
  lua_pushnil(S);
  while (lua_next(S, a)) {
    ++left;
    lua_pushvalue(S, -2);
    lua_rawget(S, b);
    if (!SameValue(S, top + 2, top + 3)) {
      lua_settop(S, top);
      return false;
    }
    lua_settop(S, top + 1);
  }
  lua_pushnil(S);
  while (lua_next(S, b)) {
    --left;
    lua_settop(S, top + 1);
  }
  return left == 0;
}

// Two tables may be merged key by key when neither is a list, or both list named things in the same order (the
// profiles). Any other list is one value: half of one and half of the other would be nobody's.
bool KeyByKey(lua_State* S, int mine, int theirs) {
  const int top = lua_gettop(S);
  for (int i = 1;; ++i) {
    lua_rawgeti(S, mine, i);
    lua_rawgeti(S, theirs, i);
    const bool a = !lua_isnil(S, top + 1), b = !lua_isnil(S, top + 2);
    bool named = false;
    if (lua_istable(S, top + 1) && lua_istable(S, top + 2)) {
      lua_pushstring(S, "Name");
      lua_rawget(S, top + 1);
      lua_pushstring(S, "Name");
      lua_rawget(S, top + 2);
      named = lua_type(S, -1) == LUA_TSTRING && lua_rawequal(S, -1, -2);
    }
    lua_settop(S, top);
    if (!a || !b) return i > 1 || (!a && !b);
    if (!named) return false;
  }
}

// Pushes the value to write (nil: none).
void PushMerged(lua_State* S, int base, int mine, int theirs, int depth) {
  if (depth > 32 || !lua_checkstack(S, 16)) return lua_pushvalue(S, mine);
  if (SameValue(S, mine, base)) return lua_pushvalue(S, theirs);
  if (SameValue(S, theirs, base) || !lua_istable(S, mine) || !lua_istable(S, theirs) || !KeyByKey(S, mine, theirs))
    return lua_pushvalue(S, mine);
  const int top = lua_gettop(S);
  lua_newtable(S);
  const int out = top + 1;
  for (int pass = 0; pass < 2; ++pass) {
    const int from = pass ? theirs : mine, other = pass ? mine : theirs;
    lua_pushnil(S);
    while (lua_next(S, from)) {
      const int key = out + 1, value = out + 2;
      lua_pushvalue(S, key);
      lua_rawget(S, other);  // out + 3
      if (pass == 0 || lua_isnil(S, out + 3)) {
        if (lua_istable(S, base)) {
          lua_pushvalue(S, key);
          lua_rawget(S, base);
        } else {
          lua_pushnil(S);
        }
        PushMerged(S, out + 4, pass ? out + 3 : value, pass ? value : out + 3, depth + 1);
        lua_pushvalue(S, key);
        lua_insert(S, -2);
        lua_rawset(S, out);
      }
      lua_settop(S, key);
    }
  }
}

// The text to write; nothing when the file's text does not run (then it is nothing to keep).
std::optional<std::string> MergePrefsText(const std::string& base, const std::string& mine, const std::string& theirs) {
  lua_State* S = lua_open();
  std::string why;
  std::optional<std::string> merged;
  if (!RunPrefsChunk(S, base, "@base", &why)) lua_newtable(S);
  if (RunPrefsChunk(S, mine, "@mine", &why) && RunPrefsChunk(S, theirs, "@theirs", &why)) {
    PushMerged(S, 1, 2, 3, 0);
    std::string out;
    WriteFields(S, -1, 0, true, out);
    merged = std::move(out);
  }
  lua_close(S);
  return merged;
}

}  // namespace

int ImportPreferences(lua_State* L, const std::string& source, std::string* why) {
  // (hostfs::ReadFile opens the file for reading only: the original's file stays as it is.)
  auto src = hostfs::ReadFile(source);
  if (!src) {
    *why = "the file cannot be read";
    return 0;
  }
  const int top = lua_gettop(L);
  if (!RunPrefsChunk(L, *src, "@" + hostfs::DisplayPath(source), why)) return 0;
  const int env = lua_gettop(L);
  // The original keeps a file only when its version.major is 1 (FA exe 0x8c8e63, in the loader
  // 0x8c89d0; another is put aside as ".bad"): one it would not use is not taken over either.
  lua_pushstring(L, "version");
  lua_rawget(L, env);
  bool goodVersion = false;
  if (lua_istable(L, -1)) {
    lua_pushstring(L, "major");
    lua_rawget(L, -2);
    goodVersion = lua_isnumber(L, -1) && lua_tonumber(L, -1) == 1;
    lua_pop(L, 1);
  }
  lua_pop(L, 1);
  if (!goodVersion) {
    *why = "its version.major is not 1 (the original would not load it either)";
    lua_settop(L, top);
    return 0;
  }
  lua_pushstring(L, "profile");
  lua_rawget(L, env);
  const int profile = lua_gettop(L);
  if (lua_istable(L, profile)) {
    lua_pushstring(L, "profiles");
    lua_rawget(L, profile);
  }
  if (!lua_istable(L, profile) || !lua_istable(L, -1)) {
    *why = "it has no profiles";
    lua_settop(L, top);
    return 0;
  }
  const int profiles = lua_gettop(L);
  lua_pushstring(L, "current");
  lua_rawget(L, profile);
  const int current = lua_isnumber(L, -1) ? static_cast<int>(lua_tonumber(L, -1)) : 0;
  lua_pop(L, 1);
  // The profiles in their order, each with the fields above only; one without a name (which the
  // game's profile dialog could not list) is left out, and `current` follows its profile.
  lua_newtable(L);
  const int taken = lua_gettop(L);
  int count = 0, newCurrent = 0;
  const int n = luaL_getn(L, profiles);
  for (int i = 1; i <= n; ++i) {
    lua_rawgeti(L, profiles, i);
    const int one = lua_gettop(L);
    bool named = false;
    if (lua_istable(L, one)) {
      lua_pushstring(L, "Name");
      lua_rawget(L, one);
      named = lua_type(L, -1) == LUA_TSTRING && lua_strlen(L, -1) > 0;
      lua_pop(L, 1);
    }
    if (named) {
      lua_newtable(L);
      for (const ProfileField& f : kProfileFields) {
        lua_pushstring(L, f.key);
        lua_rawget(L, one);
        if (lua_type(L, -1) == f.type) {
          lua_pushstring(L, f.key);
          PushCopy(L, -2);
          lua_rawset(L, -4);
        }
        lua_pop(L, 1);
      }
      lua_rawseti(L, taken, ++count);
      if (i == current) newCurrent = count;
    }
    lua_settop(L, one - 1);
  }
  if (count == 0) {
    *why = "it has no profile with a name";
    lua_settop(L, top);
    return 0;
  }
  // Into this state's preferences (empty at a first start): only `profile` is set.
  PushPrefs(L);
  lua_pushstring(L, "profile");
  lua_newtable(L);
  lua_pushstring(L, "current");
  lua_pushnumber(L, static_cast<lua_Number>(newCurrent ? newCurrent : 1));
  lua_rawset(L, -3);
  lua_pushstring(L, "profiles");
  lua_pushvalue(L, taken);
  lua_rawset(L, -3);
  lua_rawset(L, -3);
  lua_settop(L, top);
  return count;
}

// [prefsleave] True when the file holds this state's preferences afterwards, every byte of them (read back), with what
// another program changed in the file meanwhile ([prefs38]); false when there is no file or the write did not take.
bool SavePreferencesOf(lua_State* L) {
  UserState* us = UserState::From(L);
  const std::string& file = us->config().prefsFile;
  if (file.empty()) {
    static bool said = false;
    if (!said) Logf(LogLevel::Debug, "moho64ui: SavePreferences: no preferences file, kept in memory");
    said = true;
    return false;
  }
  // ([prefs38] the file was there and could not be read: this state began from nothing, and must not write that over it)
  if (PrefsUnread(L)) {
    static bool saidUnread = false;
    if (!saidUnread) Logf(LogLevel::Warning, "moho64ui: preferences NOT saved: %s could not be read at the start (it is kept)", file.c_str());
    saidUnread = true;
    return false;
  }
  std::string own;
  PushPrefs(L);
  WriteFields(L, -1, 0, true, own);
  lua_pop(L, 1);
  std::string out = own;
  if (const auto disk = ReadHeldFile(file, 200); disk && *disk != own && disk->find_first_not_of(" \t\r\n") != std::string::npos) {
    const std::string base = PrefsBase(L);
    if (*disk != base) {
      if (auto merged = MergePrefsText(base, own, *disk)) out = std::move(*merged);
      if (out != own) Logf(LogLevel::Debug, "moho64ui: preferences: the file was changed meanwhile, its changes are kept");
    }
  }
  // Never in place (the review of 2026-11-09: a write cut by a crash, the power or a full disk left a file the next
  // start could not read; that start began from nothing and wrote nothing over it: options, key bindings and
  // profiles gone). The text goes to <file>.tmp and is read back; only when every byte is there does the file
  // before become <file>.bak and the new one take its name. A start that finds the file gone between the two
  // renames, or unreadable, is CheckPrefsFile's.
  const std::string tmp = file + ".tmp";
  const auto back = hostfs::WriteFile(tmp, out) ? hostfs::ReadFile(tmp) : std::nullopt;
  if (!back || *back != out) {
    Logf(LogLevel::Warning, "moho64ui: preferences NOT saved: %s could not be written whole (the file before is kept)", tmp.c_str());
    return false;
  }
  // (the renames are hostfs's own since the engine's answer to ui request 57: one spelling of the path for the
  // write, the read back and the renames, on every system)
  std::error_code ec;
  const bool was = std::filesystem::is_regular_file(FsPath(file), ec);
  const std::string bak = file + ".bak";
  const char* stuck = "the file before could not become the backup";
  if (!was || RenameHeldFile(file, bak)) {  // (takes the place of the backup before)
    if (RenameHeldFile(tmp, file)) return SetPrefsBase(L, own), true;
    stuck = "the new file could not take the name";
    if (was) hostfs::RenameOver(bak, file);  // (the file before back under its name)
  }
  // The names could not be changed (a file held open by another program): the old way, so that a save is not
  // lost; said once.
  static bool said = false;
  if (!said) Logf(LogLevel::Warning, "moho64ui: preferences: %s (%s); written in place", stuck, tmp.c_str());
  said = true;
  if (!hostfs::WriteFile(file, out)) {
    Logf(LogLevel::Warning, "moho64ui: cannot write preferences to %s", file.c_str());
    return false;
  }
  const auto now = hostfs::ReadFile(file);  // ([prefsleave] written in place: whole only if it reads back the same)
  if (!now || *now != out) return false;
  SetPrefsBase(L, own);
  return true;
}

namespace {
std::string g_prefsNotice;  // what CheckPrefsFile did, for the player (empty: nothing)

// A path as the player reads it in the notice (the system's own separators; hostfs::DisplayPath would lower its case).
std::string ShownPath(std::string path) {
#ifdef _WIN32
  for (char& c : path)
    if (c == '/') c = '\\';
#endif
  return path;
}

// moho64ui_PrefsNotice() (ours) -> text | nil: what this start had to do about the preferences file (the backup
// taken, or a start from the defaults with the unreadable file kept), for a line on the menu.
int l_PrefsNotice(lua_State* L) {
  if (g_prefsNotice.empty()) lua_pushnil(L);
  else lua_pushstring(L, g_prefsNotice.c_str());
  return 1;
}

// Whether a preferences file is one a start can use: there, not empty, and its text runs as a preferences chunk.
bool PrefsFileIsWhole(const std::string& file, std::string* why, int waitMs = 0, bool* held = nullptr) {
  const auto src = ReadHeldFile(file, waitMs);
  if (held) *held = !src;
  if (!src) return *why = "it cannot be read", false;
  if (src->find_first_not_of(" \t\r\n") == std::string::npos) return *why = "it is empty", false;
  lua_State* S = lua_open();
  const bool ok = RunPrefsChunk(S, *src, "@" + hostfs::DisplayPath(file), why);
  lua_close(S);
  return ok;
}
}  // namespace

// Before anything reads the preferences (the program's start): a file that cannot be used is never written over.
// - The file is there but empty or not a preferences chunk (a write cut in a version that wrote in place, a disk
//   fault, a hand edit gone wrong): it is set aside as <file>.broken_<date>_<time> (kept, never deleted), and the
//   backup <file>.bak, if whole, is copied to the file's name.
// - The file is not there but <file>.tmp is (a save stopped between its two renames): the .tmp, written and read
//   back whole before the first rename, takes the name; else the backup.
// - The file is not there and no .tmp: a first start, or the player's own reset; the backup is NOT taken.
// - ([prefs38]) The file is there and cannot be read after three seconds of asking (another program holds it): it is
//   left alone, this start uses the defaults, and nothing is saved over it (LoadPrefs, SavePreferencesOf).
// What it did is logged and kept for moho64ui_PrefsNotice. Returns that text (empty: nothing to do).
std::string CheckPrefsFile(const std::string& file) {
  g_prefsNotice.clear();
  if (file.empty()) return {};
  namespace fs = std::filesystem;
  std::error_code ec;
  const fs::path self = FsPath(file), tmp = FsPath(file + ".tmp"), bak = FsPath(file + ".bak");
  std::string why, kept;
  const bool there = fs::is_regular_file(self, ec);
  if (there) {
    bool held = false;
    if (PrefsFileIsWhole(file, &why, 3000, &held)) return {};
    if (held) {
      g_prefsNotice = "Your settings file is in use by another program and could not be read. Your settings are safe, but this "
                      "start uses the defaults and saves no changes. Close the game and start it again: " + ShownPath(file);
      Logf(LogLevel::Warning, "moho64ui: %s", g_prefsNotice.c_str());
      AddMenuNotice(g_prefsNotice);
      return g_prefsNotice;
    }
    char stamp[32] = "";
    const std::time_t now = std::time(nullptr);
    if (const std::tm* t = std::localtime(&now)) std::strftime(stamp, sizeof stamp, "%Y%m%d_%H%M%S", t);
    kept = file + ".broken_" + stamp;
    ec.clear();
    fs::rename(self, FsPath(kept), ec);
    if (ec) {  // (it cannot be moved: left alone; this start reads nothing from it, and its saves go the safe way)
      Logf(LogLevel::Warning, "moho64ui: the preferences file %s cannot be used (%s) and could not be set aside (%s)", file.c_str(),
           why.c_str(), ec.message().c_str());
      return {};
    }
    Logf(LogLevel::Warning, "moho64ui: the preferences file cannot be used (%s): kept as %s", why.c_str(), kept.c_str());
  }
  std::string unused;
  const char* from = nullptr;
  ec.clear();
  if (!there && fs::is_regular_file(tmp, ec) && PrefsFileIsWhole(file + ".tmp", &unused)) {
    ec.clear();
    fs::rename(tmp, self, ec);
    if (!ec) from = "the save that was under way when the program last stopped";
  }
  ec.clear();
  if (!from && (there || fs::is_regular_file(tmp, ec)) && fs::is_regular_file(bak, ec) && PrefsFileIsWhole(file + ".bak", &unused)) {
    ec.clear();
    fs::copy_file(bak, self, fs::copy_options::overwrite_existing, ec);
    if (!ec) from = "the backup of the save before";
  }
  if (from) {
    g_prefsNotice = std::string("Your preferences were restored from ") + from + ".";
    if (!kept.empty()) g_prefsNotice += " The file that could not be read is kept as " + ShownPath(kept) + ".";
  } else if (!kept.empty()) {
    g_prefsNotice = "Your preferences file could not be read and there is no backup: this start uses the defaults. The file is kept as " +
                    ShownPath(kept) + ".";
  }
  if (!g_prefsNotice.empty()) Logf(LogLevel::Warning, "moho64ui: %s", g_prefsNotice.c_str());
  AddMenuNotice(g_prefsNotice);  // (the main menu says it in its line: notices.h)
  return g_prefsNotice;
}

std::string PreGameDataText(lua_State* L, const std::string& mapDir) {
  lua_State* S = L ? L : lua_open();  // (no state: a table of its own is enough)
  const int top = lua_gettop(S);
  lua_newtable(S);
  if (L) {
    PushPrefs(S);
    lua_pushstring(S, "PreGameData");
    lua_rawget(S, -2);
    if (lua_istable(S, -1)) {
      lua_pushnil(S);
      while (lua_next(S, -2)) {
        lua_pushvalue(S, -2);
        lua_insert(S, -2);
        lua_rawset(S, top + 1);
      }
    }
    lua_pop(S, 2);
  }
  lua_pushstring(S, "CurrentMapDir");
  lua_pushstring(S, mapDir.c_str());
  lua_rawset(S, top + 1);
  std::string out = "PreGameData = ";
  WriteValue(S, top + 1, 0, out);
  out += "\n";
  lua_settop(S, top);
  if (!L) lua_close(S);
  Logf(LogLevel::Debug, "moho64ui: the game's PreGameData: CurrentMapDir %s", mapDir.c_str());
  return out;
}

// The file is a chunk of top-level assignments: run it with a new table as its environment, and
// that table is the preferences. The chunk can reach nothing else (no globals).
static void TakePrefsText(lua_State* L, const std::string& src, const std::string& file) {
  int top = lua_gettop(L);
  std::string why;
  if (!RunPrefsChunk(L, src, "@" + file, &why)) {
    Logf(LogLevel::Warning, "moho64ui: preferences not read: %s", why.c_str());
    return;
  }
  lua_pushstring(L, kPrefsKey);
  lua_insert(L, -2);
  lua_rawset(L, LUA_REGISTRYINDEX);
  lua_settop(L, top);
  SetPrefsBase(L, src);
  SetPrefsUnread(L, false);
}
void LoadPrefs(lua_State* L, const std::string& file) {
  auto src = ReadHeldFile(file, 500);
  std::error_code ec;
  if (!src && std::filesystem::is_regular_file(FsPath(file), ec)) {
    Logf(LogLevel::Warning, "moho64ui: the preferences file %s cannot be read: this state saves nothing over it", file.c_str());
    SetPrefsUnread(L, true);
    return;
  }
  if (!src) {
    Logf(LogLevel::Info, "moho64ui: no preferences file yet (%s)", file.c_str());
    return;
  }
  TakePrefsText(L, *src, file);
}

// [prefsleave] The file read again into a state that has its preferences already: the front end's, when the game
// that ran beside it has just written the file whole (main.cpp gameSavedPrefs calls this only after a save that
// took). A file that cannot be read is not taken, nor a text that is empty (an empty text runs as a chunk: the
// state would lose everything it holds), nor one that does not run. The state then keeps what it has. The text
// tested is the text taken: the file is read once.
void ReloadPrefs(lua_State* L, const std::string& file) {
  const auto src = hostfs::ReadFile(file);
  if (!src) {
    Logf(LogLevel::Warning, "moho64ui: preferences not read again: %s cannot be read", file.c_str());
    return;
  }
  if (src->find_first_not_of(" \t\r\n") == std::string::npos) {
    Logf(LogLevel::Info, "moho64ui: preferences not read again: %s is empty", file.c_str());
    return;
  }
  TakePrefsText(L, *src, file);
}

// moho64ui_OriginalKeyBindings() (ours; the third test, 2026-11-05: "import my FAF hotkeys"): the key bindings of
// the original game's current profile, from its own preferences file (FAF's; only read, as ImportPreferences reads it),
// as {Name, UserKeyMap, UserDebugKeyMap, UserKeyMapName, UserKeyActions} (each that the profile has); nil and why when
// there is no such file or profile. The key binding dialog's import button (our hook of keybindings.lua) offers them.
int l_OriginalKeyBindings(lua_State* L) {
  const std::string& file = UserState::From(L)->config().originalPrefsFile;
  std::string why;
  auto src = file.empty() ? std::nullopt : hostfs::ReadFile(file);
  if (!src) {
    lua_pushnil(L);
    lua_pushstring(L, file.empty() ? "no original preferences file is known" : "the original's preferences file cannot be read");
    return 2;
  }
  const int top = lua_gettop(L);
  if (!RunPrefsChunk(L, *src, "@" + hostfs::DisplayPath(file), &why)) {
    lua_settop(L, top);
    lua_pushnil(L);
    lua_pushstring(L, why.c_str());
    return 2;
  }
  const int env = lua_gettop(L);
  lua_pushstring(L, "profile");
  lua_rawget(L, env);
  const int profile = lua_gettop(L);
  int current = 0;
  if (lua_istable(L, profile)) {
    lua_pushstring(L, "current");
    lua_rawget(L, profile);
    current = lua_isnumber(L, -1) ? static_cast<int>(lua_tonumber(L, -1)) : 0;
    lua_pop(L, 1);
    lua_pushstring(L, "profiles");
    lua_rawget(L, profile);
  } else {
    lua_pushnil(L);
  }
  if (!lua_istable(L, -1) || current < 1) {
    lua_settop(L, top);
    lua_pushnil(L);
    lua_pushstring(L, "the original's preferences have no current profile");
    return 2;
  }
  lua_rawgeti(L, -1, current);
  const int one = lua_gettop(L);
  if (!lua_istable(L, one)) {
    lua_settop(L, top);
    lua_pushnil(L);
    lua_pushstring(L, "the original's current profile is missing");
    return 2;
  }
  lua_newtable(L);
  const int out = lua_gettop(L);
  for (const ProfileField& f : kProfileFields) {
    if (std::string(f.key) == "options") continue;
    lua_pushstring(L, f.key);
    lua_rawget(L, one);
    if (lua_type(L, -1) == f.type) {
      lua_pushstring(L, f.key);
      PushCopy(L, -2);
      lua_rawset(L, out);
    }
    lua_pop(L, 1);
  }
  lua_replace(L, top + 1);
  lua_settop(L, top + 1);
  return 1;
}

void RegisterPrefsBindings(lua_State* L) {
  SetGlobal(L, "moho64ui_OriginalKeyBindings", l_OriginalKeyBindings);
  SetGlobal(L, "GetPreference", l_GetPreference);
  SetGlobal(L, "SetPreference", l_SetPreference);
  SetGlobal(L, "GetOptions", l_GetOptions);
  SetGlobal(L, "SavePreferences", l_SavePreferences);
  SetGlobal(L, "moho64ui_PrefsNotice", l_PrefsNotice);
}

}  // namespace moho::ui
