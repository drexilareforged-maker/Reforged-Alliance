-- Reforged's Survival mode (ours, 2026-12-19): while it is in play the game's victory check is the mode's own
-- (/moho64ui/reforged/survival_sim.lua CheckVictory): the wave army is never defeated, the players lose when every one
-- of their armies is defeated and win when the last wave is destroyed. Every other game is the check as it was.
do
    local CheckVictoryBeforeSurvival = CheckVictory
    function CheckVictory(scenarioInfo)
        local ok, active = pcall(function() return import('/moho64ui/reforged/survival_sim.lua').Active() end)
        if ok and active then
            return import('/moho64ui/reforged/survival_sim.lua').CheckVictory(scenarioInfo)
        end
        return CheckVictoryBeforeSurvival(scenarioInfo)
    end
end
