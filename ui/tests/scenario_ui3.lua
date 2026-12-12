-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-088) The Scenario window (/moho64ui/reforged/scenario.lua) and the game menu's added rows (our
-- hook of /lua/ui/game/tabs.lua). Run by work/ui3/checks/run_ui3_test.sh (Seton's Clutch, three armies): every kind of menu has
-- Key Bindings, Notify Management and Scenario before the rows that leave the game; the Scenario row opens the window with the
-- map, the objective, the players and the lobby's options in the lobby's words; Close and the key action close it; the key
-- action is registered; Restart Replay asks once (the game's own question). With ReforgedMode = 'vanilla': none of it.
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
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end
local function IndexOf(list, action)
    for i, item in list do
        if item.action == action then return i end
    end
    return nil
end
local function Has(lines, text)
    for _, l in lines do
        if string.find(l.text, text, 1, true) then return true end
    end
    return false
end

ForkThread(function()
    WaitSeconds(4)
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local tabs = import('/lua/ui/game/tabs.lua')
    local menus = tabs.RemasterMenus()
    local kinds = 0
    for name, list in menus.main do
        kinds = kinds + 1
        local a, b, c = IndexOf(list, 'ReforgedKeyBindings'), IndexOf(list, 'ReforgedNotifyManagement'), IndexOf(list, 'ReforgedScenario')
        if vanilla then
            check("Vanilla: the " .. name .. " menu is the original's", a == nil and b == nil and c == nil, true)
        else
            check("the " .. name .. " menu has the three rows in order", a ~= nil and b == a + 1 and c == b + 1, true)
            local leave = nil
            for i, item in list do
                if item.action == 'RestartGame' or item.action == 'ExitGame' or item.action == 'RemasterReport' or item.action == 'ExitSPGame' then leave = i break end
            end
            check("the " .. name .. " menu: before the rows that leave", leave == nil or c < leave, true)
        end
    end
    check("the menu has kinds", kinds >= 3, true)
    local KA = import('/lua/keymap/keymapper.lua').GetKeyActions()
    if vanilla then
        check("Vanilla: no key action", KA['reforged_objectives'], nil)
        check("Vanilla: no Scenario action", tabs.RemasterMenuAction('ReforgedScenario'), nil)
        done()
        return
    end
    check("the key action is registered", KA['reforged_objectives'] ~= nil, true)
    check("the key action is Reforged only", import('/lua/keymap/keyactions.lua').keyActions['reforged_objectives'].reforgedOnly, true)
    check("the key action has a description", import('/lua/keymap/keydescriptions.lua').keyDescriptions['reforged_objectives'] ~= nil, true)
    for _, tip in { 'reforged_menu_keybindings', 'reforged_menu_notify', 'reforged_menu_scenario' } do
        check("a tooltip " .. tip, import('/lua/ui/help/tooltips.lua').Tooltips[tip] ~= nil, true)
    end
    local S = import('/moho64ui/reforged/scenario.lua')
    check("closed at first", S.IsOpen(), false)
    local act = tabs.RemasterMenuAction('ReforgedScenario')
    check("the Scenario row's action exists", act ~= nil, true)
    act()
    WaitSeconds(0.5)
    check("the Scenario row opens the window", S.IsOpen(), true)
    local lines = S.Lines()
    for _, l in lines do LOG("TEST note: line [" .. l.text .. "]") end
    local info = SessionGetScenarioInfo()
    check("the map's name is in it", Has(lines, info.name), true)
    check("the Map, Objective, Players and Game options headings", Has(lines, "Objective") and Has(lines, "Players") and Has(lines, "Game options"), true)
    check("the player's name is in it", Has(lines, "Commander"), true)
    check("a computer player is marked", Has(lines, "(computer)"), true)
    check("the objective is the lobby's word for the victory condition", Has(lines, "Assassination") or Has(lines, "emoralization"), true)
    check("an option in the lobby's words (Unit Cap)", Has(lines, "Unit Cap"), true)
    check("the window's page text", S.dialog and S.dialog.pageText ~= nil, true)
    S.Run('reforged_objectives')
    WaitSeconds(0.3)
    check("the key action closes it", S.IsOpen(), false)
    S.Run('reforged_objectives')
    WaitSeconds(0.3)
    check("the key action opens it", S.IsOpen(), true)
    S.dialog.close.HandleEvent(S.dialog.close, { Type = 'ButtonPress' })
    WaitSeconds(0.3)
    check("Close closes it", S.IsOpen(), false)
    -- the wrap
    local w = S.Wrap("one two three four five six", 9)
    check("a text wraps at words", table.concat(w, '|'), "one two|three|four five|six")
    -- the other two rows open their windows
    tabs.RemasterMenuAction('ReforgedNotifyManagement')()
    WaitSeconds(0.5)
    check("Notify Management opens", import('/moho64ui/reforged/notifyscreen.lua').IsOpen(), true)
    import('/moho64ui/reforged/notifyscreen.lua').Open()
    -- Restart Replay asks once: the game's own question, and no question of ours before it
    local G = getfenv(0)
    local UIUtil = import('/lua/ui/uiutil.lua')
    local realQuick, realLaunch = UIUtil.QuickDialog, G.LaunchReplaySession
    local asked, launched = {}, 0
    UIUtil.QuickDialog = function(parent, text, b1, c1, b2, c2) table.insert(asked, { text = text, c1 = c1 }) end
    G.LaunchReplaySession = function() launched = launched + 1 end
    local restart = tabs.RemasterMenuAction('RestartReplay')
    check("the menu has the Restart Replay action", type(restart), 'function')
    if restart then pcall(restart) end
    check("Restart Replay asks one question", table.getn(asked), 1)
    check("  the game's: are you sure you'd like to restart", asked[1] and string.find(LOC(asked[1].text), 'restart', 1, true) ~= nil, true)
    if asked[1] and asked[1].c1 then asked[1].c1() end
    check("  Yes starts the replay at once, with no second question", launched == 1 and table.getn(asked) == 1, true)
    UIUtil.QuickDialog, G.LaunchReplaySession = realQuick, realLaunch
    done()
end)
