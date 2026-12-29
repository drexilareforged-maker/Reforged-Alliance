-- (ours, 2026-12-29; TODO 248) test callback Edge248: real shells, driving tanks, splats and decals laid at the four edges, at a corner and
-- wholly outside the map, on dry ground
Edge248Left = {}
Callbacks.Edge248 = function(data)
    local W, H, a = ScenarioInfo.size[1], ScenarioInfo.size[2], data.a
    local function Dry(x, z, r)
        for dx = -r, r, 4 do for dz = -r, r, 4 do
            local qx, qz = math.max(1, math.min(W - 1, x + dx)), math.max(1, math.min(H - 1, z + dz))
            if GetSurfaceHeight(qx, qz) > GetTerrainHeight(qx, qz) + 0.02 then return false end
        end end
        return true
    end
    -- (each edge: its inward way, and the way along it)
    local edges = { { 'west', 0, nil, 1, 0 }, { 'east', W, nil, -1, 0 }, { 'north', nil, 0, 0, 1 }, { 'south', nil, H, 0, -1 } }
    local sites = {}
    for _, e in edges do
        local long = e[2] and H or W
        local best, flattest = nil, 1000
        for t = 60, long - 60, 10 do
            local x, z = e[2] or t, e[3] or t
            if Dry(x + e[4] * 20, z + e[5] * 20, 20) then
                local lo, hi = 1000, -1000
                for k = -16, 16, 4 do for d = 1, 33, 4 do
                    local h = GetTerrainHeight(x + e[4] * d + math.abs(e[5]) * k, z + e[5] * d + math.abs(e[4]) * k)
                    lo, hi = math.min(lo, h), math.max(hi, h)
                end end
                if hi - lo < flattest then flattest, best = hi - lo, { x, z } end
            end
        end
        if best then table.insert(sites, { name = e[1], x = best[1], z = best[2], ix = e[4], iz = e[5] }) else LOG('TEST note no dry ground at the edge ' .. e[1]) end
    end
    local corner, flattest = nil, 1000  -- (the flattest dry corner: a cliff takes neither shells' holes nor burns)
    for _, c in { { W, H, -1, -1 }, { 0, H, 1, -1 }, { 0, 0, 1, 1 }, { W, 0, -1, 1 } } do
        if Dry(c[1] + c[3] * 16, c[2] + c[4] * 16, 16) then
            local lo, hi = 1000, -1000
            for u = 1, 25, 4 do for v = 1, 25, 4 do local h = GetTerrainHeight(c[1] + c[3] * u, c[2] + c[4] * v) lo, hi = math.min(lo, h), math.max(hi, h) end end
            if hi - lo < flattest then flattest, corner = hi - lo, c end
        end
    end
    if corner then table.insert(sites, { name = 'corner', x = corner[1], z = corner[2], ix = corner[3], iz = corner[4] }) end
    local answer = {}
    for _, s in sites do
        local corner = s.name == 'corner'
        local ax, az = corner and 0 or math.abs(s.iz), corner and 0 or math.abs(s.ix)  -- (along the edge)
        local function At(inward, along) local x, z = s.x + s.ix * inward + ax * along, s.z + s.iz * inward + az * along return { x, GetTerrainHeight(math.max(0, math.min(W, x)), math.max(0, math.min(H, z))), z } end
        for _, r in GetReclaimablesInRect(Rect(s.x - 50, s.z - 50, s.x + 50, s.z + 50)) or {} do if IsProp(r) then r:Destroy() end end
        local function Make(bp, inward, along) local p = At(inward, along) local u = CreateUnitHPR(bp, a, p[1], p[2], p[3], 0, 0, 0) table.insert(Edge248Left, u) return u end
        Make('uel0101', 14, 12) Make('uel0101', 14, -12)
        -- shells on the very edge, and at three units inside
        for k = 0, 2 do local u = Make('url0304', 40 + 3 * k, corner and 0 or 6) IssueAttack({ u }, At(1, -8)) end
        for k = 0, 2 do local u = Make('ual0304', 40 + 3 * k, corner and 0 or -6) IssueAttack({ u }, At(4, 4)) end
        -- aircraft shot down over the edge; tanks driving up to it and along it
        for k = 0, 1 do local p = At(2, 14 + 6 * k) local u = CreateUnitHPR('uea0304', a, p[1], p[2] + 12, p[3], 0, 0, 0) ForkThread(function() WaitTicks(20) if not u:BeenDestroyed() then u:Kill() end end) end
        if corner then
            local u = Make('ueb1201', 5, 0) ForkThread(function() WaitTicks(40) if not u:BeenDestroyed() then u:Kill() end end)  -- (a power plant blown up: the shells may not reach over the hills)
        else
            for k = 0, 2 do local u = Make('uel0303', 12 + 2 * k, -20) for _ = 1, 3 do IssueMove({ u }, At(1.5, -20 - 2 * k)) IssueMove({ u }, At(12, -24)) end end
        end
        -- the game's own marks: across the edge, and wholly outside
        local far = corner and 0 or 28
        CreateDecal(At(1, far), 0.4, 'Crater01_albedo', '', 'Albedo', 10, 10, 1200, 0, a)
        CreateSplat(At(-9, far), 0.4, 'scorch_004_albedo', 8, 8, 1200, 120, a)
        table.insert(answer, { s.name, s.x, GetTerrainHeight(s.x, s.z), s.z, s.ix, s.iz })
        LOG('TEST note site ' .. s.name .. ' ' .. s.x .. ' ' .. s.z)
    end
    Sync.Edge248 = answer
end
Callbacks.Edge248Clear = function() for _, u in Edge248Left do if not u:BeenDestroyed() then u:Destroy() end end Edge248Left = {} end
