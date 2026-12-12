-- Upgrades keep the damage, and the new shell cannot be hit (builder fact, 2026-12-12; clean-room F-sim-309). TEST
-- ONLY, appended after ui/tests/reforged_q3_kit_sim.lua. A tech 1 extractor missing 200 becomes a tech 2 extractor
-- missing 200; a blast during an upgrade hurts the old structure, not the new shell.
do
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
    local function Feed(T, ticks)
        local brain = ArmyBrains[T.army]
        brain:GiveStorage('ENERGY', 50000)
        brain:GiveStorage('MASS', 10000)
        ForkThread(function()
            for i = 1, ticks do
                brain:GiveResource('ENERGY', 50000)
                brain:GiveResource('MASS', 10000)
                WaitTicks(1)
            end
        end)
    end
    local function Find(T, id, p)
        for _, u in ArmyBrains[T.army]:GetUnitsAroundPoint(categories.ALLUNITS, p, 3, 'Ally') or {} do
            if not u:BeenDestroyed() and u:GetUnitId() == id and u:GetArmy() == T.army then return u end
        end
    end

    Q3Tests['upgrades 1 damage carries over'] = function(T)
        Feed(T, 900)
        local mex = T.spawn('ueb1103', 30, -50)
        WaitTicks(2)
        local p = mex:GetPosition()
        local oldMax = mex:GetMaxHealth()
        mex:SetHealth(mex, oldMax - 200)
        mex:SetBuildRate(300)
        IssueUpgrade({ mex }, 'ueb1202')
        local new = nil
        T.waitFor(function()
            new = Find(T, 'ueb1202', p)
            return new ~= nil and not new:IsBeingBuilt() and mex:BeenDestroyed()
        end, 60)
        T.check('the extractor is upgraded', new ~= nil and not new:IsBeingBuilt(), true)
        if new then
            WaitTicks(1)
            local missing = new:GetMaxHealth() - new:GetHealth()
            T.note(string.format('tech 1 max %.1f missing 200 -> tech 2 max %.1f missing %.1f', oldMax, new:GetMaxHealth(), missing))
            if T.reforged then
                T.near('the tech 2 extractor misses the same 200', missing, 200, 0.5)
            else
                T.near('Vanilla: the health fraction is kept', missing, new:GetMaxHealth() * 200 / oldMax, 0.5)
            end
        end
        T.clear({ new })
    end

    Q3Tests['upgrades 2 shell not hit'] = function(T)
        Feed(T, 600)
        local mex = T.spawn('ueb1103', 50, -50)
        WaitTicks(2)
        local p = mex:GetPosition()
        mex:SetBuildRate(30)
        IssueUpgrade({ mex }, 'ueb1202')
        local shell = nil
        T.waitFor(function()
            local b = mex.UnitBeingBuilt
            if Alive(b) and b:GetFractionComplete() > 0.2 then shell = b end
            return shell ~= nil
        end, 30)
        T.check('the upgrade is under way', shell ~= nil, true)
        if not shell then T.clear({ mex }) return end
        mex:SetPaused(true)
        WaitTicks(3)
        local enemy = ArmyBrains[T.enemy]:GetListOfUnits(categories.COMMAND, false)[1]
        local h0, s0 = mex:GetHealth(), shell:GetHealth()
        DamageArea(enemy, p, 4, 100, 'Normal', true, false)
        WaitTicks(1)
        local lostOld, lostShell = h0 - mex:GetHealth(), s0 - shell:GetHealth()
        T.note(string.format('a blast of 100 during the upgrade: the old extractor lost %.1f, the new shell %.1f', lostOld, lostShell))
        T.check('the blast hurts the old extractor', lostOld > 0, true)
        if T.reforged then T.near('the new shell takes no damage', lostShell, 0, 0.01) end
        mex:SetPaused(false)
        mex:SetBuildRate(300)
        local new = nil
        T.waitFor(function()
            new = Find(T, 'ueb1202', p)
            return new ~= nil and not new:IsBeingBuilt() and mex:BeenDestroyed()
        end, 60)
        T.check('the upgrade finishes', new ~= nil and not new:IsBeingBuilt(), true)
        if new then
            local h1 = new:GetHealth()
            DamageArea(enemy, p, 4, 50, 'Normal', true, false)
            WaitTicks(1)
            T.check('the finished tech 2 extractor takes damage again', new:GetHealth() < h1, true)
        end
        T.clear({ mex, new })
    end
end
