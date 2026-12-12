-- Checks of group F's P3 entries, part d: weapon data (builder bugs2, fourth shift, 2026-12-11; clean-room sim.md
-- group F). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as -ThreeArmies
-- (army 3 is the enemy). A Vanilla run shows the original's.
--   F-sim-542: a Cybran tech 1 gunship attacking a tank that drives in a straight line damages it.
--   F-sim-543: the Aeon tech 2 artillery, and the Seraphim and UEF tech 1 mobile artillery, deal their blueprint
--              damage per shot (the damage a big target loses over the shots fired, against the blueprint's).
--   F-sim-538: an Aeon tactical missile defence stops the tactical missiles fired at a structure beside it, and a missile
--              its flare turns is gone within 3 s; asked of a flare directly (flares owned by stand-in structures, live
--              missiles): a strategic missile is never turned, a turned missile is never turned again, one owner holds
--              at most 3 turned missiles at once, and those are gone 3.5 s later.
do
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function topUp(T)
        ArmyBrains[T.army]:GiveResource('MASS', 1000000)
        ArmyBrains[T.army]:GiveResource('ENERGY', 10000000)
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

    FixTests['p3d1_jester'] = function(T)
        local cx, cz = dry(T, { { 60, 0 }, { -60, 0 }, { 0, 60 }, { 0, -60 } }, 30)
        local tank = at(T, 'uel0201', cx - 30, cz, 3)
        tank:SetMaxHealth(100000)
        tank:SetHealth(tank, 100000)
        tank:SetFireState(1)
        local jester = at(T, 'xra0105', cx - 30, cz - 20)
        WaitTicks(5)
        IssueMove({ tank }, { T.origin[1] + cx + 60, 0, T.origin[3] + cz })
        IssueAttack({ jester }, tank)
        WaitSeconds(12)
        local lost = 100000 - (alive(tank) and tank:GetHealth() or 0)
        T.note(string.format('542: a Jester on a tank driving straight, 12 s: the tank lost %.0f', lost))
        T.check('542: the Jester damages a moving tank', lost > 0, true)
        T.clear({ tank, jester })
    end

    FixTests['p3d2_artillery'] = function(T)
        local cx, cz = dry(T, { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 } }, 20)
        local pw = at(T, 'ueb1301', cx - 40, cz - 40)
        local function try(id, dist, label)
            local gun = at(T, id, cx - dist / 2, cz)
            local tgt = at(T, 'ueb1301', cx + dist / 2, cz, 3)
            tgt:SetMaxHealth(1000000)
            tgt:SetHealth(tgt, 1000000)
            WaitTicks(5)
            local w = gun:GetWeapon(1)
            local bp = w:GetBlueprint()
            local shots = 0
            local before = w.CreateProjectileAtMuzzle
            w.CreateProjectileAtMuzzle = function(self, muzzle)
                shots = shots + 1
                return before(self, muzzle)
            end
            IssueAttack({ gun }, tgt)
            T.waitFor(function() topUp(T) return shots >= 6 end, 40)
            IssueStop({ gun })
            gun:SetFireState(1)
            WaitSeconds(4)
            w.CreateProjectileAtMuzzle = before
            local lost = 1000000 - tgt:GetHealth()
            local per = (bp.Damage or 0) * math.max(1, bp.DoTPulses or 1)
            local ratio = shots > 0 and per > 0 and lost / (shots * per) or -1
            T.note(string.format('543: %s (%s): %d shots, the target lost %.0f, %.1f a shot; blueprint %s x %s pulses: ratio %.2f',
                label, id, shots, lost, shots > 0 and lost / shots or 0, tostring(bp.Damage), tostring(bp.DoTPulses or 1), ratio))
            T.clear({ gun, tgt })
            return ratio
        end
        local r = try('uab2303', 70, 'Aeon tech 2 artillery')
        T.check('543: the Aeon tech 2 artillery deals its blueprint damage once a shot (ratio under 1.5)', r > 0 and r < 1.5, true)
        try('xsl0103', 20, 'Seraphim tech 1 mobile artillery')
        try('uel0103', 20, 'UEF tech 1 mobile artillery')
        T.clear({ pw })
    end

    FixTests['p3d3_flare'] = function(T)
        local cx, cz = dry(T, { { 40, 0 }, { -40, 0 }, { 0, 40 }, { 0, -40 } }, 10)
        local ox, oz = math.floor(T.origin[1]), math.floor(T.origin[3])
        -- the launcher 80 away toward the middle of the map
        local size = ScenarioInfo.size or { 512, 512 }
        local dx, dz = size[1] / 2 - (ox + cx), size[2] / 2 - (oz + cz)
        local l = math.sqrt(dx * dx + dz * dz)
        if l < 1 then dx, dz, l = 1, 0, 1 end
        local lx, lz = math.floor(cx + 80 * dx / l), math.floor(cz + 80 * dz / l)
        local pw = at(T, 'uab1301', cx - 8, cz - 8)
        local tmd = at(T, 'uab4201', cx, cz)
        local goal = at(T, 'uab1101', cx + 4, cz)
        goal:SetMaxHealth(1000000)
        goal:SetHealth(goal, 1000000)
        local tml = at(T, 'ueb2108', lx, lz, 3)
        WaitTicks(5)
        local hits = 0
        local gb = goal.OnDamage
        goal.OnDamage = function(self, instigator, amount, vector, damageType)
            if amount >= 100 then hits = hits + 1 end
            return gb(self, instigator, amount, vector, damageType)
        end
        local missiles, flares = {}, 0
        local tw = tml:GetWeapon(1)
        local tb = tw.CreateProjectileAtMuzzle
        tw.CreateProjectileAtMuzzle = function(self, muzzle)
            local p = tb(self, muzzle)
            if p then table.insert(missiles, { p = p }) end
            return p
        end
        local fw = tmd:GetWeapon(1)
        local fb = fw.CreateProjectileAtMuzzle
        fw.CreateProjectileAtMuzzle = function(self, muzzle)
            flares = flares + 1
            return fb(self, muzzle)
        end
        -- how often the engine asks a flare about a missile (the flare class's own call, counted)
        local FlareClass = import('/lua/defaultantiprojectile.lua').Flare
        local asked, askedBefore = 0, FlareClass.OnCollisionCheck
        FlareClass.OnCollisionCheck = function(self, other)
            asked = asked + 1
            return askedBefore(self, other)
        end
        tml:GiveTacticalSiloAmmo(4)
        for i = 1, 4 do IssueTactical({ tml }, goal) end
        for t = 1, 700 do
            topUp(T)
            local tick = GetGameTick()
            for _, m in missiles do
                if not m.gone then
                    if m.p:BeenDestroyed() then
                        m.gone = tick
                    elseif not m.turned then
                        local tt = m.p:GetTrackingTarget()
                        if tt and tt ~= goal then m.turned = tick end
                    end
                end
            end
            if table.getn(missiles) >= 4 then
                local open = false
                for _, m in missiles do if not m.gone then open = true end end
                if not open then break end
            end
            WaitTicks(1)
        end
        FlareClass.OnCollisionCheck = askedBefore
        T.note('538: the flares were asked about a missile ' .. asked .. ' times')
        tw.CreateProjectileAtMuzzle = tb
        fw.CreateProjectileAtMuzzle = fb
        goal.OnDamage = gb
        local turned, late, lives = 0, 0, {}
        for _, m in missiles do
            if m.turned then
                turned = turned + 1
                local life = (m.gone or GetGameTick()) - m.turned
                table.insert(lives, tostring(life))
                if not m.gone or life > 35 then late = late + 1 end
            end
        end
        T.note(string.format('538: %d missiles fired from %.0f away, %d flares, %d turned (beats from turn to gone: %s), %d hits on the structure',
            table.getn(missiles), 80, flares, turned, table.concat(lives, ' '), hits))
        T.check('538: the set-up: missiles fired and flares launched', table.getn(missiles) >= 3 and flares >= 1, true)
        T.check('538: no tactical missile reaches the structure beside the defence', hits, 0)
        T.check('538: every missile a flare turned is gone within 3.5 s', late, 0)
        T.clear({ tmd, goal, tml, pw })

        -- asked of a flare directly (flares owned by stand-in structures), with live missiles: a strategic missile
        -- launched by a silo, and one tactical missile from each of four launchers at a structure far from any defence
        local Flare = import('/lua/defaultantiprojectile.lua').Flare
        local owners, flareOf = {}, {}
        for i = 1, 3 do
            owners[i] = at(T, 'uab1101', cx - 20, cz - 10 + 6 * i)
            flareOf[i] = Flare { Owner = owners[i], Radius = 5 }
        end
        local function catch(u, list)
            local w = u:GetWeapon(1)
            local before = w.CreateProjectileAtMuzzle
            w.CreateProjectileAtMuzzle = function(self, muzzle)
                local p = before(self, muzzle)
                if p then table.insert(list, p) end
                return p
            end
            return function() w.CreateProjectileAtMuzzle = before end
        end
        local silo = at(T, 'ueb2305', lx, lz + 20, 3)
        local far = at(T, 'uab1101', cx - 30, cz + 30)
        far:SetMaxHealth(1000000)
        far:SetHealth(far, 1000000)
        local tmls, live, undo = {}, {}, {}
        for i = 1, 4 do
            tmls[i] = at(T, 'ueb2108', lx - 12 + 6 * i, lz - 10, 3)
        end
        local nukes = {}
        WaitTicks(3)
        table.insert(undo, catch(silo, nukes))
        for i = 1, 4 do table.insert(undo, catch(tmls[i], live)) end
        silo:GiveNukeSiloAmmo(1)
        local size = ScenarioInfo.size or { 512, 512 }
        IssueNuke({ silo }, { size[1] - T.origin[1], 0, size[2] - T.origin[3] })
        for i = 1, 4 do
            tmls[i]:GiveTacticalSiloAmmo(1)
            IssueTactical({ tmls[i] }, far)
        end
        T.waitFor(function() return table.getn(nukes) >= 1 and table.getn(live) >= 4 end, 60)
        for _, u in undo do u() end
        local nuke = nukes[1]
        T.check('538: the set-up: a strategic missile and four tactical missiles in flight',
            nuke ~= nil and not nuke:BeenDestroyed() and table.getn(live) >= 4, true)
        if nuke and not nuke:BeenDestroyed() then
            flareOf[1]:OnCollisionCheck(nuke)
            T.check('538: a flare does not turn a strategic missile', nuke:GetTrackingTarget() == owners[1], false)
            nuke:Destroy()
        end
        local n, first = 0, nil
        for i = 1, 4 do
            local m = live[i]
            if m and not m:BeenDestroyed() then
                flareOf[3]:OnCollisionCheck(m)
                if m:GetTrackingTarget() == owners[3] then
                    n = n + 1
                    first = first or m
                end
            end
        end
        T.note('538: of 4 missiles one flare met at once, ' .. n .. ' turned')
        T.check('538: one flare owner holds at most 3 turned missiles', n, 3)
        if first then
            flareOf[2]:OnCollisionCheck(first)
            T.check('538: a turned missile is not turned again', first:GetTrackingTarget() == owners[3], true)
        end
        WaitSeconds(3.5)
        local left = 0
        for i = 1, 4 do
            local m = live[i]
            if m and not m:BeenDestroyed() and m:GetTrackingTarget() == owners[3] then left = left + 1 end
        end
        T.check('538: the turned missiles are gone 3.5 s later', left, 0)
        for _, p in live do if p and not p:BeenDestroyed() then p:Destroy() end end
        for i = 1, 3 do if not flareOf[i]:BeenDestroyed() then flareOf[i]:Destroy() end end
        T.clear(owners)
        T.clear(tmls)
        T.clear({ silo, far })
    end
end
