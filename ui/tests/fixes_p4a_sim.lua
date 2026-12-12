-- Checks of group F's P3 entries, part 2a: economy and building (builder bugs2, fifth shift, 2026-12-11; clean-room
-- sim.md group F). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as
-- -ThreeArmies (army 2 the ally, army 3 the enemy). The wanted answers are the fixed game's; a Vanilla run shows the
-- original's.
--   F-sim-551: a resource gift to an enemy or to the giver itself moves nothing.
--   F-sim-553: a hatched crab egg cannot be reclaimed, and one killed after hatching leaves no wreck.
--   F-sim-554: an engineer that helped an enhancement and then repairs the unit pays what a fresh repairer pays.
--   F-sim-557: an extractor that is upgrading can be reclaimed; a structure being built is reclaimed to the end while
--              an engineer goes on building it.
--   F-sim-559: an engineer keeps its health when the naval structure it built dies in the beat it is finished.
--   F-sim-560: a builder never puts work into a structure while it moves (build, then move / guard orders).
--   F-sim-562: engineers guarding a shield generator go to work within 2 beats of a hit on its bubble, pay while they
--              restore it and nothing once it is full.
--   F-sim-563: a UEF tech 3 gunship pays its jammer upkeep.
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
    local function wrecksNear(p, r)
        local n, mass = 0, 0
        for _, e in GetReclaimablesInRect(Rect(p[1] - r, p[3] - r, p[1] + r, p[3] + r)) or {} do
            if IsProp(e) and not e:BeenDestroyed() and (e.MaxMassReclaim or 0) > 0 and e.AssociatedBP then
                n = n + 1
                mass = mass + (e.MaxMassReclaim or 0)
            end
        end
        return n, mass
    end

    FixTests['p4a1_gifts'] = function(T)
        local real = OkayToMessWithArmy
        OkayToMessWithArmy = function(army) return army == T.army end
        local b1, b3 = ArmyBrains[1], ArmyBrains[3]
        b1:GiveResource('MASS', 400)
        b1:GiveResource('ENERGY', 4000)
        WaitTicks(2)
        local m1, e1, m3 = b1:GetEconomyStored('MASS'), b1:GetEconomyStored('ENERGY'), b3:GetEconomyStored('MASS')
        DoCallback('GiveResourcesToPlayer', { From = 1, To = 3, Mass = 0.5, Energy = 0.5 })
        WaitTicks(1)
        T.note(string.format('551: to the enemy: the giver %.0f -> %.0f mass, the enemy %.0f -> %.0f', m1,
            b1:GetEconomyStored('MASS'), m3, b3:GetEconomyStored('MASS')))
        T.check('551: a gift to an enemy takes nothing from the giver', b1:GetEconomyStored('MASS') >= m1 * 0.9
            and b1:GetEconomyStored('ENERGY') >= e1 * 0.9, true)
        local before = b1:GetEconomyStored('MASS')
        DoCallback('GiveResourcesToPlayer', { From = 1, To = 1, Mass = 1, Energy = 0 })
        WaitTicks(1)
        T.check('551: a gift to the giver itself changes nothing', b1:GetEconomyStored('MASS') >= before * 0.9, true)
        OkayToMessWithArmy = real
    end

    FixTests['p4a2_eggs'] = function(T)
        local cx, cz = dry(T, spots, 8)
        local eggBp = 'xrl0002'
        local hatch = string.lower(__blueprints[eggBp].Economy.BuildUnit or '')
        local egg = at(T, eggBp, cx, cz)
        local p = egg:GetPosition()
        p = { p[1], p[2], p[3] }
        WaitTicks(3)
        local crab = nil
        for _, u in GetUnitsInRect(Rect(p[1] - 4, p[3] - 4, p[1] + 4, p[3] + 4)) or {} do
            if u ~= egg and u:GetArmy() == T.army and u:GetUnitId() == hatch then crab = u end
        end
        T.check('553: the set-up: the finished egg hatched its unit (' .. hatch .. ')', crab ~= nil, true)
        local eng = at(T, 'url0105', cx + 5, cz)
        WaitTicks(2)
        IssueReclaim({ eng }, egg)
        local took = T.waitFor(function()
            return alive(egg) and eng:IsUnitState('Reclaiming') and eng:GetFocusUnit() == egg
        end, 4)
        T.note('553: the engineer ' .. (took and 'reclaims' or 'does not reclaim') .. ' the hatched egg')
        T.check('553: a hatched egg cannot be reclaimed', took, false)
        T.clear({ eng, crab })
        WaitTicks(2)
        -- a second egg, killed right after it hatched
        local egg2 = at(T, eggBp, cx - 10, cz + 10)
        local p2 = egg2:GetPosition()
        p2 = { p2[1], p2[2], p2[3] }
        WaitTicks(3)
        for _, u in GetUnitsInRect(Rect(p2[1] - 4, p2[3] - 4, p2[1] + 4, p2[3] + 4)) or {} do
            if u ~= egg2 and u:GetUnitId() == hatch then u:Destroy() end
        end
        local n0 = wrecksNear(p2, 5)
        if alive(egg2) then egg2:Kill() end
        WaitSeconds(3)
        local n, mass = wrecksNear(p2, 5)
        T.note(string.format('553: an egg killed after it hatched: %d wreck(s), %.0f mass (paid %d)', n - n0, mass,
            __blueprints[eggBp].Economy.BuildCostMass or 0))
        T.check('553: an egg killed after it hatched leaves no wreck', n - n0, 0)
        T.clear({ egg, egg2 })
    end

    FixTests['p4a3_repair'] = function(T)
        local cx, cz = dry(T, spots, 10)
        local scuBp = 'uel0301'
        local enh, bt = nil, nil
        for name, e in __blueprints[scuBp].Enhancements or {} do
            if type(e) == 'table' and e.BuildTime and e.Slot and not e.Prerequisite and not string.find(name, 'Remove')
                and (e.BuildCostMass or 0) > 0 and (not bt or e.BuildTime < bt) then
                enh, bt = name, e.BuildTime
            end
        end
        local scu = at(T, scuBp, cx, cz)
        local helper = at(T, 'uel0105', cx + 6, cz)
        local fresh = at(T, 'uel0105', cx - 6, cz)
        WaitTicks(5)
        topUp(T)
        T.note('554: the enhancement ' .. tostring(enh) .. ' (build time ' .. tostring(bt) .. ')')
        IssueScript({ scu }, { TaskName = 'EnhanceTask', Enhancement = enh })
        WaitTicks(3)
        IssueGuard({ helper }, scu)
        local helped = T.waitFor(function() topUp(T) return helper:GetFocusUnit() == scu and scu:IsUnitState('Enhancing') end, 10)
        T.check('554: the set-up: an engineer helps the enhancement', helped, true)
        WaitSeconds(1)
        scu:SetBuildRate(bt or 100)
        local done = T.waitFor(function() topUp(T) return not scu:IsUnitState('Enhancing') end, 30)
        T.check('554: the set-up: the enhancement is done', done, true)
        WaitSeconds(1)
        scu:SetHealth(scu, scu:GetMaxHealth() * 0.4)
        IssueRepair({ fresh }, scu)
        T.waitFor(function()
            topUp(T)
            return helper:IsUnitState('Repairing') and fresh:IsUnitState('Repairing')
        end, 10)
        WaitSeconds(1)
        local a, b = helper:GetConsumptionPerSecondMass(), fresh:GetConsumptionPerSecondMass()
        local ae, be = helper:GetConsumptionPerSecondEnergy(), fresh:GetConsumptionPerSecondEnergy()
        T.note(string.format('554: repairing the support commander: the helper %.2f mass/s %.1f energy/s, a fresh engineer %.2f / %.1f',
            a, ae, b, be))
        T.check('554: the set-up: both repair', helper:IsUnitState('Repairing') and fresh:IsUnitState('Repairing'), true)
        T.check('554: the helper pays what a fresh repairer pays', b > 0 and math.abs(a - b) <= 0.05 * b + 0.01
            and math.abs(ae - be) <= 0.05 * be + 0.1, true)
        T.clear({ scu, helper, fresh })
    end

    FixTests['p4a4_reclaim'] = function(T)
        local cx, cz = dry(T, spots, 8)
        local mex = at(T, 'ueb1103', cx, cz)
        WaitTicks(5)
        topUp(T)
        mex:SetBuildRate(0.5)
        IssueUpgrade({ mex }, 'ueb1202')
        local up = nil
        T.waitFor(function()
            topUp(T)
            up = mex:GetFocusUnit()
            return mex:IsUnitState('Upgrading') and up and up ~= mex
        end, 10)
        T.check('557: the set-up: the extractor is upgrading', mex:IsUnitState('Upgrading'), true)
        local engs = {}
        for i = 1, 4 do table.insert(engs, at(T, 'uel0105', cx + 4 + i, cz + 3)) end
        WaitTicks(2)
        IssueReclaim(engs, mex)
        local gone = T.waitFor(function() topUp(T) return not alive(mex) end, 45)
        T.note('557: the upgrading extractor ' .. (gone and 'was reclaimed' or 'is still there after 45 s') ..
            '; its upgrade ' .. ((up and alive(up)) and 'is left' or 'is gone'))
        T.check('557: an upgrading extractor can be reclaimed', gone, true)
        T.clear({ mex, up })
        T.clear(engs)
        WaitTicks(2)
        -- a structure being built, reclaimed while an engineer goes on building it
        local bx, bz = dry(T, { { -60, 0 }, { 0, -60 }, { 60, 0 }, { 0, 60 } }, 6)
        local builder = at(T, 'uel0105', bx - 6, bz)
        WaitTicks(2)
        IssueBuildMobile({ builder }, abs(T, bx, bz), 'ueb1101', {})
        local s = nil
        T.waitFor(function()
            topUp(T)
            s = builder:GetFocusUnit()
            return s and s:GetFractionComplete() >= 0.3
        end, 30)
        T.check('557: the set-up: a power generator under construction', s ~= nil, true)
        if not s then return end
        local rec = {}
        for i = 1, 3 do table.insert(rec, at(T, 'uel0105', bx + 6, bz - 2 + 2 * i)) end
        WaitTicks(2)
        IssueReclaim(rec, s)
        local frac = { s:GetFractionComplete() }
        local gone2 = T.waitFor(function() topUp(T) return not alive(s) end, 45)
        T.note(string.format('557: reclaimed from %.2f built while its builder builds on: %s', frac[1],
            gone2 and 'gone' or string.format('still there at %.2f', alive(s) and s:GetFractionComplete() or -1)))
        T.check('557: a structure being built is reclaimed to the end while it is built on', gone2, true)
        T.clear({ s, builder })
        T.clear(rec)
    end

    FixTests['p4a5_naval'] = function(T)
        local wx, wz = T.water(3)
        T.check('559: the set-up: deep water near the commander', wx ~= nil, true)
        if not wx then return end
        local eng = T.spawnAt('ual0105', wx + 6, wz)
        WaitTicks(5)
        topUp(T)
        local h0 = eng:GetHealth()
        IssueBuildMobile({ eng }, { wx, 0, wz }, 'uab3102', {})
        local s = nil
        T.waitFor(function()
            topUp(T)
            s = eng:GetFocusUnit()
            return s and s ~= eng and s:GetFractionComplete() > 0
        end, 30)
        T.check('559: the set-up: a naval structure under construction', s ~= nil, true)
        if not s then return end
        local killedAt = nil
        local orig = s.OnStopBeingBuilt
        s.OnStopBeingBuilt = function(self, builder, layer)
            orig(self, builder, layer)
            killedAt = GetGameTick()
            self:Kill()
        end
        T.waitFor(function() topUp(T) return killedAt ~= nil or not alive(s) end, 60)
        WaitTicks(5)
        local h1 = alive(eng) and eng:GetHealth() or 0
        T.note(string.format('559: killed in the beat it was finished (%s); the engineer %.0f -> %.0f', tostring(killedAt), h0, h1))
        T.check('559: the set-up: the structure died as it was finished', killedAt ~= nil, true)
        T.check("559: the engineer's health is untouched", h1 >= h0 - 0.5, true)
        T.clear({ eng, s })
    end

    FixTests['p4a6_movebuild'] = function(T)
        local cx, cz = dry(T, { { -40, 40 }, { 40, -40 }, { 40, 40 }, { -40, -40 } }, 10)
        local tank = at(T, 'uel0201', cx - 20, cz - 20)
        local function run(name, after)
            local eng = at(T, 'uel0105', cx - 8, cz)
            WaitTicks(3)
            IssueBuildMobile({ eng }, abs(T, cx, cz), 'ueb1101', {})
            local s = nil
            T.waitFor(function()
                topUp(T)
                s = eng:GetFocusUnit()
                return s and s:GetFractionComplete() > 0.05
            end, 30)
            if not s then
                T.check('560: the set-up (' .. name .. '): a build under way', false, true)
                T.clear({ eng })
                return
            end
            after(eng, s)
            local bad, moved = 0, 0
            local last, lp = s:GetFractionComplete(), eng:GetPosition()
            lp = { lp[1], lp[3] }
            for i = 1, 60 do
                topUp(T)
                WaitTicks(1)
                if not alive(s) or not alive(eng) then break end
                local p = eng:GetPosition()
                local dx, dz = p[1] - lp[1], p[3] - lp[2]
                local sp = math.sqrt(dx * dx + dz * dz) * 10
                local f = s:GetFractionComplete()
                if sp > 0.5 then
                    moved = moved + 1
                    if f > last then bad = bad + 1 end
                end
                last, lp = f, { p[1], p[3] }
            end
            T.note(string.format('560: %s: %d beats moving, %d of them with build progress', name, moved, bad))
            T.check('560: ' .. name .. ': no build progress while the builder moves (3 beats of slowing allowed)', bad <= 3, true)
            T.clear({ eng, s })
            WaitTicks(2)
        end
        run('build, then a move', function(eng, s)
            IssueClearCommands({ eng })
            IssueMove({ eng }, abs(T, cx - 60, cz))
        end)
        run('build, then a queued move', function(eng, s)
            IssueMove({ eng }, abs(T, cx - 60, cz))
        end)
        run('build, then guarding a moving tank', function(eng, s)
            IssueMove({ tank }, abs(T, cx - 60, cz + 40))
            IssueClearCommands({ eng })
            IssueGuard({ eng }, tank)
        end)
        T.clear({ tank })
    end

    FixTests['p4a7_shieldassist'] = function(T)
        local cx, cz = dry(T, spots, 10)
        local foe = at(T, 'uel0201', cx + 80, cz + 80, 3)
        foe:SetCanTakeDamage(false)
        IssueStop({ foe })
        foe:SetFireState(1)
        local pw = at(T, 'uab1301', cx - 20, cz - 20)
        local gen = at(T, 'uab4202', cx, cz)
        local engs = {}
        for i = 1, 5 do table.insert(engs, at(T, 'ual0105', cx - 8 + 3 * i, cz - 8)) end
        T.waitFor(function() topUp(T) return gen.MyShield and gen.MyShield:IsOn() end, 15)
        WaitSeconds(2)
        IssueGuard(engs, gen)
        WaitSeconds(2)
        local s = gen.MyShield
        T.check('562: the set-up: the bubble is up', s and s:IsOn() or false, true)
        if not s then return end
        local function spend()
            local m, e = 0, 0
            for _, u in engs do
                if alive(u) then
                    m = m + u:GetConsumptionPerSecondMass()
                    e = e + u:GetConsumptionPerSecondEnergy()
                end
            end
            return m, e
        end
        local m0, e0 = spend()
        T.note(string.format('562: guards at a full bubble spend %.2f mass/s, %.1f energy/s', m0, e0))
        local seen = {}
        for _, g in gen:GetGuards() or {} do
            table.insert(seen, string.format('%s q%d%s%s', g:GetUnitId(), table.getn(g:GetCommandQueue() or {}),
                g:GetGuardedUnit() == gen and ' guarding' or '', g:GetFocusUnit() == gen and ' focused' or ''))
        end
        T.note('562: the generator\'s guards: ' .. table.concat(seen, ', '))
        local hit = math.floor(s:GetMaxHealth() * 0.6)
        Damage(foe, gen:GetPosition(), s, hit, 'Normal')
        local tick0 = GetGameTick()
        local first = nil
        T.waitFor(function()
            topUp(T)
            for _, u in engs do
                if u:IsUnitState('Repairing') or u:IsUnitState('Guarding') and u:GetFocusUnit() == gen and u:GetConsumptionPerSecondEnergy() > 0 then
                    first = GetGameTick() - tick0
                    return true
                end
            end
        end, 5)
        local h1 = s:GetHealth()
        WaitSeconds(2)
        local m1, e1 = spend()
        local h2 = s:GetHealth()
        T.note(string.format('562: bubble hit for %d: guards at work after %s beats; %.2f mass/s, %.1f energy/s; bubble %.0f -> %.0f in 2 s',
            hit, tostring(first), m1, e1, h1, h2))
        T.check('562: the bubble comes back up', h2 > h1, true)
        T.check('562: the guards pay while they restore it', m1 + e1 > 0, true)
        T.check('562: the guards go to work within 2 beats of the hit', first ~= nil and first <= 2, true)
        local full = T.waitFor(function() topUp(T) return s:GetHealth() >= s:GetMaxHealth() end, 60)
        WaitSeconds(2)
        local m2, e2 = spend()
        T.note(string.format('562: the bubble %s; guards then spend %.2f mass/s, %.1f energy/s', full and 'full' or 'not full', m2, e2))
        T.check('562: the guards pay nothing once the bubble is full', full and m2 + e2 <= 0.01, true)
        T.clear({ gen, pw, foe })
        T.clear(engs)
    end

    FixTests['p4a8_broadsword'] = function(T)
        local cx, cz = dry(T, spots, 6)
        local bp = __blueprints['uea0305']
        local upkeep = bp.Economy.MaintenanceConsumptionPerSecondEnergy or 0
        local mine = at(T, 'uea0305', cx, cz)
        local theirs = at(T, 'uea0305', cx + 10, cz, 3)
        WaitSeconds(3)
        T.note(string.format('563: blueprint upkeep %s energy/s; the player %s, army 3 %s (brains %s / %s)', upkeep,
            mine:GetConsumptionPerSecondEnergy(), theirs:GetConsumptionPerSecondEnergy(),
            tostring(ArmyBrains[1].BrainType), tostring(ArmyBrains[3].BrainType)))
        if upkeep <= 0 then
            T.note('563: the blueprint has no jammer upkeep (the original game\'s): nothing to pay')
        else
            local on = mine:IsIntelEnabled('Jammer')
            if not on then
                mine:SetScriptBit('RULEUTC_JammingToggle', false)
                WaitSeconds(3)
            end
            T.note(string.format("563: the player's jammer %s; %.1f energy/s", mine:IsIntelEnabled('Jammer') and 'on' or 'off',
                mine:GetConsumptionPerSecondEnergy()))
            T.check('563: a working jammer pays its upkeep', mine:IsIntelEnabled('Jammer') and
                mine:GetConsumptionPerSecondEnergy() >= upkeep * 0.5, true)
        end
        T.clear({ mine, theirs })
    end
end
