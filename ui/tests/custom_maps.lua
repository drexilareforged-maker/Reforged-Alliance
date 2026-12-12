-- [B1] (ours, 2026-12-11; a player's report on ui-56: a community map dropped into the maps folder never showed) The
-- player's own maps in the game's own Skirmish lobby, driven as a player drives it, at 1600x900:
--   the main menu's Skirmish; in the lobby an AI added; Game Options (the map dialog): its list holds the maps of the
--   player's maps folder that the game can play, a community map in the vault's layout among them (folder
--   "reforged_test_gap.v0003", files "reforged_test_gap_*"), and leaves out the one unzipped a folder too deep (its
--   files are not where its scenario says) with the reason in the log; the community map chosen in the list, OK; the
--   lobby's map is it; Launch: the battle starts on it (the battle's checks: --game-lua,
--   ui/tests/custom_maps_game.lua, which ends the run).
-- The maps come from work/bugs1/checks/make_test_map.py (a map of our own: nothing of the game's copied), put in a
-- scratch Documents' maps folder (--folder PERSONAL=<scratch>/), never the player's:
--   moho64ui --init <init_play.lua> --prefs <scratch> --folder PERSONAL=<docs>/ --folder LOCAL_APPDATA=<dir>/ ...
--            --no-sound --size 1600x900 --lua ui/tests/custom_maps.lua --game-lua ui/tests/custom_maps_game.lua --log out.log
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the front end's last line is "TEST front: <n> failed" and the
-- battle's "TEST done: <n> failed" (the front end's count carried over).
local failed = 0
local function check(what, ok, why)
    if ok then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": " .. tostring(why)) end
end
local GAP = '/maps/reforged_test_gap.v0003/reforged_test_gap_scenario.lua'
local PLAIN = '/maps/reforged_test_plain/reforged_test_plain_scenario.lua'
local DEEP = '/maps/reforged_test_deep.v0003/reforged_test_deep.v0003/reforged_test_deep_scenario.lua'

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
local function waitFor(cond, seconds)
    local stop = moho64ui_WallSeconds() + seconds
    while moho64ui_WallSeconds() < stop do
        if cond() then return true end
        WaitSeconds(0.25)
    end
    return cond()
end
-- (the clock of the front end runs ahead of the wall's when no window paces it: waits are on the wall clock)
local function pause(seconds)
    waitFor(function() return false end, seconds)
end
-- the middle of a control on the screen
local function centre(c)
    return math.floor((c.Left() + c.Right()) / 2), math.floor((c.Top() + c.Bottom()) / 2)
end
-- the place of the button that says `text` in the box (x0..x1, y0..y1), scanned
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

-- a local of a module, read from the first of its functions `fns` that uses it (the lobby and the map dialog keep
-- their state in locals: GUI, gameInfo, mapList ...)
local LOBBY_FNS = { 'SetSlotInfo', 'ClearSlotInfo', 'HostTryAddPlayer', 'CreateUI', 'CreateLobby', 'HostGame', 'SetGameOption',
                    'GetPlayerCount', 'FindSlotForID', 'IsPlayer', 'EveryoneHasEstablishedConnections', 'UpdateAvailableSlots' }
local MAPSELECT_FNS = { 'PopulateMapList', 'CreateDialog', 'SetDescription', 'RefreshOptions' }
local function modUp(mod, name, fns)
    for _, fname in fns or LOBBY_FNS do
        local v = upvalue(mod[fname], name)
        if v then return v end
    end
end

ForkThread(function()
    -- the game's own map list, as the dialog and the LAN screen read it
    local maputil = import('/lua/ui/maputil.lua')
    local list = maputil.EnumerateSkirmishScenarios()
    local listed = {}
    for _, s in list do listed[string.lower(s.file)] = s end
    check("the game's map list holds the community map (folder versioned, files not)", listed[GAP] ~= nil, GAP)
    check("and the plain one (folder and files alike)", listed[PLAIN] ~= nil, PLAIN)
    check("and leaves out the one a folder too deep, whose files aren't where it says", listed[DEEP] == nil, DEEP)
    -- (the hook's record is the module's own: maputil.SC64MapsLeftOut, { [file] = why })
    local why
    for file, w in (maputil.SC64MapsLeftOut or {}) do
        if string.lower(file) == DEEP then why = w end
    end
    check("saying why", why ~= nil and string.find(why, 'is not there', 1, true) ~= nil, why)
    local others = {}
    for file in (maputil.SC64MapsLeftOut or {}) do
        if string.lower(file) ~= DEEP then table.insert(others, file) end
    end
    check("nothing else left out (the game's own maps all kept)", table.getn(others) == 0, table.concat(others, ', '))
    LOG("TEST note: " .. table.getn(list) .. " maps in the game's list")
    LOG("TEST note: left out: " .. tostring(why))
    -- the main menu's Skirmish (its buttons faded in first: a click before is lost)
    local bx, by
    local found = waitFor(function() bx, by = find("Skirmish", 400, 1200, 120, 820) return bx ~= nil end, 60)
    check("the main menu's Skirmish button", found, "")
    if not found then LOG("TEST front: " .. failed .. " failed") ExitApplication() return end
    pause(3)
    -- (a player who has played before: the original's first-time question, the tutorial, isn't asked; a scratch
    -- profile has never answered it)
    import('/lua/user/prefs.lua').SetToCurrentProfile('MenuTutorialPrompt', true)
    click(bx, by)
    local lobby = import('/lua/ui/lobby/lobby.lua')
    local GUI
    local lobbyUp = waitFor(function()
        GUI = modUp(lobby, 'GUI')
        return GUI and GUI.launchGameButton and GUI.changeMapButton and labelAt(centre(GUI.launchGameButton)) == "Launch"
    end, 30)
    check("the Skirmish lobby (its Launch)", lobbyUp, GUI and GUI.launchGameButton and labelAt(centre(GUI.launchGameButton)))
    if not lobbyUp then LOG("TEST front: " .. failed .. " failed") ExitApplication() return end
    pause(1)
    local me = modUp(lobby, 'localPlayerID')
    local ok, err = pcall(lobby.HostTryAddPlayer, me, 2, "AI: Easy", false, 'easy')
    check("an AI in the second slot", ok, err)
    pause(1)
    -- Game Options: the map dialog
    click(centre(GUI.changeMapButton))
    local ms = import('/lua/ui/dialogs/mapselect.lua')
    local mapList, scenarios, keymap
    local open = waitFor(function()
        mapList = modUp(ms, 'mapList', MAPSELECT_FNS)
        scenarios = modUp(ms, 'scenarios', MAPSELECT_FNS)
        keymap = modUp(ms, 'scenarioKeymap', MAPSELECT_FNS)
        return mapList and scenarios and keymap and mapList.GetItemCount and mapList:GetItemCount() > 0
    end, 20)
    check("Game Options opens the map dialog, its list filled", open, "")
    local row
    if open then
        for r = 0, mapList:GetItemCount() - 1 do
            local s = scenarios[keymap[r + 1]]
            if s and string.lower(s.file) == GAP then row = r end
            if s and string.lower(s.file) == DEEP then check("the dialog's list has no map a folder too deep", false, s.file) end
        end
        check("the dialog's list has the community map", row ~= nil, mapList:GetItemCount() .. " rows")
        if row then
            LOG("TEST note: its row " .. row .. ": " .. tostring(mapList:GetItem(row)))
            mapList:OnClick(row)  -- (the list's own handler, as a click on that row)
            pause(0.5)
            local ok = modUp(ms, 'selectButton', MAPSELECT_FNS)
            check("the dialog's OK", ok and labelAt(centre(ok)) == "OK", ok and labelAt(centre(ok)))
            if ok then click(centre(ok)) end
            pause(1)
        end
    end
    local gameInfo = modUp(lobby, 'gameInfo')
    local chosen = gameInfo and gameInfo.GameOptions and gameInfo.GameOptions.ScenarioFile or ''
    check("the lobby's map is the community map", string.lower(chosen) == GAP, chosen)
    pcall(moho64ui_InterfacePng, (rawget(_G, 'CustomMapsOut') or '.') .. '/lobby.png')
    SetFrontEndData('custom_maps_failed', failed)
    LOG("TEST front: " .. failed .. " failed")
    click(centre(GUI.launchGameButton))
    LOG("TEST note: Launch pressed")
    pause(60)
    check("the battle started (this front end is gone)", false, "still here 60 s after Launch")
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
