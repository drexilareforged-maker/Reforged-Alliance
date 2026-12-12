-- Checks of group F's P3 entries, part c: collisions, orders and transports (builder bugs2, fourth shift, 2026-12-11;
-- clean-room sim.md group F). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies
-- as -ThreeArmies (army 2 the ally, army 3 the enemy). The wanted answers are the fixed game's; a Vanilla run shows
-- the original's.
--   F-sim-525: an air superiority fighter lets a strategic bomber's bomb pass; a strategic bomber takes no damage from an
--      allied one (an allied tank still hurts it).
--   F-sim-536: a satellite lets an artillery shell pass.
--   F-sim-537: aircraft (a fighter, an experimental) let a missile defence's interceptor fired at a strategic missile pass.
--      (the three are asked of the units' own collision and damage calls, with shells made for the purpose)
--   F-sim-535: enemy anti-air does not fire at aircraft docked in a carrier, and does once they are launched.
--   F-sim-541: three overcharge orders queued on a commander each fire.
--   F-sim-532: a Cybran commander with its laser, carried and dropped near enemies, fires its laser.
--   F-sim-533: a Seraphim commander picked up while it fires and dropped again lives.
do
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function topUp(T)
        for _, a in { T.army, 2 } do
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
    local spots = { { 60, 0 }, { 0, 60 }, { -60, 0 }, { 0, -60 }, { 40, 40 }, { -40, 40 }, { 40, -40 }, { -40, -40 } }
    local function weaponBy(u, label)
        for i = 1, u:GetWeaponCount() do
            local w = u:GetWeapon(i)
            if w:GetBlueprint().Label == label then return w end
        end
    end

    FixTests['p3c1_collide'] = function(T)
        local cx, cz = dry(T, spots, 10)
        local bomber = at(T, 'uea0304', cx, cz)
        local bomber2 = at(T, 'uea0304', cx + 10, cz, 2)
        local asf = at(T, 'uea0303', cx - 10, cz, 3)
        local tank = at(T, 'uel0201', cx, cz - 10)
        WaitTicks(5)
        -- control first, while nothing else is about: a tank's shell still meets the enemy fighter
        local ts = tank:CreateProjectile(tank:GetWeapon(1):GetBlueprint().ProjectileId, 0, 1, 0, 0, 0, 1)
        ts.ReforgedWeapon = tank:GetWeapon(1)
        T.check('525: control: a tank shell meets an enemy fighter', asf:OnCollisionCheck(ts, tank:GetWeapon(1)) and true or false, true)
        local bomb = bomber:CreateProjectile(bomber:GetWeapon(1):GetBlueprint().ProjectileId, 0, -2, 0, 0, -1, 0)
        bomb.ReforgedWeapon = bomber:GetWeapon(1)
        T.check('525: an enemy fighter lets a strategic bomb pass', asf:OnCollisionCheck(bomb, bomber:GetWeapon(1)) and true or false, false)
        local h0 = bomber2:GetHealth()
        Damage(bomber, bomber2:GetPosition(), bomber2, 100, 'Normal')
        WaitTicks(1)
        T.check('525: a strategic bomber takes no damage from an allied one', bomber2:GetHealth(), h0)
        local h1 = bomber2:GetHealth()
        Damage(tank, bomber2:GetPosition(), bomber2, 100, 'Normal')
        WaitTicks(1)
        T.check('525: control: an allied tank still hurts the strategic bomber', bomber2:GetHealth() < h1, true)
        for _, p in { ts, bomb } do if p and not p:BeenDestroyed() then p:Destroy() end end
        T.clear({ bomber, bomber2, asf, tank })
        -- F-sim-536 and 537: a satellite, a strategic missile in flight (launched by a silo at a far point), a missile
        -- defence's interceptor fired at it, a fighter and an experimental aircraft in the way, a mobile artillery's shell
        local sat = at(T, 'xea0002', cx, cz + 10, 3)
        local smd = at(T, 'ueb4302', cx + 20, cz + 20)
        local silo = at(T, 'ueb2305', cx - 20, cz + 20, 3)
        local fighter = at(T, 'uea0303', cx - 10, cz - 10, 3)
        local czar = at(T, 'uaa0310', cx + 30, cz - 30, 3)
        local gun = at(T, 'uel0103', cx, cz - 20)
        WaitTicks(5)
        local nw = silo:GetWeapon(1)
        local shell = nil
        local nb = nw.CreateProjectileAtMuzzle
        nw.CreateProjectileAtMuzzle = function(self, muzzle)
            local p = nb(self, muzzle)
            if p and not shell then shell = p end
            return p
        end
        silo:GiveNukeSiloAmmo(1)
        local size = ScenarioInfo.size or { 512, 512 }
        IssueNuke({ silo }, { size[1] - T.origin[1], 0, size[2] - T.origin[3] })
        T.waitFor(function() return shell ~= nil end, 40)
        nw.CreateProjectileAtMuzzle = nb
        T.check('537: the set-up: a strategic missile in flight', shell ~= nil and not shell:BeenDestroyed(), true)
        if shell and not shell:BeenDestroyed() then
            local smdw = smd:GetWeapon(1)
            local icp = smd:CreateProjectile(smdw:GetBlueprint().ProjectileId, 0, 5, 0, 0, 1, 0)
            icp.ReforgedWeapon = smdw
            icp.ReforgedTarget = shell
            T.check('537: an experimental aircraft lets an interceptor fired at a strategic missile pass',
                czar:OnCollisionCheck(icp, smdw) and true or false, false)
            T.check('537: a fighter lets an interceptor fired at a strategic missile pass',
                fighter:OnCollisionCheck(icp, smdw) and true or false, false)
            WaitTicks(2)
            T.note('537: the fighter the interceptor touched is ' .. (alive(fighter) and 'alive' or 'dead'))
            if not icp:BeenDestroyed() then icp:Destroy() end
            shell:Destroy()
        end
        local gw = gun:GetWeapon(1)
        local art = gun:CreateProjectile(gw:GetBlueprint().ProjectileId, 0, 2, 0, 0, 1, 0)
        art.ReforgedWeapon = gw
        T.note('536: the artillery shell is there: ' .. tostring(not art:BeenDestroyed()))
        T.check('536: the satellite lets an artillery shell pass', sat:OnCollisionCheck(art, gw) and true or false, false)
        if not art:BeenDestroyed() then art:Destroy() end
        T.clear({ sat, smd, silo, fighter, czar, gun })
    end

    FixTests['p3c2_overcharge'] = function(T)
        local cx, cz = dry(T, spots, 12)
        local cdr = at(T, 'uel0001', cx, cz)
        local tanks = {}
        for i = 1, 3 do
            local t = at(T, 'uel0201', cx + 14, cz - 8 + 6 * (i - 1), 3)
            t:SetMaxHealth(100000)
            t:SetHealth(t, 100000)
            IssueStop({ t })
            t:SetFireState(1)
            table.insert(tanks, t)
        end
        WaitTicks(5)
        local oc = weaponBy(cdr, 'OverCharge')
        local fired = 0
        local before = oc.CreateProjectileAtMuzzle
        oc.CreateProjectileAtMuzzle = function(self, muzzle)
            fired = fired + 1
            return before(self, muzzle)
        end
        cdr:SetFireState(1)
        topUp(T)
        for i = 1, 3 do IssueOverCharge({ cdr }, tanks[i]) end
        T.waitFor(function() topUp(T) return fired >= 3 end, 40)
        oc.CreateProjectileAtMuzzle = before
        T.note('541: overcharge shots from three queued orders: ' .. fired)
        T.check('541: three queued overcharge orders each fire', fired >= 3, true)
        T.clear(tanks)
        T.clear({ cdr })
    end

    FixTests['p3c3_carrier'] = function(T)
        local wx, wz, lx, lz = T.water(6)
        T.check('535: the set-up: deep water near the commander', wx ~= nil, true)
        if not wx then return end
        local carrier = T.spawnAt('uas0303', wx, wz)
        local fighters = {}
        for i = 1, 4 do table.insert(fighters, T.spawnAt('uaa0102', wx + 6 + 2 * i, wz)) end
        WaitTicks(5)
        IssueTransportLoad(fighters, carrier)
        T.waitFor(function()
            for _, f in fighters do if not f:IsUnitState('Attached') then return false end end
            return true
        end, 40)
        local docked = 0
        for _, f in fighters do if f:IsUnitState('Attached') then docked = docked + 1 end end
        T.note('535: fighters docked: ' .. docked)
        T.check('535: the set-up: the fighters are docked', docked, 4)
        local p = carrier:GetPosition()
        -- an enemy cruiser on the water beside the carrier; its anti-air weapon is the one counted
        local aax, aaz = p[1] + 18, p[3]
        for _, o in { { 18, 0 }, { -18, 0 }, { 0, 18 }, { 0, -18 }, { 12, 12 }, { -12, -12 } } do
            if GetSurfaceHeight(p[1] + o[1], p[3] + o[2]) - GetTerrainHeight(p[1] + o[1], p[3] + o[2]) > 3 then
                aax, aaz = p[1] + o[1], p[3] + o[2]
                break
            end
        end
        local aa = T.spawnAt('ues0202', aax, aaz, 3)
        WaitTicks(2)
        local w = nil
        for i = 1, aa:GetWeaponCount() do
            local ww = aa:GetWeapon(i)
            if ww:GetBlueprint().RangeCategory == 'UWRC_AntiAir' then w = ww break end
        end
        T.check('535: the set-up: the cruiser has an anti-air weapon', w ~= nil, true)
        if not w then T.clear(fighters) T.clear({ carrier, aa }) return end
        local shots = 0
        local before = w.CreateProjectileAtMuzzle
        w.CreateProjectileAtMuzzle = function(self, muzzle)
            shots = shots + 1
            return before(self, muzzle)
        end
        local ch0 = carrier:GetHealth()
        WaitSeconds(10)
        T.note(string.format('535: enemy anti-air %.0f from the carrier, 10 s: %d shots; carrier %.0f -> %.0f',
            VDist2(aax, aaz, p[1], p[3]), shots, ch0, carrier:GetHealth()))
        T.check('535: enemy anti-air does not fire at docked aircraft', shots, 0)
        IssueTransportUnload({ carrier }, carrier:GetPosition())
        local s0 = shots
        T.waitFor(function() return shots > s0 end, 20)
        T.check('535: once launched, the aircraft can be fired at', shots > s0, true)
        w.CreateProjectileAtMuzzle = before
        T.clear(fighters)
        T.clear({ carrier, aa })
    end

    -- a commander carried by the UEF tech 3 transport, dropped 30 from where it was picked up (toward `fx`, `fz`)
    local function carry(T, cdr, tr, fx, fz)
        local tb = cdr:GetBlueprint()
        T.note('carry: ' .. tostring(cdr:GetBlueprint().BlueprintId) .. ' transport class '
            .. tostring(tb.Transport and tb.Transport.TransportClass) .. ', the lift ' .. tostring(tr:GetBlueprint().BlueprintId))
        IssueClearCommands({ cdr })
        IssueTransportLoad({ cdr }, tr)
        local function aboard() return table.getn(tr:GetCargo() or {}) > 0 end
        local on = T.waitFor(function() topUp(T) return aboard() end, 60)
        T.note('carry: aboard ' .. tostring(on) .. ', attached ' .. tostring(cdr:IsUnitState('Attached')))
        if not on then return false end
        WaitSeconds(2)
        IssueTransportUnload({ tr }, { fx, GetTerrainHeight(fx, fz), fz })
        return T.waitFor(function() topUp(T) return not aboard() and not cdr:IsUnitState('Attached') end, 60)
    end

    FixTests['p3c4_cybran'] = function(T)
        local cx, cz = dry(T, { { 40, 40 }, { -40, -40 }, { 40, -40 }, { -40, 40 } }, 14)
        local cdr = at(T, 'url0001', cx, cz)
        local tr = at(T, 'xea0306', cx + 10, cz)
        WaitTicks(5)
        local enh = nil
        for _, wb in __blueprints['url0001'].Weapon or {} do
            if wb.Label == 'MLG' then enh = wb.EnabledByEnhancement end
        end
        if enh then cdr:CreateEnhancement(enh) end
        local mlg = weaponBy(cdr, 'MLG')
        T.check('532: the set-up: the commander has its laser (' .. tostring(enh) .. ')', mlg ~= nil, true)
        if not mlg then T.clear({ cdr, tr }) return end
        -- a foe to fire at before the pick-up
        local foe = at(T, 'uel0201', cx + 16, cz + 10, 3)
        foe:SetMaxHealth(1000000) foe:SetHealth(foe, 1000000)
        IssueStop({ foe }) foe:SetFireState(1)
        local lasers = 0
        local before = mlg.CreateProjectileAtMuzzle
        mlg.CreateProjectileAtMuzzle = function(self, muzzle)
            lasers = lasers + 1
            return before(self, muzzle)
        end
        IssueAttack({ cdr }, foe)
        T.waitFor(function() topUp(T) return lasers > 0 end, 20)
        T.note('532: laser shots before the pick-up: ' .. lasers)
        IssueClearCommands({ cdr })
        local dropped = carry(T, cdr, tr, T.origin[1] + cx - 20, T.origin[3] + cz - 20)
        T.check('532: the set-up: carried and dropped', dropped, true)
        local p = cdr:GetPosition()
        local foes = {}
        for i = 1, 3 do
            local f = CreateUnitHPR('uel0201', 3, p[1] + 12, p[2], p[3] - 6 + 6 * (i - 1), 0, 0, 0)
            f:SetMaxHealth(1000000) f:SetHealth(f, 1000000)
            IssueStop({ f }) f:SetFireState(1)
            table.insert(foes, f)
        end
        local l0 = lasers
        T.waitFor(function() topUp(T) return lasers > l0 end, 20)
        T.note('532: laser shots in 20 s after the drop, enemies 12 away: ' .. (lasers - l0))
        T.check('532: dropped near enemies, the laser fires', lasers > l0, true)
        mlg.CreateProjectileAtMuzzle = before
        T.clear(foes)
        T.clear({ foe, cdr, tr })
    end

    FixTests['p3c5_seraphim'] = function(T)
        local cx, cz = dry(T, { { -40, -40 }, { 40, 40 }, { -40, 40 }, { 40, -40 } }, 14)
        local cdr = at(T, 'xsl0001', cx, cz)
        local tr = at(T, 'xea0306', cx + 10, cz)
        local foe = at(T, 'uel0201', cx + 14, cz + 6, 3)
        foe:SetMaxHealth(1000000) foe:SetHealth(foe, 1000000)
        IssueStop({ foe }) foe:SetFireState(1)
        local shots = 0
        local w = cdr:GetWeapon(1)
        local before = w.CreateProjectileAtMuzzle
        w.CreateProjectileAtMuzzle = function(self, muzzle)
            shots = shots + 1
            return before(self, muzzle)
        end
        IssueAttack({ cdr }, foe)
        T.waitFor(function() topUp(T) return shots > 0 end, 20)
        T.note('533: shots before the pick-up: ' .. shots)
        local dropped = carry(T, cdr, tr, T.origin[1] + cx + 20, T.origin[3] + cz - 20)
        T.check('533: the set-up: carried and dropped', dropped, true)
        WaitSeconds(5)
        T.check('533: the Seraphim commander lives after the drop', alive(cdr), true)
        w.CreateProjectileAtMuzzle = before
        T.clear({ foe, cdr, tr })
    end
end
