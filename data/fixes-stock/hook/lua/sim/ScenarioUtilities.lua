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
