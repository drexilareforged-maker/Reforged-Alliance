#include "sim/replay.h"

#include <algorithm>
#include <cstdlib>
#include <cstring>

namespace moho {
namespace {

struct Reader {
  const std::string& d;
  size_t p = 0;
  bool ok = true;

  bool Need(size_t n) {
    if (p + n > d.size()) ok = false;
    return ok;
  }
  std::string CStr() {
    size_t e = d.find('\0', p);
    if (e == std::string::npos) {
      ok = false;
      return {};
    }
    std::string s = d.substr(p, e - p);
    p = e + 1;
    return s;
  }
  uint32_t U32() {
    if (!Need(4)) return 0;
    uint32_t v;
    std::memcpy(&v, d.data() + p, 4);
    p += 4;
    return v;
  }
  uint8_t U8() {
    if (!Need(1)) return 0;
    return static_cast<uint8_t>(d[p++]);
  }
  std::string Bytes(size_t n) {
    if (!Need(n)) return {};
    std::string s = d.substr(p, n);
    p += n;
    return s;
  }
};

bool PushValue(lua_State* L, Reader& r, int depth) {
  if (depth > 64) return false;
  uint8_t t = r.U8();
  if (!r.ok) return false;
  switch (t) {
    case 0: {
      if (!r.Need(4)) return false;
      float f;
      std::memcpy(&f, r.d.data() + r.p, 4);
      r.p += 4;
      lua_pushnumber(L, f);
      return true;
    }
    case 1: {
      std::string s = r.CStr();
      lua_pushlstring(L, s.data(), s.size());
      return r.ok;
    }
    case 2: lua_pushnil(L); return true;
    case 3: lua_pushboolean(L, r.U8() != 0); return r.ok;
    case 4: {
      // Each open level keeps its table and the key being read on the stack (two slots a level, one more for the
      // innermost value), and the stream allows 64 levels: about 9 nested tables already fill the LUA_MINSTACK (20)
      // slots the caller is given. Without room made here a deep table in a player's SimCallback or order data wrote
      // past the stack (as the ui's GetPreference copy did, 2026-10-27). lua_checkstack only moves ci->top while the
      // stack has room; it fails only past LUA_MAXCSTACK (2048), which 64 levels cannot reach.
      if (!lua_checkstack(L, 3)) return false;
      lua_newtable(L);
      while (r.ok && r.p < r.d.size() && r.d[r.p] != 5) {
        if (!PushValue(L, r, depth + 1)) return false;
        if (!PushValue(L, r, depth + 1)) return false;
        if (lua_isnil(L, -2)) lua_pop(L, 2);
        else lua_rawset(L, -3);
      }
      if (!r.Need(1)) return false;
      ++r.p;  // table end
      return true;
    }
    default: return false;
  }
}

}  // namespace

bool PushSerializedLua(lua_State* L, const std::string& blob) {
  Reader r{blob};
  int top = lua_gettop(L);
  if (!PushValue(L, r, 0)) {
    lua_settop(L, top);
    return false;
  }
  return true;
}

bool ScenarioMarksFixes(const std::string& scenario) {
  lua_State* L = lua_open();
  if (!L) return false;
  bool marked = false;
  if (PushSerializedLua(L, scenario) && lua_istable(L, -1)) {
    lua_pushstring(L, "Options");
    lua_rawget(L, -2);
    if (lua_istable(L, -1)) {
      lua_pushstring(L, "RemasterFixes");
      lua_rawget(L, -2);
      marked = lua_type(L, -1) == LUA_TSTRING && !std::strcmp(lua_tostring(L, -1), "on");
    }
  }
  lua_close(L);
  return marked;
}

int ScenarioSimOrder(const std::string& scenario, int* version) {
  if (version) *version = 0;
  lua_State* L = lua_open();
  if (!L) return 0;
  int order = 0;
  if (PushSerializedLua(L, scenario) && lua_istable(L, -1)) {
    lua_pushstring(L, "Options");
    lua_rawget(L, -2);
    if (lua_istable(L, -1)) {
      lua_pushstring(L, "RemasterSimOrder");
      lua_rawget(L, -2);
      order = lua_type(L, -1) == LUA_TSTRING && !std::strcmp(lua_tostring(L, -1), "parallel") ? 1 : 0;
      lua_pop(L, 1);
      lua_pushstring(L, "RemasterSimOrderVersion");
      lua_rawget(L, -2);
      if (version && lua_type(L, -1) == LUA_TNUMBER) *version = static_cast<int>(lua_tonumber(L, -1));
    }
  }
  lua_close(L);
  return order;
}

std::string ScenarioOptionString(const std::string& scenario, const char* key) {
  lua_State* L = lua_open();
  if (!L) return std::string();
  std::string value;
  if (PushSerializedLua(L, scenario) && lua_istable(L, -1)) {
    lua_pushstring(L, "Options");
    lua_rawget(L, -2);
    if (lua_istable(L, -1)) {
      lua_pushstring(L, key);
      lua_rawget(L, -2);
      if (lua_type(L, -1) == LUA_TSTRING) value = lua_tostring(L, -1);
    }
  }
  lua_close(L);
  return value;
}

int ScenarioHumanArmies(const ReplayHeader& header) {
  lua_State* L = lua_open();
  if (!L) return -1;
  int humans = 0;
  for (const ReplayHeader::Army& a : header.armies) {
    const int top = lua_gettop(L);
    if (!PushSerializedLua(L, a.options) || !lua_istable(L, -1)) {
      humans = -1;
      break;
    }
    lua_pushstring(L, "Human");
    lua_rawget(L, -2);
    if (lua_toboolean(L, -1)) ++humans;
    lua_settop(L, top);
  }
  lua_close(L);
  return humans;
}

int ScenarioPathing(const std::string& scenario, int* version) {
  if (version) *version = 0;
  lua_State* L = lua_open();
  if (!L) return 0;
  int on = 0;
  if (PushSerializedLua(L, scenario) && lua_istable(L, -1)) {
    lua_pushstring(L, "Options");
    lua_rawget(L, -2);
    if (lua_istable(L, -1)) {
      lua_pushstring(L, "ReforgedPathing");
      lua_rawget(L, -2);
      on = lua_type(L, -1) == LUA_TSTRING && !std::strcmp(lua_tostring(L, -1), "flowfield") ? 1 : 0;
      lua_pop(L, 1);
      if (on && version) {  // [flowfield] the flow version (DESIGN.md 5.3): none = 1, the builds before step S0b
        *version = 1;
        lua_pushstring(L, "ReforgedPathingVersion");
        lua_rawget(L, -2);
        if (lua_type(L, -1) == LUA_TNUMBER) *version = static_cast<int>(lua_tonumber(L, -1));
      }
    }
  }
  lua_close(L);
  return on;
}

bool ScenarioOrdersAfterDefeat(const std::string& scenario) {
  lua_State* L = lua_open();
  if (!L) return false;
  bool on = false;
  if (PushSerializedLua(L, scenario) && lua_istable(L, -1)) {
    lua_pushstring(L, "Options");
    lua_rawget(L, -2);
    if (lua_istable(L, -1)) {
      lua_pushstring(L, "RemasterOrdersAfterDefeat");
      lua_rawget(L, -2);
      on = lua_type(L, -1) == LUA_TSTRING && !std::strcmp(lua_tostring(L, -1), "on");
    }
  }
  lua_close(L);
  return on;
}

int HeaderGameVersion(const std::string& versionLine) {
  size_t e = versionLine.size();
  while (e > 0 && (versionLine[e - 1] == ' ' || versionLine[e - 1] == '\r' || versionLine[e - 1] == '\n')) --e;
  size_t b = e;
  while (b > 0 && versionLine[b - 1] >= '0' && versionLine[b - 1] <= '9') --b;
  if (b == e || e - b > 6) return 0;
  return std::atoi(versionLine.substr(b, e - b).c_str());
}

std::string GameVersionLine(int version) { return "Supreme Commander v1.50." + std::to_string(version); }

int NewGameVersion() {
  if (const char* v = getenv("MOHO64_GAME_VERSION"); v && *v) {
    const int n = std::atoi(v);
    if (n == kGameVersion3839 || n == kGameVersion3840) return n;
  }
  return kNewGameVersion;
}

namespace {
const std::string kBuildKey("\x01ReforgedBuild\0\x01", 16);  // (a string's type byte, the key, the value's type byte)
const std::string kIdsKey("\x01ReforgedIds\0\x01", 14);

bool PlainMark(const std::string& build, size_t most) {
  if (build.empty() || build.size() > most) return false;
  for (char c : build)
    if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '.')) return false;
  return true;
}

// Takes the mark WithMark set out of `scenario` and gives its value ("" when there is none).
std::string TakeMark(std::string* scenario, const std::string& key, size_t most) {
  const size_t at = scenario->rfind(key);
  if (at == std::string::npos || scenario->back() != 5) return std::string();
  const size_t from = at + key.size(), end = scenario->find('\0', from);
  if (end == std::string::npos || end + 2 != scenario->size()) return std::string();
  std::string build = scenario->substr(from, end - from);
  if (!PlainMark(build, most)) return std::string();
  scenario->erase(at, end + 1 - at);
  return build;
}

std::string WithMark(const std::string& scenario, const std::string& key, const std::string& build, size_t most) {
  if (!PlainMark(build, most) || scenario.size() < 2 || scenario.front() != 4 || scenario.back() != 5) return scenario;
  std::string out = scenario.substr(0, scenario.size() - 1);
  out += key + build;
  out.push_back('\0');
  out.push_back(5);
  return out;
}

constexpr size_t kBuildMost = 24, kIdsMost = 4096;
}  // namespace

std::string WithBuildMark(const std::string& scenario, const std::string& build) {
  return WithMark(scenario, kBuildKey, build, kBuildMost);
}

std::string WithIdsMark(const std::string& scenario, const std::vector<int>& ids) {
  std::string text;
  for (int id : ids) text += (text.empty() ? "" : ".") + std::to_string(id);
  return WithMark(scenario, kIdsKey, text, kIdsMost);
}

std::optional<ReplayHeader> ReadReplayHeader(const std::string& data, std::string* error) {
  Reader r{data};
  ReplayHeader h;
  auto fail = [&](const char* what) -> std::optional<ReplayHeader> {
    if (error) *error = std::string("replay header: ") + what + " at byte " + std::to_string(r.p);
    return std::nullopt;
  };
  h.version = r.CStr();
  if (!r.ok || h.version.rfind("Supreme Commander", 0) != 0) return fail("not a replay");
  r.CStr();  // "\r\n"
  std::string vm = r.CStr();  // "Replay v1.9\r\n/maps/x/x.scmap"
  size_t nl = vm.find("\r\n");
  if (nl == std::string::npos) return fail("bad version line");
  h.replayVersion = vm.substr(0, nl);
  h.map = vm.substr(nl + 2);
  r.CStr();  // "\r\n\x1a"
  uint32_t n = r.U32();
  h.mods = r.Bytes(n);
  n = r.U32();
  h.scenario = r.Bytes(n);
  h.build = TakeMark(&h.scenario, kBuildKey, kBuildMost);
  const std::string ids = TakeMark(&h.scenario, kIdsKey, kIdsMost);  // [backin]
  for (size_t at = 0; at < ids.size(); at = std::min(ids.find('.', at), ids.size() - 1) + 1) h.ids.push_back(std::atoi(ids.c_str() + at));
  int ns = r.U8();
  for (int i = 0; i < ns && r.ok; ++i) {
    ReplayHeader::Source s;
    s.name = r.CStr();
    s.pausesAllowed = static_cast<int32_t>(r.U32());
    h.sources.push_back(s);
  }
  h.cheats = r.U8() != 0;
  int na = r.U8();
  for (int i = 0; i < na && r.ok; ++i) {
    ReplayHeader::Army a;
    n = r.U32();
    a.options = r.Bytes(n);
    for (int b = r.U8(); r.ok && b != 255; b = r.U8()) a.sources.push_back(b);  // header writer 0x8764aa
    a.source = a.sources.empty() ? 255 : a.sources.front();
    h.armies.push_back(a);
  }
  h.seed = r.U32();
  if (!r.ok) return fail("truncated");
  h.streamOffset = r.p;
  return h;
}

}  // namespace moho
