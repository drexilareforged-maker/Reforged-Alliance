-- Checks of group F's P3 entries, part 2b: wrecks and transfers (builder bugs2, fifth shift, 2026-12-11; clean-room
-- sim.md group F). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as
-- -ThreeArmies (army 2 the ally, army 3 the enemy). The wanted answers are the fixed game's; a Vanilla run shows the
-- original's.
--   F-sim-555: a support commander assisting an allied engineer of another faction does not rebuild that engineer's
--              structure when it dies (it cannot build it).
--   F-sim-564: an aircraft shot down over deep water leaves its wreck on the sea floor; a unit killed half built in a
--              factory leaves its wreck where it was; where a wreck's box is centred is a note (builder fact's).
--   F-sim-565: a submarine killed in the water leaves 0.6 of a land unit's wreck; a Kennel drone leaves none; the UEF
--              battlecruiser leaves mass.
--   F-sim-566: a tank killed while an engineer reclaims it dies as killed (its death, its wreck).
--   F-sim-567: building on one spot does not remove a matching wreck elsewhere.
--   F-sim-569: a unit being captured is not given away.
--   F-sim-570: a UEF engineering station whose upgrade begins as it is finished makes its drone, hands it over, and
--              goes; the upgraded station has its blueprint's drones.
do
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function abs(T, dx, dz) return { math.floor(T.origin[1]) + dx, 0, math.floor(T.origin[3]) + dz } end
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
    -- the wrecks (props made from a unit) within r of p, with their mass: a list of { prop, mass }
    local function wrecks(p, r)
        local out = {}
        for _, e in GetReclaimablesInRect(Rect(p[1] - r, p[3] - r, p[1] + r, p[3] + r)) or {} do
            if IsProp(e) and not e:BeenDestroyed() and e.AssociatedBP then
                table.insert(out, { prop = e, mass = e.MaxMassReclaim or 0 })
            end
        end
        return out
    end
    local function newWreck(before, p, r)
        local seen = {}
        for _, w in before do seen[w.prop] = true end
        for _, w in wrecks(p, r) do
            if not seen[w.prop] then return w end
        end
    end
    local function copy(p) return { p[1], p[2], p[3] } end

    FixTests['p4b1_scurebuild'] = function(T)
        local cx, cz = dry(T, spots, 8)
        local eng = at(T, 'url0105', cx - 6, cz, 2)
        local scu = at(T, 'uel0301', cx - 6, cz + 6)
        WaitTicks(5)
        topUp(T)
        IssueBuildMobile({ eng }, abs(T, cx, cz), 'urb1101', {})
        local s = nil
        T.waitFor(function()
            topUp(T)
            s = eng:GetFocusUnit()
            return s and s:GetFractionComplete() > 0.05
        end, 30)
        T.check("555: the set-up: the ally's engineer builds", s ~= nil, true)
        if not s then return end
        IssueGuard({ scu }, eng)
        T.waitFor(function() topUp(T) return scu:GetFocusUnit() == s end, 15)
        T.note('555: the support commander ' .. (scu:GetFocusUnit() == s and 'helps' or 'does not help') .. ' the build')
        local sp = copy(s:GetPosition())
        s:Kill()
        local rebuilt = false
        for i = 1, 80 do
            topUp(T)
            WaitTicks(1)
            local f = scu:GetFocusUnit()
            if f and f ~= s and alive(f) and f:GetArmy() == T.army and f:GetUnitId() == 'urb1101' then rebuilt = true end
        end
        T.check('555: the support commander does not build a structure it cannot build', rebuilt, false)
        T.clear({ eng, scu })
        for _, u in GetUnitsInRect(Rect(sp[1] - 4, sp[3] - 4, sp[1] + 4, sp[3] + 4)) or {} do
            if u:GetUnitId() == 'urb1101' then u:Destroy() end
        end
    end

    FixTests['p4b2_wreckplace'] = function(T)
        -- an aircraft shot down over deep water
        local wx, wz = T.water(6)
        if wx then
            local gs = CreateUnitHPR('uea0203', T.army, wx, GetSurfaceHeight(wx, wz) + 20, wz, 0, 0, 0)
            WaitTicks(10)
            local before = wrecks({ wx, 0, wz }, 30)
            gs:Kill()
            local w = nil
            T.waitFor(function()
                w = newWreck(before, { wx, 0, wz }, 30)
                return w ~= nil
            end, 40)
            if w then
                local p = w.prop:GetPosition()
                local ground, surf = GetTerrainHeight(p[1], p[3]), GetSurfaceHeight(p[1], p[3])
                T.note(string.format('564: the gunship wreck at height %.1f (sea floor %.1f, surface %.1f)', p[2], ground, surf))
                T.check('564: a gunship shot down over deep water leaves its wreck on the sea floor', math.abs(p[2] - ground) < 1.5, true)
            else
                T.check('564: a gunship shot down over deep water leaves a wreck', false, true)
            end
        else
            T.note('564: no deep water near the commander: the aircraft part not run')
        end
        -- a tank killed half built in a factory
        local cx, cz = dry(T, spots, 10)
        local fac = at(T, 'ueb0101', cx, cz)
        WaitTicks(5)
        topUp(T)
        IssueBuildFactory({ fac }, 'uel0201', 1)
        local u = nil
        T.waitFor(function()
            topUp(T)
            u = fac:GetFocusUnit()
            return u and u:GetFractionComplete() >= 0.6
        end, 40)
        T.check('564: the set-up: a tank 60 % built in a factory', u ~= nil, true)
        if u then
            local up = copy(u:GetPosition())
            local before = wrecks(up, 8)
            u:Kill()
            local w = nil
            T.waitFor(function()
                w = newWreck(before, up, 8)
                return w ~= nil
            end, 10)
            if w then
                local p = w.prop:GetPosition()
                local d = math.sqrt((p[1] - up[1]) * (p[1] - up[1]) + (p[3] - up[3]) * (p[3] - up[3]))
                T.note(string.format('564: the half-built tank at (%.1f %.1f %.1f), its wreck at (%.1f %.1f %.1f)', up[1], up[2], up[3],
                    p[1], p[2], p[3]))
                T.check('564: a unit killed half built leaves its wreck where it was', d < 0.6 and math.abs(p[2] - up[2]) < 0.6, true)
            else
                T.note('564: the half-built tank left no wreck')
            end
        end
        T.clear({ fac })
        -- the wreck's box: centred where the unit's was
        local tx, tz = dry(T, { { -60, 0 }, { 0, -60 }, { 60, 0 }, { 0, 60 } }, 6)
        local tank = at(T, 'uel0303', tx, tz)
        WaitTicks(5)
        local ue = tank:GetCollisionExtents()
        local before = wrecks(abs(T, tx, tz), 10)
        tank:Kill()
        local w = nil
        T.waitFor(function()
            w = newWreck(before, abs(T, tx, tz), 10)
            return w ~= nil
        end, 15)
        if w and ue and w.prop.GetCollisionExtents then
            local we = w.prop:GetCollisionExtents()
            if we then
                local function mid(e, k) return (e.Min[k] + e.Max[k]) / 2 end
                local dx, dy, dz = mid(we, 1) - mid(ue, 1), mid(we, 2) - mid(ue, 2), mid(we, 3) - mid(ue, 3)
                T.note(string.format('564: the wreck box centre is off the unit box centre by (%.2f %.2f %.2f)', dx, dy, dz))
                -- (the wreck's box is builder fact's, with its D-318 / D-319: a note here, not a check)
                T.note("564: the wreck's box is " .. ((math.abs(dx) < 0.3 and math.abs(dy) < 0.3 and math.abs(dz) < 0.3)
                    and '' or 'not ') .. "centred where the unit's was")
            else
                T.note('564: the wreck has no collision box to compare')
            end
        else
            T.note('564: no wreck or no box to compare (' .. tostring(w) .. ', ' .. tostring(ue) .. ')')
        end
    end

    FixTests['p4b3_wreckvalue'] = function(T)
        -- a submarine killed in the water
        local wx, wz = T.water(8)
        if wx then
            local sub = T.spawnAt('ues0203', wx, wz)
            WaitTicks(10)
            local layer = sub:GetCurrentLayer()
            local before = wrecks({ wx, 0, wz }, 20)
            sub:Kill()
            local w = nil
            T.waitFor(function()
                w = newWreck(before, { wx, 0, wz }, 20)
                return w ~= nil
            end, 40)
            local bp = __blueprints['ues0203']
            local land = (bp.Economy.BuildCostMass or 0) * ((bp.Wreckage or {}).MassMult or 0)
            T.note(string.format('565: a submarine (layer %s) killed: wreck %.1f mass; cost x MassMult %.1f', layer,
                w and w.mass or -1, land))
            T.check('565: a submarine killed in the water leaves at most 0.6 x 0.9 of its cost x MassMult',
                w ~= nil and w.mass <= land * 0.54 + 0.5, true)
        else
            T.note('565: no deep water near the commander: the submarine part not run')
        end
        -- a Kennel drone
        local cx, cz = dry(T, spots, 6)
        local drone = at(T, 'xea3204', cx, cz)
        -- (a drone made with no station dies by itself on the next tick, in the original too, and in Reforged its body
        --  is gone a few ticks later: the position and the wrecks are taken at once, and it is killed only if it lives)
        local dp = copy(drone:GetPosition())
        local b2 = wrecks(dp, 10)
        if alive(drone) then drone:Kill() end
        WaitSeconds(5)
        T.check('565: a Kennel drone leaves no wreck', newWreck(b2, dp, 10) == nil, true)
        -- the UEF battlecruiser
        if wx then
            local bc = T.spawnAt('xes0307', wx + 20, wz)
            WaitTicks(10)
            local b3 = wrecks({ wx + 20, 0, wz }, 30)
            bc:Kill()
            local w3 = nil
            T.waitFor(function()
                w3 = newWreck(b3, { wx + 20, 0, wz }, 30)
                return w3 ~= nil
            end, 60)
            T.note('565: the battlecruiser left ' .. (w3 and string.format('a wreck of %.0f mass', w3.mass) or 'no wreck'))
            T.check('565: the UEF battlecruiser leaves mass', w3 ~= nil and w3.mass > 0, true)
        end
    end

    FixTests['p4b4_reclaimdeath'] = function(T)
        local cx, cz = dry(T, spots, 8)
        local foe = at(T, 'uel0202', cx, cz, 3)
        IssueStop({ foe })
        foe:SetFireState(1)
        foe:SetImmobile(true)
        local eng = at(T, 'uel0105', cx + 6, cz)
        WaitTicks(5)
        topUp(T)
        local died, reclaimed = nil, nil
        local origK, origR = foe.OnKilled, foe.OnReclaimed
        foe.OnKilled = function(self, a, b, c)
            died = GetGameTick()
            return origK(self, a, b, c)
        end
        foe.OnReclaimed = function(self, a)
            reclaimed = GetGameTick()
            return origR(self, a)
        end
        local fp = copy(foe:GetPosition())
        local before = wrecks(fp, 10)
        IssueReclaim({ eng }, foe)
        local on = T.waitFor(function() return eng:IsUnitState('Reclaiming') and eng:GetFocusUnit() == foe end, 10)
        T.check('566: the set-up: the engineer reclaims the enemy tank', on, true)
        WaitSeconds(1)
        local hit = GetGameTick()
        Damage(eng, fp, foe, foe:GetHealth() + 10, 'Normal')
        WaitTicks(1)
        T.note(string.format('566: killed at beat %d: its death began at %s', hit, tostring(died)))
        T.check('566: the set-up: the tank is killed', died ~= nil, true)
        eng:SetBuildRate(100000)
        local w = nil
        T.waitFor(function()
            w = newWreck(before, fp, 10)
            return w ~= nil
        end, 15)
        T.note('566: the dying tank ' .. (reclaimed and ('was reclaimed at beat ' .. reclaimed) or 'was not reclaimed') .. ', ' ..
            (w and string.format('its wreck lies there (%.0f mass)', w.mass) or 'no wreck'))
        T.check('566: a dying tank is not reclaimed', reclaimed == nil or (died ~= nil and reclaimed < died), true)
        T.check('566: and leaves its wreck', w ~= nil, true)
        T.clear({ eng, foe })
    end

    FixTests['p4b5_remotewreck'] = function(T)
        local ax, az = dry(T, { { 40, 40 }, { -40, 40 }, { 40, -40 }, { -40, -40 } }, 6)
        local bx, bz = dry(T, { { -60, 0 }, { 60, 0 }, { 0, -60 }, { 0, 60 } }, 6)
        local pg = at(T, 'ueb1101', ax, az)
        WaitTicks(5)
        local ap = copy(pg:GetPosition())
        local before = wrecks(ap, 6)
        pg:Kill()
        local w = nil
        T.waitFor(function()
            w = newWreck(before, ap, 6)
            return w ~= nil
        end, 10)
        T.check('567: the set-up: a power generator wreck', w ~= nil, true)
        if not w then return end
        local eng = at(T, 'uel0105', bx - 6, bz)
        WaitTicks(3)
        IssueBuildMobile({ eng }, abs(T, bx, bz), 'ueb1101', {})
        local s = nil
        T.waitFor(function()
            topUp(T)
            s = eng:GetFocusUnit()
            return s and s:GetFractionComplete() > 0.1
        end, 30)
        T.check('567: the set-up: another one is built elsewhere', s ~= nil, true)
        T.check('567: the wreck elsewhere is still there', not w.prop:BeenDestroyed(), true)
        T.clear({ eng, s })
        if not w.prop:BeenDestroyed() then w.prop:Destroy() end
    end

    FixTests['p4b6_capturegive'] = function(T)
        local cx, cz = dry(T, spots, 6)
        local tank = at(T, 'uel0201', cx, cz)
        local cap = at(T, 'uel0105', cx + 5, cz, 3)
        WaitTicks(5)
        topUp(T)
        tank:SetFireState(1)
        IssueCapture({ cap }, tank)
        local on = T.waitFor(function() topUp(T) return tank:IsUnitState('BeingCaptured') end, 10)
        T.check('569: the set-up: the tank is being captured', on, true)
        local real = OkayToMessWithArmy
        OkayToMessWithArmy = function(army) return army == T.army end
        DoCallback('GiveUnitsToPlayer', { From = 1, To = 2 }, { tank })
        OkayToMessWithArmy = real
        WaitTicks(3)
        local given = false
        for _, u in ArmyBrains[2]:GetListOfUnits(categories.uel0201, false) or {} do
            local p = u:GetPosition()
            if math.abs(p[1] - (math.floor(T.origin[1]) + cx)) < 3 and math.abs(p[3] - (math.floor(T.origin[3]) + cz)) < 3 then given = true end
        end
        T.note('569: after the gift the tank is ' .. (given and "the ally's" or (alive(tank) and ('army ' .. tank:GetArmy() .. "'s") or 'gone')))
        T.check('569: a unit being captured is not given away', given, false)
        T.clear({ tank, cap })
        for _, u in ArmyBrains[2]:GetListOfUnits(categories.uel0201, false) or {} do u:Destroy() end
        for _, u in ArmyBrains[3]:GetListOfUnits(categories.uel0201, false) or {} do u:Destroy() end
    end

    FixTests['p4b7_kennel'] = function(T)
        local cx, cz = dry(T, spots, 8)
        local eng = at(T, 'uel0208', cx - 8, cz)
        WaitTicks(5)
        topUp(T)
        IssueBuildMobile({ eng }, abs(T, cx, cz), 'xeb0104', {})
        local st = nil
        T.waitFor(function()
            topUp(T)
            st = eng:GetFocusUnit()
            return st and st:GetUnitId() == 'xeb0104' and st:GetFractionComplete() > 0.2
        end, 40)
        T.check('570: the set-up: an engineering station under construction', st ~= nil, true)
        if not st then return end
        local sp = copy(st:GetPosition())
        local function drones()
            local n = 0
            for _, u in ArmyBrains[T.army]:GetListOfUnits(categories.POD, false) or {} do
                local p = u:GetPosition()
                if alive(u) and math.abs(p[1] - sp[1]) < 40 and math.abs(p[3] - sp[3]) < 40 then n = n + 1 end
            end
            return n
        end
        local function stations()
            local out = {}
            for _, u in GetUnitsInRect(Rect(sp[1] - 3, sp[3] - 3, sp[1] + 3, sp[3] + 3)) or {} do
                if alive(u) and (u:GetUnitId() == 'xeb0104' or u:GetUnitId() == 'xeb0204') then
                    table.insert(out, string.format('%s %.2f%s', u:GetUnitId(), u:GetFractionComplete(),
                        u:IsUnitState('Upgrading') and ' upgrading' or ''))
                end
            end
            return table.concat(out, ', ')
        end
        -- (an order given to a unit still being built is not kept here, so the upgrade is ordered in the beat the
        -- station is seen finished: it starts before the station's own 0.1 s wait for its drone is over)
        eng:SetBuildRate(60)
        local fin = T.waitFor(function() topUp(T) return not alive(st) or st:GetFractionComplete() >= 1 end, 60)
        if alive(st) then
            IssueUpgrade({ st }, 'xeb0204')
            st:SetBuildRate(100)
        end
        T.note('570: finished: ' .. stations() .. '; upgrade ordered, queue ' ..
            table.getn(alive(st) and st:GetCommandQueue() or {}) .. '; drones ' .. drones())
        local pods = table.getn(__blueprints['xeb0204'].Economy.EngineeringPods or {})
        WaitSeconds(3)
        local n1 = drones()
        T.note(string.format('570: 3 s on: %s; %d drone(s) near', stations(), n1))
        T.check('570: a station with an upgrade queued makes its drone', n1 >= 1, true)
        IssueClearCommands({ eng })
        for i = 1, 24 do
            topUp(T)
            WaitSeconds(5)
            if math.mod(i, 4) == 0 then T.note(string.format('570: +%d s: %s; %d drone(s)', 5 * i, stations(), drones())) end
            local s = stations()
            if string.find(s, 'xeb0204 1.00') and not string.find(s, 'xeb0104') then break end
        end
        WaitSeconds(3)
        local n2 = drones()
        T.note(string.format('570: after the upgrade: %s; %d drone(s) (its blueprint lists %d)', stations(), n2, pods))
        T.check('570: the upgraded station has its drones', n2, pods)
        T.check('570: the old station is gone after the upgrade', string.find(stations(), 'xeb0104') == nil, true)
        T.clear({ eng, st })
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories.xeb0204 + categories.xeb0104 + categories.POD, false) or {} do u:Destroy() end
    end
end
