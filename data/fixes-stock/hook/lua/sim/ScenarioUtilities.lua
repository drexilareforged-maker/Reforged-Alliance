-- [camp] (2026-12-12, builder camp; players' report PR-01) An operation's armies start neutral to each other, as the
-- operations are made for: each army's Alliances in the operation's save name only the relations it needs (the
-- player's allies and enemies, an "Enemy" one way only, an army such as X1CA_002's OrderNeutral or the tutorial's
-- Neutrals with none at all), and InitializeScenarioArmies applies them one way each (SetAllianceOneWay). The engine
-- starts every army an enemy of every other, which is right for a skirmish but made, in Operation 1, the UEF's own
-- defences shoot the town they guard (Civilians and UEF name no relation to each other): the town fell during the
-- second mission's cinematic and the operation was lost. Every pair of armies is set neutral first, then the
-- operation's own relations are applied over it. InitializeScenarioArmies is the operations' call only (skirmish
-- maps call InitializeArmies), so a skirmish is not touched. A fix file: both modes.
do
    local InitializeScenarioArmiesBeforeNeutral = InitializeScenarioArmies
    function InitializeScenarioArmies()
        local n = table.getn(ListArmies())
        for i = 1, n do
            for j = i + 1, n do
                SetAlliance(i, j, 'Neutral')
            end
        end
        local result = InitializeScenarioArmiesBeforeNeutral()
        -- [camp2] (2026-12-13, players' report PR-51: the mission cannot be won) Neutral is not enough for the town: a shell
        -- hits any army that is not an ally, so the UEF's own turrets, firing at the Order's units in the town, killed town
        -- buildings on their way (X1CA_001: 2 to 3 of 23 in 8 minutes, the mission lost when the town falls). An army called
        -- Civilians that the operation's save leaves neutral with another army (no enemy either way) is that army's ally.
        for i = 1, n do
            local brain = ArmyBrains[i]
            if brain and string.find(string.lower(brain.Name or ''), '^civilian') then
                for j = 1, n do
                    if j ~= i and not IsEnemy(i, j) and not IsEnemy(j, i) and not IsAlly(i, j) then
                        SetAlliance(i, j, 'Ally')
                        SetAlliance(j, i, 'Ally')
                    end
                end
            end
        end
        return result
    end
end

-- [mapcompat] (2026-12-19, builder mapcompat; owner decision 2026-12-19: community maps made for the FAF version of the game
-- should load and play here) ScenarioUtils.CreateWreckage(unit, keepUnit): a map's script (OnStart or OnPopulate) turns a unit
-- it has just made into the wreck of that unit, as the map's author lays wrecks about the map (the group-wreckage option of
-- the original's own CreateArmyGroup does the same: unit:CreateWreckageProp(), then unit:Destroy()). The wreck takes the
-- unit's place and its blueprint's Wreckage values (the map may have changed MassMult first); the unit itself is then
-- removed, unless the second argument is true (its meaning is the caller's: true keeps the unit). The game's own scripts
-- have no such function: a map that calls it did not load ("access to nonexistent global variable CreateWreckage" at its
-- OnStart; the simulation did not start). Added only when the module has none; nothing in the game's own scripts calls it,
-- so a game on a stock map is the same with and without it. Both modes. Written from how the maps call it, the original's
-- CreateArmyGroup and what a wreck needs; no other scripts were read.
if rawget(getfenv(1), 'CreateWreckage') == nil then
    function CreateWreckage(unit, keepUnit)
        if not unit or unit:BeenDestroyed() then return end
        unit:CreateWreckageProp(0)
        if not keepUnit then unit:Destroy() end
    end
end

-- [coop] (2026-12-27) a campaign mission with partners (/moho64ui/reforged/coop_sim.lua): their armies are set up with the
-- operation's own. Without the game option ReforgedCoop nothing changes.
do
    local InitializeScenarioArmiesBeforeCoop = InitializeScenarioArmies
    function InitializeScenarioArmies()
        local how = ScenarioInfo.Options and ScenarioInfo.Options.ReforgedCoop
        if how ~= 'on' and how ~= 'shared' then return InitializeScenarioArmiesBeforeCoop() end
        local Coop = import('/moho64ui/reforged/coop_sim.lua')
        Coop.BeforeArmies(Scenario)
        local result = InitializeScenarioArmiesBeforeCoop()
        Coop.AfterArmies()
        return result
    end
end
