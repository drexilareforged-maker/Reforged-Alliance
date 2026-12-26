-- (ours, 2026-12-26; TODO 93) test callback Shots93: rows of tanks of one kind each, firing at walls of a neutral-coloured
-- enemy that does not fire back, each kind on its own strip
Callbacks.Shots93 = function(data)
    local a, b = data.a, data.b
    local home = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
    SetAlliance(a, b, 'Enemy')
    local out = {}
    for _, r in GetReclaimablesInRect(Rect(home[1] + data.dx - 15, home[3] + data.dz - 15, home[1] + data.dx + 35, home[3] + data.dz + 45)) or {} do
        if IsProp(r) then r:Destroy() end
    end
    for i, bp in data.kinds do
        local x, z = home[1] + data.dx, home[3] + data.dz + (i - 1) * 9
        local mark = CreateUnitHPR(data.target, b, x + 15, GetTerrainHeight(x + 15, z), z, 0, 0, 0)
        mark:SetMaxHealth(1000000) mark:SetHealth(mark, 1000000) mark:SetFireState(1)
        for k = 0, 2 do
            local u = CreateUnitHPR(bp, a, x, GetTerrainHeight(x, z + k * 1.6 - 1.6), z + k * 1.6 - 1.6, 0, 1.57, 0)
            IssueAttack({ u }, mark)
        end
        out[i] = { x + 7.5, GetTerrainHeight(x + 7.5, z), z }
    end
    Sync.Shots93 = out
end
