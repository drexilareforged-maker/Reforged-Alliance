-- [menu-skirmish] TEST ONLY: the main menu's Skirmish, as the original's ButtonSkirmish does it (lua/ui/menus/main.lua 909-922):
-- CreateLobby, then HostGame for a single-player skirmish. Errors after "TEST hosted" in the log are the lobby's.
--   moho64ui --init game\init_play.lua --prefs <scratch>\Game.prefs --import-prefs none --stage frontend
--            --lua <this file> --frames 120 --log out.log   (ours, 2026-12-09)
local failed = 0
local function check(what, ok, why)
    if ok then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": " .. tostring(why)) end
end
local lobby = import('/lua/ui/lobby/lobby.lua')
local ok, err = pcall(lobby.CreateLobby, 'None', 0, 'Tester', nil, nil, GetFrame(0), function() LOG("TEST lobby exited") end)
check("CreateLobby", ok, err)
if ok then
    ok, err = pcall(lobby.HostGame, "Tester's Skirmish", '/maps/SCMP_009/SCMP_009_scenario.lua', true)
    check("HostGame (a single-player skirmish)", ok, err)
end
LOG("TEST hosted")
LOG("TEST done: " .. failed .. " failed")
