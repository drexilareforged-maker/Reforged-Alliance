-- Reforged's Survival mode (ours, 2026-12-19): while it is in play, the wave army's armies start with nothing: no commander and no
-- group of starting units (the game's InitializeArmies asks CreateInitialArmyGroup for both); and the map's extra mass
-- markers named SURVIVAL_EXTRA_MEX_<base>_<k> are made by difficulty: easy all, normal half of each base's, hard one a
-- base, brutal none (the game's CreateResources makes a deposit for every marker with `resource` set; the ones to leave
-- out have it cleared for that call and set again after). Only while Survival is in play.
do
    local CreateInitialArmyGroupBeforeSurvival = CreateInitialArmyGroup
    function CreateInitialArmyGroup(strArmy, createCommander)
        local ok, mine = pcall(function() return import('/moho64ui/reforged/survival_sim.lua').IsSurvivalArmy(strArmy) end)
        if ok and mine then return {}, false end
        return CreateInitialArmyGroupBeforeSurvival(strArmy, createCommander)
    end

    local CreateResourcesBeforeSurvival = CreateResources
    function CreateResources()
        local ok, skip = pcall(function() return import('/moho64ui/reforged/survival_sim.lua').ExtraMexForThisGame() end)
        local saved = {}
        if ok and type(skip) == 'table' and skip[1] then
            local markers = GetMarkers()
            for _, name in skip do
                local m = markers[name]
                if m and m.resource then saved[name] = m.resource; m.resource = false end
            end
        end
        local r = CreateResourcesBeforeSurvival()
        if next(saved) then
            local markers = GetMarkers()
            for name, v in saved do markers[name].resource = v end
            LOG("Reforged survival: " .. table.getn(skip) .. " extra mass markers left out of this game")
        end
        return r
    end
end
