-- (for rs110.lua, ours, 2026-12-30) THE REFERENCE DEFENDER of rsbal_sim.lua, one for the old mode and the new: a mortal commander in the
-- middle and an army of 420 m + 84 m^2 mass at minute m (x RBalDef), topped up whole when a round begins and by 12 units at most every 20 s
-- (tier 1 to minute 6.5, tier 2 to 13, tier 3 after; a sixth anti-air), tactical missile defence from minute 7. New here: a site of the enemy's it
-- is told of is answered as a player would: a strategic missile defence 3 minutes after the launcher is announced, and a third of the army goes for
-- the site whenever at most 25 enemies of the waves are left. One line a round and the units alive at once. TEST ONLY.
Callbacks.TestRS110 = function(data)
    local M, Rs = import('/moho64ui/reforged/rsurv_mode.lua'), import('/moho64ui/reforged/rsurv_sim.lua')
    local brain, scale = ArmyBrains[1], tonumber(data.Def) or 1
    local t0 = GetGameTick()
    local army, tmd, n, tn, last, homed, smd = {}, {}, 0, 0, 0, 0, nil
    local base, bn = {}, 0
    local function Ok(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function Make(id, x, z) return CreateUnitHPR(id, brain.Name, x, GetTerrainHeight(x, z), z, 0, 0, 0) end
    local function Cost(id) local bp = __blueprints[id]; return bp and bp.Economy and bp.Economy.BuildCostMass or 50 end
    local function Mine() local k, m = {}, 0; for _, u in army do if Ok(u) then table.insert(k, u); m = m + u.rsCost end end; army = k; return m end
    local function TopUp(most, spread)
        local m = (GetGameTick() - t0) / 600
        if spread then local S = M.State; m = m + (S.phase == 'build' and S.phaseEnd and (S.phaseEnd - GetGameTick()) / 600 or 0) end
        local want, have, made = (420 * m + 84 * m * m) * scale, Mine(), 0
        local ground, aa = 'uel0201', 'uel0104'
        if m >= 13 then ground, aa = 'uel0303', 'uel0205' elseif m >= 6.5 then ground, aa = 'uel0202', 'uel0205' end
        while have < want and made < most and table.getn(army) < 400 do
            local id = math.mod(n, 6) == 5 and aa or ground
            n, made = n + 1, made + 1
            local a = n * 2.39996
            local r = spread and math.min(math.max(8, Rs.Dome.radius - 8), 3 + 2.2 * math.sqrt(math.mod(n, 220))) or 14
            local u = Make(id, Rs.Dome.x + math.cos(a) * r, Rs.Dome.z + math.sin(a) * r)
            u.rsCost = Cost(id)
            have = have + u.rsCost
            table.insert(army, u)
        end
        return have
    end
    -- (Play = 'good': besides the army a base of the same mass, as a player who builds has: shields, anti-air, point defence, power for them)
    local function Build(most)
        local m, k, have, made = (GetGameTick() - t0) / 600, {}, 0, 0
        for _, u in base do if Ok(u) then table.insert(k, u); have = have + u.rsCost end end
        base = k
        local want = 420 * m + 84 * m * m
        local list = m >= 13 and { 'ueb4301', 'ueb2304', 'ueb2301', 'ueb2304', 'ueb2301', 'ueb2301', 'ueb1301' } or m >= 6 and { 'ueb4202', 'ueb2204', 'ueb2301', 'ueb2301', 'ueb1201' }
            or { 'ueb2101', 'ueb2104', 'ueb2101', 'ueb1101' }
        while have < want and made < most and table.getn(base) < 160 do
            bn, made = bn + 1, made + 1
            local id = list[math.mod(bn, table.getn(list)) + 1]
            local a, r = bn * 2.39996, 12 + math.min(math.max(4, Rs.Dome.radius - 20), 38) * math.sqrt(math.mod(bn, 120) / 120)
            local u = Make(id, Rs.Dome.x + math.cos(a) * r, Rs.Dome.z + math.sin(a) * r)
            u.rsCost = Cost(id)
            have = have + u.rsCost
            table.insert(base, u)
        end
    end
    ForkThread(function()
        WaitTicks(20)
        local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
        if data.Play == 'god' and cdr then cdr:SetCanTakeDamage(false) end
        local wave, peak, peakAll, lowHp = 0, 0, 0, 1
        -- (what hurts the commander)
        local hurt = {}
        if cdr then
            local was = cdr.OnDamage
            cdr.OnDamage = function(self, by, amount, vec, kind)
                local id = by and by.GetUnitId and by:GetUnitId() or by and by.GetLauncher and by:GetLauncher() and by:GetLauncher():GetUnitId() or 'x'
                hurt[id] = (hurt[id] or 0) + (amount or 0)
                was(self, by, amount, vec, kind)
                if not self.rsGone and (self.Dead or self:GetHealth() <= 0) then
                    self.rsGone = true
                    local list = {}
                    for i, k in hurt do table.insert(list, { i, k }) end
                    table.sort(list, function(a, b) return a[2] > b[2] end)
                    local said = ''
            for i, e in list do if i <= 6 then said = said .. string.format('%s %d, ', e[1], e[2]) end end
                    LOG('RS110 killed by ' .. id .. ' (' .. tostring(kind) .. ' ' .. math.floor(amount or 0) .. '): ' .. said)
                end
            end
        end
        local function Round(S, w)
            LOG(string.format("RS110 over %d: peak wave units %d, all units alive %d, commander's least health %.0f%%, sites %d",
                w, peak, peakAll, lowHp * 100, table.getn(S.pockets or {})))
            local list = {}
            for id, k in hurt do table.insert(list, { id, k }) end
            table.sort(list, function(a, b) return a[2] > b[2] end)
            local said = ''
            for i, e in list do if i <= 6 then said = said .. string.format('%s %d, ', e[1], e[2]) end end
            LOG('RS110 hurt ' .. w .. ': ' .. said)
            hurt = {}
            peak, peakAll, lowHp = 0, 0, 1
        end
        while not IsGameOver() do
            WaitTicks(10)
            local S, now = M.State, GetGameTick()
            local x, z, R = Rs.Dome.x, Rs.Dome.z, Rs.Dome.radius
            if S and S.rsRound then
                if S.rsRound ~= last then
                    if last > 0 then Round(S, last) end
                    last = S.rsRound
                    TopUp(400, true)
                    if data.Play == 'good' then Build(160) end
                elseif S.phase ~= 'closing' and math.mod(now, 200) == 0 and (S.phase == 'wave') then
                    TopUp(12, false)
                    if data.Play == 'good' then Build(3) end
                end
                peak, peakAll = math.max(peak, S.waveUnits or 0), math.max(peakAll, (S.alive or 0) + table.getn(brain:GetListOfUnits(categories.ALLUNITS, false)))
                if Ok(cdr) then lowHp = math.min(lowHp, cdr:GetHealth() / cdr:GetMaxHealth()) end
                if S.phase == 'wave' and wave ~= S.rsRound and (S.waveUnits or 0) > 0 and now - (S.waveTick or 0) >= 10 then
                    wave = S.rsRound
                    local by, ids, mass, count, hp, t4, air, facs, other = {}, {}, 0, 0, 0, {}, 0, {}, 0
                    for _, u in S.units do
                        if Ok(u) and u.ReforgedWave == wave then
                            local id = u:GetUnitId()
                            by[id] = (by[id] or 0) + 1
                            mass, count, hp = mass + Cost(id), count + 1, hp + u:GetMaxHealth()
                            if EntityCategoryContains(categories.EXPERIMENTAL, u) then t4[id] = (t4[id] or 0) + 1 end
                            if EntityCategoryContains(categories.AIR, u) then air = air + 1 end
                            facs[string.sub(id, 2, 2)] = true
                        elseif Ok(u) and u.ReforgedWave then other = other + 1 end
                    end
                    local ex, fs = {}, {}
                    for id, k in t4 do table.insert(ex, id .. 'x' .. k) end
                    for f, _ in facs do table.insert(fs, f) end
                    table.sort(ex); table.sort(fs)
                    LOG(string.format("RS110 round %d min %.1f mode %s: %d units (air %d) mass %d health %d, factions %s, experimentals %s, modifier %s, older enemies alive %d; defender %d units %d mass, radius %.0f, pause %s",
                        wave, now / 600, tostring(S.rsMode), count, air, mass, hp, table.concat(fs, ''), ex[1] and table.concat(ex, ' ') or '-', S.rsModKey ~= '' and tostring(S.rsModKey) or '-', other, table.getn(army), Mine(), R, tostring(S.rsPause)))
                end
                local m = (now - t0) / 600
                if math.mod(now, 100) == 0 then
                    local want, live, made = m >= 7 and math.min(12, math.floor(m / 2)) or 0, 0, 0
                    for _, u in tmd do if Ok(u) then live = live + 1 end end
                    while live < want and made < 4 do
                        tn, live, made = tn + 1, live + 1, made + 1
                        table.insert(tmd, Make('ueb4201', x + math.cos(tn * 1.9) * 9, z + math.sin(tn * 1.9) * 9))
                    end
                    -- (the enemy's sites)
                    for _, p in S.pockets or {} do
                        if p.state == 'active' and p.missile and now - p.born > 1800 and not Ok(smd) then
                            smd = Make('ueb4302', x + 15, z + 15)
                            smd:GiveTacticalSiloAmmo(0); smd:GiveNukeSiloAmmo(3); smd:SetAutoMode(true)
                            LOG("RS110 the defender's missile defence stands")
                        end
                    end
                end
                if S.phase == 'closing' and S.rsRound ~= homed then
                    homed = S.rsRound
                    Mine()
                    if army[1] then IssueClearCommands(army); IssueMove(army, { x, GetTerrainHeight(x, z), z }) end
                end
                if S.phase == 'wave' and math.mod(now, 50) == 0 then
                    local best, bd, left = nil, nil, 0
                    for _, u in S.units do if Ok(u) and u.ReforgedWave then left = left + 1 end end
                    local reach = left <= 15 and 1000 or R + 160
                    for _, u in S.units do
                        if Ok(u) and u.ReforgedWave then
                            local p = u:GetPosition()
                            local d = VDist2(p[1], p[3], x, z)
                            if d <= reach and (not bd or d < bd) then best, bd = p, d end
                        end
                    end
                    Mine()
                    local go, site = {}, nil
                    for _, p in S.pockets or {} do if p.state == 'active' and now - p.born > 600 then site = site or p end end
                    if site and left <= 25 then
                        local strike = {}
                        for i, u in army do if math.mod(i, 3) == 0 then table.insert(strike, u) else table.insert(go, u) end end
                        if strike[1] and math.mod(now, 300) == 0 then IssueClearCommands(strike); IssueAggressiveMove(strike, { site.x, GetTerrainHeight(site.x, site.z), site.z }) end
                    else go = army end
                    if best and go[1] then
                        local k = math.min(1, (left <= 15 and 1000 or R + 130) / math.max(bd, 1))
                        IssueAggressiveMove(go, { x + (best[1] - x) * k, best[2], z + (best[3] - z) * k })
                    end
                end
            end
        end
        if M.State then Round(M.State, last) end
    end)
end
