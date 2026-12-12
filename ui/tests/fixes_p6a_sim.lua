-- Checks of group F's P3 entries, sixth shift part a: weapons (builder bugs2, 2026-12-11; clean-room sim.md group F,
-- clarifications.md reader R-q1 rows 2-5). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1
-- -SimTest). Armies as -ThreeArmies (army 3 is the enemy). A Vanilla run shows the original's.
--   F-sim-543: the damage a shell of the Aeon tech 2 artillery and of the Seraphim and UEF tech 1 mobile artillery deals
--              to a big target, hit by hit: the Seraphim and UEF shells deal none themselves and split into 5
--              fragments that each deal the shell's damage once (at most 5 hits a shell); the Aeon shell deals its
--              damage in 5 pulses (impact + 4) at most.
--   F-sim-583: the Seraphim quantum gateway sends a unit out by the exit nearest its rally point: three sides, three
--              exits (Reforged; the original has one).
--   F-sim-544: a Seraphim destroyer ordered to attack a submarine fires whole torpedo salvos.
--   F-sim-545: an artillery shell landing in a grove fells the trees within 0.75 x its splash radius (Reforged).
--   F-sim-597/598/599: the drones' collision offset, the missing categories, the support commander's splash
--              enhancement (blueprint facts, Reforged).
--   F-sim-600: a gun given to an ally just after it fired waits one full reload before it fires again (Reforged).
do
    local function gone(u) return not u or u.Dead or u:BeenDestroyed() end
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

    -- shots of `id` at a big enemy structure `range` away; every damage event the structure takes is logged with
    -- the shell it came from (the shell itself, or its fragment); returns the most hits one shell dealt, the shells
    -- fired, and the damage per shell over the blueprint's damage
    local function shots(T, id, range, want)
        local cx, cz = dry(T, { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 } }, 20)
        local gun = at(T, id, cx - range / 2, cz)
        local tgt = at(T, 'ueb1301', cx + range / 2, cz, 3)
        tgt:SetMaxHealth(1000000)
        tgt:SetHealth(tgt, 1000000)
        WaitTicks(5)
        local w = gun:GetWeapon(1)
        local bp = w:GetBlueprint()
        local shells, byShell, events = 0, {}, {}
        -- the shell (number) whose impact is being dealt now: the shell's and its fragments' OnImpact are wrapped
        local cur, last = nil, nil
        local function tag(p, n, kind)
            local oi = p.OnImpact
            p.OnImpact = function(self, tt, te)
                local was = cur
                cur = n
                byShell[n][kind] = byShell[n][kind] + 1
                local r = oi(self, tt, te)
                cur = was
                return r
            end
        end
        local before = w.CreateProjectileAtMuzzle
        w.CreateProjectileAtMuzzle = function(self, muzzle)
            local p = before(self, muzzle)
            -- (a weapon class may not hand the shell back: counted, its hits not told apart)
            shells = shells + 1
            local n = shells
            byShell[n] = { hits = 0, dealt = 0, shell = 0, frag = 0 }
            if p then
                tag(p, n, 'shell')
                local ccp = p.CreateChildProjectile
                p.CreateChildProjectile = function(self, b)
                    local c = ccp(self, b)
                    if c then tag(c, n, 'frag') end
                    return c
                end
            end
            return p
        end
        local tb = tgt.OnDamage
        tgt.OnDamage = function(self, instigator, amount, vector, damageType)
            -- (a damage-over-time pulse comes later from its own thread: counted for the shell that struck last)
            local n = cur or last
            if cur then last = cur end
            table.insert(events, string.format('%s%s:%.0f', tostring(n or '?'), cur and '' or '~', amount))
            if n and byShell[n] then
                byShell[n].hits = byShell[n].hits + 1
                byShell[n].dealt = byShell[n].dealt + amount
            end
            return tb(self, instigator, amount, vector, damageType)
        end
        local h0 = tgt:GetHealth()
        IssueAttack({ gun }, tgt)
        T.waitFor(function() topUp(T) return shells >= want end, 60)
        IssueStop({ gun })
        gun:SetFireState(1)
        WaitSeconds(5)
        w.CreateProjectileAtMuzzle = before
        tgt.OnDamage = tb
        local lost = h0 - tgt:GetHealth()
        local most, per = 0, {}
        for i = 1, shells do
            most = math.max(most, byShell[i].hits)
            table.insert(per, string.format('%d hits %.0f (%d impact, %d fragments)', byShell[i].hits, byShell[i].dealt,
                byShell[i].shell, byShell[i].frag))
        end
        local dmg = bp.Damage or 0
        T.note(string.format('543: %s: %d shells, blueprint damage %s radius %s; per shell: %s; the target lost %.0f (%.2f x the damage a shell)',
            id, shells, tostring(bp.Damage), tostring(bp.DamageRadius), table.concat(per, ' '), lost,
            shells > 0 and dmg > 0 and lost / (shells * dmg) or -1))
        T.note('543: ' .. id .. ' damage events (shell:amount): ' .. table.concat(events, ' '))
        T.clear({ gun, tgt })
        -- (hits told apart by shell when the shells were handed back; else the hits over the shells)
        if most == 0 and shells > 0 then most = table.getn(events) / shells end
        return most, shells
    end

    FixTests['p6a1_artillery'] = function(T)
        local pw = at(T, 'ueb1301', -40, -40)
        local m, n = shots(T, 'uel0103', 20, 6)
        T.check('543: the UEF tech 1 artillery: shells fired', n >= 3, true)
        T.check('543: the UEF tech 1 artillery: at most 5 hits a shell (5 fragments, the shell none)', m <= 5, true)
        m, n = shots(T, 'xsl0103', 20, 6)
        T.check('543: the Seraphim tech 1 artillery: shells fired', n >= 3, true)
        T.check('543: the Seraphim tech 1 artillery: at most 5 hits a shell (5 fragments, the shell none)', m <= 5, true)
        m, n = shots(T, 'uab2303', 70, 2)
        T.check('543: the Aeon tech 2 artillery: shells fired', n >= 1, true)
        T.check('543: the Aeon tech 2 artillery: at most 5 hits a shell (impact + 4 pulses)', m <= 5, true)
        T.clear({ pw })
    end

    -- F-sim-583: the gateway's exit for a rally point on each of three sides (its own roll-off choice, asked directly
    -- with a support commander as the unit being built)
    FixTests['p6a2_gateway'] = function(T)
        local cx, cz = dry(T, { { 0, -40 }, { 0, 40 }, { -40, 0 }, { 40, 0 } }, 12)
        local gw = at(T, 'xsb0304', cx, cz)
        local sacu = at(T, 'xsl0301', cx + 20, cz + 20)
        WaitTicks(3)
        local pts = gw:GetBlueprint().Physics.RollOffPoints or {}
        T.note('583: the gateway has ' .. table.getn(pts) .. ' roll-off points')
        local p = gw:GetPosition()
        local exits, seen, n = {}, {}, 0
        for _, side in { { 0, 30 }, { -30, -20 }, { 30, -20 } } do
            -- (the rally point the factory's script reads, given directly: an order to a factory made by the test
            -- does not move it)
            local rally = Vector(p[1] + side[1], p[2], p[3] + side[2])
            gw.GetRallyPoint = function() return rally end
            gw.UnitBeingBuilt = sacu
            local spin, x, y, z = gw:CalculateRollOffPoint()
            gw.UnitBeingBuilt = nil
            gw.GetRallyPoint = nil
            local key = string.format('%.1f,%.1f', x - p[1], z - p[3])
            table.insert(exits, string.format('rally (%d, %d): exit %s spin %s', side[1], side[2], key, tostring(spin)))
            if not seen[key] then
                seen[key] = true
                n = n + 1
            end
        end
        T.note('583: ' .. table.concat(exits, '; '))
        if T.reforged then
            T.check('583: the gateway has three roll-off points', table.getn(pts), 3)
            T.check('583: rally points on three sides give three different exits', n, 3)
        end
        T.clear({ gw, sacu })
    end

    -- F-sim-544: a Seraphim destroyer ordered to attack a submarine fires whole torpedo salvos (each salvo its
    -- blueprint's MuzzleSalvoSize; a salvo = torpedoes less than 1.5 s apart)
    FixTests['p6a3_torpedo'] = function(T)
        local wx, wz = T.water(6)
        if not wx then
            T.note('544: no deep water near, skipped')
            return
        end
        local function deep(x, z) return GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > 6 end
        local sx, sz
        for k = 0, 31 do
            local a = k * math.pi / 16
            for _, r in { 30, 25, 35, 20 } do
                local x, z = wx + r * math.cos(a), wz + r * math.sin(a)
                if not sx and deep(x, z) then sx, sz = x, z end
            end
        end
        if not sx then
            T.note('544: no second deep spot near, skipped')
            return
        end
        local ds = T.spawnAt('xss0201', wx, wz)
        ds:SetCanTakeDamage(false)
        local sub = T.spawnAt('uas0203', sx, sz, 3)
        sub:SetMaxHealth(1000000)
        sub:SetHealth(sub, 1000000)
        sub:SetFireState(1)
        local w
        for i = 1, ds:GetWeaponCount() do
            if ds:GetWeapon(i):GetBlueprint().Label == 'Torpedo1' then w = ds:GetWeapon(i) end
        end
        local size = w:GetBlueprint().MuzzleSalvoSize or 1
        local times = {}
        local before = w.CreateProjectileAtMuzzle
        w.CreateProjectileAtMuzzle = function(self, muzzle)
            local p = before(self, muzzle)
            if p then table.insert(times, GetGameTick()) end
            return p
        end
        WaitTicks(5)
        IssueAttack({ ds }, sub)
        T.waitFor(function() return table.getn(times) >= size * 4 end, 50)
        IssueStop({ ds })
        w.CreateProjectileAtMuzzle = before
        -- salvos: runs of torpedoes under 15 beats apart
        local salvos, cur, last = {}, 0, nil
        for _, t in times do
            if last and t - last >= 15 then
                table.insert(salvos, cur)
                cur = 0
            end
            cur = cur + 1
            last = t
        end
        if cur > 0 then table.insert(salvos, cur) end
        local whole = 0
        for i, n in salvos do
            if n >= size then whole = whole + 1 end
        end
        local function words(list)
            local out = {}
            for _, v in list do table.insert(out, tostring(v)) end
            return table.concat(out, ' ')
        end
        T.note(string.format('544: torpedoes at beats %s; salvos %s (blueprint salvo %d)', words(times), words(salvos), size))
        T.check('544: the destroyer fired at the submarine on its order', table.getn(times) >= size, true)
        -- (the last salvo may be cut by the stop order of the test itself)
        local judged = math.max(1, table.getn(salvos) - 1)
        T.check('544: every salvo but the last the test stopped is whole', whole >= judged, true)
        T.clear({ ds, sub })
    end

    -- F-sim-545: shells of the Aeon tech 2 artillery fired at the ground in a planted grove: trees within 0.75 x the
    -- splash radius of an impact fall (Reforged; the original's shell fells none)
    FixTests['p6a4_trees'] = function(T)
        local cx, cz = dry(T, { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 } }, 20)
        local ox, oz = math.floor(T.origin[1]), math.floor(T.origin[3])
        local gun = at(T, 'uab2303', cx - 30, cz)
        local tx, tz = ox + cx + 30, oz + cz
        local TREE = '/env/evergreen/props/trees/brch01_s1_prop.bp'
        local trees, felled = {}, {}
        for i = -6, 6 do
            for k = -6, 6 do
                local x, z = tx + i, tz + k
                local t = CreatePropHPR(TREE, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                if t then
                    local n = table.getn(trees) + 1
                    trees[n] = { t = t, x = x, z = z }
                    local od = t.OnDamage
                    t.OnDamage = function(self, instigator, amount, direction, kind)
                        if kind == 'Force' and not felled[n] then felled[n] = true end
                        return od(self, instigator, amount, direction, kind)
                    end
                end
            end
        end
        local w = gun:GetWeapon(1)
        local radius = w:GetBlueprint().DamageRadius or 0
        local impacts = {}
        local before = w.CreateProjectileAtMuzzle
        w.CreateProjectileAtMuzzle = function(self, muzzle)
            local p = before(self, muzzle)
            if p then
                local oi = p.OnImpact
                p.OnImpact = function(pr, tt, te)
                    local q = pr:GetPosition()
                    table.insert(impacts, { q[1], q[3], tt })
                    return oi(pr, tt, te)
                end
            end
            return p
        end
        WaitTicks(5)
        IssueAttack({ gun }, Vector(tx, GetTerrainHeight(tx, tz), tz))
        T.waitFor(function() topUp(T) return table.getn(impacts) >= 3 end, 60)
        IssueStop({ gun })
        gun:SetFireState(1)
        WaitSeconds(2)
        w.CreateProjectileAtMuzzle = before
        local reach = 0.75 * radius
        local near, far, fell = 0, 0, 0
        for n, tr in trees do
            local inReach = false
            for _, im in impacts do
                local dx, dz = tr.x - im[1], tr.z - im[2]
                if dx * dx + dz * dz <= (reach + 0.5) * (reach + 0.5) then inReach = true end
            end
            if felled[n] then
                fell = fell + 1
                if not inReach then far = far + 1 end
            end
            if inReach then near = near + 1 end
        end
        local where = {}
        for _, im in impacts do table.insert(where, string.format('(%.1f, %.1f %s)', im[1] - tx, im[2] - tz, tostring(im[3]))) end
        T.note(string.format('545: %d trees planted, %d impacts %s, radius %.2f (reach %.2f): %d trees in reach of an impact, %d felled, %d felled out of reach',
            table.getn(trees), table.getn(impacts), table.concat(where, ' '), radius, reach, near, fell, far))
        T.check('545: the set-up: trees planted and shells landed', table.getn(trees) > 100 and table.getn(impacts) >= 1, true)
        if T.reforged then
            T.check('545: an artillery shell fells trees in its reach', fell >= 1, true)
            T.check('545: no tree out of the reach of every impact falls', far, 0)
        end
        for _, tr in trees do if not tr.t:BeenDestroyed() then tr.t:Destroy() end end
        T.clear({ gun })
    end

    -- F-sim-597, 598, 599: blueprint facts (Reforged)
    FixTests['p6a5_blueprints'] = function(T)
        local function bp(id) return __blueprints[id] or {} end
        local function has(id, cat)
            for _, c in bp(id).Categories or {} do if c == cat then return true end end
            return false
        end
        local e = (bp('uel0301').Enhancements or {})
        local on, off = (e.HighExplosiveOrdnance or {}).NewDamageRadius, (e.HighExplosiveOrdnanceRemove or {}).NewDamageRadius
        T.note(string.format('597-599: drone offsets %s %s; sacu splash on %s off %s; xsl0304 ARTILLERY %s, xsa0202 BOMBER %s, xsa0402 BOMBER %s, xrl0403 FACTORY %s, ues0305 COUNTERINTELLIGENCE %s',
            tostring(bp('uea0001').CollisionOffsetY), tostring(bp('uea0003').CollisionOffsetY), tostring(on), tostring(off),
            tostring(has('xsl0304', 'ARTILLERY')), tostring(has('xsa0202', 'BOMBER')), tostring(has('xsa0402', 'BOMBER')),
            tostring(has('xrl0403', 'FACTORY')), tostring(has('ues0305', 'COUNTERINTELLIGENCE'))))
        if T.reforged then
            T.check('597: the UEF commander drones sit lower for ground fire', bp('uea0001').CollisionOffsetY == -0.5 and bp('uea0003').CollisionOffsetY == -0.5, true)
            T.check('599: the support commander splash enhancement removes what it adds', on ~= nil and off ~= nil and on + off == 0, true)
            T.check('598: the categories their role needs', has('xsl0304', 'ARTILLERY') and has('xsa0202', 'BOMBER')
                and has('xsa0402', 'BOMBER') and has('ues0305', 'COUNTERINTELLIGENCE'), true)
        end
    end

    -- F-sim-600: an artillery piece that has just fired is given to the ally: it cannot fire again before one full
    -- reload from the gift (Reforged; the original's new unit fires as soon as it aims)
    FixTests['p6a6_gift'] = function(T)
        local cx, cz = dry(T, { { 0, -40 }, { 0, 40 }, { -40, 0 }, { 40, 0 } }, 14)
        local gun = at(T, 'uel0103', cx - 12, cz)
        local tgt = at(T, 'ueb1301', cx + 12, cz, 3)
        tgt:SetMaxHealth(1000000)
        tgt:SetHealth(tgt, 1000000)
        WaitTicks(5)
        local rof = gun:GetWeapon(1):GetBlueprint().RateOfFire or 1
        local shots = {}
        local function count(u)
            local w = u:GetWeapon(1)
            local before = w.CreateProjectileAtMuzzle
            w.CreateProjectileAtMuzzle = function(self, muzzle)
                table.insert(shots, GetGameTick())
                return before(self, muzzle)
            end
        end
        count(gun)
        IssueAttack({ gun }, tgt)
        T.waitFor(function() return table.getn(shots) >= 1 end, 30)
        local given = GetGameTick()
        local new = import('/lua/SimUtils.lua').TransferUnitsOwnership({ gun }, 2)
        local n = new and new[1]
        local first
        if n and not n:BeenDestroyed() then
            shots = {}
            count(n)
            IssueAttack({ n }, tgt)
            T.waitFor(function() return table.getn(shots) >= 1 end, math.ceil(1 / rof) + 10)
            first = shots[1]
        end
        local reload = math.floor(10 / rof + 0.5)
        T.note(string.format('600: uel0103 (rate of fire %.2f, reload %d beats) fired, given at beat %d; its first shot for the ally %s',
            rof, reload, given, first and ('at +' .. (first - given)) or 'none'))
        T.check('600: the set-up: the gun fired and was given', n ~= nil, true)
        if T.reforged and first then
            T.check('600: the given gun waits one full reload before it fires', first - given >= reload - 1, true)
        end
        T.clear({ n, tgt })
    end
end
