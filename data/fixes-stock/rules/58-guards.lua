-- [reforged-rules] (2026-12-12, builder fact) Build guards (clean-room sim.md group D: F-sim-307, the blueprint
-- half). Run by the Reforged blueprint layer in a Reforged game only. The UEF engineering station (xeb0104) lists its
-- upgraded tier (xeb0204) in its build list because its upgrade needs that; the tier is now one it may reach only by
-- upgrading (General.ReforgedUpgradeOnly, read by the fixes package's Unit.OnStartBuild), so an order to build it
-- beside the station is removed at once.
rawget(_G, 'ReforgedBlueprintStep')('build guards: upgrade-only tiers', function(bps)
    local n = 0
    local units = (bps and bps.Unit) or {}
    for id, nextId in { xeb0104 = 'xeb0204' } do
        local bp = units[id]
        if type(bp) == 'table' then
            bp.General = bp.General or {}
            local list = bp.General.ReforgedUpgradeOnly or {}
            local have = false
            for _, v in list do
                if v == nextId then have = true end
            end
            if not have then table.insert(list, nextId) end
            bp.General.ReforgedUpgradeOnly = list
            n = n + 1
        end
    end
    return n
end)
