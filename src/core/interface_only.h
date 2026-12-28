// [supcom-fork] [uifiles] (ours, 2026-12-27, TODO 1) Which files of the game only the interface reads.
// The online version check (ui/user/identity.cpp) counts the files a battle is made of. It counted the original's interface
// scripts too, and those may differ between the editions sold (Steam's own update of 2011 changed the main menu, the lobby and
// the tooltips in lua.scd; the lobby reads lua/productcode.lua, the edition's own code). So a player with Steam's copy and one
// with another edition's were refused ("the game code differs: lua.scd"), though their battles are the same.
// The list: folders and files of lua.scd that no script of the original's simulation names (all its scripts searched,
// 2026-12-27) and that only scripts of the interface read. It is used with the original's scripts only: LOUD's read others. Under /lua/ui/ the simulation reads one file, the unit
// restrictions' list (mohodata.scd's lua/siminit.lua): that one stays in the count. A battle that reads one of the others
// after all (a map's or a mod's script) says so in its log: script_state.cpp LoadScriptWithHooks.
#pragma once
#include <string_view>

namespace moho {

// `path`: a normalized path of the game's file system (lower case, forward slashes)
inline bool InterfaceOnly(std::string_view path) {
  constexpr std::string_view kFolders[] = {"/lua/ui/", "/lua/keymap/", "/lua/options/", "/lua/skins/", "/lua/web/"};
  constexpr std::string_view kFiles[] = {"/lua/productcode.lua", "/lua/usermusic.lua", "/lua/usercamera.lua", "/lua/singleplayerlaunch.lua"};
  constexpr std::string_view kSimReads = "/lua/ui/lobby/restrictedunitsdata.lua";
  if (path.substr(0, 5) != "/lua/" || path == kSimReads) return false;
  for (std::string_view f : kFolders)
    if (path.substr(0, f.size()) == f) return true;
  for (std::string_view f : kFiles)
    if (path == f) return true;
  return false;
}

}  // namespace moho
