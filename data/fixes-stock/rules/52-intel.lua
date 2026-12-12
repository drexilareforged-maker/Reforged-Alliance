-- [reforged-rules] (2026-12-11, builder fact) Intel that is always on, the blueprint half of F-sim-331 (clean-room
-- sim.md group D; the balance table's "intel that is always on and cannot be switched off" rows). Run by the Reforged
-- blueprint layer in a Reforged game only. The behaviour is in the Reforged hook package "intel"
-- (data/fixes-stock/reforged-hook/intel/lua/sim/Unit.lua): the listed intel types are never switched off by an
-- energy stall or the player's toggles.
ReforgedBlueprintStep('intel always on', function(bps)
    local list = {
        uel0301 = { 'Omni' },               -- UEF support commander
        ues0103 = { 'Radar', 'Sonar' },     -- UEF frigate
        url0001 = { 'Omni' },               -- Cybran commander
        url0101 = { 'Radar' },              -- Cybran land scout
        url0301 = { 'Omni' },               -- Cybran support commander
        url0402 = { 'Sonar' },              -- Cybran experimental spiderbot
        xsl0101 = { 'Radar' },              -- Seraphim combat scout
    }
    for id, kinds in list do
        local bp = bps.Unit[id]
        if bp then
            bp.Reforged = bp.Reforged or {}
            bp.Reforged.IntelAlwaysOn = bp.Reforged.IntelAlwaysOn or {}
            for _, k in kinds do bp.Reforged.IntelAlwaysOn[k] = true end
        end
    end
end)
