-- (ours, 2026-12-29; TODO 256 b, 257, 258) test callback Marks258: the units ui/tests/marks258.lua takes pictures of
Marks258Row = {}
Callbacks.Marks258 = function(data)
    local a, b = data.a, data.a == 1 and 2 or 1
    local boss = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]
    local home = boss:GetPosition()
    local function Clear(x, z, r) for _, p in GetReclaimablesInRect(Rect(x - r, z - r, x + r, z + r)) or {} do if IsProp(p) then p:Destroy() end end end
    local function Make(bp, army, x, z, turn) local u = CreateUnitHPR(bp, army, x, GetSurfaceHeight(x, z), z, 0, turn or 0, 0) return u end
    local out = {}
    if data.part == 'home' then out = { home[1], home[2], home[3] }
    elseif data.part == 'walk' then IssueMove({ boss }, { home[1] + 4, home[2], home[3] + 4 }) out = { 1 }
    elseif data.part == 'row' then
        local x, z = home[1], home[3] + 22
        Clear(x, z, 20)
        for i, bp in { 'uel0001', 'ual0001', 'url0001', 'xsl0001', 'uel0301', 'ual0301', 'url0301', 'xsl0301' } do
            table.insert(Marks258Row, Make(bp, a, x + (math.mod(i - 1, 4) - 1.5) * 6, z + math.floor((i - 1) / 4) * 7))
        end
        out = { x, GetSurfaceHeight(x, z), z + 3 }
    elseif data.part == 'each' then
        for i, u in Marks258Row do local p = u:GetPosition() out[i] = { p[1], p[2], p[3] } end
    elseif data.part == 'ally' then SetAlliance(a, b, 'Ally') out = { 1 }
    elseif data.part == 'veil' then
        SetAlliance(a, b, 'Neutral')  -- (nobody shoots)
        for i, owner in { a, b } do  -- (the field of one, in it tanks of both: the owner's left, the other's right)
            local x, z = home[1] + (i - 1.5) * 60, home[3] + 24
            Clear(x, z, 20)
            Make('url0306', owner, x, z + 3)
            for k = 0, 1 do Make('uel0303', owner, x - 3, z - 2 + 3 * k) Make('uel0303', owner == a and b or a, x + 3, z - 2 + 3 * k) end
            out[i] = { x, GetSurfaceHeight(x, z), z }
        end
    else  -- shots: two rows that never die, guns, artillery and missiles
        SetAlliance(a, b, 'Enemy')
        local x, z = home[1] + 70, home[3]  -- (not over the commander)
        for _, c in { boss, GetArmyBrain(b):GetListOfUnits(categories.COMMAND, false)[1] } do c:SetCanBeKilled(false) end
        for side, army in { a, b } do
            local s = side == 1 and -1 or 1
            for i, bp in { 'uel0201', 'ual0201', 'uel0303', 'url0303', 'uel0304', 'ual0304', 'uel0111', 'url0111', 'url0402', 'xsl0401', 'uel0202', 'xsl0304' } do
                for k = 0, 1 do
                    local u = Make(bp, army, x + s * (bp == 'uel0201' and 9 or bp == 'ual0201' and 9 or 16 + k * 3), z + (i - 6.5) * 6, -s * 1.57)
                    u:SetMaxHealth(1000000) u:SetHealth(u, 1000000)
                end
            end
        end
        for i, bp in { 'ueb2302', 'ueb2108', 'ueb2204' } do
            local u = Make(bp, a, x - 45, z + (i - 2) * 14) 
            local t = { x + 25, GetSurfaceHeight(x + 25, z), z + (i - 2) * 10 }
            if bp == 'ueb2108' then u:GiveTacticalSiloAmmo(8) for _ = 1, 8 do IssueTactical({ u }, t) end else IssueAttack({ u }, t) end
        end
        out = { x, GetSurfaceHeight(x, z), z }
    end
    Sync.Marks258 = { [data.part] = out }
end
