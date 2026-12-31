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

    -- (TODO 318, 2026-12-31, a player: "Restart replay in the in-game menu doesn't work") The game's own action launches the
    -- replay's file again from inside the replay, by a name only its own Replay dialog keeps: a replay the launcher opened
    -- has none, and the program starts no session while one runs. The same question; then the running replay starts over.
    actions.RestartReplay = function()
        UIUtil.QuickDialog(GetFrame(0), "<LOC EXITDLG_0002>Are you sure you'd like to restart?",
            "<LOC _Yes>", function() RestartSession() end,
            "<LOC _No>", nil,
            nil, nil,
            true,
            {escapeButton = 2, enterButton = 1, worldCover = true})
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
-- of /moho64ui/reforged/scenario.lua, also on its key action). Reforged games only: a Vanilla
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
    end
end

-- [ui3] (ours, 2026-12-12; ui.md F-ui-089, engine batch 4 E19) The Game Resumed banner names who resumed the game ("By
-- <name>", as the pause banner names who paused; not for the player's own resume), in a Reforged game. The program says who
-- in Sync.ResumedBy (our hook of /lua/UserSync.lua hands it to /moho64ui/reforged/pauserules.lua); the banner takes it, and
-- when the program's resume came first it waits up to half a second for it, then shows the plain banner. A Vanilla game and a
-- program that says nothing: the game's own banner.
do
    local OnPauseBeforeResumer = OnPause
    function OnPause(state, pausedBy, lTimeoutsRemaining, isOwner)
        if state or pausedBy then return OnPauseBeforeResumer(state, pausedBy, lTimeoutsRemaining, isOwner) end
        local rules
        local ok = pcall(function()
            rules = import('/moho64ui/reforged/pauserules.lua')
            if not rules.Reforged() then rules = nil end
        end)
        if not ok or not rules then return OnPauseBeforeResumer(state, pausedBy, lTimeoutsRemaining, isOwner) end
        local function Show()
            local by = rules.TakeResumer()
            if by then
                rules.State.named = rules.State.named + 1
                return OnPauseBeforeResumer(false, by, lTimeoutsRemaining, by == SessionGetLocalCommandSource())
            end
            return OnPauseBeforeResumer(false, nil, lTimeoutsRemaining, isOwner)
        end
        if rules.Resumer() then return Show() end
        ForkThread(function()
            local waited = 0
            while waited < 0.5 and not rules.Resumer() do
                WaitSeconds(0.05)
                waited = waited + 0.05
            end
            -- (paused again in the meantime: that pause's banner is the one that counts)
            if rules.State.by then return end
            Show()
        end)
    end
end

-- [surv-timer] (2026-12-21) A pause refused in a Ranked Reforged Survival run (rsurv.lua PauseDenied, called from the hook of gamemain.lua):
-- the pause button had gone down with the click or the key before the pause was asked for; it is put back up, with its glow, a moment later
-- (the button's own handler sets the glow after asking).
function ReforgedPauseUndo()
    ForkThread(function()
        WaitSeconds(0.05)
        pcall(function()
            if pauseBtn then
                pauseBtn:SetCheck(false, true)
                pauseBtn:SetGlowState(false)
            end
        end)
    end)
end
