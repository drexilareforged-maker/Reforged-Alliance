-- [campsave] (2026-12-14, players' report PR-68: saving in the campaign) An operation writes its replay, as every other game
-- does here. The original makes none for an operation (createReplay false), and a saved game is the game's replay so far
-- (special_files.cpp InternalSaveGame), so nothing could be saved. Its replay plays as the game went (the engine: sim.h
-- scriptsAsRecorded). This file is a hook: the program reads it after the game's /lua/singleplayerlaunch.lua. Both modes.
if type(SetupCampaignSession) == "function" then
    local SetupCampaignSessionBeforeReplay = SetupCampaignSession
    function SetupCampaignSession(a, b, c, d, e, f)
        local info = SetupCampaignSessionBeforeReplay(a, b, c, d, e, f)
        if type(info) == 'table' then info.createReplay = true end
        -- [campcap] (TODO 114, 2026-12-26) the player's unit limit chosen in Options > Gameplay (the original's 500 unless chosen)
        if type(info) == 'table' and info.scenarioInfo and info.scenarioInfo.Options and not info.scenarioInfo.tutorial then
            local ok, units = pcall(function() return tonumber(GetOptions('reforged_campaign_units')) end)
            if ok and units and units > 500 then info.scenarioInfo.Options.ReforgedCampaignUnits = tostring(units) end
        end
        return info
    end
end
