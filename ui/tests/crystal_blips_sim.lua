-- [fix-camp2] TEST ONLY (with crystal_blips.lua): Callbacks.CrysBlip {x=,z=} makes the jammer crystal; its own script makes the blips.
Callbacks.CrysBlip = function(data)
    local y = GetTerrainHeight(data.x, data.z)
    local c = CreateUnitHPR('xsc9002', 1, data.x, y, data.z, 0, 0, 0)
    LOG(string.format('CRYS made crystal %s at %.1f,%.1f,%.1f tick %d', tostring(c), data.x, y, data.z, GetGameTick()))
end
