-- Reforged's Survival mode (ours, 2026-12-19; the rules and the waves are /moho64ui/reforged/survival_sim.lua). Joined to
-- the end of /lua/simInit.lua in a Reforged game only. Everything here does nothing unless the lobby's Survival option
-- is on and the game has a human and an enemy slot (Active); then:
--   - an enemy slot's brain gets no AI (the wave army has none): its OnCreateAI is the shared set-up alone;
--   - it gets no prebuilt units either (and no commander: our hook of ScenarioUtilities.lua);
--   - after the game's BeginSession the sides are set, the entry points and nests made, and the waves started.
do
    local Survival = '/moho64ui/reforged/survival_sim.lua'

    local OnCreateArmyBrainBeforeSurvival = OnCreateArmyBrain
    function OnCreateArmyBrain(index, brain, name, nickname)
        pcall(function() import(Survival).AutoOn() end)   -- [rsdark1] a map made for Reforged Survival plays the mode (before anything reads the options)
        local ok, mine = pcall(function() return import(Survival).IsSurvivalArmy(name) end)
        if ok and mine then
            brain.OnCreateAI = import(Survival).CreateBrain
            -- [m28] (2026-12-29) An M28 key on this slot is nobody's: M28 (in the game by that key, or by an ally's) must not count the wave
            -- army as one of its own. With no other M28 army it took itself to be playing and failed on every event it then looked at.
            local setup = ScenarioInfo.ArmySetup[name]
            if setup and string.sub(setup.AIPersonality or '', 1, 3) == 'm28' then setup.AIPersonality = 'adaptive' end
        end
        return OnCreateArmyBrainBeforeSurvival(index, brain, name, nickname)
    end

    local InitializePrebuiltUnitsBeforeSurvival = InitializePrebuiltUnits
    function InitializePrebuiltUnits(name)
        local ok, mine = pcall(function() return import(Survival).IsSurvivalArmy(name) end)
        if ok and mine then return end
        return InitializePrebuiltUnitsBeforeSurvival(name)
    end

    local BeginSessionBeforeSurvival = BeginSession
    function BeginSession()
        BeginSessionBeforeSurvival()
        local ok, why = pcall(function() import(Survival).Begin() end)
        if not ok then WARN("Reforged survival: could not begin: " .. tostring(why)) end
    end
end
