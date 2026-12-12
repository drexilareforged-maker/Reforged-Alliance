-- Checks of group F's remaining P2 entries (builder bugs2, third shift, 2026-12-11; clean-room sim.md group F). TEST
-- ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as -ThreeArmies (army 3 is the
-- enemy). The wanted answers are the fixed game's; a Vanilla run shows the original's (F-568: fixes_restrict_sim.lua).
--   F-sim-548: a mass fabricator switched off takes its adjacency bonus back from the factory beside it, and gives it
--              again when switched on; the same for a mass extractor.
--   F-sim-601: every direct hit of a splash anti-air shell on a fast plane deals its splash to the plane.
--   F-sim-606: split and fragmentation shells (tactical missiles, cluster artillery) fired at a structure under a full
--              bubble shield never reach the structure.
--   F-sim-610: the Colossus's claws never take a structure; a claw takes one unit at a time; the unit is damaged at
--              the arm, not killed whole on arrival.
--   F-sim-628: a jammer's false blips that were scouted come back after the scouting ends.
--   F-sim-531 (not present, notes only): an Aeon point defence at 10 % built and a UEF one at the same spot (the
--              control), each attacked by 3 tanks for 10 s; how far its root bone is sunk, and its hits, are noted.
do
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function power(T, dx, dz, n)
        local list = {}
        for i = 1, n do table.insert(list, at(T, 'ueb1301', dx + 12 * i, dz)) end
        return list
    end
    local function weapon1(id)
        local bp = __blueprints[id]
        return bp and bp.Weapon and bp.Weapon[1] or {}
    end

    FixTests['p2a_adjacency'] = function(T)
        local Buff = import('/lua/sim/Buff.lua')
        local AB = import('/lua/sim/AdjacencyBuffs.lua')
        local function has(u, list)
            for _, b in list or {} do
                if Buff.HasBuff(u, b) then return true end
            end
            return false
        end
        -- a dry stretch for the buildings (adjacency joins only units on the same layer: a fabricator standing in
        -- shallow water is on the seabed and gives nothing to a factory on land, seen at the first spot tried)
        local function dry(cx, cz)
            local ox, oz = math.floor(T.origin[1]), math.floor(T.origin[3])
            for x = cx - 10, cx + 22, 2 do
                for z = cz - 6, cz + 6, 2 do
                    if GetSurfaceHeight(ox + x, oz + z) > GetTerrainHeight(ox + x, oz + z) then return false end
                end
            end
            return true
        end
        local cx, cz = nil, nil
        for _, c in { { 40.5, 40.5 }, { 40.5, -39.5 }, { -39.5, 40.5 }, { -39.5, -39.5 }, { 60.5, 0.5 }, { 0.5, 60.5 },
                      { -60.5, 0.5 }, { 0.5, -60.5 }, { 80.5, 80.5 }, { -80.5, 80.5 }, { 80.5, -80.5 }, { -80.5, -80.5 } } do
            if dry(c[1], c[2]) then cx, cz = c[1], c[2] break end
        end
        T.note(string.format('548: buildings at (%s, %s) from the commander', tostring(cx), tostring(cz)))
        cx, cz = cx or 40.5, cz or 40.5
        local pw = power(T, cx - 10, cz + 30, 2)
        -- a tech 3 fabricator (3 x 3, skirt 6) and a tech 1 extractor (2 x 2, skirt 2), then a tech 1 land factory
        -- (5 x 5, skirt 8) between them, their skirts touching. (The givers first: a unit made whole calls its own
        -- OnAdjacentTo before its script is ready, so only the older unit's call counts, as in the original.)
        local fab = at(T, 'ueb1303', cx + 7, cz)
        local mex = at(T, 'ueb1103', cx - 4.5, cz + 0.5)
        WaitSeconds(1)
        local fac = at(T, 'ueb0101', cx, cz)
        T.note(string.format('548: layers: fabricator %s, extractor %s, factory %s', fab:GetCurrentLayer(),
            mex:GetCurrentLayer(), fac:GetCurrentLayer()))
        WaitSeconds(1)
        local list = AB[__blueprints['ueb1303'].Adjacency]
        T.check('548: control: a working fabricator gives its bonus to the factory beside it', has(fac, list), true)
        fab:SetScriptBit('RULEUTC_ProductionToggle', true)
        WaitTicks(3)
        T.check('548: a fabricator switched off takes its bonus back', has(fac, list), false)
        fab:SetScriptBit('RULEUTC_ProductionToggle', false)
        WaitTicks(3)
        T.check('548: switched on again, it gives it again', has(fac, list), true)
        local ml = AB[__blueprints['ueb1103'].Adjacency]
        if not has(fac, ml) then
            -- (the engine joined the extractor and the factory in none of the runs, Reforged, Vanilla or without the
            -- fix, though their skirts touch: the call it would make is made here by hand, so the extractor's own
            -- start, stop and start again are what the checks below look at)
            T.note('548: the extractor gave the factory nothing when it was made; its adjacency call is made by the test')
            mex:OnAdjacentTo(fac, fac)
            WaitTicks(2)
        end
        T.check('548: control: a working extractor gives its bonus', has(fac, ml), true)
        mex:SetScriptBit('RULEUTC_ProductionToggle', true)
        WaitTicks(3)
        T.check('548: an extractor switched off takes its bonus back', has(fac, ml), false)
        mex:SetScriptBit('RULEUTC_ProductionToggle', false)
        WaitTicks(3)
        T.check('548: switched on again, the extractor gives it again', has(fac, ml), true)
        -- a fabricator that is switched off and then built next to: no bonus until it is switched on
        fab:SetScriptBit('RULEUTC_ProductionToggle', true)
        WaitTicks(3)
        local fac2 = at(T, 'ueb0101', cx + 14, cz)
        WaitSeconds(1)
        T.check('548: a new neighbour of a fabricator that is off gets no bonus', has(fac2, list), false)
        fab:SetScriptBit('RULEUTC_ProductionToggle', false)
        WaitTicks(3)
        T.check('548: and gets it once the fabricator is on', has(fac2, list), true)
        fab:Destroy()
        WaitTicks(3)
        T.check('548: a destroyed fabricator leaves no bonus behind', has(fac2, list) or has(fac, list), false)
        T.clear({ fac, fac2, mex })
        T.clear(pw)
    end

    FixTests['p2c_splash'] = function(T)
        local id = nil
        for _, c in { 'ueb2304', 'urb2304', 'uab2304', 'xsb2304', 'ueb2204', 'urb2204' } do
            if (weapon1(c).DamageRadius or 0) > 0 then id = c break end
        end
        local w = weapon1(id)
        local script = string.gsub(w.ProjectileId, '_proj%.bp$', '_script.lua')
        local cls = import(script).TypeClass
        local aa = at(T, id, 0, -60)
        local radar = at(T, 'ueb3201', 0, -40)
        local pw = power(T, -40, -80, 1)
        local plane = at(T, 'uea0302', 4, -60, 3)
        plane:SetMaxHealth(100000)
        plane:SetHealth(plane, 100000)
        local hits, misses, other = 0, 0, 0
        local before = cls.OnImpact
        cls.OnImpact = function(self, targetType, targetEntity)
            if targetEntity == plane and alive(plane) then
                local h = plane:GetHealth()
                before(self, targetType, targetEntity)
                if alive(plane) and plane:GetHealth() < h then hits = hits + 1 else misses = misses + 1 end
                return
            end
            other = other + 1
            return before(self, targetType, targetEntity)
        end
        -- the plane flies straight away from the anti-air at full speed, then over it and away the other side, so
        -- the shells chase it and strike its tail
        local o = aa:GetPosition()
        local fastest = 0
        for i = 1, 4 do
            IssueClearCommands({ plane })
            IssueMove({ plane }, { o[1] + (math.mod(i, 2) == 1 and 200 or -200), o[2], o[3] + 2 })
            for k = 1, 90 do
                WaitTicks(1)
                if alive(plane) then
                    local vx, vy, vz = plane:GetVelocity()
                    fastest = math.max(fastest, math.sqrt(vx * vx + vy * vy + vz * vz))
                end
            end
        end
        T.note(string.format('601: the plane moved up to %.2f a tick; %d other impacts', fastest, other))
        cls.OnImpact = before
        T.note(string.format('601: %s (splash %.1f) at a plane of speed %s: %d direct hits dealt their splash, %d did not',
            id, w.DamageRadius, tostring(__blueprints['uea0302'].Air.MaxAirspeed), hits, misses))
        T.check('601: control: the anti-air hits the plane', hits + misses >= 5, true)
        T.check('601: every direct hit deals its splash to the plane', misses, 0)
        T.clear({ aa, plane, radar })
        T.clear(pw)
    end

    FixTests['p2d_split'] = function(T)
        -- a tech 1 generator under a tech 2 bubble (kept full), 80 south-west of the commander
        local cx, cz = -80, -80
        local pgen = at(T, 'ueb1101', cx, cz)
        local bubble = at(T, 'ueb4202', cx, cz + 4)
        local pw = power(T, cx - 60, cz - 30, 3)
        local r = ((__blueprints['ueb4202'].Defense.Shield.ShieldSize or 26) / 2)
        WaitSeconds(3)
        local h0 = pgen:GetHealth()
        local up, absorbed = true, 0
        local keeper = ForkThread(function()
            local first = true
            while true do
                if alive(bubble) and bubble.MyShield then
                    local s = bubble.MyShield
                    local m = s:GetMaxHealth()
                    if not first then absorbed = absorbed + math.max(0, m - s:GetHealth()) end
                    first = false
                    if s:GetHealth() <= 0 or not bubble:ShieldIsOn() then up = false end
                    s:SetHealth(s, m)
                end
                WaitTicks(1)
            end
        end)
        local shooters = {}
        -- cluster artillery (tech 1 mobile artillery of the UEF and the Seraphim), outside the bubble in its range
        local function arty(bp, ang)
            local d = math.min(r + 10, (weapon1(bp).MaxRadius or 30) - 4)
            local u = at(T, bp, cx + d * math.cos(ang), cz + d * math.sin(ang), 3)
            table.insert(shooters, u)
            return u
        end
        local a1 = arty('uel0103', 0)
        local a2 = arty('xsl0103', math.pi / 2)
        -- a Cybran tactical missile launcher (the Loa, which splits when shot down) 70 out, with missiles
        local tml = at(T, 'urb2108', cx + 70, cz, 3)
        table.insert(shooters, tml)
        tml:GiveTacticalSiloAmmo(6)
        WaitTicks(5)
        IssueAttack({ a1, a2 }, pgen)
        for i = 1, 6 do IssueTactical({ tml }, pgen) end
        WaitSeconds(45)
        KillThread(keeper)
        local h1 = alive(pgen) and pgen:GetHealth() or 0
        T.note(string.format('606: generator under a full bubble: health %.0f -> %.0f (bubble stayed up: %s, it took %.0f)',
            h0, h1, tostring(up), absorbed))
        T.check('606: control: the shells reach the bubble', absorbed > 0, true)
        T.check('606: control: the bubble stays up', up, true)
        T.check('606: no split or cluster shell gets through a full bubble', h1, h0)
        T.clear(shooters)
        T.clear({ pgen, bubble })
        T.clear(pw)
    end

    FixTests['p2e_claws'] = function(T)
        local gc = at(T, 'ual0401', 90, 0)
        gc:SetWeaponEnabledByLabel('EyeWeapon', false)
        local claws = { gc:GetWeaponByLabel('RightArmTractor'), gc:GetWeaponByLabel('LeftArmTractor') }
        local fac = at(T, 'ueb0101', 110.5, 0.5, 3)
        local onFactory = 0
        for i = 1, 60 do
            for _, w in claws do
                if w and w:GetCurrentTarget() == fac then onFactory = onFactory + 1 end
            end
            WaitTicks(1)
        end
        T.check('610: a claw never takes a structure', onFactory, 0)
        fac:Destroy()
        local tanks = {}
        local last, diedFull = {}, 0
        -- three tanks ahead of the Colossus and three behind it (whichever way it faces, the claws reach one group)
        for i = 1, 6 do
            local side = i <= 3 and 1 or -1
            local t = at(T, 'uel0202', 90 - 8 + 4 * math.mod(i, 3) + 4, side * (14 + 2 * math.mod(i, 3)), 3)
            t:SetMaxHealth(1500)
            t:SetHealth(t, 1500)
            IssueStop({ t })
            table.insert(tanks, t)
        end
        local both = 0
        local function holds(w)
            if not w then return nil end
            if w.ReforgedPullThread then return w.ReforgedHeld end
            return w:GetCurrentTarget()
        end
        for k = 1, 300 do
            for i, t in tanks do
                if alive(t) then
                    last[i] = t:GetHealth()
                elseif last[i] then
                    if last[i] > 300 then diedFull = diedFull + 1 end
                    last[i] = nil
                end
            end
            -- (what each claw holds: the Reforged claw's own hold, the original's current target)
            local a, b = holds(claws[1]), holds(claws[2])
            if a and b and a == b then both = both + 1 end
            WaitTicks(1)
        end
        local dead = 0
        for _, t in tanks do if not alive(t) then dead = dead + 1 end end
        T.note(string.format('610: %d of 6 tanks (1500 health) dead after 30 s; %d died from above 300 health at once', dead, diedFull))
        T.check('610: control: the claws take tanks', dead >= 1, true)
        T.check('610: a pulled tank is damaged at the arm, not killed whole', diedFull, 0)
        T.check('610: two claws never hold the same unit', both, 0)
        T.clear(tanks)
        T.clear({ gc })
    end

    FixTests['p2f_jammer'] = function(T)
        local brain = ArmyBrains[T.army]
        local jam = at(T, 'xel0209', 0, 90, 3)
        IssueStop({ jam })
        local radar = at(T, 'ueb3201', 0, 20)
        local pw = power(T, -40, 20, 1)
        local seen = {}
        brain.OnIntelChange = function(self, blip, reconType, val)
            if blip and blip:GetSource() == jam then seen[blip] = true end
            return self.__index.OnIntelChange(self, blip, reconType, val)
        end
        local function fakes()
            local live, unknown = 0, 0
            for b in seen do
                if not b:BeenDestroyed() and b ~= jam:GetBlip(T.army) then
                    live = live + 1
                    if b:IsOnRadar(T.army) and not b:IsKnownFake(T.army) then unknown = unknown + 1 end
                end
            end
            return live, unknown
        end
        T.waitFor(function()
            local _, u = fakes()
            return u > 0
        end, 25)
        WaitSeconds(2)
        local l0, u0 = fakes()
        T.note(string.format('628: before scouting: %d false blips, %d on radar and not known false', l0, u0))
        T.check('628: control: the jammer shows false blips on radar', u0 > 0, true)
        -- scouted: an omni sensor beside the jammer sees through every false blip, then it is gone
        local omni = at(T, 'ueb3104', 0, 60)
        WaitSeconds(4)
        local l1, u1 = fakes()
        T.note(string.format('628: while scouted: %d false blips, %d not known false', l1, u1))
        T.check('628: control: the scouting gives every false blip away', u1, 0)
        omni:Destroy()
        WaitSeconds(22)
        local l2, u2 = fakes()
        T.note(string.format('628: 22 s after the scouting: %d false blips, %d on radar and not known false', l2, u2))
        T.check('628: scouted false blips come back', u2 > 0, true)
        brain.OnIntelChange = nil
        T.clear({ jam, radar })
        T.clear(pw)
    end

    FixTests['p2g_aeonaim'] = function(T)
        -- one point defence at a time at the same spot: an Aeon one, then a UEF one (the control); each is built by an
        -- engineer of its faction to 10 % and paused, then 3 enemy tanks are ordered to attack it for 10 s
        local function trial(engBp, bp)
            local eng = at(T, engBp, -60, 20)
            eng:SetCanTakeDamage(false)
            local u = nil
            for _, off in { { -6, 0 }, { 0, -6 }, { 0, 6 } } do
                local x, z = math.floor(T.origin[1]) - 60 + off[1] + 0.5, math.floor(T.origin[3]) + 20 + off[2] + 0.5
                IssueClearCommands({ eng })
                IssueBuildMobile({ eng }, { x, GetTerrainHeight(x, z), z }, bp, {})
                T.waitFor(function()
                    u = (ArmyBrains[T.army]:GetListOfUnits(categories[bp], false) or {})[1]
                    return u and u:GetFractionComplete() >= 0.1
                end, 15)
                if u and u:GetFractionComplete() >= 0.1 then break end
            end
            eng:SetPaused(true)
            if not u then
                T.note(string.format('531: %s was not begun', bp))
                T.clear({ eng })
                return nil
            end
            local p, root = u:GetPosition(), u:GetPosition(0)
            local sunk = p[2] - root[2]
            local shooters = {}
            for i = 1, 3 do table.insert(shooters, at(T, 'uel0201', -90, 16 + 3 * i, 3)) end
            IssueAttack(shooters, u)
            local h0, first = u:GetHealth(), nil
            for k = 1, 100 do
                if not alive(u) or u:GetHealth() <= h0 - 5 then first = first or k end
                WaitTicks(1)
            end
            local h1 = alive(u) and u:GetHealth() or 0
            T.note(string.format('531: %s at %.0f %% built: its root bone %.2f below where it will stand; health %.0f -> %.0f in 10 s, first hit %s',
                bp, 100 * (alive(u) and u:GetFractionComplete() or 0), sunk, h0, h1, first and ('at tick ' .. first) or 'never'))
            T.clear(shooters)
            T.clear({ u, eng })
            WaitTicks(5)
            return { sunk = sunk, hit = first ~= nil and h0 - h1 >= 20 }
        end
        local aeon = trial('ual0105', 'uab2101')
        local uef = trial('uel0105', 'ueb2101')
        -- (our engine aims at and hits the collision box, which the root bone's slider does not move: with its model
        -- sunk 0.85, the Aeon one took its first hit at the same beat as the UEF one and died as fast; F-531 is not
        -- present here, so the Aeon result is a note, not a check)
        T.check('531: control: the UEF point defence under construction is hit', uef and uef.hit, true)
        T.note('531: the Aeon point defence under construction is hit: ' .. tostring(aeon and aeon.hit))
    end
end
