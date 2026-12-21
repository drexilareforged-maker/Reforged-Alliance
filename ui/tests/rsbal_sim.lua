-- Reforged Survival balance measurements (rsbal1, 2026-12-20). TEST ONLY: appended to the scratch copy of
-- data/fixes-stock/hook/lua/SimCallbacks.lua by the runner (-SimTest). The interface's side (rsbal_run.lua) sends TestRSBal steps.
-- Steps: play (an immortal commander and defenders each round, like rsurv1's self-play; RSBalDef scales the defenders),
--        measure (per round: spawn places, orders, speeds, the first arrival at the dome edge, the wave dead, the economy).
do
    local DoCallbackBeforeRSBal = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestRSBal' or not CheatsEnabled() then
            return DoCallbackBeforeRSBal(name, data, units)
        end
        local M = import('/moho64ui/reforged/rsurv_mode.lua')
        local Rs = import('/moho64ui/reforged/rsurv_sim.lua')
        local step = data and data.Step
        local brain = ArmyBrains[1]
        local function Make(id, x, z)
            return CreateUnitHPR(id, brain.Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        end
        if step == 'play' then
            local scale = tonumber(data.Def) or 1
            ForkThread(function()
                WaitTicks(30)
                local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
                if cdr then cdr:SetCanTakeDamage(false) end
                local last = 0
                while not IsGameOver() do
                    WaitTicks(10)
                    local S = M.State
                    if S and S.rsRound and S.rsRound ~= last and S.phase == 'build' then
                        last = S.rsRound
                        local r = S.rsRound
                        local n = math.floor((4 + 2 * r) * scale)
                        local x, z = Rs.Dome.x, Rs.Dome.z
                        local R = Rs.Dome.radius
                        local ring = math.max(8, math.min(R - 6, 24))
                        for i = 1, n do
                            local a = i * 6.2832 / n
                            Make('uel0303', x + math.cos(a) * ring, z + math.sin(a) * ring)
                        end
                        for i = 1, 2 + math.floor(r / 2) do
                            local a = i * 1.7
                            Make('uel0205', x + math.cos(a) * (ring - 4), z + math.sin(a) * (ring - 4))
                        end
                        LOG(string.format("RSBAL defenders round %d: %d assault bots + AA (radius %.1f)", r, n, R))
                    end
                    if cdr and not cdr.Dead then cdr:AdjustHealth(cdr, 100000) end
                end
            end)
        elseif step == 'ref' then
            -- THE REFERENCE DEFENDER (the same for every before/after): a mortal commander and an army that grows with the clock: the army's mass
            -- at minute m is 420 m + 84 m^2 (x RBalDef), topped up at the start of each round's build (what a decent player rebuilds),
            -- tier 1 tanks before minute 6.5, tier 2 heavy tanks to 13, tier 3 assault bots after; a sixth of it anti-air. It stands in the dome and,
            -- every 5 s, attack-moves to the enemy nearest the middle when one is inside the dome's radius + 25.
            local scale = tonumber(data.Def) or 1
            local T = { army = {}, startTick = GetGameTick() }
            local function Cost(id) local bp = __blueprints[id]; return bp and bp.Economy and bp.Economy.BuildCostMass or 50 end
            ForkThread(function()
                WaitTicks(30)
                local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
                local last = 0
                local n = 0
                while not IsGameOver() do
                    WaitTicks(10)
                    local S = M.State
                    local x, z, R = Rs.Dome.x, Rs.Dome.z, Rs.Dome.radius
                    if S and S.rsRound and S.rsRound ~= last and S.phase == 'build' then
                        last = S.rsRound
                        local left = S.phaseEnd and (S.phaseEnd - GetGameTick()) / 600 or 0
                        local m = (GetGameTick() - T.startTick) / 600 + left
                        local target = (420 * m + 84 * m * m) * scale
                        local keep, have = {}, 0
                        for _, u in T.army do if not u.Dead and not u:BeenDestroyed() then table.insert(keep, u); have = have + (u.rsCost or 0) end end
                        T.army = keep
                        local ground, aa = 'uel0201', 'uel0104'
                        if m >= 13 then ground, aa = 'uel0303', 'uel0205' elseif m >= 6.5 then ground, aa = 'uel0202', 'uel0205' end
                        local made = 0
                        while have < target and made < 400 do
                            local id = (math.mod(n, 6) == 5) and aa or ground
                            n = n + 1
                            local a = n * 2.39996
                            local r = math.min(math.max(8, R - 8), 3 + 2.2 * math.sqrt(math.mod(n, 220)))
                            local u = Make(id, x + math.cos(a) * r, z + math.sin(a) * r)
                            u.rsCost = Cost(id)
                            have = have + u.rsCost
                            made = made + 1
                            table.insert(T.army, u)
                        end
                        LOG(string.format("RSBAL defender round %d minute %.1f: army target %d mass, %d units alive before, %d made (%s, %s), have %d mass", S.rsRound, m, target, table.getn(keep), made, ground, aa, have))
                    end
                    -- (tactical missile defence round the commander: from minute 7 one more every 2 minutes, 12 at most; a player who has met missiles builds them)
                    if S and math.mod(GetGameTick(), 100) == 0 then
                        local m = (GetGameTick() - T.startTick) / 600
                        local want = m >= 7 and math.min(12, math.floor(m / 2)) or 0
                        T.tmd = T.tmd or {}
                        local live = 0
                        for _, u in T.tmd do if not u.Dead and not u:BeenDestroyed() then live = live + 1 end end
                        local made = 0
                        while live < want and made < 4 do
                            T.tn = (T.tn or 0) + 1
                            local a = T.tn * 1.9
                            local u = Make('ueb4201', x + math.cos(a) * 9, z + math.sin(a) * 9)
                            table.insert(T.tmd, u)
                            live = live + 1
                            made = made + 1
                        end
                    end
                    -- (a player builds while the wave is on: every 20 s the army is topped up, 12 units at most, to the clock's target)
                    if S and S.phase == 'wave' and math.mod(GetGameTick(), 200) == 0 then
                        local m = (GetGameTick() - T.startTick) / 600
                        local target = (420 * m + 84 * m * m) * scale
                        local have = 0
                        for _, u in T.army do if not u.Dead and not u:BeenDestroyed() then have = have + (u.rsCost or 0) end end
                        local ground, aa = 'uel0201', 'uel0104'
                        if m >= 13 then ground, aa = 'uel0303', 'uel0205' elseif m >= 6.5 then ground, aa = 'uel0202', 'uel0205' end
                        local made = 0
                        while have < target and made < 12 do
                            local id = (math.mod(n, 6) == 5) and aa or ground
                            n = n + 1
                            local a = n * 2.39996
                            local u = Make(id, x + math.cos(a) * 14, z + math.sin(a) * 14)
                            u.rsCost = Cost(id)
                            have = have + u.rsCost
                            made = made + 1
                            table.insert(T.army, u)
                        end
                    end
                    -- the dome is about to close: the army walks home (a player's Recall)
                    if S and S.phase == 'closing' and S.rsRound ~= T.homed then
                        T.homed = S.rsRound
                        local alive = {}
                        for _, u in T.army do if not u.Dead and not u:BeenDestroyed() then table.insert(alive, u) end end
                        if alive[1] then
                            IssueClearCommands(alive)
                            IssueMove(alive, { x, GetTerrainHeight(x, z), z })
                        end
                    end
                    -- the attack-move
                    if S and S.phase == 'wave' and math.mod(GetGameTick(), 50) == 0 then
                        local best, bd
                        local left = 0
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() and u.ReforgedWave == S.rsRound then left = left + 1 end
                        end
                        local reach = left <= 15 and 1000 or R + 160   -- (the last few are hunted wherever they stand)
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() and u.ReforgedWave == S.rsRound then
                                local p = u:GetPosition()
                                local d = math.sqrt((p[1] - x) * (p[1] - x) + (p[3] - z) * (p[3] - z))
                                if d <= reach and (not bd or d < bd) then best, bd = p, d end
                            end
                        end
                        if best then
                            local alive = {}
                            for _, u in T.army do if not u.Dead and not u:BeenDestroyed() then table.insert(alive, u) end end
                            if alive[1] then
                                local d = math.sqrt((best[1] - x) * (best[1] - x) + (best[3] - z) * (best[3] - z))
                                local k = math.min(1, (left <= 15 and 1000 or R + 130) / math.max(d, 1))
                                IssueAggressiveMove(alive, { x + (best[1] - x) * k, best[2], z + (best[3] - z) * k })
                            end
                        end
                    end
                end
            end)
        elseif step == 'measure' then
            ForkThread(function()
                WaitTicks(30)
                local pos = {}
                for _, u in brain:GetListOfUnits(categories.MASSEXTRACTION, false) do
                    local p = u:GetPosition()
                    table.insert(pos, string.format("(%.4f, %.4f)", p[1], p[3]))
                end
                LOG("RSBAL start extractors: " .. table.concat(pos, " "))
                local function Def()
                    local n, mass, t1, t2, t3, air = 0, 0, 0, 0, 0, 0
                    local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
                    for _, u in brain:GetListOfUnits(categories.MOBILE - categories.COMMAND, false) do
                        if not u.Dead then
                            n = n + 1
                            local bp = u:GetBlueprint()
                            mass = mass + (bp.Economy and bp.Economy.BuildCostMass or 0)
                        end
                    end
                    local hp = cdr and not cdr.Dead and (cdr:GetHealth() / math.max(1, cdr:GetMaxHealth())) or 0
                    return string.format("defender: %d mobile units %d mass, commander %.0f%%", n, mass, hp * 100)
                end
                local T0 = {}
                local lastKey, spawnTick, reached, ack = nil, 0, false, false
                local track = {}
                local deadLogged = false
                local function Eco()
                    local function f(k) local ok, v = pcall(function() return brain:GetEconomyIncome(k) end); return ok and v or -1 end
                    local function g(k) local ok, v = pcall(function() return brain:GetEconomyStored(k) end); return ok and v or -1 end
                    return string.format("mass income %.1f/tick stored %.0f, energy income %.1f/tick stored %.0f", f('MASS'), g('MASS'), f('ENERGY'), g('ENERGY'))
                end
                while not IsGameOver() do
                    WaitTicks(10)
                    local S = M.State
                    do
                        local cdr0 = brain:GetListOfUnits(categories.COMMAND, false)[1]
                        if cdr0 and not cdr0.Dead then
                            local hp = cdr0:GetHealth()
                            if T0 and T0.hp and T0.hp - hp > 800 then
                                local cp = cdr0:GetPosition()
                                local near = {}
                                if S and S.units then
                                    for _, u in S.units do
                                        if not u.Dead and not u:BeenDestroyed() then
                                            local p = u:GetPosition()
                                            local d = math.sqrt((p[1] - cp[1]) * (p[1] - cp[1]) + (p[3] - cp[3]) * (p[3] - cp[3]))
                                            if d < 260 then near[u:GetUnitId()] = (near[u:GetUnitId()] or 0) + 1 end
                                        end
                                    end
                                end
                                local parts = {}
                                for id, n in near do table.insert(parts, id .. 'x' .. n) end
                                table.sort(parts)
                                LOG(string.format("RSBAL acu LOST %d hp in 1 s at tick %d (now %d): enemies within 260: %s; %s", T0.hp - hp, GetGameTick(), hp, table.concat(parts, ' '), Def()))
                            end
                            T0 = T0 or {}
                            T0.hp = hp
                        end
                    end
                    if S and S.phase == 'wave' and math.mod(GetGameTick(), 300) == 0 then
                        local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
                        if cdr and not cdr.Dead then LOG(string.format("RSBAL acu round %s tick %d hp %.0f of %.0f; %s", tostring(S.rsRound), GetGameTick(), cdr:GetHealth(), cdr:GetMaxHealth(), Def())) end
                    end
                    if S and S.phase == 'wave' and S.rsRound then
                        local w = S.rsRound
                        local key = w
                        local cx, cz, R = Rs.Dome.x, Rs.Dome.z, Rs.Dome.radius
                        if key ~= lastKey then
                            lastKey, spawnTick, reached, ack, deadLogged = key, GetGameTick(), false, false, false
                            track = {}
                            LOG(string.format("RSBAL round %d WAVE START tick %d (game minute %.2f) dome radius %.1f mode %s adapt %.3f; economy: %s; %s", w, spawnTick, (spawnTick - (S.startTick or 0)) / 600, R, tostring(S.rsMode), S.adapt or 1, Eco(), Def()))
                        end
                        if S.rsCountDone ~= w then
                            S.rsCountDone = w
                            local real = 0
                            for _, u in S.units do if not u.Dead and not u:BeenDestroyed() and u.ReforgedWave == w then real = real + 1 end end
                            local pub = Sync.ReforgedRS and Sync.ReforgedRS.round
                            LOG(string.format("RSBAL round %d COUNT at the first look (%d ticks after the wave): live wave units %d, S.waveUnits %d, pending %d, published alive %s%s", w, GetGameTick() - spawnTick, real, S.waveUnits, table.getn(S.pending), tostring(pub and pub.alive), (real ~= S.waveUnits) and " COUNT-MISMATCH" or ""))
                        end
                        local now = GetGameTick()
                        local t = (now - spawnTick) / 10
                        -- the wave's units
                        local alive, minD, sum = 0, 1e9, 0
                        local minG, minA = 1e9, 1e9
                        local list = {}
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() and u.ReforgedWave == w then
                                local p = u:GetPosition()
                                local d = math.sqrt((p[1] - cx) * (p[1] - cx) + (p[3] - cz) * (p[3] - cz))
                                local tr = track[u]
                                if not tr then
                                    local bp = u:GetBlueprint()
                                    local sp = bp.Physics and bp.Physics.MaxSpeed or 0
                                    if bp.Air and bp.Air.MaxAirspeed and bp.Air.MaxAirspeed > 0 then sp = bp.Air.MaxAirspeed end
                                    local mass = bp.Economy and bp.Economy.BuildCostMass or 0
                                    local id = u:GetUnitId()
                                    tr = { id = id, bp = sp, mass = mass, x = p[1], z = p[3], len = 0, d0 = d, stopped = 0, n = 0, seen = now, air = bp.Physics and bp.Physics.MotionType == 'RULEUMT_Air' }
                                    track[u] = tr
                                else
                                    local dd = math.sqrt((p[1] - tr.x) * (p[1] - tr.x) + (p[3] - tr.z) * (p[3] - tr.z))
                                    tr.len = tr.len + dd
                                    tr.n = tr.n + 1
                                    if not reached and dd < 0.2 * (tr.bp or 0) then tr.stopped = tr.stopped + 1 end
                                    tr.x, tr.z = p[1], p[3]
                                    tr.dlast = dd
                                end
                                tr.d = d
                                if tr.air then (function() if d < minA then minA = d end end)() else (function() if d < minG then minG = d end end)() end
                                alive = alive + 1
                                if d < minD then minD = d end
                                sum = sum + d
                                table.insert(list, u)
                            end
                        end
                        -- the view probe (at +3 s and +12 s): how many of the wave's units the player's army sees (seen now / on radar), the
                        -- units farther than 60 from every player unit counted apart; and whether the wave army sees the player's commander
                        for _, at in { 3, 12 } do
                            S.rsVisDone = S.rsVisDone or {}
                            if t >= at and not S.rsVisDone[w * 100 + at] then
                                S.rsVisDone[w * 100 + at] = true
                                local me = brain:GetArmyIndex()
                                local foe = S.armies[1]:GetArmyIndex()
                                local cd = brain:GetListOfUnits(categories.COMMAND, false)[1]
                                local mine = brain:GetListOfUnits(categories.ALLUNITS, false)
                                local seen, radar, farSeen, farTotal = 0, 0, 0, 0
                                for _, u in list do
                                    local p = u:GetPosition()
                                    local far = true
                                    for _, m in mine do
                                        local q = m:GetPosition()
                                        if (p[1] - q[1]) * (p[1] - q[1]) + (p[3] - q[3]) * (p[3] - q[3]) < 3600 then far = false; break end
                                    end
                                    if far then farTotal = farTotal + 1 end
                                    local b = u:GetBlip(me)
                                    local sn = b and b:IsSeenNow(me) and true or false
                                    local ro = b and b:IsOnRadar(me) and true or false
                                    if sn then seen = seen + 1 end
                                    if ro then radar = radar + 1 end
                                    if far and (sn or ro) then farSeen = farSeen + 1 end
                                end
                                local cb = cd and cd:GetBlip(foe)
                                LOG(string.format("RSBAL round %d VIEW at +%d s: the player sees %d of %d wave units now (%d on radar); of the %d farther than 60 from every player unit, %d seen or on radar; the wave army sees the player's commander: %s", w, at, seen, alive, radar, farTotal, farSeen, tostring(cb and cb:IsSeenNow(foe))))
                            end
                        end
                        -- spawn report at +2 s
                        if not ack and t >= 2 then
                            ack = true
                            local per = {}
                            local n, mass = 0, 0
                            for u, tr in track do
                                n = n + 1; mass = mass + tr.mass
                                per[tr.id] = per[tr.id] or { n = 0, bp = tr.bp, d0 = 0, mass = tr.mass }
                                per[tr.id].n = per[tr.id].n + 1
                                per[tr.id].d0 = per[tr.id].d0 + tr.d
                            end
                            local tiers = { 0, 0, 0, 0, air = 0 }
                            for u, tr in track do
                                local k = 1
                                if EntityCategoryContains(categories.EXPERIMENTAL, u) then k = 4 elseif EntityCategoryContains(categories.TECH3, u) then k = 3 elseif EntityCategoryContains(categories.TECH2, u) then k = 2 end
                                tiers[k] = tiers[k] + 1
                                if tr.air then tiers.air = tiers.air + 1 end
                            end
                            LOG(string.format("RSBAL round %d TIERS: T1 %d, T2 %d, T3 %d, T4 %d (air %d); budget planned %d", w, tiers[1], tiers[2], tiers[3], tiers[4], tiers.air, S.card and 0 or 0))
                            local ids = {}
                            for id, e in per do table.insert(ids, string.format("%s x%d speed %.2f at %.0f from centre", id, e.n, e.bp, e.d0 / e.n)) end
                            table.sort(ids)
                            for _, u in S.units do
                                if u.ReforgedWave == w and (u.SvRole == 'ex' or u.SvRole == 'exair') and not u.Dead then
                                    LOG(string.format("RSBAL round %d EXPERIMENTAL %s: health %.0f of blueprint %.0f", w, u:GetUnitId(), u:GetMaxHealth(), u:GetBlueprint().Defense and u:GetBlueprint().Defense.MaxHealth or 0))
                                end
                            end
                            LOG(string.format("RSBAL round %d spawned: %d units, %d mass, nearest %.0f farthest edge distance; types: %s", w, n, mass, minD - R, table.concat(ids, "; ")))
                            for _, sq in S.squads do
                                if sq.wave == w then
                                    local cmd = '?'
                                    local first = sq.units and sq.units[1]
                                    if first and not first.Dead then
                                        local ok, q = pcall(function() return first:GetCommandQueue() end)
                                        if ok and type(q) == 'table' and q[1] then cmd = tostring(q[1].commandType) .. '/' .. tostring(q[1].type) .. 'x' .. table.getn(q) elseif ok then cmd = 'empty' else cmd = 'noapi' end
                                    end
                                    local gx = sq.gate and sq.gate.x
                                    local gd = gx and math.sqrt((sq.gate.x - cx) * (sq.gate.x - cx) + (sq.gate.z - cz) * (sq.gate.z - cz)) or -1
                                    LOG(string.format("RSBAL round %d squad %d class %s units %d gate %s at %.0f from centre first order %s target %s", w, sq.id, tostring(sq.class), sq.units and table.getn(sq.units) or 0, tostring(sq.gate and sq.gate.dir), gd, cmd, tostring(sq.target and sq.target.key)))
                                end
                            end
                        end
                        -- the first arrival at the dome edge
                        S.rsFirstK = S.rsFirstK or {}
                        if not S.rsFirstK['g' .. w] and minG <= R then
                            S.rsFirstK['g' .. w] = true
                            LOG(string.format("RSBAL round %d FIRST GROUND UNIT AT DOME EDGE %.1f s after the spawn (radius %.1f)", w, t, R))
                        end
                        if not S.rsFirstK['a' .. w] and minA <= R then
                            S.rsFirstK['a' .. w] = true
                            LOG(string.format("RSBAL round %d FIRST AIR UNIT AT DOME EDGE %.1f s after the spawn (radius %.1f)", w, t, R))
                        end
                        if not reached and minD <= R then
                            reached = true
                            local per = {}
                            for u, tr in track do
                                if not u.Dead then
                                    local e = per[tr.id] or { n = 0, v = 0, bp = tr.bp, stopped = 0, nn = 0, air = tr.air }
                                    per[tr.id] = e
                                    e.n = e.n + 1
                                    e.v = e.v + (tr.n > 0 and tr.len / (tr.n) or 0)
                                    e.stopped = e.stopped + tr.stopped
                                    e.nn = e.nn + tr.n
                                end
                            end
                            local parts = {}
                            for id, e in per do
                                local avg = e.v / e.n
                                table.insert(parts, string.format("%s: bp %.2f, observed %.2f u/s (%.0f%%), stopped-samples %d of %d", id, e.bp, avg, e.bp > 0 and 100 * avg / e.bp or 0, e.stopped, e.nn))
                            end
                            table.sort(parts)
                            LOG(string.format("RSBAL round %d FIRST AT DOME EDGE %.1f s after the spawn (radius %.1f, %d alive); speeds so far: %s", w, t, R, alive, table.concat(parts, " | ")))
                        end
                        -- every 5 s
                        if math.mod(math.floor(t + 0.5), 5) == 0 and not S.rsLastBal or (S.rsLastBal ~= math.floor(t)) and math.mod(math.floor(t), 5) == 0 then
                            S.rsLastBal = math.floor(t)
                            LOG(string.format("RSBAL round %d t=%d alive %d nearest to the edge %.1f mean distance %.1f (pending %d)", w, math.floor(t), alive, alive > 0 and (minD - R) or 0, alive > 0 and sum / alive or 0, table.getn(S.pending)))
                        end
                        if alive > 0 and (math.floor(t) == 45 or math.floor(t) == 90 or math.floor(t) == 150) and S.rsLeftAt ~= math.floor(t) + w * 1000 then
                            S.rsLeftAt = math.floor(t) + w * 1000
                            local by = {}
                            for _, u in list do
                                local tr = track[u]
                                local k = tostring(tr.id) .. '/' .. tostring(u.SvRole)
                                by[k] = by[k] or { n = 0, idle = 0, d = 0, sp = 0 }
                                by[k].n = by[k].n + 1
                                by[k].d = by[k].d + (tr.d or 0)
                                by[k].sp = by[k].sp + (tr.dlast or 0)
                                if u:IsIdleState() then by[k].idle = by[k].idle + 1 end
                            end
                            local parts = {}
                            for k, e in by do table.insert(parts, string.format("%s x%d idle %d at %.0f moving %.1f/s", k, e.n, e.idle, e.d / e.n, e.sp / e.n)) end
                            table.sort(parts)
                            LOG(string.format("RSBAL round %d LEFT at t=%d: %s", w, math.floor(t), table.concat(parts, " | ")))
                        end
                        if alive == 0 and not S.pending[1] and t >= 2 and not deadLogged then
                            deadLogged = true
                            LOG(string.format("RSBAL round %d WAVE DEAD %.1f s after the spawn (game minute %.2f); first at the edge: %s; %s", w, t, (now - (S.startTick or 0)) / 600, tostring(reached), Def()))
                        end
                    end
                end
            end)
        end
    end
end
