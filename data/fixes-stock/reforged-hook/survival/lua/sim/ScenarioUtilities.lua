-- Reforged's Survival mode (ours, 2026-12-19): the wave army's armies start with nothing: no commander and no group
-- of starting units (the game's InitializeArmies asks CreateInitialArmyGroup for both). Only while Survival is in play.
do
    local CreateInitialArmyGroupBeforeSurvival = CreateInitialArmyGroup
    function CreateInitialArmyGroup(strArmy, createCommander)
        local ok, mine = pcall(function() return import('/moho64ui/reforged/survival_sim.lua').IsSurvivalArmy(strArmy) end)
        if ok and mine then return {}, false end
        return CreateInitialArmyGroupBeforeSurvival(strArmy, createCommander)
    end
end
