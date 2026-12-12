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
        return InitializeScenarioArmiesBeforeNeutral()
    end
end
