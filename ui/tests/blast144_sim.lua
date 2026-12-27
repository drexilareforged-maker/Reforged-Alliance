-- (ours, 2026-12-27; TODO 144) test callback Blast144: one kind of explosion, made at a cleared place beside the commander
BlastLeft, BlastPlaces = {}, {}
Callbacks.Blast144 = function(data)
    local a, b = data.a, data.b
    local home = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
    if not BlastPlaces[1] then  -- (dry, flat ground near the commander, each place its own)
        local cand = {}
        for dx = -150, 150, 6 do for dz = -150, 150, 6 do
            local px, pz = home[1] + dx, home[3] + dz
            local far = math.sqrt(dx * dx + dz * dz)
            if far > 22 and px > 50 and pz > 50 and px < ScenarioInfo.size[1] - 50 and pz < ScenarioInfo.size[2] - 50 then
                local lo, hi, dry = 1000, -1000, true
                for a = 0, 11 do for r = 0, 15, 5 do
                    local qx, qz = px + r * math.sin(a * 0.5236), pz + r * math.cos(a * 0.5236)
                    local h = GetTerrainHeight(qx, qz)
                    if GetSurfaceHeight(qx, qz) > h + 0.05 then dry = false end
                    lo, hi = math.min(lo, h), math.max(hi, h)
                end end
                if dry and hi - lo < 3 then table.insert(cand, { px, pz, far }) end
            end
        end end
        table.sort(cand, function(p, q) return p[3] < q[3] end)
        for _, c in cand do
            local free = true
            for _, t in BlastPlaces do if VDist2(c[1], c[2], t[1], t[2]) < 34 then free = false end end
            if free then table.insert(BlastPlaces, c) end
        end
        LOG('TEST note places ' .. table.getn(BlastPlaces) .. ' of ' .. table.getn(cand))
    end
    local at = BlastPlaces[math.mod(data.n - 1, math.max(table.getn(BlastPlaces), 1)) + 1]
    local x, z = at[1], at[2]
    local y = GetTerrainHeight(x, z)
    SetAlliance(a, b, 'Enemy')
    for _, r in GetReclaimablesInRect(Rect(x - 45, z - 45, x + 45, z + 45)) or {} do if IsProp(r) then r:Destroy() end end
    for _, u in BlastLeft or {} do if not u:BeenDestroyed() then u:Destroy() end end
    BlastLeft = {}
    local function Make(bp, army, px, pz, up) local u = CreateUnitHPR(bp, army, px, GetTerrainHeight(px, pz) + (up or 0), pz, 0, 0, 0) table.insert(BlastLeft, u) return u end
    if data.how == 'shell' then
        local mark = Make('ueb5101', b, x, z)
        mark:SetMaxHealth(10000000) mark:SetHealth(mark, 10000000)
        for k = -1, 1 do
            local u = Make(data.bp, a, x - 42, z + k * 4)
            IssueAttack({ u }, mark)
        end
    elseif data.how == 'fall' then
        for k = -1, 1 do local u = Make(data.bp, a, x + k * 7, z, 18) ForkThread(function() WaitTicks(12 + (k + 1) * 8) if not u:BeenDestroyed() then u:Kill() end end) end
    else
        for k = -1, 1 do local u = Make(data.bp, a, x + k * 7, z) ForkThread(function() WaitTicks(12 + (k + 1) * 8) if not u:BeenDestroyed() then u:Kill() end end) end
    end
    Sync.Blast144 = { x, y, z }
end
