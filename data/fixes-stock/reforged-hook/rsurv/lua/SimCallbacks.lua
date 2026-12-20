-- Reforged Survival (ours, 2026-12-20; builder rsurv1): the interface's Recall button. SimCallback({ Func = 'ReforgedRSurvRecall', Args = {} })
-- sends every unit of the player's that moves and stands outside the dome home (the dome's closing countdown: what is still outside when it
-- ends is destroyed). Package "rsurv", joined to the end of /lua/SimCallbacks.lua in a Reforged game only; it does nothing unless the
-- lobby's option ReforgedRSurvival is on and the dome is closing.
do
    local DoCallbackBeforeRSurv = DoCallback

    function DoCallback(name, data, units)
        if name ~= 'ReforgedRSurvRecall' then
            return DoCallbackBeforeRSurv(name, data, units)
        end
        local info = rawget(_G, 'ScenarioInfo')
        if not (info and info.Options and info.Options.ReforgedRSurvival == 'on') then return end
        local ok, why = pcall(function() import('/moho64ui/reforged/rsurv_mode.lua').Recall() end)
        if not ok then WARN("Reforged Survival: the recall failed: " .. tostring(why)) end
    end
end
