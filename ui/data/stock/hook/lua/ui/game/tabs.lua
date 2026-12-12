-- FA Remastered: "Report a Problem" in the game's menu (this file is a hook: the program reads it after the game's
-- /lua/ui/game/tabs.lua, which stays as it is; the two are one chunk, so the game's own tables `menus` and `actions`
-- are in reach here). 2026-11-20, on the debugger's next step: "I'll let you decide what is the best as in most
-- convenient and gets us the best info". The row stands in every kind of the menu (a game one plays, a replay, a
-- network game) before the rows that leave the game, and opens the report's question (/moho64ui/lua/report.lua: one
-- line of what happened, then the report's zip onto the Desktop). The menu closes first, as for its other rows.
do
    local row = { action = 'RemasterReport', label = 'Report a Problem', tooltip = 'esc_remaster_report' }
    local leaving = { RestartGame = true, RestartReplay = true, EndSPGame = true, EndMPGame = true, EndGame = true,
                      ExitSPGame = true, ExitMPGame = true, ExitGame = true, Return = true }
    for _, list in menus.main do
        local at = table.getn(list) + 1
        for i, item in list do
            if leaving[item.action] then
                at = i
                break
            end
        end
        table.insert(list, at, row)
    end
    actions.RemasterReport = function()
        import("/moho64ui/lua/report.lua").Ask()
    end

    -- [supcom-fork] Save Game in an online game too (SupCom 64 step 6 task F, requested: saves in
    -- multiplayer games): the game so far, as any save (special_files.cpp InternalSaveGame); the launcher keeps who sat
    -- where beside it, and resumes it in a lobby of its own. Every player may save: each one's copy is the same game.
    if menus.main.gpgnet then
        table.insert(menus.main.gpgnet, 1, { action = 'Save', disableOnGameOver = true, label = '<LOC _Save_Game>Save Game', tooltip = 'esc_save' })
    end

    -- (for the tests: the menu's lists and the action's function)
    function RemasterMenus() return menus end
    function RemasterMenuAction(name) return actions[name] end
end

-- [supcom-fork] The pause button for a watcher who hosts the game (requested: a watcher
-- who hosts the game can pause it). The original's pause tab is off for every
-- observer (disableForObserver); the simulation itself takes a pause from any command source that has pauses left, an
-- observer's too. Here it stays on for the host: a local game's one player (the launcher's Spectate) or a network
-- game's host (the engine's moho64ui_IsGameHost, game build ui-45 on). Other watchers keep it off, as in the original.
do
    local asked = rawget(_G, 'moho64ui_IsGameHost')
    local host = asked and asked() or (not asked and not SessionIsMultiplayer())
    if host then
        for _, tab in tabs do
            if tab.pause then tab.disableForObserver = nil end
        end
    end
    function ReforgedPauseForWatcher() return host end  -- (for the tests)
end

-- [ui3] (ours, 2026-12-11; Q3-ui3, ui.md F-ui-088) The game menu's added rows, in every kind of menu (a game one plays, a
-- replay, a network game), before the rows that leave the game: Key Bindings, Notify Management and Scenario (the window
-- of /moho64ui/reforged/scenario.lua, also on its key action). Restart Replay asks first. Reforged games only: a Vanilla
-- game's menu is the original's.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local rows = {
            { action = 'ReforgedKeyBindings', label = 'Key Bindings', tooltip = 'reforged_menu_keybindings' },
            { action = 'ReforgedNotifyManagement', label = 'Notify Management', tooltip = 'reforged_menu_notify' },
            { action = 'ReforgedScenario', label = 'Scenario', tooltip = 'reforged_menu_scenario' },
        }
        local leaving = { RemasterReport = true, RestartGame = true, RestartReplay = true, EndSPGame = true, EndMPGame = true,
                          EndGame = true, ExitSPGame = true, ExitMPGame = true, ExitGame = true, Return = true }
        for _, list in menus.main do
            local at = table.getn(list) + 1
            for i, item in list do
                if leaving[item.action] then
                    at = i
                    break
                end
            end
            for _, row in rows do
                table.insert(list, at, row)
                at = at + 1
            end
        end
        actions.ReforgedKeyBindings = function()
            import('/lua/ui/dialogs/keybindings.lua').CreateUI()
        end
        actions.ReforgedNotifyManagement = function()
            import('/moho64ui/reforged/notifyscreen.lua').Open()
        end
        actions.ReforgedScenario = function()
            import('/moho64ui/reforged/scenario.lua').Open()
        end
        local RestartReplay = actions.RestartReplay
        if RestartReplay then
            actions.RestartReplay = function()
                import('/lua/ui/uiutil.lua').QuickDialog(GetFrame(0), "Restart the replay from the beginning?",
                    "<LOC _Yes>Yes", function() RestartReplay() end, "<LOC _No>No", nil, nil, nil, true,
                    { worldCover = false, enterButton = 1, escapeButton = 2 })
            end
        end
    end
end
