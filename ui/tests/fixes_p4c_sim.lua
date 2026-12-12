-- Checks of group F's P3 entries, part 2c: intel (builder bugs2, fifth shift, 2026-12-11; clean-room sim.md group F).
-- TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as -ThreeArmies (army 2 the
-- ally, army 3 the enemy). The wanted answers are the fixed game's; a Vanilla run shows the original's.
--   F-sim-571: a jamming crystal that is reclaimed leaves no blip makers behind.
--   F-sim-572: sonar only in water: Monkeylord, Megalith and Salem have none on land and do on the sea floor / water;
--              the Cybran commander has none without its torpedo enhancement.
--   F-sim-573: an energy stall that takes a ship's stealth field leaves its radar on once energy is back.
--   F-sim-574: a ship made in the water has water vision from the start; a tank on land has none.
--   F-sim-575: an omni radius buff starts from the unit's omni radius, not its radar radius.
--   F-sim-576: scouts shot down over enemy ground leave no lasting vision there.
--   F-sim-578: a UEF tech 3 sonar platform under construction can be seen by an enemy surface ship beside it.
do
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function topUp(T)
        for _, a in { T.army, 2, 3 } do
            ArmyBrains[a]:GiveResource('MASS', 1000000)
            ArmyBrains[a]:GiveResource('ENERGY', 10000000)
        end
    end
    local function dry(T, list, r)
        local ox, oz = math.floor(T.origin[1]), math.floor(T.origin[3])
        for _, c in list do
            local ok = true
            for x = c[1] - r, c[1] + r, 2 do
                for z = c[2] - r, c[2] + r, 2 do
                    if GetSurfaceHeight(ox + x, oz + z) > GetTerrainHeight(ox + x, oz + z) then ok = false end
                end
            end
            if ok then return c[1], c[2] end
        end
        return list[1][1], list[1][2]
    end
    local spots = { { 60, 0 }, { 0, 60 }, { -60, 0 }, { 0, -60 }, { 40, 40 }, { -40, 40 }, { 40, -40 }, { -40, -40 },
                    { 80, 80 }, { -80, 80 }, { 80, -80 }, { -80, -80 } }
    local function on(u, k) return alive(u) and u:IsIntelEnabled(k) and true or false end

    FixTests['p4c1_crystal'] = function(T)
        local cx, cz = dry(T, spots, 8)
        local crystal = at(T, 'xsc9002', cx, cz, 3)
        WaitSeconds(2)
        local cp = crystal:GetPosition()
        cp = { cp[1], cp[2], cp[3] }
        local function makers()
            local n = 0
            for _, u in ArmyBrains[3]:GetListOfUnits(categories.xsc9010 + categories.xsc9011, false) or {} do
                local p = u:GetPosition()
                if alive(u) and math.abs(p[1] - cp[1]) < 40 and math.abs(p[3] - cp[3]) < 40 then n = n + 1 end
            end
            return n
        end
        T.check('571: the set-up: the crystal makes its blip makers', makers() > 0, true)
        local engs = {}
        for i = 1, 4 do table.insert(engs, at(T, 'uel0105', cx + 5 + i, cz + 3)) end
        WaitTicks(2)
        IssueReclaim(engs, crystal)
        local gone = T.waitFor(function() topUp(T) return not alive(crystal) end, 60)
        T.check('571: the set-up: the crystal is reclaimed', gone, true)
        WaitSeconds(15)
        local n = makers()
        T.note(string.format('571: 15 s after the reclaim: %d blip maker(s) left', n))
        T.check('571: a reclaimed crystal leaves no blip makers', n, 0)
        T.clear(engs)
        T.clear({ crystal })
    end

    FixTests['p4c2_sonar'] = function(T)
        local wx, wz = T.water(8)
        local cx, cz = dry(T, spots, 12)
        local function pair(bp, name, wantLand, wantWater)
            local l = at(T, bp, cx, cz)
            local w = wx and T.spawnAt(bp, wx, wz) or nil
            if w then
                local p = w:GetPosition()
                Warp(w, { wx, GetTerrainHeight(wx, wz), wz })
            end
            WaitSeconds(3)
            T.note(string.format('572: %s: on land (layer %s) sonar %s; in the sea (layer %s) sonar %s', name, l:GetCurrentLayer(),
                tostring(on(l, 'Sonar')), w and w:GetCurrentLayer() or '-', w and tostring(on(w, 'Sonar')) or '-'))
            T.check('572: ' .. name .. ': no sonar on land', on(l, 'Sonar'), wantLand)
            if w and wantWater ~= nil then T.check('572: ' .. name .. ': sonar in the sea', on(w, 'Sonar'), wantWater) end
            T.clear({ l, w })
            WaitTicks(2)
        end
        pair('url0402', 'Monkeylord', false, true)
        pair('xrl0403', 'Megalith', false, true)
        pair('urs0201', 'Salem', false, true)
        -- the Cybran commander, without and with its torpedo enhancement
        local cdr = at(T, 'url0001', cx + 20, cz)
        WaitSeconds(3)
        local before = on(cdr, 'Sonar')
        T.note('572: a Cybran commander without the torpedo enhancement: sonar ' .. tostring(before))
        T.check('572: a Cybran commander has no sonar without its torpedo enhancement', before, false)
        T.clear({ cdr })
    end

    FixTests['p4c3_stall'] = function(T)
        local wx, wz = T.water(6)
        if not wx then
            T.note('573: no deep water near the commander: not run')
            return
        end
        local brain = ArmyBrains[T.army]
        local ship = T.spawnAt('xrs0205', wx, wz)
        WaitSeconds(3)
        topUp(T)
        WaitSeconds(2)
        local r0, s0 = on(ship, 'Radar'), on(ship, 'RadarStealthField')
        T.check('573: the set-up: radar and stealth field on', r0 and s0, true)
        for i = 1, 40 do
            brain:TakeResource('ENERGY', brain:GetEconomyStored('ENERGY'))
            WaitTicks(1)
        end
        local r1, s1 = on(ship, 'Radar'), on(ship, 'RadarStealthField')
        T.note(string.format('573: in the stall: radar %s, stealth field %s', tostring(r1), tostring(s1)))
        local back = T.waitFor(function() topUp(T) return on(ship, 'Radar') and on(ship, 'RadarStealthField') end, 30)
        T.note(string.format('573: energy back: radar %s, stealth field %s', tostring(on(ship, 'Radar')), tostring(on(ship, 'RadarStealthField'))))
        T.check('573: after the stall the radar is on again', on(ship, 'Radar'), true)
        T.check('573: after the stall the stealth field is on again', on(ship, 'RadarStealthField'), true)
        T.clear({ ship })
    end

    FixTests['p4c4_watervision'] = function(T)
        local wx, wz = T.water(4)
        local cx, cz = dry(T, spots, 6)
        local tank = at(T, 'uel0201', cx, cz)
        local ship = wx and T.spawnAt('ues0103', wx, wz) or nil
        WaitTicks(3)
        T.check('574: a tank on land has no water vision', on(tank, 'WaterVision'), false)
        if ship then
            T.note('574: a frigate made in the water (layer ' .. ship:GetCurrentLayer() .. '): water vision ' .. tostring(on(ship, 'WaterVision')))
            T.check('574: a ship made in the water has water vision from the start', on(ship, 'WaterVision'), true)
        end
        T.clear({ tank, ship })
    end

    FixTests['p4c5_omni'] = function(T)
        local cx, cz = dry(T, spots, 6)
        local u = at(T, 'ueb3104', cx, cz)
        WaitSeconds(2)
        local bp = __blueprints['ueb3104'].Intel
        local o0, r0 = u:GetIntelRadius('Omni'), u:GetIntelRadius('Radar')
        local Buff = import('/lua/sim/Buff.lua')
        local BB = rawget(_G, 'BuffBlueprint')
        if not BB then
            T.note('575: no BuffBlueprint here: not run')
            T.clear({ u })
            return
        end
        BB { Name = 'FixTestOmni', DisplayName = 'FixTestOmni', BuffType = 'FIXTESTOMNI', Stacks = 'REPLACE', Duration = -1,
             Affects = { OmniRadius = { Add = 0, Mult = 1 } } }
        Buff.ApplyBuff(u, 'FixTestOmni')
        WaitTicks(2)
        local o1 = u:GetIntelRadius('Omni')
        T.note(string.format('575: omni %s (blueprint %s), radar %s (blueprint %s); after an omni buff x1: omni %s',
            tostring(o0), tostring(bp.OmniRadius), tostring(r0), tostring(bp.RadarRadius), tostring(o1)))
        T.check('575: an omni buff of x1 keeps the omni radius', math.abs((o1 or 0) - (bp.OmniRadius or 0)) < 0.5, true)
        T.clear({ u })
    end

    FixTests['p4c6_crashvision'] = function(T)
        -- a spot far from every unit of the player and the ally
        local spot = nil
        local start = { ArmyBrains[3]:GetArmyStartPos() }
        local cands = { { start[1], start[2] } }
        for k = 0, 7 do
            local a = k * math.pi / 4
            table.insert(cands, { T.origin[1] + 250 * math.cos(a), T.origin[3] + 250 * math.sin(a) })
        end
        for _, c in cands do
            if c[1] and c[2] and c[1] > 20 and c[2] > 20 then
                local near = false
                for _, a in { T.army, 2 } do
                    for _, u in ArmyBrains[a]:GetListOfUnits(categories.ALLUNITS, false) or {} do
                        local p = u:GetPosition()
                        if math.abs(p[1] - c[1]) < 120 and math.abs(p[3] - c[2]) < 120 then near = true end
                    end
                end
                if not near and GetSurfaceHeight(c[1], c[2]) <= GetTerrainHeight(c[1], c[2]) + 0.1 then
                    spot = c
                    break
                end
            end
        end
        if not spot then
            T.note('576: no land spot 120 from every own unit: not run')
            return
        end
        local x, z = spot[1], spot[2]
        local mark = CreateUnitHPR('uel0201', 3, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        mark:SetCanTakeDamage(false)
        IssueStop({ mark })
        mark:SetFireState(1)
        local scouts = {}
        for i = 1, 10 do
            local s = CreateUnitHPR('uea0101', T.army, x + i - 5, GetTerrainHeight(x, z) + 15, z + 3, 0, 0, 0)
            table.insert(scouts, s)
        end
        WaitSeconds(2)
        local function seen()
            local b = mark:GetBlip(T.army)
            return b and b:IsSeenNow(T.army) and true or false
        end
        T.check('576: the set-up: the scouts see the enemy tank', seen(), true)
        for _, s in scouts do if alive(s) then s:Kill() end end
        WaitSeconds(30)
        local still = seen()
        T.note('576: 30 s after the scouts were shot down the tank is ' .. (still and 'still seen' or 'unseen'))
        T.check('576: crashed scouts leave no lasting vision', still, false)
        T.clear({ mark })
        T.clear(scouts)
    end

    FixTests['p4c7_harms'] = function(T)
        local wx, wz = T.water(6)
        if not wx then
            T.note('578: no deep water near the commander: not run')
            return
        end
        local scu = CreateUnitHPR('uel0301', T.army, wx + 8, GetTerrainHeight(wx + 8, wz), wz, 0, 0, 0)
        local ship = T.spawnAt('ues0103', wx - 16, wz, 3)
        ship:SetCanTakeDamage(false)
        IssueStop({ ship })
        ship:SetFireState(1)
        WaitTicks(5)
        topUp(T)
        IssueBuildMobile({ scu }, { wx, 0, wz }, 'ues0305', {})
        local s = nil
        T.waitFor(function()
            topUp(T)
            s = scu:GetFocusUnit()
            return s and s ~= scu and s:GetFractionComplete() > 0.1
        end, 40)
        T.check('578: the set-up: a sonar platform under construction', s ~= nil, true)
        if not s then
            T.clear({ scu, ship })
            return
        end
        scu:SetBuildRate(0.01)
        WaitSeconds(2)
        local p = s:GetPosition()
        local b = s:GetBlip(3)
        local seen = b and b:IsSeenNow(3) and true or false
        T.note(string.format('578: under construction (%.2f): layer %s, height %.1f (surface %.1f); the enemy ship %s it',
            s:GetFractionComplete(), s:GetCurrentLayer(), p[2], GetSurfaceHeight(p[1], p[3]), seen and 'sees' or 'does not see'))
        T.check('578: a sonar platform under construction can be seen by an enemy ship', seen, true)
        T.clear({ s, scu, ship })
    end
end
