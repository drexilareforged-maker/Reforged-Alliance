-- Upgrade fields kept (builder fact, 2026-12-12; a check of fact.patch's HQ and support factories). TEST ONLY,
-- appended after ui/tests/reforged_q3_kit_sim.lua. The fields the factories package sets on an upgrade's new unit in
-- OnStartBuild (ReforgedUpgradeBase: the cost difference; DisallowCollisions: a support factory's upgrade) are read
-- every beat of the upgrade; the whole upgrade's draw is the difference; the finished unit is an HQ / support factory.
do
    local function Feed(T, ticks)
        local brain = ArmyBrains[T.army]
        brain:GiveStorage('ENERGY', 100000)
        brain:GiveStorage('MASS', 20000)
        ForkThread(function()
            for i = 1, ticks do
                brain:GiveResource('ENERGY', 100000)
                brain:GiveResource('MASS', 20000)
                WaitTicks(1)
            end
        end)
    end
    local function Find(T, id, p)
        for _, u in ArmyBrains[T.army]:GetUnitsAroundPoint(categories.ALLUNITS, p, 3, 'Ally') or {} do
            if not u:BeenDestroyed() and u:GetUnitId() == id and u:GetArmy() == T.army then return u end
        end
    end
    -- upgrades `f` into `to`; the fields watched every beat until the new unit is finished
    local function Watch(T, f, to, collide)
        local p = f:GetPosition()
        local from = f:GetBlueprint().Economy
        local tbp = __blueprints[to].Economy
        local wantM = math.max(0, tbp.BuildCostMass - from.BuildCostMass)
        local wantE = math.max(0, tbp.BuildCostEnergy - from.BuildCostEnergy)
        f:SetBuildRate(200)
        IssueUpgrade({ f }, to)
        T.check(to .. ': the upgrade starts', T.waitFor(function() return f:IsUnitState('Upgrading') end, 5), true)
        local shell = f:GetFocusUnit()
        local id = shell and shell:GetEntityId()
        local mass, energy, beats, lostBase, lostColl, lastFrac = 0, 0, 0, 0, 0, 0
        while shell and not shell:BeenDestroyed() and shell:GetFractionComplete() < 1 and beats < 900 do
            beats = beats + 1
            mass = mass + f:GetConsumptionPerSecondMass() * 0.1
            energy = energy + f:GetConsumptionPerSecondEnergy() * 0.1
            if shell.ReforgedUpgradeBase == nil then lostBase = lostBase + 1 end
            if collide and not shell.DisallowCollisions then lostColl = lostColl + 1 end
            lastFrac = shell:GetFractionComplete()
            WaitTicks(1)
        end
        T.waitFor(function() return f:BeenDestroyed() end, 5)
        T.note(string.format('%s: %d beats, last fraction %.3f, mass %.1f (want %d), energy %.1f (want %d)', to, beats, lastFrac, mass, wantM, energy, wantE))
        T.check(to .. ': the cost difference is on the new unit every beat', lostBase, 0)
        if collide then T.check(to .. ': the new unit stays free of collisions every beat', lostColl, 0) end
        T.near(to .. ': mass drawn by the whole upgrade (the difference)', mass, wantM, wantM * 0.03 + 5)
        T.near(to .. ': energy drawn by the whole upgrade (the difference)', energy, wantE, wantE * 0.03 + 20)
        local new = Find(T, to, p)
        T.check(to .. ': the new unit is finished, the same entity', new ~= nil and not new:IsBeingBuilt() and new:GetEntityId() == id, true)
        T.check(to .. ': the finished unit keeps no cost difference', new and new.ReforgedUpgradeBase, nil)
        return new
    end

    Q3Tests['upgfields 1 HQ and support upgrades'] = function(T)
        if not T.reforged then
            T.note('Vanilla: no HQ and support factories')
            return
        end
        Feed(T, 1200)
        local f1 = T.spawn('ueb0101', 40, 40)
        WaitTicks(2)
        local hq = Watch(T, f1, 'ueb0201', false)
        local f2 = T.spawn('ueb0101', 40, 70)
        WaitTicks(3)
        T.check('with the HQ: the T1 factory may upgrade to the support factory', f2:CanBuild('ueb0211'), true)
        local sup = Watch(T, f2, 'ueb0211', true)
        if sup then
            WaitTicks(2)
            T.check('the support factory builds T2 tanks (support status)', sup:CanBuild('uel0202'), true)
            T.check('the support factory is not an HQ', EntityCategoryContains(categories.REFORGEDHQ, sup), false)
            T.note('the finished support factory: DisallowCollisions = ' .. tostring(sup.DisallowCollisions))
        end
        T.clear({ hq, sup })
    end
end
