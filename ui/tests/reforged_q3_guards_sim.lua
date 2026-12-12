-- Build guards (builder fact, 2026-12-12; clean-room F-sim-307). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. A restricted unit finished by a repair is removed as it is finished (a finished
-- one repaired is kept); the UEF engineering station cannot build its next tier beside itself; a failed build is
-- removed a beat after it fails, not in the same beat.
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
    local function Count(T, id, p, r)
        local n = 0
        for _, u in ArmyBrains[T.army]:GetUnitsAroundPoint(categories.ALLUNITS, p, r, 'Ally') or {} do
            if u:GetArmy() == T.army and not u:BeenDestroyed() and u:GetUnitId() == id then n = n + 1 end
        end
        return n
    end

    Q3Tests['guards 1 restricted finished'] = function(T)
        Feed(T, 900)
        local e = T.spawn('uel0105', 30, 50)
        e:SetBuildRate(10)
        local site = T.pos(34, 56)
        IssueBuildMobile({ e }, site, 'ueb2101', {})
        local pd = nil
        T.waitFor(function()
            local f = Alive(e) and e:GetFocusUnit()
            if f and f:GetUnitId() == 'ueb2101' then pd = f end
            return pd ~= nil and pd:GetFractionComplete() >= 0.3
        end, 30)
        T.check('the engineer has a point defence 30 % built', pd ~= nil, true)
        if not pd then T.clear({ e }) return end
        IssueClearCommands({ e })
        WaitTicks(3)
        local saved = ScenarioInfo.ReforgedRestricted
        local r = {}
        for k, v in saved or {} do r[k] = v end
        r.ueb2101 = true
        ScenarioInfo.ReforgedRestricted = r
        -- a finished point defence of the restricted kind, damaged and repaired: kept
        local whole = T.spawn('ueb2101', 20, 60)
        WaitTicks(2)
        whole:SetHealth(whole, whole:GetMaxHealth() * 0.5)
        local e2 = T.spawn('uel0105', 24, 60)
        IssueRepair({ e2 }, whole)
        e:SetBuildRate(100)
        IssueRepair({ e }, pd)
        T.waitFor(function() return pd:BeenDestroyed() or not pd:IsBeingBuilt() end, 30)
        local gone = pd:BeenDestroyed()
        WaitTicks(5)
        local left = Count(T, 'ueb2101', site, 3)
        T.note('the restricted point defence finished by a repair: ' .. (gone and 'removed' or 'kept') .. ', ' .. left ..
            ' left at the site')
        if T.reforged then
            T.check('a restricted unit finished by a repair is removed', left, 0)
        else
            T.check('Vanilla: the restricted unit is finished and kept', left, 1)
        end
        T.waitFor(function() return not Alive(whole) or whole:GetHealth() >= whole:GetMaxHealth() end, 20)
        T.check('a finished restricted unit is repaired and kept', Alive(whole), true)
        ScenarioInfo.ReforgedRestricted = saved
        T.clear({ e, e2, whole })
        for _, u in ArmyBrains[T.army]:GetUnitsAroundPoint(categories.ueb2101, site, 3, 'Ally') or {} do u:Destroy() end
    end

    Q3Tests['guards 2 station tier'] = function(T)
        Feed(T, 300)
        local st = T.spawn('xeb0104', -40, 50)
        WaitTicks(5)
        local p = T.pos(-30, 50)
        IssueBuildMobile({ st }, p, 'xeb0204', {})
        WaitTicks(30)
        local made = Count(T, 'xeb0204', p, 6)
        T.note('the UEF station told to build xeb0204 beside itself: ' .. made .. ' after 3 s')
        if T.reforged then T.check('the station does not build its next tier as a structure', made, 0) end
        for _, u in ArmyBrains[T.army]:GetUnitsAroundPoint(categories.xeb0204, p, 6, 'Ally') or {} do u:Destroy() end
        for _, u in ArmyBrains[T.army]:GetUnitsAroundPoint(categories.xea3204, T.pos(-40, 50), 30, 'Ally') or {} do u:Destroy() end
        T.clear({ st })
    end

    Q3Tests['guards 3 failed build a beat later'] = function(T)
        Feed(T, 300)
        local fac = T.spawn('ueb0101', -40, -50)
        fac:SetBuildRate(20)
        IssueBuildFactory({ fac }, 'uel0201', 1)
        local tank = nil
        T.waitFor(function()
            local b = fac.UnitBeingBuilt
            if Alive(b) and b:GetFractionComplete() > 0.1 then tank = b end
            return tank ~= nil
        end, 20)
        T.check('the factory has a tank under way', tank ~= nil, true)
        if not tank then T.clear({ fac }) return end
        local atOnce, failTick = nil, nil
        local own = tank.OnFailedToBeBuilt
        tank.OnFailedToBeBuilt = function(self)
            failTick = GetGameTick()
            local r = own(self)
            atOnce = self:BeenDestroyed()
            return r
        end
        IssueClearCommands({ fac })
        T.waitFor(function() return failTick ~= nil and tank:BeenDestroyed() end, 3)
        T.note('the cancelled tank: failed at ' .. tostring(failTick) .. ', removed in that call: ' .. tostring(atOnce) ..
            ', gone by ' .. GetGameTick())
        T.check('the cancelled tank fails and is removed', failTick ~= nil and tank:BeenDestroyed(), true)
        T.check((T.reforged and '' or 'Vanilla: ') .. 'the failed build is removed ' .. (T.reforged and 'a beat later' or 'at once'),
            atOnce, not T.reforged)
        T.clear({ fac })
    end
end
