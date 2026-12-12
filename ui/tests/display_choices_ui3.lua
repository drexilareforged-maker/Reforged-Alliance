-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-091) The display choices: Show Player Names (On / Allies Only), Always Show Enemy Lifebars,
-- Always Show Custom Names (options rows, the console's switches), and the names in our score board and in the chat lines.
-- Run with -Window, three armies (1 the player, 2 an ally, 3 an enemy); Vanilla offers no rows and shows every name.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
local Prefs = import('/lua/user/prefs.lua')

local function row(key)
    local ok, options = pcall(function() return import('/lua/options/options.lua').options end)
    if not ok or not options then return nil end
    for _, tab in options do
        if type(tab) == 'table' and type(tab.items) == 'table' then
            for _, item in tab.items do
                if item.key == key then return item end
            end
        end
    end
end

local ConVar = import('/moho64ui/reforged/viewkeys.lua').ConVar

ForkThread(function()
    WaitSeconds(6)
    local rchat = import('/moho64ui/reforged/chat.lua')
    local chat = import('/lua/ui/game/chat.lua')
    local armies = GetArmiesTable().armiesTable
    local ally, enemy = armies[2].nickname, armies[3].nickname

    if vanilla then
        check("Vanilla: no Show Player Names row", row('reforged_show_names'), nil)
        check("Vanilla: no lifebars row", row('reforged_enemy_lifebars'), nil)
        check("Vanilla: no custom names row", row('reforged_custom_names'), nil)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end

    -- the rows
    check("the Show Player Names row", row('reforged_show_names') ~= nil and row('reforged_show_names').default, 1)
    check("the lifebars row is off at first", row('reforged_enemy_lifebars') ~= nil and row('reforged_enemy_lifebars').default, 0)
    check("the custom names row is on at first", row('reforged_custom_names') ~= nil and row('reforged_custom_names').default, 1)
    local bars = row('reforged_enemy_lifebars')
    if bars then
        bars.set('reforged_enemy_lifebars', 1, false)
        check("the lifebars row switches the console's setting on", ConVar('ui_ForceLifbarsOnEnemy'), true)
        bars.set('reforged_enemy_lifebars', 0, false)
        check("and off", ConVar('ui_ForceLifbarsOnEnemy'), false)
    end
    local names = row('reforged_custom_names')
    if names then
        names.set('reforged_custom_names', 0, false)
        check("the custom names row switches them off", ConVar('ui_RenderCustomNames'), false)
        names.set('reforged_custom_names', 1, false)
        check("and on", ConVar('ui_RenderCustomNames'), true)
    end

    -- names on: as they are
    Prefs.SetOption('reforged_show_names', 1)
    check("On: an enemy's name as it is", rchat.ShownName(3, enemy), enemy)
    -- allies only
    Prefs.SetOption('reforged_show_names', 2)
    check("Allies Only: an enemy is Player 3", rchat.ShownName(3, enemy), 'Player 3')
    check("an ally's name as it is", rchat.ShownName(2, ally), ally)
    check("the player's own name as it is", rchat.ShownName(1, armies[1].nickname), armies[1].nickname)
    check("a name with no army (a watcher's) as it is", rchat.ShownName(nil, 'Someone'), 'Someone')

    -- the chat lines
    local lines = chat.ReforgedState().lines
    chat.ReceiveChat(enemy, { Chat = true, to = 'all', text = 'from the enemy' })
    chat.ReceiveChat(ally, { Chat = true, to = 'all', text = 'from the ally' })
    local state = chat.ReforgedState()
    check("two lines came", state.lines, lines + 2)
    local history = chat.ReforgedState().last
    check("the ally's line carries the ally's name", history and string.find(history.name, ally, 1, true) ~= nil, true)
    Prefs.SetOption('reforged_show_names', 2)
    -- the enemy's line: its name is Player 3 (the entry before the last)
    local rec = rchat.State
    local found = false
    local okAll, hist = pcall(function() return chat.ReforgedHistory and chat.ReforgedHistory() end)
    if okAll and hist then
        for _, e in hist do
            if e.text == 'from the enemy' then found = string.find(e.name, 'Player 3', 1, true) ~= nil and string.find(e.name, enemy, 1, true) == nil end
        end
    end
    check("the enemy's line is from Player 3", found, true)
    check("its colour is still the army's (the lookup found the real army)", (function()
        for _, e in hist or {} do
            if e.text == 'from the enemy' then return e.color == armies[3].color end
        end
    end)(), true)
    Prefs.SetOption('reforged_show_names', 1)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
