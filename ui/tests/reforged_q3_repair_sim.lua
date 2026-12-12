-- Repair (builder fact, 2026-12-11; clean-room F-sim-302, 306). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. What a repair costs (0.75 of the build cost rate, for the repairer and for an
-- engineer assisting it; building costs the whole rate), and the repairers of a structure that dies rebuilding it on
-- its wreck (a guard does not; a support commander that guarded it does).
do
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

    local rich = 0
    local function Rich(T, on)
        rich = rich + 1
        if not on then return end
        local mine = rich
        local brain = ArmyBrains[T.army]
        brain:GiveStorage('ENERGY', 20000)
        brain:GiveStorage('MASS', 5000)
        ForkThread(function()
            while rich == mine do
                brain:GiveResource('ENERGY', 20000)
                brain:GiveResource('MASS', 5000)
                WaitTicks(1)
            end
        end)
    end

    Q3Tests['repair 1 cost'] = function(T)
        Rich(T, true)
        local tank = T.spawn('uel0201', 30, 30)
        local e1 = T.spawn('uel0105', 26, 26)
        local e2 = T.spawn('uel0105', 24, 28)
        WaitTicks(3)
        local tbp = tank:GetBlueprint()
        local max = tank:GetMaxHealth()
        tank:SetHealth(tank, max * 0.5)
        local time, energy, mass = e1:GetBuildCosts(tbp)
        local fullMass, fullEnergy = mass / time, energy / time
        IssueRepair({ e1 }, tank)
        T.waitFor(function() return e1:IsUnitState('Repairing') end, 10)
        WaitTicks(5)
        IssueGuard({ e2 }, e1)
        T.waitFor(function() return e2:GetFocusUnit() == tank end, 10)
        WaitTicks(3)
        local want = T.reforged and 0.75 or 1
        local mode = T.reforged and '' or 'Vanilla: '
        T.note(string.format('repairer: mass %.4f/s energy %.3f/s; whole build rate %.4f / %.3f', e1:GetConsumptionPerSecondMass(),
            e1:GetConsumptionPerSecondEnergy(), fullMass, fullEnergy))
        T.near(mode .. 'the repairer spends mass at ' .. want .. ' of the build rate', e1:GetConsumptionPerSecondMass() / fullMass, want, 0.01)
        T.near(mode .. 'the repairer spends energy at ' .. want .. ' of the build rate', e1:GetConsumptionPerSecondEnergy() / fullEnergy, want, 0.01)
        T.check('the assister repairs the tank too', e2:GetFocusUnit() == tank, true)
        T.near(mode .. 'the assister spends mass at ' .. want .. ' of the build rate', e2:GetConsumptionPerSecondMass() / fullMass, want, 0.01)
        -- the mass spent over the repair: want x the half of the tank's cost (both engineers)
        local spent = 0
        T.waitFor(function()
            spent = spent + (e1:GetConsumptionPerSecondMass() + e2:GetConsumptionPerSecondMass()) / 10
            return tank:GetHealth() >= max
        end, 60)
        T.note(string.format('repaired to %.1f of %.1f; mass spent %.2f of the half cost %.2f', tank:GetHealth(), max, spent,
            0.5 * tbp.Economy.BuildCostMass))
        T.near(mode .. 'mass spent on the half-health tank = ' .. want .. ' x half its mass', spent / (0.5 * tbp.Economy.BuildCostMass), want, 0.06)
        -- building an unfinished unit costs the whole rate
        IssueClearCommands({ e1, e2 })
        IssueBuildMobile({ e1 }, T.pos(40, 10), 'ueb1101', {})
        local g = nil
        T.waitFor(function()
            local f = e1:GetFocusUnit()
            if f and f:GetUnitId() == 'ueb1101' then g = f end
            return g ~= nil
        end, 15)
        WaitTicks(5)
        if g then
            local gt, ge, gm = e1:GetBuildCosts(g:GetBlueprint())
            T.near('building costs the whole build rate (mass)', e1:GetConsumptionPerSecondMass() / (gm / gt), 1, 0.01)
        end
        T.clear({ tank, e1, e2, g })
        Rich(T, false)
    end

    Q3Tests['repair 2 rebuild on the wreck'] = function(T)
        Rich(T, true)
        local radar = T.spawn('ueb3101', -30, 40)
        local r1 = T.spawn('uel0105', -36, 34)
        local r2 = T.spawn('uel0105', -24, 34)
        local guard = T.spawn('uel0105', -30, 32)
        local sacu = T.spawn('uel0301', -30, 48)
        WaitTicks(5)
        local at = radar:GetPosition()
        at = { at[1], at[2], at[3] }
        -- (the radar is held at 30 % health while they gather, so the repair does not end first)
        local low = radar:GetMaxHealth() * 0.3
        radar:SetHealth(radar, low)
        IssueRepair({ r1, r2 }, radar)
        IssueGuard({ guard, sacu }, radar)
        T.waitFor(function()
            if radar:GetHealth() > low then radar:SetHealth(radar, low) end
            return r1:IsUnitState('Repairing') and r2:IsUnitState('Repairing') and guard:GetFocusUnit() == radar
                and sacu:GetFocusUnit() == radar
        end, 20)
        T.note(string.format('repairing: %s %s; guard focus on the radar %s, sacu %s', tostring(r1:IsUnitState('Repairing')),
            tostring(r2:IsUnitState('Repairing')), tostring(guard:GetFocusUnit() == radar), tostring(sacu:GetFocusUnit() == radar)))
        radar:Kill(nil, 'Normal', 0)
        local function Rebuilding(e)
            local f = Alive(e) and e:GetFocusUnit()
            return f and f ~= radar and f:GetUnitId() == 'ueb3101' and VDist2(f:GetPosition()[1], f:GetPosition()[3], at[1], at[3]) < 1
        end
        T.waitFor(function() return Rebuilding(r1) and Rebuilding(r2) end, 20)
        local mode = T.reforged and '' or 'Vanilla: '
        T.check(mode .. 'the first repairer rebuilds the radar on its wreck', Rebuilding(r1) and true or false, T.reforged)
        T.check(mode .. 'the second repairer rebuilds the radar on its wreck', Rebuilding(r2) and true or false, T.reforged)
        T.check(mode .. 'the support commander that guarded it rebuilds it', Rebuilding(sacu) and true or false, T.reforged)
        local q = guard.GetCommandQueue and guard:GetCommandQueue() or {}
        T.check('the guard is given no build order of its own', table.getn(q) == 0 or not Rebuilding(guard), true)
        T.note('the guard\'s queue holds ' .. table.getn(q) .. ' orders; focus on the new radar: ' .. tostring(Rebuilding(guard) and true or false))
        -- a repairer that cannot build what died (a tech 1 engineer, a tech 2 radar): no build order, sent to its place
        local radar2 = T.spawn('ueb3201', -60, 40)
        local r4 = T.spawn('uel0105', -66, 34)
        WaitTicks(5)
        local at2 = radar2:GetPosition()
        at2 = { at2[1], at2[2], at2[3] }
        local low3 = radar2:GetMaxHealth() * 0.3
        radar2:SetHealth(radar2, low3)
        IssueRepair({ r4 }, radar2)
        T.waitFor(function()
            if radar2:GetHealth() > low3 then radar2:SetHealth(radar2, low3) end
            return r4:IsUnitState('Repairing')
        end, 15)
        T.note('the tech 1 engineer can build the tech 2 radar: ' .. tostring(r4:CanBuild('ueb3201')))
        radar2:Kill(nil, 'Normal', 0)
        WaitSeconds(6)
        local f4 = Alive(r4) and r4:GetFocusUnit()
        local q4 = r4.GetCommandQueue and r4:GetCommandQueue() or {}
        T.note('the tech 1 engineer after the tech 2 radar died: ' .. table.getn(q4) .. ' orders, its place '
            .. string.format('%.1f', VDist2(r4:GetPosition()[1], r4:GetPosition()[3], at2[1], at2[3])) .. ' away')
        T.check('a repairer that cannot build it starts no rebuild', f4 and f4:GetUnitId() == 'ueb3201' or false, false)
        T.check('the game goes on (no script stop): the engineer lives', Alive(r4) and true or false, true)
        T.clear({ r4 })
        for _, e in GetReclaimablesInRect(at2[1] - 3, at2[3] - 3, at2[1] + 3, at2[3] + 3) or {} do
            if IsProp(e) and not e:BeenDestroyed() then e:Destroy() end
        end
        -- a structure whose death leaves no wreck: nothing happens
        local g2 = T.spawn('ueb1101', 30, -40)
        local r3 = T.spawn('uel0105', 36, -34)
        WaitTicks(3)
        local low2 = g2:GetMaxHealth() * 0.3
        g2:SetHealth(g2, low2)
        IssueRepair({ r3 }, g2)
        T.waitFor(function()
            if g2:GetHealth() > low2 then g2:SetHealth(g2, low2) end
            return r3:IsUnitState('Repairing')
        end, 15)
        T.check("the generator's repairer is at work before it dies", r3:IsUnitState('Repairing'), true)
        g2:Kill(nil, 'Normal', 2)
        WaitSeconds(4)
        local f3 = Alive(r3) and r3:GetFocusUnit()
        T.check('overkilled (no wreck): its repairer does not rebuild it', f3 and f3:GetUnitId() == 'ueb1101' or false, false)
        T.clear({ r1, r2, guard, sacu, r3 })
        for _, e in GetReclaimablesInRect(at[1] - 3, at[3] - 3, at[1] + 3, at[3] + 3) or {} do
            if IsProp(e) and not e:BeenDestroyed() then e:Destroy() end
        end
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories.ueb3101 + categories.ueb1101, false) or {} do
            if u:IsBeingBuilt() then u:Destroy() end
        end
        Rich(T, false)
    end
end
