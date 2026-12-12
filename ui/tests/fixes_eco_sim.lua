-- Checks of the economy and building fixes (builder bugs2, 2026-12-11; clean-room sim.md group F, "Economy and
-- building"). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as -ThreeArmies.
-- Each check logs what the game did; the wanted answers are the fixed game's (a Vanilla run shows the original's).
--   F-sim-556: a factory killed, or removed, part way through a unit takes the unit with it; a finished unit that
--              rolled off is not touched.
--   F-sim-620: a commander repaired through a stall and through a negative income stays a finished unit.
--   F-sim-549: a paused engineer that rolls on to its next structure draws nothing until it is unpaused.
--   F-sim-550: a factory pays the full cost of every unit, with cancels and re-queues between.
--   F-sim-552: an enhancement cancelled at 99 % and given again costs its full price in all; the UEF commander's
--              drones: never more than its enhancements give.
FixTests['eco'] = function(T)
    local brain = ArmyBrains[T.army]
    -- an economy that never stalls: generators, fabricators and storage beside the base
    local eco = {}
    for i = 0, 3 do
        table.insert(eco, T.spawn('ueb1301', -60, -60 + i * 14))
        table.insert(eco, T.spawn('ueb1106', -45, -60 + i * 4))
        table.insert(eco, T.spawn('ueb1105', -40, -60 + i * 4))
    end
    WaitSeconds(2)
    brain:GiveResource('MASS', 100000)
    brain:GiveResource('ENERGY', 1000000)
    local function topUp()
        brain:GiveResource('MASS', 100000)
        brain:GiveResource('ENERGY', 1000000)
    end
    local function cost(id) return __blueprints[id].Economy.BuildCostMass end
    local function building(f) return f:GetFocusUnit() or f.UnitBeingBuilt end
    local function buildTo(f, id, frac, seconds)
        IssueBuildFactory({ f }, id, 1)
        local u
        T.waitFor(function()
            topUp()
            u = building(f)
            return u and not u.Dead and u:GetFractionComplete() >= frac
        end, seconds or 60)
        return u
    end
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end

    -- F-sim-556 (a): a land factory killed at half a tank
    local f1 = T.spawn('ueb0101', 40, 40)
    WaitTicks(5)
    local tank = buildTo(f1, 'uel0201', 0.5)
    T.note(string.format('556: the tank at %.2f when its factory is killed', tank and tank:GetFractionComplete() or -1))
    f1:Kill()
    T.waitFor(function() return not alive(tank) end, 10)
    T.check('556: a killed factory takes its half-built tank', alive(tank), false)
    -- (b) a factory destroyed another way (as a reclaim or a transfer does) at half a tank
    local f2 = T.spawn('ueb0101', 40, 70)
    WaitTicks(5)
    local tank2 = buildTo(f2, 'uel0201', 0.5)
    f2:Destroy()
    T.waitFor(function() return not alive(tank2) end, 10)
    T.check('556: a removed factory takes its half-built tank', alive(tank2), false)
    -- (c) a naval factory killed at half a frigate
    local wx, wz = T.water(6)
    if wx then
        local f3 = T.spawnAt('ueb0103', wx, wz)
        WaitTicks(5)
        local frigate = buildTo(f3, 'ues0103', 0.5, 120)
        T.note(string.format('556: the frigate at %.2f when its naval factory is killed',
            frigate and frigate:GetFractionComplete() or -1))
        f3:Kill()
        T.waitFor(function() return not alive(frigate) end, 20)
        T.check('556: a killed naval factory takes its half-built frigate', alive(frigate), false)
    else
        T.note('556: no deep water near the player; the naval case is not run')
    end
    -- (d) a factory killed after its tank finished and drove off
    local f4 = T.spawn('ueb0101', 70, 40)
    WaitTicks(5)
    local done = buildTo(f4, 'uel0201', 1.0)
    T.waitFor(function() topUp() return done and not done:IsUnitState('BeingBuilt') and not building(f4) end, 30)
    WaitSeconds(5)
    f4:Kill()
    WaitSeconds(3)
    T.check('556: a killed factory leaves the finished tank it built', alive(done), true)
    T.clear({ done })

    -- F-sim-620: the commander repaired through a stall, then through a negative income
    local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
    cdr:SetHealth(cdr, cdr:GetMaxHealth() * 0.4)
    local engs = { T.spawn('uel0105', 5, 5), T.spawn('uel0105', -5, 5), T.spawn('uel0105', 5, -5) }
    WaitTicks(5)
    IssueRepair(engs, cdr)
    local drain = T.spawn('ueb1101', -20, -20)
    WaitTicks(2)
    local worst, beingBuilt = 1, false
    for i = 1, 300 do
        brain:TakeResource('ENERGY', 1000000)
        brain:TakeResource('MASS', 100000)
        if i == 150 and drain and not drain.Dead then drain:SetProductionPerSecondEnergy(-100000) end
        worst = math.min(worst, cdr:GetFractionComplete())
        if cdr:IsUnitState('BeingBuilt') then beingBuilt = true end
        WaitTicks(1)
    end
    T.note(string.format('620: the commander at %.0f of %.0f health; its least fraction complete %.4f', cdr:GetHealth(),
        cdr:GetMaxHealth(), worst))
    T.check('620: the commander stays finished through a stall and a negative income', worst == 1 and not beingBuilt, true)
    T.check('620: the player is still in the game', brain:IsDefeated(), false)
    T.clear(engs)
    T.clear({ drain })
    cdr:SetHealth(cdr, cdr:GetMaxHealth())
    topUp()

    -- F-sim-549: an engineer paused as it finishes its first of three generators
    local eng = T.spawn('uel0105', 20, -20)
    WaitTicks(5)
    local sites = { { 26, -40 }, { 34, -40 }, { 42, -40 } }
    for _, s in sites do
        IssueBuildMobile({ eng }, { T.origin[1] + s[1], 0, T.origin[3] + s[2] }, 'ueb1101', {})
    end
    local first
    T.waitFor(function()
        topUp()
        first = first or eng:GetFocusUnit()
        return first and first:GetFractionComplete() >= 1
    end, 60)
    eng:SetPaused(true)
    local drawn, startedNext = 0, false
    for i = 1, 100 do
        topUp()
        drawn = drawn + eng:GetConsumptionPerSecondMass() + eng:GetConsumptionPerSecondEnergy()
        local fu = eng:GetFocusUnit()
        if fu and fu ~= first then startedNext = true end
        WaitTicks(1)
    end
    T.note(string.format('549: paused 10 s after its first generator: drew %.1f (a sum of per-second rates), %s', drawn,
        startedNext and 'its next structure begun' or 'no next structure begun'))
    T.check('549: a paused engineer draws nothing on its next structure', drawn, 0)
    eng:SetPaused(false)
    T.waitFor(function() topUp() return eng:GetConsumptionPerSecondEnergy() > 0 end, 30)
    T.check('549: and draws again once unpaused', eng:GetConsumptionPerSecondEnergy() > 0, true)
    IssueClearCommands({ eng })
    T.clear({ eng })

    -- F-sim-550: five tanks with a cancel and a re-queue part way through each; what the factory drew in all
    local f5 = T.spawn('ueb0101', 70, 70)
    WaitTicks(5)
    local paid, made = 0, 0
    local seen = {}
    local function sample()
        topUp()
        paid = paid + f5:GetConsumptionPerSecondMass() * 0.1
        local u = building(f5)
        if u and not seen[u] then seen[u] = true end
    end
    for n = 1, 5 do
        IssueBuildFactory({ f5 }, 'uel0201', 1)
        for i = 1, 40 do sample() WaitTicks(1) end
        IssueClearFactoryCommands({ f5 })
        for i = 1, 5 do sample() WaitTicks(1) end
        IssueBuildFactory({ f5 }, 'uel0201', 1)
        T.waitFor(function()
            sample()
            local u = building(f5)
            return u and u:GetFractionComplete() >= 1
        end, 60)
        for i = 1, 30 do sample() WaitTicks(1) end
    end
    local tanks = 0
    for u in seen do
        if not u.Dead and not u:BeenDestroyed() and u:GetFractionComplete() >= 1 then tanks = tanks + 1 end
    end
    T.note(string.format('550: %d tanks finished, %.0f mass drawn, %.0f each by the blueprint', tanks, paid, cost('uel0201')))
    T.check('550: the factory drew at least the full cost of the tanks it finished', paid >= tanks * cost('uel0201') * 0.99, true)
    for u in seen do
        if not u.Dead and not u:BeenDestroyed() then u:Destroy() end
    end
    T.clear({ f5 })

    -- F-sim-552 (a): the commander's enhancement cancelled at 99 % and given again
    local enh = 'AdvancedEngineering'
    local bpE = cdr:GetBlueprint().Enhancements[enh]
    if bpE then
        local spent = 0
        IssueScript({ cdr }, { TaskName = 'EnhanceTask', Enhancement = enh })
        T.waitFor(function()
            topUp()
            spent = spent + cdr:GetConsumptionPerSecondMass() * 0.1
            return cdr:GetWorkProgress() >= 0.99
        end, 120)
        IssueClearCommands({ cdr })
        WaitTicks(5)
        local had = cdr:HasEnhancement(enh)
        IssueScript({ cdr }, { TaskName = 'EnhanceTask', Enhancement = enh })
        T.waitFor(function()
            topUp()
            spent = spent + cdr:GetConsumptionPerSecondMass() * 0.1
            return cdr:HasEnhancement(enh)
        end, 120)
        T.note(string.format('552: %s: %.0f mass drawn in all, %.0f by the blueprint; installed after the cancel: %s', enh,
            spent, bpE.BuildCostMass, tostring(had)))
        T.check('552: a cancelled enhancement is not installed', had, false)
        T.check('552: the enhancement given again costs its full price in all', spent >= bpE.BuildCostMass * 0.99, true)
    else
        T.note('552: the commander has no ' .. enh)
    end
    -- (b) the UEF commander's drones
    local uef = T.spawn('uel0001', -30, 30)
    WaitTicks(5)
    local function pods()
        local n = 0
        for _, u in brain:GetListOfUnits(categories.uea0001, false) do
            if not u.Dead then n = n + 1 end
        end
        return n
    end
    uef:CreateEnhancement('LeftPod')
    WaitTicks(2)
    uef:CreateEnhancement('RightPod')
    WaitTicks(5)
    T.check('552: two drone enhancements, two drones', pods(), 2)
    if uef.RightPod and not uef.RightPod.Dead then uef.RightPod:Kill() end
    WaitSeconds(3)
    T.check('552: the right drone killed, one drone left', pods(), 1)
    if uef.LeftPod and not uef.LeftPod.Dead then uef.LeftPod:Kill() end
    WaitSeconds(3)
    T.check('552: the left drone killed too, none left', pods(), 0)
    T.clear({ uef })
    T.clear(eco)
end
