// [supcom-fork] This copy of the game, as one set of numbers: for the LAN lobby's version check
// (ui/data/hook/lua/ui/lobby/lobby.lua; the SupCom 64 project's step 5, 2026-11-29). Two copies that would play a
// different game are told apart in the lobby, before the launch, not by a desync once the game runs.
//   program  the running program's own bytes
//   code     the game's scripts, blueprints, models and animations (.lua .bp .scm .sca) as this copy's file system
//            shows them: FAF's code and the game's own archives (a zip entry by its CRC-32, nothing unpacked). Also
//            listed as `sources`, one entry (name, hash, file count) per archive or top folder (PR-81, 2026-12-18),
//            for the lobby to say which one differs from another PC's. The
//            maps, the mods, the translations and our interface's files are left out (the maps and mods are checked
//            one by one for the game set up: moho64ui_ContentId)
//   ours     our own scripts: data/fixes and data/ai beside the program (the sim state's), the interface's own files
//            (/moho64ui/) and our built-in mods (/mods/m28-variant/, /mods/ultra-shields-fix/)
// Made once, on a thread of its own, from a copy of the file system's mounts (the one the menus use is not touched),
// when the lobby first asks.
#pragma once
#include <string>

struct lua_State;

namespace moho::ui {

// The file that keeps each folder file's hash for the next run, by its path, size and write time (beside the
// preferences: a second start reads only what changed). "" keeps none. Before the identity is started.
void SetIdentityCacheFile(const std::string& file);
// Start making it now, on its thread (a live window does at start, so that it is there when a lobby opens; else the
// lobby's first ask starts it). Once per run.
void StartGameIdentity(lua_State* L);

// moho64ui_GameIdentity() -> { program = hex, code = hex, ours = hex, files = n, seconds = s,
//   sources = { { name, id = hex, files }, ... } } | nil while it is
//   made (the first call starts it);
// moho64ui_ContentId(vdir) -> hex, files | nil (no such file): the same for what is under one virtual folder
//   ("/maps/scmp_009/", "/mods/x/"): scripts, blueprints, models, animations and maps (.scmap), made at once;
// moho64ui_IdentityForTests(part, value) (a run with a test script only): the part ("program", "code", "ours" or
//   "content", every ContentId) says `value` from then on.
void RegisterIdentityBindings(lua_State* L);

}  // namespace moho::ui
