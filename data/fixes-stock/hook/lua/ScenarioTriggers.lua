-- [coop] (ours, 2026-12-27) A campaign mission with partners (/moho64ui/reforged/coop_sim.lua): where a trigger of the operation waits
-- for units, numbers or sightings of the player, the partners' count as well. A hook of the game's /lua/scenariotriggers.lua.
-- Without the game option ReforgedCoop nothing changes.
do
    local function Coop() return import('/moho64ui/reforged/coop_sim.lua') end
    local function Team(brain)
        if not (ScenarioInfo.Options and ScenarioInfo.Options.ReforgedCoop == 'on') then return nil end
        return Coop().TeamOf(brain)
    end

    -- An area watched for the player's units: how many of the team's stand in it. As the original's: without a number one is
    -- enough and the callback is given that unit, with one the callback is given them all; inverted it waits until there are
    -- none (fewer than the number); looked at every half second
    local AreaTriggerThreadBeforeCoop = AreaTriggerThread
    function AreaTriggerThread(callback, rectangles, category, onceOnly, invert, aiBrain, number, requireBuilt, name)
        local team = Team(aiBrain)
        if not team then
            return AreaTriggerThreadBeforeCoop(callback, rectangles, category, onceOnly, invert, aiBrain, number, requireBuilt, name)
        end
        local Utils = import('/lua/sim/ScenarioUtilities.lua')
        local rects = {}
        for _, r in rectangles do table.insert(rects, type(r) == 'string' and Utils.AreaToRect(r) or r) end
        while true do
            local found = {}
            for _, r in rects do
                for _, u in GetUnitsInRect(r) or {} do
                    if EntityCategoryContains(category, u) and not (requireBuilt and u:IsBeingBuilt()) then
                        for _, b in team do
                            if u:GetAIBrain() == b then table.insert(found, u) break end
                        end
                    end
                end
            end
            local there = table.getn(found) >= (number or 1)
            if there ~= (invert and true or false) then
                local what = number and found or found[1]
                if name then callback(TriggerManager, name, what) else callback(what) end
                if onceOnly then return end
            end
            WaitTicks(5)
        end
    end

    -- A number of an army (units built, lost, killed): all of the team together (TODO 340; before, the first of them to reach it)
    local CreateArmyStatTriggerBeforeCoop = CreateArmyStatTrigger
    function CreateArmyStatTrigger(callback, aiBrain, name, triggers)
        local team = Team(aiBrain)
        if not team then return CreateArmyStatTriggerBeforeCoop(callback, aiBrain, name, triggers) end
        if Coop().CanWatch(triggers) then
            ForkThread(Coop().WatchNumbers, callback, team, triggers)
            return
        end
        local once = Coop().Once(callback)
        for _, b in team do CreateArmyStatTriggerBeforeCoop(once, b, name, triggers) end
    end

    -- What an army sees: the first of the team that sees it
    local CreateArmyIntelTriggerBeforeCoop = CreateArmyIntelTrigger
    function CreateArmyIntelTrigger(callback, aiBrain, reconType, blip, value, category, onceOnly, targetAIBrain)
        local team = Team(aiBrain)
        if not team then
            return CreateArmyIntelTriggerBeforeCoop(callback, aiBrain, reconType, blip, value, category, onceOnly, targetAIBrain)
        end
        local call = onceOnly and Coop().Once(callback) or callback
        for _, b in team do CreateArmyIntelTriggerBeforeCoop(call, b, reconType, blip, value, category, onceOnly, targetAIBrain) end
    end

    -- A unit near one of an army's: the first of the team's
    local CreateUnitNearTypeTriggerThreadBeforeCoop = CreateUnitNearTypeTriggerThread
    function CreateUnitNearTypeTriggerThread(callback, unit, brain, category, distance, name)
        local team = Team(brain)
        if not team then return CreateUnitNearTypeTriggerThreadBeforeCoop(callback, unit, brain, category, distance, name) end
        local once = Coop().Once(callback)
        for _, b in team do ForkThread(CreateUnitNearTypeTriggerThreadBeforeCoop, once, unit, b, category, distance, name) end
    end
end
