-- (ours, 2026-12-27; TODO 144) test callback Blast144b: two land armies with much artillery
Callbacks.Blast144b = function(data)
    local a, b = data.a, data.b
    local home = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
    local cx, cz = ScenarioInfo.size[1] * 0.5, ScenarioInfo.size[2] * 0.5
    local best, bx, bz = 1e9, cx, cz
    for x = 90, ScenarioInfo.size[1] - 90, 10 do for z = 90, ScenarioInfo.size[2] - 90, 10 do
        local lo, hi, dry = 1000, -1000, true
        for dx = -60, 60, 15 do for dz = -40, 40, 20 do
            local h = GetTerrainHeight(x + dx, z + dz)
            if GetSurfaceHeight(x + dx, z + dz) > h + 0.05 then dry = false end
            lo, hi = math.min(lo, h), math.max(hi, h)
        end end
        if dry and VDist2(x, z, home[1], home[3]) > 60 and hi - lo < best then best, bx, bz = hi - lo, x, z end
    end end
    SetAlliance(a, b, 'Enemy') SetAlliance(b, a, 'Enemy')
    local kinds = { 'uel0201', 'url0202', 'ual0201', 'xsl0202', 'uel0303', 'url0103', 'uel0103', 'xsl0304', 'uel0304', 'ual0103' }
    for s, army in { a, b } do
        local side, all = s == 1 and -1 or 1, {}
        for i = 0, 159 do
            local bp = kinds[math.mod(i, 10) + 1]
            local px, pz = bx + side * (26 + 3 * math.floor(i / 20)), bz - 30 + 3 * math.mod(i, 20)
            local u = CreateUnitHPR(bp, army, px, GetTerrainHeight(px, pz), pz, 0, -side * 1.57, 0)
            u:SetMaxHealth(u:GetMaxHealth() * 4) u:SetHealth(u, u:GetMaxHealth())
            table.insert(all, u)
        end
        IssueAggressiveMove(all, { bx - side * 20, GetTerrainHeight(bx, bz), bz })
    end
    LOG('TEST note battle at ' .. bx .. ' ' .. bz .. ' rough ' .. best)
    Sync.Blast144b = { bx, GetTerrainHeight(bx, bz), bz }
end
