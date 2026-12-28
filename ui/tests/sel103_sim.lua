do
    local Before = DoCallback
    local T = {}
    function DoCallback(name, data, units)
        if name ~= 'S103' then return Before(name, data, units) end
        local o = ArmyBrains[1]:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local s, sz = o[1] < 512 and 1 or -1, o[3] < 512 and 1 or -1
        if data.what == 'rig' then
            local at = { }
            for i, bp in { 'uel0201', 'uea0102', 'uea0303', 'uea0304', 'uea0104', 'ura0401', 'uaa0310', 'uea0203' } do
                local x, z = o[1] + s * (30 + 30 * math.mod(i - 1, 3)), o[3] + sz * (30 + 30 * math.floor((i - 1) / 3))
                T[i] = CreateUnitHPR(bp, 1, x, GetTerrainHeight(x, z) + (i > 1 and 20 or 0), z, 0, 0, 0)
                T[i].Tag = bp
                if i > 1 then for k = 0, 3 do IssuePatrol({ T[i] }, { x + (k == 1 and 30 or k == 2 and 30 or 0), 0, z + (k > 1 and 30 or 0) }) end end
            end
            -- a place in deep water near by for the ships
            local best
            for r = 20, 400, 8 do for a = 0, 23 do
                local x, z = o[1] + r * math.cos(a * 0.2618), o[3] + r * math.sin(a * 0.2618)
                if not best and x > 40 and z > 40 and x < 980 and z < 980 and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > 8 then best = { x, z } end
            end end
            if best then for k, bp in { 'ues0201', 'ues0203', 'ues0103' } do
                T[8 + k] = CreateUnitHPR(bp, 1, best[1], 0, best[2] + 14 * (k - 1), 0, 0, 0) T[8 + k].Tag = bp
            end end
        end
        local at = {}
        for i, u in T do local p = u:GetPosition() table.insert(at, { id = u:GetEntityId(), bp = u.Tag, p[1], p[2], p[3], up = p[2] - GetSurfaceHeight(p[1], p[3]) }) end
        Sync.S103 = at
    end
end
