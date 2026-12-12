-- [mapgen] (ours, 2026-12-11) A map that hides its preview (hidePreviewMarkers = true: the map generator's blind and
-- unexplored maps) shows no picture and no start spots in the game's own screens: a map picture (the LAN screen's,
-- small and large), the lobby, the lobby's map dialog. A map that doesn't hide it (a generated casual one, the game's
-- own) shows both as before. Hooks: stock/hook/lua/ui/controls/mappreview.lua, lobby/lobby.lua, maputil.lua.
--   moho64ui --init play\init_play.lua --prefs <scratch> --import-prefs none --stage frontend --lua <this file>
--            --maps <a folder with the two generated maps below> --frames 2000 --log out.log
-- The two maps are the map generator's (1.23.0), made from their names alone (byte for byte the same on every PC):
-- the launcher's "Generate a map" (Or make it again from its name), or neroxis-generator --map-name <name>.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function upvalue(fn, name)
    if type(fn) ~= 'function' then return nil end
    for i = 1, 250 do
        local n, v = debug.getupvalue(fn, i)
        if not n then break end
        if n == name then return v end
    end
end
local function label(p) return p and p.SC64Label and p.SC64Label:GetText() or nil end

local blindName = 'neroxis_map_generator_1.23.0_74ykmmw5gtpa4_aicaeai_aaaaaadldqbea'
local casualName = 'neroxis_map_generator_1.23.0_mtjeeb5rjaebs_aicae'
local function file(name) return '/maps/' .. name .. '/' .. name .. '_scenario.lua' end
local plainFile = '/maps/SCMP_009/SCMP_009_scenario.lua'

ForkThread(function()
    WaitFrames(3)
    local MapUtil = import('/lua/ui/maputil.lua')
    local MP = import('/lua/ui/controls/mappreview.lua')
    local blind, casual, plain = MapUtil.LoadScenario(file(blindName)), MapUtil.LoadScenario(file(casualName)), MapUtil.LoadScenario(plainFile)
    check("the three maps are there", type(blind) == 'table' and type(casual) == 'table' and type(plain) == 'table', true)
    if type(blind) ~= 'table' or type(casual) ~= 'table' or type(plain) ~= 'table' then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the blind map hides its preview", blind.hidePreviewMarkers, true)

    -- 1. which maps hide it, and their start spots
    check("SC64MapHidden: the blind map", MP.SC64MapHidden(blind.map), true)
    check("SC64MapHidden: in other letters", MP.SC64MapHidden(string.upper(blind.map)), true)
    check("SC64MapHidden: the casual generated map", MP.SC64MapHidden(casual.map), false)
    check("SC64MapHidden: the game's own map", MP.SC64MapHidden(plain.map), false)
    check("SC64MapHidden: nothing", MP.SC64MapHidden(nil), false)
    check("no start spots for the blind map", table.getsize(MapUtil.GetStartPositions(blind)), 0)
    check("the casual map's two start spots", table.getsize(MapUtil.GetStartPositions(casual)), 2)
    check("the game's own map's start spots", table.getsize(MapUtil.GetStartPositions(plain)) > 0, true)

    -- 2. a map picture, large (the lobby's) and small (the LAN screen's list)
    local big = MP.MapPreview(GetFrame(0))
    big.Width:Set(240)
    big.Height:Set(240)
    check("large: the blind map 'set'", big:SetTextureFromMap(blind.map), true)
    check("large: its line", label(big), "Hidden until the battle")
    big:Show()
    check("large: shown again, the line stays", label(big) ~= nil and not big.SC64Label:IsHidden(), true)
    check("large: the casual map set", big:SetTextureFromMap(casual.map), true)
    check("large: no line over it", label(big), nil)
    big:Show()
    check("large: shown again, still no line", label(big), nil)
    big:SetTextureFromMap(blind.map)
    check("large: the blind map again", label(big), "Hidden until the battle")
    check("large: SetTexture of a picture takes the line away", (big:SetTexture('') or true) and label(big), nil)
    big:SetTextureFromMap(blind.map)
    big:ClearTexture()
    check("large: ClearTexture takes the line away", label(big), nil)
    local small = MP.MapPreview(GetFrame(0))
    small.Width:Set(58)
    small.Height:Set(58)
    small:SetTextureFromMap(blind.map)
    check("small: '?' for the blind map", label(small), "?")
    small:SetTextureFromMap(plain.map)
    check("small: the game's own map shows", label(small), nil)
    big:Destroy()
    small:Destroy()

    -- 3. the lobby (the LAN game's and the skirmish's are the same screen, lobby.lua's UpdateGame)
    local lobby = import('/lua/ui/lobby/lobby.lua')
    local ok, why = pcall(lobby.CreateLobby, 'None', 0, 'Tester', nil, nil, GetFrame(0), function() end)
    check("CreateLobby", ok, true)
    if not ok then LOG("TEST note: " .. tostring(why)) end
    ok, why = pcall(lobby.HostGame, "Tester's Skirmish", file(blindName), true)
    check("HostGame on the blind map", ok, true)
    if not ok then LOG("TEST note: " .. tostring(why)) end
    WaitFrames(30)
    local game = upvalue(lobby.ShowMapPositions, 'SC64GameShowMapPositions')
    local GUI = upvalue(game, 'GUI')
    -- (the lobby's gameInfo and UpdateGame are locals of its module: found as upvalues of its functions)
    local gameInfo, update
    for _, fn in lobby do
        if type(fn) == 'function' then
            gameInfo = gameInfo or upvalue(fn, 'gameInfo')
            update = update or upvalue(fn, 'UpdateGame')
        end
    end
    check("the lobby is up", type(GUI) == 'table' and GUI.mapView ~= nil and type(gameInfo) == 'table', true)
    if type(GUI) == 'table' and GUI.mapView and type(gameInfo) == 'table' then
        local function markers() return table.getsize(GUI.markers or {}) end
        check("lobby, blind map: its line", label(GUI.mapView), "Hidden until the battle")
        check("lobby, blind map: no start spots", markers(), 0)
        check("the lobby's UpdateGame found", type(update), 'function')
        if type(update) == 'function' then
            gameInfo.GameOptions.ScenarioFile = file(casualName)
            update()
            WaitFrames(3)
            check("lobby, casual map: no line", label(GUI.mapView), nil)
            check("lobby, casual map: two start spots", markers(), 2)
            gameInfo.GameOptions.ScenarioFile = file(blindName)
            update()
            WaitFrames(3)
            check("lobby, blind map again: its line", label(GUI.mapView), "Hidden until the battle")
            check("lobby, blind map again: the spots taken away", markers(), 0)
            gameInfo.GameOptions.ScenarioFile = plainFile
            update()
            WaitFrames(3)
            check("lobby, the game's own map: no line", label(GUI.mapView), nil)
            check("lobby, the game's own map: its spots", markers() > 0, true)
        end
    end

    -- 4. the lobby's map dialog, opened on the blind map
    local okDialog, dialogWhy = pcall(function()
        local mapselect = import('/lua/ui/dialogs/mapselect.lua')
        mapselect.CreateDialog(function() end, function() end, GUI and GUI.panel or nil, true, file(blindName), {}, {}, nil)
    end)
    check("the map dialog opens", okDialog, true)
    if not okDialog then LOG("TEST note: " .. tostring(dialogWhy)) end
    WaitFrames(10)
    local mapselect = import('/lua/ui/dialogs/mapselect.lua')
    local preview = upvalue(mapselect.PreloadMap, 'preview')
    local selected = upvalue(mapselect.PreloadMap, 'selectedScenario')
    check("map dialog: the blind map selected", type(selected) == 'table' and selected.file, file(blindName))
    check("map dialog: its line", label(preview), "Hidden until the battle")

    LOG("TEST done: " .. failed .. " failed")
end)
