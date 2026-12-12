-- [ui3] (ours, 2026-12-12; ui.md F-ui-150, Reader R-q4 row 22) The Escape key's quit question ("Are you sure you'd like to
-- quit?") gets a third button, Restart Session, when a session is active and the game says it can restart (SessionCanRestart):
-- Yes / No / Restart Session, Enter = Yes, Escape = No. The button restarts at once, with no second question. This file is a
-- hook: the program reads it after the game's /lua/ui/dialogs/eschandler.lua, one chunk with it, so its `quickDialog`, `UIUtil`
-- and `Prefs` are in reach. In a Vanilla game, with the option Quick Exit on, with no session (the lobby) or a session that
-- cannot restart, the game's own question is asked.
do
    local HandleEscOfTheGame = HandleEsc
    function HandleEsc(yesNoOnly)
        local ok, offer = pcall(function()
            if not yesNoOnly or quickDialog then return false end
            if Prefs.GetOption('quick_exit') == 'true' then return false end
            if import('/moho64ui/reforged/mode.lua').Vanilla() then return false end
            return SessionIsActive() and SessionCanRestart()
        end)
        if not (ok and offer) then
            return HandleEscOfTheGame(yesNoOnly)
        end
        GetCursor():Show()
        quickDialog = UIUtil.QuickDialog(GetFrame(0), "<LOC EXITDLG_0000>Are you sure you'd like to quit?",
            "<LOC _Yes>", function() ExitApplication() end,
            "<LOC _No>", function() quickDialog:Destroy() quickDialog = false end,
            "Restart Session", function() quickDialog = false RestartSession() end,
            true,
            {escapeButton = 2, enterButton = 1, worldCover = true})
    end
end
