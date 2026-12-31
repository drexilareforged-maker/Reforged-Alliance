-- (ours, 2026-12-30; TODO 304) test callback Rof304: every standing gun alone and with generators on its sides; the multiplier the buffs give
-- and the measured time between two shots.
Callbacks.Rof304 = function()
    ForkThread(function()
        local fails, van = 0, not rawget(_G, '__reforged_rules')
        local b = GetArmyBrain(1)
        b:GiveStorage('ENERGY', 50000000)
        ForkThread(function() while true do b:GiveResource('ENERGY', 50000000) WaitTicks(3) end end)
        SetArmyUnitCap(1, 5000)
        local mx, mz = GetMapSize()
        -- cases: gun, generator, how many, the reload's share wanted (Reforged), (Vanilla)
        local T1, T2, T3 = 'ueb1101', 'ueb1201', 'ueb1301'
        local cases = {
            { 'ueb2303', nil, 0, 1, 1 }, { 'ueb2303', T3, 4, 0.6, 0.7 }, { 'ueb2303', T2, 4, 0.75, 0.8 },
            { 'ueb2302', nil, 0, 1, 1 }, { 'ueb2302', T3, 1, 0.9, 1 }, { 'ueb2302', T3, 4, 0.6, 1 }, { 'ueb2302', T2, 4, 1, 1 },
            { 'uab2302', nil, 0, 1, 1 }, { 'uab2302', T3, 4, 0.6, 1 }, { 'urb2302', nil, 0, 1, 1 }, { 'urb2302', T3, 4, 0.6, 1 },
            { 'xsb2302', nil, 0, 1, 1 }, { 'xsb2302', T3, 4, 0.6, 1 },
            { 'ueb2401', nil, 0, 1, 1 }, { 'ueb2401', T3, 4, 1, 1 }, { 'xab2307', nil, 0, 1, 1 }, { 'xab2307', T3, 4, 0.84, 0.7 },
            { 'ueb2305', T3, 4, 1, 1 },
        }
        local spots = {}
        for z = 40, mz - 40, 34 do for x = 40, mx - 40, 34 do
            local ok = true
            for dx = -14, 14, 7 do for dz = -14, 14, 7 do
                if math.abs(GetTerrainHeight(x + dx, z + dz) - GetTerrainHeight(x, z)) > 2 or GetSurfaceHeight(x + dx, z + dz) > GetTerrainHeight(x + dx, z + dz) then ok = false end
            end end
            if ok then table.insert(spots, { x + 0.5, z + 0.5 }) end  -- (odd footprints stand on halves)
        end end
        LOG('TEST note places ' .. table.getn(spots) .. ', vanilla ' .. tostring(van))
        local list = {}
        for i, k in cases do
            local s = spots[i]
            if not s then LOG('TEST FAIL no place for case ' .. i) fails = fails + 1 break end
            local function Make(id, x, z) return CreateUnitHPR(id, 1, x, GetTerrainHeight(x, z), z, 0, 0, 0) end
            local g = Make(k[1], s[1], s[2])
            local a = __blueprints[k[1]].Physics.SkirtSizeX
            for n = 1, k[3] do
                local d = (a + __blueprints[k[2]].Physics.SkirtSizeX) / 2
                Make(k[2], s[1] + ({ d, -d, 0, 0 })[n], s[2] + ({ 0, 0, d, -d })[n])
            end
            local one = { u = g, k = k, shots = {} }
            table.insert(list, one)
            local w = g:GetWeapon(1)
            local own = w.CreateProjectileAtMuzzle
            w.CreateProjectileAtMuzzle = function(self, m)
                local t, l = GetGameTick(), table.getn(one.shots)
                if l == 0 or t - one.shots[l] > 12 then table.insert(one.shots, t) end
                return own(self, m)
            end
        end
        WaitTicks(10)
        for _, one in list do
            local r = __blueprints[one.k[1]].Weapon[1]
            local x, z = one.u:GetPosition()[1], one.u:GetPosition()[3]
            local far = math.max((r.MinRadius or 0) + 30, math.min(r.MaxRadius - 10, 100))
            local tx, tz = x < mx / 2 and x + far or x - far, z
            if one.k[1] ~= 'ueb2305' then IssueAttack({ one.u }, { tx, GetSurfaceHeight(tx, tz), tz }) end
        end
        WaitSeconds(135)
        local alone = {}
        for _, one in list do
            local u, k = one.u, one.k
            local mult = 1
            for name, v in (u.Buffs and u.Buffs.Affects and u.Buffs.Affects.RateOfFire) or {} do mult = mult + (v.Add or 0) * v.Count end
            local s = one.shots
            local n = table.getn(s)
            local gap = n > 2 and (s[n] - s[2]) / (n - 2) / 10 or 0
            if k[3] == 0 then alone[k[1]] = gap end
            local want = van and k[5] or k[4]
            local share = alone[k[1]] and alone[k[1]] > 0 and gap / alone[k[1]] or 0
            local ok = math.abs(mult - want) < 0.002 and (k[1] == 'ueb2305' or k[1] == 'xab2307' or math.abs(share - want) < 0.05)
            if not ok then fails = fails + 1 end
            LOG(string.format('TEST %s %s with %d %s: reload by the buffs x%.3f (want %.3f), measured %.2f s between shots, x%.3f of alone, %d shots', ok and 'ok  ' or 'FAIL', k[1], k[3], k[2] or '-', mult, want, gap, share, n))
        end
        Sync.Rof304Done = { failed = fails }
    end)
end
