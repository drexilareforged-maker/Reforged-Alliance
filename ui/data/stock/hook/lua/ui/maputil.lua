-- [lan] (ours, 2026-12-10, game ui-54; a player's report: hosting a LAN game showed the main menu for a second, then
-- only the menu's background). This file is a hook: the program reads it after the original game's
-- /lua/ui/maputil.lua, which stays as it is.
-- The original's map list (EnumerateSkirmishScenarios) runs every *_scenario.lua under /maps, the player's own maps
-- folder (Documents\My Games\Gas Powered Games\Supreme Commander Forged Alliance\maps) among them, and stops at the
-- first map it cannot read: a scenario file that does not parse or calls what the game lacks (LoadScenario's
-- doscript), one with no ScenarioInfo (nil to IsScenarioPlayable), one without standard teams, or one without a name
-- (the list's sort). The LAN screen (/lua/ui/lobby/gameselect.lua) and the lobby's map dialog
-- (/lua/ui/dialogs/mapselect.lua) make that list when they are loaded, so one such map in the player's folder left
-- the LAN screen unmade ("Error importing '/lua/ui/lobby/gameselect.lua'") and the player before the background alone.
-- Here a map that cannot be read is left out of the list, with a line in the log naming it and why; every other
-- map is read and listed exactly as before. A map the lobby names (LoadScenario of the game's own ScenarioFile)
-- that cannot be read is nil, as one that is not there.
-- What was left out, for the tests and the LAN screen: SC64MapsLeftOut = { [file] = why }, SC64MapsLeftOutCount.
-- [B1] (ours, 2026-12-11; a player's report on ui-56: a community map dropped into the maps folder never showed) Also
-- left out: a map whose scenario names a map, save or script file that is not there. The usual case is a map unzipped
-- one folder too deep (maps\X\X\...): the list found its scenario file at /maps/X/X/, but its files name /maps/X/, so
-- Launch failed on it ("cannot load map"). The launcher moves such a folder up (its mapfix.rs) and says what it can't
-- move; here the game no longer offers a map it cannot load.
SC64MapsLeftOut = {}
SC64MapsLeftOutCount = 0

local function SC64LeaveOut(file, why)
    file = tostring(file or '?')
    if not SC64MapsLeftOut[file] then
        SC64MapsLeftOutCount = SC64MapsLeftOutCount + 1
        WARN("SupCom 64: the map " .. file .. " is left out of the map lists: " .. tostring(why))
    end
    SC64MapsLeftOut[file] = tostring(why)
end

local SC64GameLoadScenario = LoadScenario
function LoadScenario(scenName)
    local ok, scenario = pcall(SC64GameLoadScenario, scenName)
    if not ok then
        SC64LeaveOut(scenName, "its scenario file cannot be read (" .. tostring(scenario) .. ")")
        return nil
    end
    return scenario
end

-- [builtin-maps] (ours, 2026-12-20, game ui-77: "the map for survival needs to be built in") Maps that come inside the
-- game build (<build>\data\maps, mounted at /maps by init_play.lua before the player's own maps folder): { base = the
-- version the build has }. A copy of an OLDER version in the player's own folder (the vault's v0001 of Reforged Survival:
-- Crater, say) is not listed beside the built-in one: the lists show the map once. The older folder stays where it is and
-- still plays by its path (an old replay of it). The same version in the player's folder is the same path as the
-- built-in one, so it is one file set, not two: the engine takes the first search path's file for a path, the build's.
-- (game ui-82, the playground maps: the list holds every map the build carries; and the other way round, a NEWER
-- version of one of them in the player's folder (a vault update after this build) is listed instead of the build's copy,
-- so the lists still show each map once, the newest.)
local SC64BuiltinMaps = {
    reforged_survival_crater = 2,
    survival_horde_ee = 22,
    beach_survival_ee = 10,
    survival_5th_dimension_center_ee = 8,
    aeon_illuminate_survival = 11,
    supreme_tower_defence = 8,
    survival_versus = 30,
    rainmakers_survival = 66,
    survival_arena = 2,
    survival_arena_river = 2,
}
local function SC64BuiltInScenario(base, ver)
    return string.format('/maps/%s.v%04d/%s_scenario.lua', base, ver, base)
end
local function SC64OlderThanBuiltIn(file)
    local _, _, base, ver = string.find(string.lower(tostring(file or '')), '^/maps/([^/]+)%.v(%d+)/')
    local have = base and SC64BuiltinMaps[base]
    if not have then return false end
    ver = tonumber(ver)
    if ver < have then
        -- (only when the build's own copy is there: a source tree with no data\maps keeps the older one in the list)
        return DiskGetFileInfo(SC64BuiltInScenario(base, have)) and true or false
    elseif ver == have then
        -- (the build's copy, or the same version in the player's folder: left out when a newer version is there)
        for newer = have + 1, have + 30 do
            if DiskGetFileInfo(SC64BuiltInScenario(base, newer)) then return true end
        end
    end
    return false
end

local SC64GameIsScenarioPlayable = IsScenarioPlayable
function IsScenarioPlayable(scenario)
    if type(scenario) ~= 'table' then return false end  -- (LoadScenario's nil: not there, no ScenarioInfo, or left out)
    if SC64OlderThanBuiltIn(scenario.file) then return false end  -- ([builtin-maps] the newest copy is listed once)
    local ok, playable = pcall(SC64GameIsScenarioPlayable, scenario)
    if not ok then
        SC64LeaveOut(scenario.file, "it has no standard teams (Configurations.standard.teams)")
        return false
    end
    -- (the list is sorted by name: a map without one stopped the sort)
    if playable and scenario.type == "skirmish" and type(scenario.name) ~= 'string' then
        SC64LeaveOut(scenario.file, "it has no name")
        return false
    end
    -- [B1] (each file it names there, or the map can't start)
    if playable then
        for _, key in { 'map', 'save', 'script' } do
            local f = scenario[key]
            if type(f) == 'string' and f ~= '' and not DiskGetFileInfo(f) then
                SC64LeaveOut(scenario.file, "its " .. key .. " file " .. f .. " is not there (is its folder inside another folder?)")
                return false
            end
        end
    end
    return playable
end

-- [mapgen] (ours, 2026-12-11) A map that hides its preview (its scenario's hidePreviewMarkers = true: the map
-- generator's blind and unexplored maps) gives no start spots to the screens that draw them on its picture: the
-- lobby's map dialog (/lua/ui/dialogs/mapselect.lua) and the lobby (whose own hook leaves them out before asking).
-- Nothing else of the interface asks for them; the game itself reads the map's own files.
local SC64GameGetStartPositions = GetStartPositions
function GetStartPositions(scenario)
    if type(scenario) == 'table' and scenario.hidePreviewMarkers == true then return {} end
    return SC64GameGetStartPositions(scenario)
end
