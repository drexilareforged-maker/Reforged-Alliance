-- Checks of F-sim-538, the Aeon flares (builder bugs2, sixth shift, 2026-12-11; clean-room sim.md group F and
-- clarifications.md, reader R-q1 row 6). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest).
-- Armies as -ThreeArmies (army 3 is the enemy). A Vanilla run shows the original's.
--   p5a1: salvos of tactical missiles (UEF, Cybran, Aeon, Seraphim launchers, 60 to 120 away) at a structure beside an
--         Aeon tactical missile defence: how many reach it, how many a flare turned, how long a turned one lives.
--   p5a2: the same against the Aeon cruiser and the Omen battleship on water (when the map has deep water near).
--   p5a3: the rules, asked of the flares a real defence shell carries, with live missiles: a strategic missile is never
--         turned, an allied missile is never turned, one shell turns at most 3, a turned missile is never turned
--         again, a turned one turns at 120 degrees a second and is gone 10 to 15 ticks later (Reforged).
-- Lines starting "FLARE" in the log follow each missile and flare shell (telemetry, not checks).
do
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function gone(p) return not p or p:BeenDestroyed() end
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
    local function dist(a, b)
        local dx, dy, dz = a[1] - b[1], a[2] - b[2], a[3] - b[3]
        return math.sqrt(dx * dx + dy * dy + dz * dz)
    end
    local function flat(a, b)
        local dx, dz = a[1] - b[1], a[3] - b[3]
        return math.sqrt(dx * dx + dz * dz)
    end
    local function wrapFire(u, list)
        local w = u:GetWeapon(1)
        local before = w.CreateProjectileAtMuzzle
        w.CreateProjectileAtMuzzle = function(self, muzzle)
            local p = before(self, muzzle)
            if p then table.insert(list, { p = p, at = GetGameTick() }) end
            return p
        end
        return function() w.CreateProjectileAtMuzzle = before end
    end
    local function weaponOf(u, label)
        for i = 1, u:GetWeaponCount() do
            local w = u:GetWeapon(i)
            if w:GetBlueprint().Label == label then return w end
        end
    end

    -- Missiles from `launchers` (unit ids, each fires `each`) placed `range` away toward `toward` (default the map's
    -- middle), at `goal` beside the defence `def`; returns fired, turned, hits, late.
    local function salvo(T, tag, def, goal, launchers, range, each, toward)
        local dp = def:GetPosition()
        local size = ScenarioInfo.size or { 512, 512 }
        toward = toward or { size[1] / 2, 0, size[2] / 2 }
        local dx, dz = toward[1] - dp[1], toward[3] - dp[3]
        local l = math.sqrt(dx * dx + dz * dz)
        if l < 1 then dx, dz, l = 1, 0, 1 end
        local ux, uz = dx / l, dz / l
        local hits = 0
        local gb = goal.OnDamage
        goal.OnDamage = function(self, instigator, amount, vector, damageType)
            if amount >= 100 then hits = hits + 1 end
            return gb(self, instigator, amount, vector, damageType)
        end
        local missiles, shells, undo = {}, {}, {}
        local lu = {}
        for i, id in launchers do
            local side = (i - (table.getn(launchers) + 1) / 2) * 8
            local x, z = dp[1] + range * ux - side * uz, dp[3] + range * uz + side * ux
            lu[i] = CreateUnitHPR(id, 3, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            table.insert(undo, wrapFire(lu[i], missiles))
        end
        for i = 1, def:GetWeaponCount() do
            local w = def:GetWeapon(i)
            if w:GetBlueprint().WeaponCategory == 'Defense' then
                local before = w.CreateProjectileAtMuzzle
                w.CreateProjectileAtMuzzle = function(self, muzzle)
                    local p = before(self, muzzle)
                    if p then
                        table.insert(shells, { p = p, at = GetGameTick() })
                        local near, nd = nil, 1e9
                        for _, m in missiles do
                            if not gone(m.p) then
                                local d = dist(m.p:GetPosition(), dp)
                                if d < nd then near, nd = m, d end
                            end
                        end
                        local pp = p:GetPosition()
                        LOG(string.format('FLARE %s shell %d fired beat %d at %.1f up; nearest missile %.1f from the defence, %.1f up (flat %.1f)',
                            tag, table.getn(shells), GetGameTick(), pp[2] - dp[2], nd,
                            near and near.p:GetPosition()[2] - dp[2] or -1, near and flat(near.p:GetPosition(), dp) or -1))
                    end
                    return p
                end
                table.insert(undo, function() w.CreateProjectileAtMuzzle = before end)
            end
        end
        local FlareClass = import('/lua/defaultantiprojectile.lua').Flare
        local asks, askedBefore = 0, FlareClass.OnCollisionCheck
        FlareClass.OnCollisionCheck = function(self, other)
            asks = asks + 1
            local o = self.Owner
            local before = other:GetTrackingTarget()
            local r = askedBefore(self, other)
            if o and not o:BeenDestroyed() and not other:BeenDestroyed() then
                LOG(string.format('FLARE %s ask beat %d: sphere %.0f, missile %.1f from its shell, %.1f from the defence; turned %s',
                    tag, GetGameTick(), self.Radius or -1, dist(other:GetPosition(), o:GetPosition()),
                    dist(other:GetPosition(), dp), tostring(other:GetTrackingTarget() == o and before ~= o)))
            end
            return r
        end
        WaitTicks(5)
        for i = 1, table.getn(lu) do
            lu[i]:GiveTacticalSiloAmmo(each)
            for k = 1, each do IssueTactical({ lu[i] }, goal) end
        end
        local want = table.getn(lu) * each
        for t = 1, 1200 do
            topUp(T)
            local tick = GetGameTick()
            for _, m in missiles do
                if not m.gone then
                    if m.p:BeenDestroyed() then
                        m.gone = tick
                        LOG(string.format('FLARE %s missile gone beat %d at %.1f from the defence, %.1f up%s', tag, tick,
                            m.last and dist(m.last, dp) or -1, m.last and m.last[2] - dp[2] or -1,
                            m.turned and (' (turned at ' .. m.turned .. ')') or ''))
                    else
                        m.last = m.p:GetPosition()
                        if not m.turned then
                            local tt = m.p:GetTrackingTarget()
                            if tt and tt ~= goal then m.turned = tick end
                        end
                    end
                end
            end
            if table.getn(missiles) >= want then
                local open = false
                for _, m in missiles do if not m.gone then open = true end end
                if not open then break end
            end
            WaitTicks(1)
        end
        FlareClass.OnCollisionCheck = askedBefore
        for _, u in undo do u() end
        goal.OnDamage = gb
        local turned, late, slow, lives = 0, 0, 0, {}
        for _, m in missiles do
            if m.turned then
                turned = turned + 1
                local life = (m.gone or GetGameTick()) - m.turned
                table.insert(lives, tostring(life))
                if not m.gone or life > 35 then late = late + 1 end
                if not m.gone or life > 17 then slow = slow + 1 end
            end
        end
        -- (a missile that reaches its goal does several damage calls of 100 or more: the missiles that reached it are
        --  counted, the ones no flare turned and that ended within 20 of it; the calls are only noted)
        local reached, gp = 0, goal:GetPosition()
        for _, m in missiles do
            if m.gone and not m.turned and m.last and dist(m.last, gp) <= 20 then reached = reached + 1 end
        end
        T.note(string.format('538 %s: %d missiles from %.0f away, %d flare shells, %d asks, %d turned (beats from turn to gone: %s), %d reached it (%d damage calls)',
            tag, table.getn(missiles), range, table.getn(shells), asks, turned, table.concat(lives, ' '), reached, hits))
        T.clear(lu)
        return table.getn(missiles), turned, reached, late, slow
    end

    FixTests['p5a1_flare_tmd'] = function(T)
        local cx, cz = dry(T, { { 40, 0 }, { -40, 0 }, { 0, 40 }, { 0, -40 } }, 10)
        local pw = at(T, 'uab1301', cx - 8, cz - 8)
        local runs = {
            { 'uef80', { 'ueb2108' }, 80, 4 },
            { 'uef120', { 'ueb2108' }, 120, 4 },
            { 'uef60', { 'ueb2108' }, 60, 4 },
            { 'cybran80', { 'urb2108' }, 80, 4 },
            { 'aeon80', { 'uab2108' }, 80, 4 },
            { 'seraphim80', { 'xsb2108' }, 80, 4 },
            { 'mixed100', { 'ueb2108', 'urb2108', 'uab2108', 'xsb2108' }, 100, 1 },
        }
        local allFired, allHits, allTurned, allLate, allSlow = 0, 0, 0, 0, 0
        for _, r in runs do
            local tmd = at(T, 'uab4201', cx, cz)
            local goal = at(T, 'uab1101', cx + 4, cz)
            goal:SetMaxHealth(1000000)
            goal:SetHealth(goal, 1000000)
            local fired, turned, hits, late, slow = salvo(T, r[1], tmd, goal, r[2], r[3], r[4])
            allFired, allHits, allTurned, allLate = allFired + fired, allHits + hits, allTurned + turned, allLate + late
            allSlow = allSlow + slow
            T.clear({ tmd, goal })
            WaitTicks(5)
        end
        T.note(string.format('538 defence: %d missiles, %d hits on the structure, %d turned, %d turned ones late', allFired, allHits, allTurned, allLate))
        T.check('538: the set-up: missiles fired', allFired >= 20, true)
        T.check('538: at most 1 in 4 missiles reaches the structure beside the defence', allHits * 4 <= allFired, true)
        T.check('538: every missile a flare turned is gone within 3.5 s', allLate, 0)
        if T.reforged then
            -- (shot down 10 to 15 ticks after the turn, or sooner on the shell; +2 for the beats of the count)
            T.check('538: every missile a flare turned is gone within 17 beats', allSlow, 0)
        end
        T.clear({ pw })
    end

    FixTests['p5a2_flare_ships'] = function(T)
        local wx, wz = T.water(6)
        if not wx then
            T.note('538 ships: no deep water near, skipped')
            return
        end
        local allFired, allHits, allLate = 0, 0, 0
        for _, id in { 'uas0202', 'uas0302' } do
            local ship = T.spawnAt(id, wx, wz)
            ship:SetMaxHealth(1000000)
            ship:SetHealth(ship, 1000000)
            for i = 1, ship:GetWeaponCount() do
                local w = ship:GetWeapon(i)
                if w:GetBlueprint().WeaponCategory ~= 'Defense' then w:SetWeaponEnabled(false) end
            end
            WaitTicks(10)
            -- (the launchers toward the commander, on land)
            local fired, turned, hits, late = salvo(T, id, ship, ship, { 'ueb2108', 'urb2108' }, 80, 2, T.origin)
            allFired, allHits, allLate = allFired + fired, allHits + hits, allLate + late
            T.clear({ ship })
            WaitTicks(5)
        end
        T.note(string.format('538 ships: %d missiles, %d hits', allFired, allHits))
        T.check('538: ships: at most 1 in 4 missiles reaches the ship', allHits * 4 <= allFired, true)
        T.check('538: ships: every missile a flare turned is gone within 3.5 s', allLate, 0)
    end

    FixTests['p5a3_flare_rules'] = function(T)
        local cx, cz = dry(T, { { -40, 0 }, { 40, 0 }, { 0, -40 }, { 0, 40 } }, 10)
        local ox, oz = math.floor(T.origin[1]), math.floor(T.origin[3])
        -- live missiles, fired by launchers at a far structure: an enemy strategic missile first (it climbs for some
        -- seconds), then four enemy tactical missiles and one allied (each caught as its class makes it)
        local TAC = '/projectiles/TIFMissileCruise01/TIFMissileCruise01_script.lua'
        local NUKE = '/projectiles/TIFMissileNuke01/TIFMissileNuke01_script.lua'
        local function catchClass(path, list)
            local C = import(path).TypeClass
            local oc = C.OnCreate
            C.OnCreate = function(self, inWater)
                oc(self, inWater)
                table.insert(list, { p = self })
            end
            return function() C.OnCreate = oc end
        end
        local hx, hz = math.floor(cx / 2), math.floor(cz / 2)
        local far = at(T, 'uab1101', -cx, -cz, 3)
        local farMine = at(T, 'uab1101', -cx, -cz + 8)
        far:SetCanTakeDamage(false)
        farMine:SetCanTakeDamage(false)
        local enemies = {}
        for i = 1, 4 do enemies[i] = at(T, 'ueb2108', hx - 12 + 5 * i, hz, 3) end
        local friend = at(T, 'ueb2108', hx + 14, hz, 2)
        local silo = at(T, 'ueb2305', hx, hz + 14, 3)
        WaitTicks(3)
        local tacs, nukes = {}, {}
        local undoT, undoN = catchClass(TAC, tacs), catchClass(NUKE, nukes)
        silo:GiveNukeSiloAmmo(1)
        local size = ScenarioInfo.size or { 512, 512 }
        IssueNuke({ silo }, { size[1] - T.origin[1], 0, size[2] - T.origin[3] })
        T.waitFor(function() return table.getn(nukes) >= 1 end, 40)
        for i = 1, 4 do
            enemies[i]:GiveTacticalSiloAmmo(1)
            IssueTactical({ enemies[i] }, farMine)
        end
        friend:GiveTacticalSiloAmmo(1)
        IssueTactical({ friend }, far)
        local live, mine = {}, {}
        T.waitFor(function()
            live, mine = {}, {}
            for _, m in tacs do
                if not gone(m.p) then
                    if m.p:GetArmy() == 3 then table.insert(live, m) else table.insert(mine, m) end
                end
            end
            return table.getn(live) >= 4 and table.getn(mine) >= 1
        end, 30)
        undoT()
        undoN()
        local nk = nukes[1] and nukes[1].p
        T.note(string.format('538 rules: in flight %d strategic, %d enemy tactical, %d allied tactical',
            (nk and not gone(nk)) and 1 or 0, table.getn(live), table.getn(mine)))
        T.check('538: the set-up: a strategic missile and five tactical missiles in flight',
            nk ~= nil and not gone(nk) and table.getn(live) >= 4 and table.getn(mine) >= 1, true)
        -- a real defence shell (made by an Aeon defence of army 1 30 above it; its spheres made by the shell)
        local tmd = at(T, 'uab4201', cx + 30, cz + 30)
        local shells = {}
        local un = wrapFire(tmd, shells)
        local w = tmd:GetWeapon(1)
        local shell
        local Flare = import('/lua/defaultantiprojectile.lua').Flare
        if T.reforged then
            shell = tmd:CreateProjectile('/projectiles/AIMAntiMissile01/AIMAntiMissile01_proj.bp', 0, 30, 0, 0, 1, 0)
        end
        un()
        local spheres = {}
        for _, e in (shell and shell.ReforgedFlares) or {} do table.insert(spheres, e) end
        if not T.reforged then
            -- (the original's shell carries no flare of its own; a flare made as its weapon makes one)
            shell = tmd:CreateProjectile('/projectiles/AIMAntiMissile01/AIMAntiMissile01_proj.bp', 0, 30, 0, 0, 1, 0)
            spheres = { Flare { Owner = shell, Radius = 15 } }
        end
        local radii = {}
        for _, s in spheres do table.insert(radii, tostring(s.Radius)) end
        table.sort(radii)
        T.note('538 rules: the shell carries flare spheres of radius ' .. table.concat(radii, ', '))
        if T.reforged then
            T.check('538: the shell carries spheres of radius 13, 18 and 23', table.concat(radii, ','), '13,18,23')
        end
        local sphere = spheres[1]
        if not sphere or gone(shell) then return end
        local nuke = nukes[1] and nukes[1].p
        if nuke and not gone(nuke) then
            sphere:OnCollisionCheck(nuke)
            T.check('538: a flare does not turn a strategic missile', nuke:GetTrackingTarget() == shell, false)
            nuke:Destroy()
        end
        local m0 = mine[1] and mine[1].p
        if m0 and not gone(m0) then
            sphere:OnCollisionCheck(m0)
            T.check('538: a flare does not turn an allied missile', m0:GetTrackingTarget() == shell, false)
        end
        local n, first, turnedAt = 0, nil, GetGameTick()
        for i = 1, 4 do
            local m = live[i] and live[i].p
            if m and not gone(m) then
                spheres[math.mod(i - 1, table.getn(spheres)) + 1]:OnCollisionCheck(m)
                if m:GetTrackingTarget() == shell then
                    n = n + 1
                    first = first or m
                end
            end
        end
        T.note('538 rules: of 4 enemy missiles one shell\'s flares met, ' .. n .. ' turned')
        T.check('538: one flare shell turns at most 3 missiles', n, 3)
        if first then
            local other = tmd:CreateProjectile('/projectiles/AIMAntiMissile01/AIMAntiMissile01_proj.bp', 5, 30, 0, 0, 1, 0)
            local f2 = other and ((other.ReforgedFlares or {})[1] or Flare { Owner = other, Radius = 15 })
            if f2 then
                f2:OnCollisionCheck(first)
                T.check('538: a turned missile is not turned again', first:GetTrackingTarget() == shell, true)
            end
            if other and not gone(other) then other:Destroy() end
        end
        -- how long the turned ones live (the shell held, so that they cannot meet it)
        local goneAt = {}
        for t = 1, 40 do
            for i = 1, 4 do
                local m = live[i] and live[i].p
                if m and not goneAt[i] and m:BeenDestroyed() then goneAt[i] = GetGameTick() - turnedAt end
            end
            WaitTicks(1)
        end
        local lives, early, late = {}, 0, 0
        for i = 1, 4 do
            if goneAt[i] then table.insert(lives, tostring(goneAt[i])) end
        end
        T.note('538 rules: beats from the turn to gone: ' .. table.concat(lives, ' '))
        if T.reforged then
            local within = 0
            for _, b in lives do
                local v = tonumber(b)
                if v >= 10 and v <= 16 then within = within + 1 end
            end
            T.check('538: the turned missiles are gone 1.0 to 1.5 s after the turn', within, n)
        end
        for _, m in live do if not gone(m.p) then m.p:Destroy() end end
        for _, m in mine do if not gone(m.p) then m.p:Destroy() end end
        if not gone(shell) then shell:Destroy() end
        if nk and not gone(nk) then nk:Destroy() end
        T.clear(enemies)
        T.clear({ friend, silo, tmd, far, farMine })
    end
end
