-- [rules1] (2026-12-19, players' 15.12 #18) Reforged games only. The three strategic missile submarines (ues0304,
-- uas0304, urs0304; the Seraphim have none: their xss0304 is the submarine hunter) are made with automatic missile
-- building OFF in the original (AI.InitialAutoMode false), so one click on the build button gave one missile and the
-- next needed another click,
-- while the strategic missile launchers on land (and the missile defence, the tactical launchers and the mobile
-- launchers) start with it ON and keep building to their store. In a Reforged game the submarines start with it on
-- too: one click builds on to the full store; a right click on the button still switches it off.
ReforgedBlueprintStep('rules1: strategic missile submarines build missiles on their own', function(bps)
    for _, id in { 'ues0304', 'uas0304', 'urs0304' } do
        local bp = bps.Unit and bps.Unit[id]
        if bp then
            bp.AI = bp.AI or {}
            bp.AI.InitialAutoMode = true
        end
    end
end)
