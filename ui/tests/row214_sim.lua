-- the nearest wide deep sea to army 1's start
local function NavySea()
    local x0, z0 = GetArmyBrain(1):GetArmyStartPos()
    local best, bd
    for x = 100, 924, 16 do for z = 100, 924, 16 do
        local ok = true
        for dx = -70, 70, 14 do for dz = -28, 28, 14 do
            if GetSurfaceHeight(x + dx, z + dz) - GetTerrainHeight(x + dx, z + dz) < 5 then ok = false break end
        end if not ok then break end end
        local d = (x - x0) * (x - x0) + (z - z0) * (z - z0)
        if ok and (not bd or d < bd) then best, bd = { x, GetSurfaceHeight(x, z), z }, d end
    end end
    return best
end
Callbacks.NavyRow = function(data)
    local x, z = GetArmyBrain(1):GetArmyStartPos()
    for i, id in { 'uel0309', 'url0309', 'xsl0309' } do CreateUnitHPR(id, 1, x + 8 * i, GetSurfaceHeight(x + 8 * i, z + 8), z + 8, 0, 0, 0) end
    Sync.NavySea = NavySea()
end
