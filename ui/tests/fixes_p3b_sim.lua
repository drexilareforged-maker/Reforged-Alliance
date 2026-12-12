-- Checks of group F's P3 entries, part b: weapons, buffs, transfers and deaths (builder bugs2, fourth shift,
-- 2026-12-11; clean-room sim.md group F). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1
-- -SimTest). Armies as -ThreeArmies (army 2 the ally, army 3 the enemy). The wanted answers are the fixed game's; a
-- Vanilla run shows the original's.
--   F-sim-513: a Monkeylord killed while its laser is on a structure: no beam hit after its death beat (its shells
--              already in flight still land).
--   F-sim-515: an Aeon commander's Chrono Dampener never stuns an allied unit; two of them out of step cannot keep an
--              enemy tank stunned for good.
--   F-sim-516: a rate-of-fire buff changes how often a weapon fires.
--   F-sim-517: an Aeon support commander's regeneration enhancement and its veterancy regeneration add up.
--   F-sim-518: a support commander given to an ally keeps one health enhancement's bonus, not two.
--   F-sim-521: a veteran tank given to an ally keeps its level and its share of health.
--   F-sim-523: a Ythotha killed at 90 % built leaves no energy being; a finished one reclaimed leaves one.
--   F-sim-524: a Paragon's death blast takes a tech 3 power generator next to it at full damage.
do
    local Buff = import('/lua/sim/Buff.lua')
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
    -- the regeneration a unit shows over `s` seconds from half health (per second)
    local function regen(u, s)
        u:SetHealth(u, u:GetMaxHealth() / 2)
        WaitTicks(1)
        local h0 = u:GetHealth()
        WaitSeconds(s)
        return (u:GetHealth() - h0) / s
    end

    FixTests['p3b1_beam'] = function(T)
        local cx, cz = dry(T, spots, 12)
        local ml = at(T, 'url0402', cx, cz)
        local wall = at(T, 'ueb1301', cx + 22, cz, 3)
        wall:SetMaxHealth(1000000)
        wall:SetHealth(wall, 1000000)
        -- every hit on the structure: the beat and the amount (the beam's hits are the largest)
        local hits = {}
        local before = wall.OnDamage
        wall.OnDamage = function(self, instigator, amount, vector, damageType)
            table.insert(hits, { GetGameTick(), amount })
            return before(self, instigator, amount, vector, damageType)
        end
        IssueAttack({ ml }, wall)
        local on = T.waitFor(function() return wall:GetHealth() < 1000000 - 500 end, 30)
        T.check('513: the set-up: the Monkeylord lasers the structure', on, true)
        WaitTicks(3)
        local beam = 0
        for _, h in hits do if h[2] > beam then beam = h[2] end end
        local h0 = wall:GetHealth()
        local dead = GetGameTick()
        ml:Kill()
        WaitTicks(1)
        local h1 = wall:GetHealth()
        WaitSeconds(4)
        local h2 = wall:GetHealth()
        local late, lateBeam = {}, 0
        for _, h in hits do
            if h[1] > dead then
                table.insert(late, string.format('+%d:%.0f', h[1] - dead, h[2]))
                if h[1] > dead + 1 and h[2] >= beam then lateBeam = lateBeam + 1 end
            end
        end
        T.note(string.format('513: the structure: %.0f at the death, %.0f a beat after, %.0f 4 s after; the beam hits %.0f',
            h0, h1, h2, beam))
        T.note('513: hits after the death (beat:amount): ' .. table.concat(late, ' '))
        T.check('513: no beam hit from a dead Monkeylord after its death beat', lateBeam, 0)
        wall.OnDamage = before
        T.clear({ wall })
        T.waitFor(function() return ml:BeenDestroyed() end, 15)
    end

    FixTests['p3b2_chrono'] = function(T)
        local cx, cz = dry(T, { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 } }, 12)
        local pw = at(T, 'uab1301', cx - 40, cz)
        local cdr = at(T, 'ual0001', cx, cz)
        cdr:CreateEnhancement('ChronoDampener')
        local friend = at(T, 'ual0201', cx + 6, cz + 4, 2)
        local foe = at(T, 'uel0201', cx + 8, cz - 4, 3)
        for _, u in { friend, foe } do
            u:SetMaxHealth(100000) u:SetHealth(u, 100000)
            IssueStop({ u })
            u:SetFireState(1)
        end
        local friendStun, foeStun = 0, 0
        for i = 1, 150 do
            topUp(T)
            WaitTicks(1)
            if friend:IsStunned() then friendStun = friendStun + 1 end
            if foe:IsStunned() then foeStun = foeStun + 1 end
        end
        T.note(string.format('515: one commander, 15 s: the ally stunned %d beats, the enemy %d', friendStun, foeStun))
        T.check('515: the set-up: the enemy is stunned', foeStun > 0, true)
        T.check('515: the ally is never stunned', friendStun, 0)
        -- a second commander, out of step
        local cdr2 = at(T, 'ual0001', cx + 14, cz, 2)
        WaitSeconds(1.5)
        cdr2:CreateEnhancement('ChronoDampener')
        local stunned, n = 0, 300
        for i = 1, n do
            topUp(T)
            WaitTicks(1)
            if foe:IsStunned() then stunned = stunned + 1 end
        end
        T.note(string.format('515: two commanders, 30 s: the enemy stunned %d of %d beats', stunned, n))
        T.check('515: two commanders out of step do not keep the enemy stunned (under 90 % of the time)', stunned < 0.9 * n, true)
        T.clear({ cdr, cdr2, friend, foe, pw })
    end

    FixTests['p3b3_rate'] = function(T)
        local cx, cz = dry(T, spots, 10)
        local tank = at(T, 'uel0201', cx, cz)
        local wall = at(T, 'ueb1301', cx + 14, cz, 3)
        wall:SetMaxHealth(1000000)
        wall:SetHealth(wall, 1000000)
        local w = tank:GetWeapon(1)
        local shots = 0
        local before = w.CreateProjectileAtMuzzle
        w.CreateProjectileAtMuzzle = function(self, muzzle)
            shots = shots + 1
            return before(self, muzzle)
        end
        IssueAttack({ tank }, wall)
        T.waitFor(function() return shots > 0 end, 20)
        local s0 = shots
        WaitSeconds(15)
        local plain = shots - s0
        if not Buffs['ReforgedTestRateOfFire'] then
            BuffBlueprint { Name = 'ReforgedTestRateOfFire', DisplayName = 'ReforgedTestRateOfFire', BuffType = 'TESTROF',
                Stacks = 'REPLACE', Duration = -1, Affects = { RateOfFire = { Add = -0.5, Mult = 1 } } }
        end
        Buff.ApplyBuff(tank, 'ReforgedTestRateOfFire')
        WaitSeconds(2)
        local s1 = shots
        WaitSeconds(15)
        local fast = shots - s1
        T.note(string.format('516: shots in 15 s: %d plain, %d with the buff (rate x2)', plain, fast))
        T.check('516: a rate-of-fire buff makes the weapon fire faster (at least 1.6 x)', fast >= 1.6 * plain and plain > 0, true)
        w.CreateProjectileAtMuzzle = before
        T.clear({ tank, wall })
    end

    FixTests['p3b4_regen'] = function(T)
        local cx, cz = dry(T, spots, 6)
        local pw = at(T, 'uab1301', cx - 30, cz)
        local scu = at(T, 'ual0301', cx, cz)
        WaitTicks(3)
        topUp(T)
        local base = regen(scu, 3)
        scu:CreateEnhancement('SystemIntegrityCompensator')
        WaitTicks(2)
        local enh = regen(scu, 3)
        local leveled = false
        if T.reforged and scu.ReforgedAddVetMass then
            local t = scu.ReforgedVetLevels
            scu:SetVeteranLevel(1)
            leveled = true
        else
            scu:SetVeteranLevel(1)
            leveled = true
        end
        WaitTicks(2)
        local both = regen(scu, 3)
        T.note(string.format('517: an Aeon support commander regenerates %.1f/s, %.1f with the enhancement, %.1f with it and veterancy 1',
            base, enh, both))
        T.check('517: the set-up: the enhancement adds regeneration', enh > base + 5, true)
        T.check('517: veterancy adds to the enhancement\'s regeneration (not in its place)', both > enh + 0.5, true)
        -- the other order: veterancy first, then the enhancement
        local scu2 = at(T, 'ual0301', cx + 8, cz)
        WaitTicks(3)
        scu2:SetVeteranLevel(1)
        WaitTicks(2)
        local vet = regen(scu2, 3)
        scu2:CreateEnhancement('SystemIntegrityCompensator')
        WaitTicks(2)
        local both2 = regen(scu2, 3)
        T.note(string.format('517: veterancy 1 first: %.1f/s, then with the enhancement %.1f', vet, both2))
        T.check('517: the enhancement after veterancy keeps the veterancy regeneration too', both2 > enh + 0.5, true)
        T.clear({ scu, scu2, pw })
    end

    FixTests['p3b5_transfer'] = function(T)
        local cx, cz = dry(T, spots, 6)
        local pw = at(T, 'xsb1301', cx - 30, cz)
        -- a Seraphim support commander with a health enhancement (one with NewHealth and no prerequisite)
        local scu = at(T, 'xsl0301', cx, cz)
        WaitTicks(3)
        local name, add = nil, 0
        local names = {}
        for k, e in __blueprints['xsl0301'].Enhancements or {} do
            if type(e) == 'table' and e.NewHealth and not e.Prerequisite then table.insert(names, k) end
        end
        table.sort(names)
        name = names[1]
        if name then add = __blueprints['xsl0301'].Enhancements[name].NewHealth end
        T.check('518: the set-up: a health enhancement found', name ~= nil, true)
        if not name then return end
        scu:CreateEnhancement(name)
        WaitTicks(2)
        local m0 = scu:GetMaxHealth()
        local new = import('/lua/SimUtils.lua').TransferUnitsOwnership({ scu }, 2)
        local u = new and new[1]
        WaitTicks(5)
        local m1 = u and alive(u) and u:GetMaxHealth() or -1
        T.note(string.format('518: %s (+%d): max health %.0f before the gift, %.0f after', name, add, m0, m1))
        T.check('518: the given support commander has the bonus once', math.abs(m1 - m0) < 1, true)
        -- F-521: a veteran tank at half health
        local tank = at(T, 'uel0201', cx + 10, cz)
        WaitTicks(3)
        if T.reforged and tank.ReforgedAddVetMass then
            for i = 1, 3 do
                local t = tank.ReforgedVetLevels or {}
                tank:ReforgedAddVetMass(1000000)
            end
        else
            tank:SetVeterancy(3)
        end
        WaitTicks(2)
        local lv0, mass0 = tank.VeteranLevel, tank.ReforgedVetMass
        tank:SetHealth(tank, tank:GetMaxHealth() / 2)
        WaitTicks(1)
        local f0 = tank:GetHealth() / tank:GetMaxHealth()
        local given = import('/lua/SimUtils.lua').TransferUnitsOwnership({ tank }, 2)
        local t2 = given and given[1]
        WaitTicks(5)
        local lv1 = t2 and t2.VeteranLevel or -1
        local f1 = t2 and alive(t2) and t2:GetHealth() / t2:GetMaxHealth() or -1
        T.note(string.format('521: a tank at level %s (mass %s), health %.2f, given: level %s (mass %s), health %.2f',
            tostring(lv0), tostring(mass0), f0, tostring(lv1), tostring(t2 and t2.ReforgedVetMass), f1))
        T.check('521: the set-up: the tank is at level 3', lv0, 3)
        T.check('521: the given tank keeps its level', lv1, lv0)
        T.check('521: the given tank keeps its share of health (no level-up heal)', math.abs(f1 - f0) < 0.02, true)
        if T.reforged then
            T.check('521: the given tank keeps its veterancy mass', t2 and t2.ReforgedVetMass == mass0 or false, true)
        end
        T.clear({ u, t2, pw })
    end

    FixTests['p3b6_ythotha'] = function(T)
        local cx, cz = dry(T, { { -60, 0 }, { 60, 0 }, { 0, -60 }, { 0, 60 } }, 14)
        local function beings()
            local n = 0
            for _, u in ArmyBrains[T.army]:GetListOfUnits(categories.ALLUNITS, false) do
                if u:GetUnitId() == 'xsl0402' and alive(u) then n = n + 1 end
            end
            return n
        end
        local eng = at(T, 'xsl0309', cx - 16, cz)
        WaitTicks(3)
        eng:SetBuildRate(__blueprints['xsl0401'].Economy.BuildTime / 8)
        IssueBuildMobile({ eng }, { T.origin[1] + cx, 0, T.origin[3] + cz }, 'xsl0401', {})
        local u
        T.waitFor(function()
            topUp(T)
            u = eng:GetFocusUnit()
            return u and u:GetFractionComplete() >= 0.9
        end, 60)
        IssueClearCommands({ eng })
        eng:Destroy()
        T.check('523: the set-up: a Ythotha at 90 % built', u ~= nil and u:GetFractionComplete() < 1, true)
        if u then
            local b0 = beings()
            u:Kill()
            T.waitFor(function() return u:BeenDestroyed() end, 20)
            WaitTicks(5)
            T.check('523: a Ythotha killed unfinished leaves no energy being', beings() - b0, 0)
        end
        for _, b in ArmyBrains[T.army]:GetListOfUnits(categories.ALLUNITS, false) do
            if b:GetUnitId() == 'xsl0402' then b:Destroy() end
        end
        -- a finished one, reclaimed
        local y = at(T, 'xsl0401', cx, cz)
        local rec = at(T, 'xsl0105', cx - 16, cz)
        WaitTicks(5)
        rec:SetBuildRate(100000)
        local b1 = beings()
        IssueReclaim({ rec }, y)
        T.waitFor(function() topUp(T) return y:BeenDestroyed() end, 40)
        WaitTicks(5)
        T.note('523: the finished Ythotha ' .. (y:BeenDestroyed() and 'was reclaimed' or 'was NOT reclaimed'))
        T.check('523: a finished Ythotha reclaimed leaves an energy being', beings() - b1, 1)
        for _, b in ArmyBrains[T.army]:GetListOfUnits(categories.ALLUNITS, false) do
            if b:GetUnitId() == 'xsl0402' then b:Destroy() end
        end
        T.clear({ rec })
    end

    FixTests['p3b7_paragon'] = function(T)
        local cx, cz = dry(T, { { 80, 80 }, { -80, 80 }, { 80, -80 }, { -80, -80 } }, 14)
        local par = at(T, 'xab1401', cx, cz)
        local gen = at(T, 'ueb1301', cx + 12, cz, 3)
        WaitSeconds(1)
        local g0 = gen:GetHealth()
        par:Kill()
        WaitSeconds(3)
        T.note(string.format('524: a Paragon dies 12 from an enemy tech 3 power generator (%.0f health): it has %s left',
            g0, alive(gen) and string.format('%.0f', gen:GetHealth()) or 'nothing'))
        T.check('524: the Paragon\'s death blast destroys the generator', alive(gen), false)
        T.clear({ gen })
    end
end
