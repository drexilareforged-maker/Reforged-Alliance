-- [maps-live] (ours, 2026-12-11; maps added while the game runs) A map put in the player's maps folder while the
-- program runs is in the game's own Game Options (the map dialog, /lua/ui/dialogs/mapselect.lua and its hook) without a
-- restart, driven as a player drives it, at 1600x900, in the main menu's Skirmish lobby or in the game's own LAN lobby:
--   the lobby (Skirmish: the main menu's Skirmish; LAN: Multiplayer LAN, Create, OK, the host's lobby); Game Options:
--   the list as at the start, without the late map; a filter set (Supported Players 8), Cancel; Game Options again with
--   nothing added: the dialog's list is the same list as before (the hook did nothing) and its filters are back at All;
--   Cancel; the test asks for the late map (it writes the file named by /mapsdrop; work/bugs1/checks/maps_live.ps1
--   moves a map folder into the scratch maps folder when it sees it), then opens Game Options until the map is listed
--   (a player opening it again): the late map is in the list, one map more than before and every other map kept, the
--   filters at All; the dialog still works: the late map chosen shows its name, size and players and the OK is on,
--   the Supported Players filter keeps it at 2 and leaves it out at 8, All brings the whole list back, OK: the lobby's
--   map is the late map. Skirmish then launches: the battle on the late map (--game-lua ui/tests/maps_live_game.lua).
--   moho64ui --init <init_play.lua> --prefs <scratch> --folder PERSONAL=<docs>/ ... --no-sound --size 1600x900
--            --lua ui/tests/maps_live.lua [--game-lua ui/tests/maps_live_game.lua] -- /mapslive skirmish|lan /mapsdrop <file>
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the front end's last line is "TEST front: <n> failed" (Skirmish:
-- the battle's "TEST done: <n> failed" follows, the count carried over; LAN: "TEST done" straight after).
local failed = 0
local function check(what, ok, why)
    if ok then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": " .. tostring(why)) end
end
local LATE = '/maps/reforged_test_late.v0002/reforged_test_late_scenario.lua'
local modeArg = GetCommandLineArg('/mapslive', 1)
local MODE = modeArg and modeArg[1] or 'skirmish'
local dropArg = GetCommandLineArg('/mapsdrop', 1)
local DROP = dropArg and dropArg[1]

local function click(x, y)
    moho64ui_MouseMove(x, y)
    WaitSeconds(0.1)
    moho64ui_MouseButton("Left", true, x, y)
    WaitSeconds(0.05)
    moho64ui_MouseButton("Left", false, x, y)
    WaitSeconds(0.2)
end
local function labelAt(x, y)
    local c = moho64ui_ControlAt(x, y)
    if not c then return "" end
    local t = ""
    pcall(function() if c.label then t = c.label:GetText() elseif c.GetText then t = c:GetText() end end)
    return tostring(t or "")
end
-- (the front end's clock runs ahead of the wall's when no window paces it: waits are on the wall clock)
local function waitFor(cond, seconds)
    local stop = moho64ui_WallSeconds() + seconds
    while moho64ui_WallSeconds() < stop do
        if cond() then return true end
        WaitSeconds(0.25)
    end
    return cond()
end
local function pause(seconds) waitFor(function() return false end, seconds) end
local function centre(c) return math.floor((c.Left() + c.Right()) / 2), math.floor((c.Top() + c.Bottom()) / 2) end
local function find(text, x0, x1, y0, y1)
    for y = y0, y1, 6 do
        for x = x0, x1, 12 do
            if labelAt(x, y) == text then return x, y end
        end
    end
end
local function upvalue(fn, name)
    if type(fn) ~= 'function' then return nil end
    for i = 1, 300 do
        local n, v = debug.getupvalue(fn, i)
        if not n then return nil end
        if n == name then return v end
    end
end
-- a local of a module, read from the first of its functions `fns` that uses it
local LOBBY_FNS = { 'SetSlotInfo', 'ClearSlotInfo', 'HostTryAddPlayer', 'CreateUI', 'CreateLobby', 'HostGame', 'SetGameOption',
                    'GetPlayerCount', 'FindSlotForID', 'IsPlayer', 'EveryoneHasEstablishedConnections', 'UpdateAvailableSlots' }
local MAPSELECT_FNS = { 'PopulateMapList', 'CreateDialog', 'SetDescription', 'RefreshOptions', 'CreateFilter' }
local function modUp(mod, name, fns)
    for _, fname in fns or LOBBY_FNS do
        local v = upvalue(mod[fname], name)
        if v then return v end
    end
end
-- (the hook's CreateDialog wraps the original's: the original's locals are the wrapped function's upvalues)
local function dialogUp(ms, name)
    local v = modUp(ms, name, MAPSELECT_FNS)
    if v ~= nil then return v end
    return upvalue(upvalue(ms.CreateDialog, 'SC64OriginalCreateDialog'), name)
end
local function finish()
    LOG("TEST front: " .. failed .. " failed")
    if MODE ~= 'skirmish' then LOG("TEST done: " .. failed .. " failed") end
    ExitApplication()
end

ForkThread(function()
    LOG("TEST note: mode " .. MODE .. ", drop file " .. tostring(DROP))
    local kind = type(rawget(_G, 'moho64ui_RescanMaps'))
    check("the program reads its maps folders again on asking (moho64ui_RescanMaps)", kind == 'function' or kind == 'cfunction', kind)
    check("the test was told where to ask for the late map (/mapsdrop)", DROP ~= nil, DROP)
    local first = moho64ui_RescanMaps and moho64ui_RescanMaps()
    check("asked with nothing added: nothing came or went", first == 0, first)
    local maputil = import('/lua/ui/maputil.lua')
    local listed = false
    for _, s in maputil.EnumerateSkirmishScenarios() do
        if string.lower(s.file) == LATE then listed = true end
    end
    check("the late map isn't there at the start", not listed, LATE)
    -- the lobby
    local Prefs = import('/lua/user/prefs.lua')
    Prefs.SetToCurrentProfile('MenuTutorialPrompt', true)
    Prefs.SetToCurrentProfile('NetName', 'Tester')
    Prefs.SetToCurrentProfile('last_game_name', 'Maps test')
    local button = MODE == 'lan' and "Multiplayer LAN" or "Skirmish"
    local bx, by
    local found = waitFor(function() bx, by = find(button, 400, 1200, 120, 820) return bx ~= nil end, 60)
    check("the main menu's " .. button .. " button", found, "")
    if not found then finish() return end
    pause(3)
    click(bx, by)
    if MODE == 'lan' then
        local cx, cy
        local up = waitFor(function() cx, cy = find("Create", 300, 1300, 100, 850) return cx ~= nil end, 30)
        check("the LAN screen's Create", up, "")
        if not up then finish() return end
        click(cx, cy)
        local ox, oy
        up = waitFor(function() ox, oy = find("OK", 300, 1300, 100, 850) return ox ~= nil end, 30)
        check("the game's name, OK", up, "")
        if not up then finish() return end
        click(ox, oy)
    end
    local lobby = import('/lua/ui/lobby/lobby.lua')
    local GUI
    local lobbyUp = waitFor(function()
        GUI = modUp(lobby, 'GUI')
        return GUI and GUI.changeMapButton and GUI.launchGameButton and labelAt(centre(GUI.changeMapButton)) ~= ""
    end, 40)
    check("the " .. MODE .. " lobby (its Game Options)", lobbyUp, GUI and GUI.changeMapButton and labelAt(centre(GUI.changeMapButton)))
    if not lobbyUp then finish() return end
    pause(1)
    if MODE == 'skirmish' then
        local me = modUp(lobby, 'localPlayerID')
        local ok, err = pcall(lobby.HostTryAddPlayer, me, 2, "AI: Easy", false, 'easy')
        check("an AI in the second slot", ok, err)
        pause(1)
    end
    local ms
    -- Game Options opened; its list, row by row, as scenario files
    local function open()
        click(centre(GUI.changeMapButton))
        ms = import('/lua/ui/dialogs/mapselect.lua')
        local mapList
        local up = waitFor(function()
            mapList = dialogUp(ms, 'mapList')
            return mapList and mapList.GetItemCount and mapList:GetItemCount() > 0 and labelAt(centre(dialogUp(ms, 'selectButton'))) == "OK"
        end, 20)
        return up, mapList
    end
    local function rows()
        local mapList, scenarios, keymap = dialogUp(ms, 'mapList'), dialogUp(ms, 'scenarios'), dialogUp(ms, 'scenarioKeymap')
        local out = {}
        for r = 0, mapList:GetItemCount() - 1 do
            local s = scenarios[keymap[r + 1]]
            out[r] = s and string.lower(s.file) or '?'
        end
        return out, mapList:GetItemCount()
    end
    local function rowOf(file)
        local list, n = rows()
        for r = 0, n - 1 do if list[r] == file then return r end end
    end
    local function cancel()
        local x, y = find("Cancel", 300, 1300, 100, 880)
        if x then click(x, y) else check("the dialog's Cancel", false, "not found") end
        pause(1)
    end
    local function filtersAtStart()
        local current = dialogUp(ms, 'currentFilters') or {}
        local filters = dialogUp(ms, 'filters') or {}
        local function all(f)
            local c = f and f.combo
            if not c then return false end
            local ok, item, text = pcall(function() return c:GetItem(), c._text:GetText() end)
            return ok and item == 1 and text == "All"
        end
        local combosAll = all(filters[1]) and all(filters[2])
        return current['map_select_supportedplayers'] == 0 and current['map_select_size'] == 0
            and current['map_select_supportedplayers_limiter'] == "equal" and current['map_select_size_limiter'] == "equal",
            combosAll
    end
    local function setPlayers(index)  -- (the Supported Players combo's own handler, as a choice in it: 1 All, 2 "2", 8 "8")
        local filters = dialogUp(ms, 'filters')
        local combo = filters and filters[1] and filters[1].combo
        if not combo then return false end
        local ok, err = pcall(function()
            combo:SetItem(index)
            combo.OnClick(combo, index, '')
        end)
        if not ok then LOG("TEST note: the filter's combo: " .. tostring(err)) end
        return ok
    end
    -- 1. as at the start
    local up = open()
    check("Game Options opens, its list filled", up, "")
    if not up then finish() return end
    local before, nBefore = rows()
    local listBefore = dialogUp(ms, 'scenarios')
    check("its list hasn't the late map", rowOf(LATE) == nil, nBefore .. " rows")
    LOG("TEST note: " .. nBefore .. " maps listed at the start")
    check("a filter set (Supported Players 8)", setPlayers(8), "")
    pause(0.5)
    local _, nEight = rows()
    LOG("TEST note: " .. nEight .. " maps for 8 players")
    cancel()
    -- 2. again, nothing added
    up = open()
    check("Game Options again with nothing added", up, "")
    if not up then finish() return end
    check("  the same list as before (nothing made again)", rawequal(dialogUp(ms, 'scenarios'), listBefore), "another table")
    local _, nAgain = rows()
    check("  every map still listed", nAgain == nBefore, nAgain .. " rows, " .. nBefore .. " before")
    local atStart, combosAll = filtersAtStart()
    check("  the filters at their start (Cancel reset them)", atStart and combosAll, tostring(atStart) .. " " .. tostring(combosAll))
    cancel()
    -- 3. the late map put in the maps folder
    local asked = DROP and moho64ui_WriteFileForTests(DROP, "the test is ready for the late map\n")
    check("the late map asked for", asked == true, asked)
    LOG("TEST note: asked for the late map at " .. string.format("%.1f", moho64ui_WallSeconds()))
    local opens, seen = 0, nil
    local stop = moho64ui_WallSeconds() + 60
    while moho64ui_WallSeconds() < stop do
        opens = opens + 1
        up = open()
        if not up then break end
        seen = rowOf(LATE)
        if seen then break end
        cancel()
        pause(1)
    end
    check("Game Options lists the late map, without a restart", seen ~= nil, opens .. " opens")
    LOG("TEST note: listed at the " .. opens .. ". opening since the ask, " .. string.format("%.1f", moho64ui_WallSeconds()))
    if not seen then finish() return end
    local after, nAfter = rows()
    check("  one map more", nAfter == nBefore + 1, nAfter .. " rows, " .. nBefore .. " before")
    local kept = {}
    for r = 0, nAfter - 1 do kept[after[r]] = true end
    local lost = {}
    for r = 0, nBefore - 1 do if not kept[before[r]] then table.insert(lost, before[r]) end end
    check("  every map of before still listed", table.getn(lost) == 0, table.concat(lost, ', '))
    check("  the list made again (a new list)", not rawequal(dialogUp(ms, 'scenarios'), listBefore), "the same table")
    atStart, combosAll = filtersAtStart()
    check("  the filters at their start", atStart and combosAll, tostring(atStart) .. " " .. tostring(combosAll))
    -- 4. the dialog still works on it
    local mapList = dialogUp(ms, 'mapList')
    mapList:OnClick(seen)  -- (the list's own handler, as a click on that row)
    pause(1)
    local description = dialogUp(ms, 'description')
    local d0 = description and description.GetItemCount and description:GetItemCount() > 0 and description:GetItem(0)
    check("  chosen, its name in the map's info", d0 == 'Reforged Test Late', d0)
    local info = {}
    for i = 1, (description and description:GetItemCount() or 0) - 1 do table.insert(info, tostring(description:GetItem(i))) end
    local text = table.concat(info, ' | ')
    check("  its size and players", string.find(text, '5km x 5km', 1, true) ~= nil and string.find(text, 'Max Players: 2', 1, true) ~= nil, text)
    local okButton = dialogUp(ms, 'selectButton')
    local asked2, disabled = pcall(function() return okButton:IsDisabled() end)
    check("  the OK is on", okButton and asked2 and not disabled, tostring(asked2) .. " " .. tostring(disabled))
    local selected = dialogUp(ms, 'selectedScenario')
    check("  the dialog's choice is it", selected and string.lower(selected.file or '') == LATE, selected and selected.file)
    setPlayers(2)
    pause(0.5)
    local _, nTwo = rows()
    check("  Supported Players 2 keeps it", rowOf(LATE) ~= nil and nTwo <= nAfter, nTwo .. " rows")
    setPlayers(8)
    pause(0.5)
    local _, nEightAfter = rows()
    check("  Supported Players 8 leaves it out (the same maps as before it came)", rowOf(LATE) == nil and nEightAfter == nEight, nEightAfter .. " rows, " .. nEight .. " before")
    setPlayers(1)
    pause(0.5)
    local _, nAll = rows()
    check("  All brings the whole list back", nAll == nAfter and rowOf(LATE) ~= nil, nAll .. " rows")
    seen = rowOf(LATE)
    mapList:OnClick(seen)
    pause(0.5)
    click(centre(okButton))
    pause(1.5)
    local gameInfo = modUp(lobby, 'gameInfo')
    local chosen = gameInfo and gameInfo.GameOptions and gameInfo.GameOptions.ScenarioFile or ''
    check("the lobby's map is the late map", string.lower(chosen) == LATE, chosen)
    local last = moho64ui_RescanMaps()
    check("asked again, nothing more added: nothing came or went", last == 0, last)
    if MODE ~= 'skirmish' then finish() return end
    SetFrontEndData('maps_live_failed', failed)
    LOG("TEST front: " .. failed .. " failed")
    click(centre(GUI.launchGameButton))
    LOG("TEST note: Launch pressed")
    pause(60)
    check("the battle started (this front end is gone)", false, "still here 60 s after Launch")
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
