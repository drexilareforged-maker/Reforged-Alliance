
-- [leftover test only] PR-76: a tank made and sent far off (army 1)
Callbacks.LO_Walker = function(data, units)
    if not CheatsEnabled() then return end
    local u = CreateUnitHPR('uel0201', 1, data.x, GetTerrainHeight(data.x, data.z), data.z, 0, 0, 0)
    IssueMove({ u }, Vector(data.x + 80, GetTerrainHeight(data.x + 80, data.z + 20), data.z + 20))
    LOG('LO walker ' .. u:GetEntityId())
end
