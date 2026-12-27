-- [bugs1] (ours, 2026-12-11; ui.md F-ui-154, U6) This file is a hook: the program reads it after the original game's
-- /lua/ui/dialogs/score.lua, which stays as it is, as one chunk with it (so it sees the original's file-level locals).
-- The original's end-of-game score screen (the General, Units and Resources grids) is made by CreateSkirmishScreen. In a
-- Reforged game, when that is done, /moho64ui/reforged/scorescreen.lua puts a strip of tabs over it: Standard (the
-- screen as it is), Chart, Graph, Dual and Exit. A Vanilla game, a campaign's screen, and a screen that could not be
-- made: the original's, as it is.
do
    local SC64OriginalCreateSkirmishScreen = CreateSkirmishScreen
    function CreateSkirmishScreen(victory, showCampaign, operationVictoryTable)
        SC64OriginalCreateSkirmishScreen(victory, showCampaign, operationVictoryTable)
        -- ([coop] 2026-12-27: a mission with partners has no Restart)
        if showCampaign and dialog then
            local ok2, why2 = pcall(function() import('/moho64ui/reforged/coop_ui.lua').EndScreen(dialog) end)
            if not ok2 then WARN("Reforged co-op: the end screen: " .. tostring(why2)) end
        end
        if showCampaign or not dialog then return end
        local ok, why = pcall(function() import('/moho64ui/reforged/scorescreen.lua').Attach(dialog) end)
        if not ok then WARN("Reforged score screen: " .. tostring(why)) end
    end
end
