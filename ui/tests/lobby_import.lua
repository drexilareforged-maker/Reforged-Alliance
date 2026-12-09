-- [menu-skirmish] TEST ONLY: the game's own lobby loads (the main menu's Skirmish imports it) (game ui-51).
--   moho64ui --init game\init_play.lua --prefs <scratch>\Game.prefs --import-prefs none --stage frontend
--            --lua <this file> --frames 8 --log out.log
-- (ours, 2026-12-09: the stock hook read GetAIPlayerData, which the original's lobby has not, and the import failed)
local failed = 0
local function check(what, ok, why)
    if ok then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": " .. tostring(why)) end
end
local ok, mod = pcall(import, '/lua/ui/lobby/lobby.lua')
check("the lobby module loads", ok, mod)
if ok then
    check("it has CreateLobby", type(mod.CreateLobby) == 'function', type(mod.CreateLobby))
    check("the version check is there", type(rawget(mod, 'SC64VersionCheck')) == 'table', type(rawget(mod, 'SC64VersionCheck')))
end
-- (the flow-field copy's check of its own lobby option, Pathfinding, is left out: that work is not in this build)
-- (game ui-51, the Reforged AI back: the lobby's list of AIs has its four levels first, then the game's own AIs)
local aok, am = pcall(import, '/lua/ui/lobby/aitypes.lua')
check("the list of AIs loads", aok and type(am) == 'table' and type(am.aitypes) == 'table', am)
if aok and type(am) == 'table' and type(am.aitypes) == 'table' then
    local keys = {}
    for i, a in am.aitypes do keys[i] = a.key end
    LOG("TEST note: the lobby's AIs: " .. table.concat(keys, ','))
    local want = { 'reforged_novice', 'reforged_apprentice', 'reforged', 'reforged_advanced' }
    local first = true
    for i = 1, 4 do if keys[i] ~= want[i] then first = false end end
    check("the Reforged AI's four levels come first", first, table.concat(keys, ','))
    local has = {}
    for _, k in keys do has[k] = true end
    check("the game's own AIs follow (easy, medium, adaptive, rush, turtle, tech)", has.easy and has.medium and has.adaptive and has.rush and has.turtle and has.tech, table.concat(keys, ','))
    local extreme = false
    for _, k in keys do if k == 'reforged_extreme' then extreme = true end end
    check("Extreme is not offered", not extreme, table.concat(keys, ','))
end
LOG("TEST done: " .. failed .. " failed")
