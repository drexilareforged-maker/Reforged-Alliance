-- Checks of group F's P3 entries, seventh shift part a: weapons (builder bugs2, 2026-12-11; clean-room sim.md group
-- F). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as -ThreeArmies (army 2
-- the ally, army 3 the enemy). The wanted answers are the fixed game's; a Vanilla run shows the original's.
--   F-sim-597: an enemy interceptor sent at a UEF commander's drone shoots it.
--   F-sim-607: artillery shells landing on dry land never enter the water.
--   F-sim-611: a walking Galactic Colossus does not keep a target that lies behind it.
--   F-sim-612: the Seraphim torpedo bomber's torpedo splits into 3 at the water, each a third of the damage.
--   F-sim-617: Stop orders given again and again do not make a weapon fire faster than its rate of fire.
--   F-sim-706: damage over time: N pulses over T, the first at once (the impact), the last T after (the pulse thread
--              of the weapons-dot package, F-sim-346).
--   F-sim-707: a missile whose launcher is gone deals its damage as itself.
--   F-sim-711: one stored missile, two launch orders: one missile, the count 0.
--   F-sim-712: the Absolver's shield damage is dealt first, only to a shield that is up.
--   F-sim-738: a given unit's weapons its scripts keep off stay off (the Seraphim support commander's missile, the
--              Megalith's hack-peg launcher).
--   F-sim-739: killing an allied unit gives no veterancy.
do
    local function gone(u) return not u or u.Dead or u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function topUp()
        for _, a in { 1, 2, 3 } do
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
    local function tough(u, h)
        u:SetMaxHealth(h or 1000000)
        u:SetHealth(u, h or 1000000)
    end
    local function hold(u)
        IssueStop({ u })
        u:SetFireState(1)
    end
    -- counts the shells a weapon makes (and hands each to `each`)
    local function countShells(w, each)
        local n = { count = 0 }
        local before = w.CreateProjectileAtMuzzle
        w.CreateProjectileAtMuzzle = function(self, muzzle)
            local p = before(self, muzzle)
            n.count = n.count + 1
            if p and each then each(p) end
            return p
        end
        return n
    end

    FixTests['p7a01_land'] = function(T)
        local cx, cz = dry(T, { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 } }, 40)
        local gun = at(T, 'uab2303', cx - 35, cz)
        WaitTicks(5)
        local enter, impacts = 0, {}
        countShells(gun:GetWeapon(1), function(p)
            p.OnEnterWater = function(self) enter = enter + 1 end
            local oi = p.OnImpact
            p.OnImpact = function(self, tt, te)
                impacts[tt] = (impacts[tt] or 0) + 1
                return oi(self, tt, te)
            end
        end)
        local ox, oz = math.floor(T.origin[1]), math.floor(T.origin[3])
        IssueAttack({ gun }, { ox + cx + 30, GetTerrainHeight(ox + cx + 30, oz + cz), oz + cz })
        WaitSeconds(20)
        local list = {}
        for k, v in impacts do table.insert(list, k .. ' ' .. v) end
        T.note('607: impacts on dry land: ' .. table.concat(list, ', ') .. '; water entries ' .. enter)
        T.check('607: the set-up: shells landed', next(impacts) ~= nil, true)
        T.check('607: shells landing on dry land never enter the water', enter, 0)
        T.clear({ gun })
    end

    FixTests['p7a02_colossus'] = function(T)
        local cx, cz = dry(T, { { -60, -60 }, { -60, 60 }, { 60, -60 }, { 60, 60 } }, 40)
        local col = at(T, 'ual0401', cx, cz - 50)
        tough(col)
        WaitTicks(5)
        -- the claws off: they would take the near enemy (Reforged's claws hold it at the arm)
        col:SetWeaponEnabledByLabel('RightArmTractor', false)
        col:SetWeaponEnabledByLabel('LeftArmTractor', false)
        -- one enemy beside the Colossus's path, one farther along it: once the Colossus has passed the first, the
        -- second lies ahead of it within its main weapon's reach
        local near = at(T, 'uel0303', cx + 6, cz - 20, 3)
        tough(near)
        near:SetImmobile(true)
        hold(near)
        local far = at(T, 'uel0303', cx - 6, cz + 15, 3)
        tough(far)
        far:SetImmobile(true)
        hold(far)
        WaitSeconds(4)
        local w = col:GetWeaponByLabel('EyeWeapon')
        local reach = w and w:GetBlueprint().MaxRadius or 40
        local ox, oz = math.floor(T.origin[1]), math.floor(T.origin[3])
        IssueMove({ col }, { ox + cx, 0, oz + cz + 70 })
        local behindTicks, behindRun, worst, moved, aimed, nearBehind, both = 0, 0, 0, 0, 0, 0, 0
        for i = 1, 300 do
            WaitTicks(1)
            if gone(col) then break end
            local vx, vy, vz = col:GetVelocity()
            local moving = math.abs(vx) + math.abs(vz) > 0.001
            local t = w and w:GetCurrentTarget()
            local p = col:GetPosition()
            if moving then moved = moved + 1 end
            if t then aimed = aimed + 1 end
            local function lies(u)  -- 1 ahead within reach, -1 behind within reach, 0 out of reach
                local q = u:GetPosition()
                local dx, dz = q[1] - p[1], q[3] - p[3]
                if dx * dx + dz * dz > reach * reach then return 0 end
                return dx * vx + dz * vz < 0 and -1 or 1
            end
            local ahead = moving and lies(far) == 1
            if moving and lies(near) == -1 then
                nearBehind = nearBehind + 1
                if ahead then both = both + 1 end
            end
            if ahead and t and not (t.BeenDestroyed and t:BeenDestroyed()) then
                local q = t:GetPosition()
                if (q[1] - p[1]) * vx + (q[3] - p[3]) * vz < 0 then
                    behindTicks = behindTicks + 1
                    behindRun = behindRun + 1
                    if behindRun > worst then worst = behindRun end
                else
                    behindRun = 0
                end
            else
                behindRun = 0
            end
        end
        T.note(string.format('611: the Colossus moved %d ticks (watch thread %s); its main weapon (reach %s) had a target %d ticks; the near enemy lay behind it within reach for %d ticks, %d of them with the other ahead within reach; then the weapon held a target behind it for %d ticks, at most %d in a row',
            moved, tostring(col.ReforgedBehindWatch ~= nil), tostring(reach), aimed, nearBehind, both, behindTicks, worst))
        T.check('611: the set-up: the Colossus walked', moved > 50, true)
        T.check('611: the set-up: an enemy behind and one ahead, both within reach', both > 10, true)
        -- (its watch looks every 3 ticks; the engine may take the one behind again in between)
        T.check('611: a walking Colossus drops a target behind it (an enemy ahead within reach): at most 15 ticks in a row', worst <= 15, true)
        T.clear({ col, near, far })
    end

    FixTests['p7a03_torpedo'] = function(T)
        local wx, wz = T.water(8)
        if not wx then
            T.note('612: no deep water near the commander: not run')
            return
        end
        local sub = T.spawnAt('uas0203', wx, wz, 3)
        tough(sub)
        hold(sub)
        sub:SetImmobile(true)
        local bomber = T.spawnAt('xsa0204', wx - 60, wz)
        WaitTicks(5)
        local children, drops, split = 0, {}, {}
        local h = sub:GetHealth()
        countShells(bomber:GetWeaponByLabel('Bomb'), function(p)
            local ccp = p.CreateChildProjectile
            p.CreateChildProjectile = function(self, b)
                local c = ccp(self, b)
                children = children + 1
                if self.TestWater and not self.TestSplit then
                    self.TestSplit = true
                    table.insert(split, GetGameTick() - self.TestWater)
                end
                return c
            end
            local enter = p.OnEnterWater
            p.OnEnterWater = function(self)
                self.TestWater = GetGameTick()
                return enter(self)
            end
        end)
        -- each hit on the submarine, one by one
        local onDamage = sub.OnDamage
        sub.OnDamage = function(self, instigator, amount, vector, kind)
            table.insert(drops, string.format('%.0f', amount))
            return onDamage(self, instigator, amount, vector, kind)
        end
        IssueAttack({ bomber }, sub)
        for i = 1, 300 do
            WaitTicks(1)
            topUp()
            if table.getn(drops) >= 9 then break end
        end
        local big = 0
        for _, d in drops do if tonumber(d) > 200 then big = big + 1 end end
        local dmg = 0
        for _, wb in __blueprints['xsa0204'].Weapon or {} do if wb.Label == 'Bomb' then dmg = wb.Damage or 0 end end
        local late = 0
        local list = {}
        for _, t in split do
            table.insert(list, tostring(t))
            if t > late then late = t end
        end
        T.note(string.format('612: torpedo damage %s; children made %d; split (ticks after entering the water) %s; each hit on the submarine: %s',
            tostring(dmg), children, table.concat(list, ' '), table.concat(drops, ' ')))
        T.check('612: the set-up: the submarine was hit', table.getn(drops) > 0, true)
        T.check('612: the torpedo splits as it enters the water (within a tick)', table.getn(split) > 0 and late <= 1, true)
        T.check('612: no hit of the whole torpedo (each split torpedo a third)', big, 0)
        T.clear({ sub, bomber })
    end

    FixTests['p7a04_stopspam'] = function(T)
        local cx, cz = dry(T, { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 } }, 20)
        local gun = at(T, 'uel0201', cx - 8, cz)
        local tgt = at(T, 'uel0201', cx + 8, cz, 3)
        tough(tgt)
        hold(tgt)
        tgt:SetImmobile(true)
        WaitTicks(5)
        local w = gun:GetWeapon(1)
        local rof = w:GetBlueprint().RateOfFire or 1
        local n = countShells(w)
        for i = 1, 150 do
            IssueStop({ gun })
            IssueAttack({ gun }, tgt)
            WaitTicks(2)
        end
        local most = math.floor(30 * rof) + 1
        T.note(string.format('617: 30 s of Stop and Attack every 2 ticks: %d shells (rate of fire %s: at most %d)', n.count,
            tostring(rof), most))
        T.check('617: the set-up: it fired', n.count > 0, true)
        T.check('617: Stop orders do not make it fire faster than its rate of fire', n.count <= most, true)
        T.clear({ gun, tgt })
    end

    FixTests['p7a05_dot'] = function(T)
        local DD = import('/lua/sim/defaultdamage.lua')
        local cx, cz = dry(T, { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 } }, 10)
        local u = at(T, 'ueb1301', cx, cz, 3)
        tough(u)
        WaitTicks(2)
        local ticks, t0 = {}, GetGameTick()
        local ob = u.OnDamage
        u.OnDamage = function(self, inst, amount, vec, dt)
            table.insert(ticks, tostring(GetGameTick() - t0))
            return ob(self, inst, amount, vec, dt)
        end
        -- (a 5-pulse, 4 s damage over time: the impact's own hit is the first pulse; the thread is handed the 4 after
        -- it, 4 / 4 s apart, as the Reforged shell's impact starts it)
        ForkThread(DD.AreaDoTThread, nil, u:GetPosition(), 4, 1, 2, 10, 'Normal', false)
        WaitSeconds(6)
        local area = table.concat(ticks, ' ')
        ticks, t0 = {}, GetGameTick()
        ForkThread(DD.UnitDoTThread, nil, u, 4, 1, 10, 'Normal', false)
        WaitSeconds(6)
        local unit = table.concat(ticks, ' ')
        u.OnDamage = ob
        T.note('706: the 4 pulses after the impact, 1 s apart: area at ticks ' .. area .. '; on a unit at ticks ' .. unit)
        -- (the area pulses on this structure are a note only: some runs of either mode see fewer of them)
        T.check('706: damage over time on a unit: each later pulse waits first, the last 4 s after the impact', unit, '10 20 30 40')
        T.clear({ u })
    end

    FixTests['p7a06_instigator'] = function(T)
        local cx, cz = dry(T, { { -60, -60 }, { 60, -60 }, { -60, 60 }, { 60, 60 } }, 10)
        local tml = at(T, 'ueb2108', cx, cz)
        local tgt = at(T, 'ueb1301', cx + 120, cz, 3)
        tough(tgt)
        WaitTicks(5)
        topUp()
        tml:GiveTacticalSiloAmmo(1)
        local fired = countShells(tml:GetWeapon(1))
        local inst, errs = nil, 0
        local ob = tgt.OnDamage
        tgt.OnDamage = function(self, i, amount, vec, dt)
            if not inst then inst = i or false end
            return ob(self, i, amount, vec, dt)
        end
        IssueTactical({ tml }, tgt)
        T.waitFor(function() return fired.count > 0 end, 20)
        WaitTicks(2)
        tml:Destroy()
        T.waitFor(function() return inst ~= nil end, 30)
        local kind = 'nothing'
        if inst then
            if inst.GetUnitId then
                kind = 'the unit ' .. inst:GetUnitId() .. ((inst:BeenDestroyed() and ' (destroyed)') or '')
            elseif inst.GetBlueprint then
                kind = 'a shell'
            end
        end
        T.note('707: the missile was fired (' .. fired.count .. '), the launcher destroyed; the damage came from ' .. kind)
        T.check('707: the set-up: the missile struck', inst ~= nil and inst ~= false, true)
        T.check('707: a missile whose launcher is gone deals its damage as itself', kind, 'a shell')
        T.clear({ tgt })
    end

    FixTests['p7a07_counted'] = function(T)
        local cx, cz = dry(T, { { -60, -60 }, { 60, -60 }, { -60, 60 }, { 60, 60 } }, 10)
        local tml = at(T, 'ueb2108', cx, cz)
        local tgt = at(T, 'ueb1301', cx + 120, cz, 3)
        tough(tgt)
        WaitTicks(5)
        tml:GiveTacticalSiloAmmo(1)
        local fired = countShells(tml:GetWeapon(1))
        IssueTactical({ tml }, tgt)
        WaitTicks(1)
        IssueTactical({ tml }, tgt)
        WaitSeconds(12)
        local left = tml:GetTacticalSiloAmmoCount()
        T.note('711: one stored missile, two launch orders a tick apart: ' .. fired.count .. ' missile(s), the count ' .. left)
        T.check('711: one stored missile launches one missile', fired.count, 1)
        T.check('711: the count never goes below zero', left, 0)
        T.clear({ tml, tgt })
    end

    FixTests['p7a08_absolver'] = function(T)
        local cx, cz = dry(T, { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 } }, 20)
        local gen = at(T, 'ueb4202', cx + 20, cz, 3)
        WaitSeconds(3)
        local s = gen.MyShield
        if not s then
            T.check('712: the set-up: the generator has its shield', false, true)
            T.clear({ gen })
            return
        end
        local gun = at(T, 'dal0310', cx - 30, cz)
        WaitTicks(5)
        local w = gun:GetWeapon(1)
        local bp = w:GetBlueprint()
        local data = bp.DamageToShields or 0
        -- one shot onto a shield holding less than the shot's shield damage: the shield damage first breaks it, the
        -- shot's own damage goes on to the generator
        s:SetHealth(s, math.max(1, math.floor(data / 2)))
        local gh = gen:GetHealth()
        local n = countShells(w)
        IssueAttack({ gun }, gen)
        T.waitFor(function() return n.count >= 1 end, 20)
        IssueStop({ gun })
        gun:SetFireState(1)
        WaitSeconds(4)
        local hit = gh - gen:GetHealth()
        local up = s:IsOn() and s:GetHealth() > 0
        T.note(string.format('712: shield damage %s, damage %s; a shield of %d: the generator lost %.0f, the shield is %s',
            tostring(data), tostring(bp.Damage), math.floor(data / 2), hit, up and 'up' or 'down'))
        T.check('712: the shield damage breaks a weak shield first and the shot goes on to the generator', hit > 0, true)
        T.clear({ gun, gen })
    end

    FixTests['p7a09_transfer'] = function(T)
        local SU = import('/lua/SimUtils.lua')
        local cx, cz = dry(T, { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 } }, 30)
        local function shotsAfterGift(id, label, dist)
            local u = at(T, id, cx, cz)
            WaitSeconds(2)
            local new = SU.TransferUnitsOwnership({ u }, 2)
            local n = new and new[1]
            if not n or gone(n) then return nil end
            local w = n:GetWeaponByLabel(label)
            if not w then return nil end
            local c = countShells(w)
            local tgt = at(T, 'ueb1301', cx + dist, cz, 3)
            tough(tgt)
            WaitSeconds(15)
            T.clear({ n, tgt })
            WaitTicks(2)
            return c.count
        end
        local sacu = shotsAfterGift('xsl0301', 'Missile', 40)
        local mega = shotsAfterGift('xrl0403', 'HackPegLauncher', 25)
        T.note('738: shells in 15 s after a gift: the plain Seraphim support commander\'s missile ' .. tostring(sacu) ..
            ', the Megalith\'s hack-peg launcher ' .. tostring(mega))
        T.check('738: a given plain support commander fires no missile', sacu, 0)
        T.check('738: a given Megalith fires no hack peg', mega, 0)
    end

    FixTests['p7a10_vet'] = function(T)
        local cx, cz = dry(T, { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 } }, 20)
        local killer = at(T, 'uel0303', cx, cz)
        WaitTicks(5)
        local function killWith(who, id)
            local v = at(T, id, cx + 10, cz, who)
            WaitTicks(2)
            Damage(killer, v:GetPosition(), v, v:GetMaxHealth() * 4, 'Normal')
            WaitTicks(5)
            if not gone(v) then v:Destroy() end
        end
        killWith(2, 'ual0401')
        killWith(T.army, 'ual0401')
        WaitTicks(5)
        local own = killer.VeteranLevel or 0
        local mass = killer.ReforgedVetMass or 0
        killWith(3, 'ual0401')
        WaitTicks(5)
        local enemy = killer.VeteranLevel or 0
        T.note(string.format('739: after killing an allied and an own Colossus: level %d (veterancy mass %s); after an enemy one: level %d',
            own, tostring(mass), enemy))
        T.check('739: killing allied and own units gives no veterancy', own, 0)
        T.check('739: the control: killing an enemy one does', enemy > 0, true)
        T.clear({ killer })
    end

    FixTests['p7a11_drone'] = function(T)
        local cdr = ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]
        if not cdr or not cdr:GetBlueprint().Enhancements or not cdr:GetBlueprint().Enhancements.LeftPod then
            T.note('597: the commander has no drone enhancement (not UEF): not run')
            return
        end
        cdr:CreateEnhancement('LeftPod')
        WaitSeconds(2)
        local drone = nil
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories.uea0001, false) do drone = u end
        if not drone then
            T.check('597: the set-up: the drone is out', false, true)
            return
        end
        tough(drone)
        local hits, from = 0, {}
        local onDamage = drone.OnDamage
        drone.OnDamage = function(self, instigator, amount, vector, kind)
            hits = hits + 1
            local id = instigator and instigator.GetUnitId and instigator:GetUnitId() or tostring(kind)
            from[id] = (from[id] or 0) + amount
            return onDamage(self, instigator, amount, vector, kind)
        end
        local function dealt()
            local list = {}
            for k, v in from do table.insert(list, k .. ' ' .. math.floor(v)) end
            return table.concat(list, ', ')
        end
        local p = drone:GetPosition()
        local fighter = CreateUnitHPR('ura0102', 3, p[1] + 50, p[2] + 20, p[3], 0, 0, 0)
        local shells = countShells(fighter:GetWeapon(1))
        WaitTicks(5)
        local h = drone:GetHealth()
        IssueAttack({ fighter }, drone)
        local aimed, nearest = 0, 9999
        for i = 1, 150 do
            WaitTicks(1)
            if gone(drone) or gone(fighter) then break end
            local w = fighter:GetWeapon(1)
            if w and w:GetCurrentTarget() == drone then aimed = aimed + 1 end
            local a, b = fighter:GetPosition(), drone:GetPosition()
            local d = VDist3(a, b)
            if d < nearest then nearest = d end
        end
        local lost = h - drone:GetHealth()
        local q = drone:GetPosition()
        T.note(string.format('597: an enemy interceptor sent at the drone: the drone lost %.0f in 15 s (%d hits: %s); the interceptor fired %d shells, its weapon on the drone %d ticks, it came within %.1f; the drone %.1f over the ground',
            lost, hits, dealt(), shells.count, aimed, nearest, q[2] - GetTerrainHeight(q[1], q[3])))
        T.check('597: an interceptor shoots a UEF commander\'s drone', lost > 0, true)
        T.clear({ fighter })
        -- ground anti-air (the collision half, the balance's lower box): a note only
        hits, from = 0, {}
        local x, z = q[1] + 15, q[3]
        local aa = CreateUnitHPR('url0104', 3, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        WaitTicks(5)
        h = drone:GetHealth()
        IssueAttack({ aa }, drone)
        WaitSeconds(10)
        T.note(string.format('597: an enemy mobile anti-air gun at the drone: the drone lost %.0f in 10 s (%d hits: %s)',
            h - drone:GetHealth(), hits, dealt()))
        T.clear({ aa, drone })
    end
end
