-- Check of F-sim-568 (builder bugs2, third shift, 2026-12-11; clean-room sim.md group F). TEST ONLY: appended after
-- ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). The fix is the engine's and holds in both modes, so a Reforged
-- and a Vanilla run give the same answers:
--   an upgrade to a unit the army may not build is refused (no new unit is made); the same upgrade once the
--   restriction is lifted goes ahead; restricted factory and engineer builds are refused (controls). Once more with
--   the lobby's list set as well (a Reforged game's unit restrictions): still no unit is ever made.
do
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end

    FixTests['restrict'] = function(T)
        local function count(cat)
            local n = 0
            for _, u in ArmyBrains[T.army]:GetListOfUnits(cat, false) or {} do
                if alive(u) then n = n + 1 end
            end
            return n
        end
        local mex = at(T, 'ueb1103', -40, 40)
        local fac = at(T, 'ueb0101', -60.5, 40.5)
        local eng = at(T, 'uel0105', -40, 55)
        WaitSeconds(1)
        local cats = categories.ueb1202 + categories.uel0201 + categories.ueb2101
        -- the three orders, watched every beat for 3 s: the most of each kind there ever were
        local function orders(label)
            IssueUpgrade({ mex }, 'ueb1202')
            IssueBuildFactory({ fac }, 'uel0201', 1)
            IssueBuildMobile({ eng }, { math.floor(T.origin[1]) - 30.5, 0, math.floor(T.origin[3]) + 55.5 }, 'ueb2101', {})
            local most = { 0, 0, 0 }
            for k = 1, 30 do
                most[1] = math.max(most[1], count(categories.ueb1202))
                most[2] = math.max(most[2], count(categories.uel0201))
                most[3] = math.max(most[3], count(categories.ueb2101))
                WaitTicks(1)
            end
            T.note(string.format('568: %s: at most %d new extractors, %d tanks, %d point defences; extractor upgrading %s',
                label, most[1], most[2], most[3], tostring(alive(mex) and mex:IsUnitState('Upgrading'))))
            if alive(mex) then IssueClearCommands({ mex }) end
            IssueClearCommands({ fac, eng })
            for _, u in ArmyBrains[T.army]:GetListOfUnits(cats, false) or {} do u:Destroy() end
            WaitTicks(2)
            return most
        end
        AddBuildRestriction(T.army, cats)
        local most = orders('restricted')
        T.check('568: an upgrade to a restricted unit is refused', most[1], 0)
        T.check('568: control: a factory build of a restricted unit is refused', most[2], 0)
        T.check('568: control: an engineer build of a restricted unit is refused', most[3], 0)
        -- the same with the lobby's list as well (ScenarioInfo.ReforgedRestricted, which a Reforged game's unit
        -- restrictions also set and a Reforged hook stops builds by, once a build has begun): the engine refuses
        -- first, so no unit is ever made and that hook has nothing to stop (its log line stays out)
        local saved = ScenarioInfo.ReforgedRestricted
        ScenarioInfo.ReforgedRestricted = { ueb1202 = true, uel0201 = true, ueb2101 = true }
        most = orders('restricted, with the lobby list')
        ScenarioInfo.ReforgedRestricted = saved
        T.check('568: with the lobby list as well, no unit is ever made', most[1] + most[2] + most[3], 0)
        RemoveBuildRestriction(T.army, cats)
        if alive(mex) then
            IssueUpgrade({ mex }, 'ueb1202')
            WaitSeconds(2)
            T.check('568: control: the same upgrade goes ahead once allowed', count(categories.ueb1202) >= 1, true)
        end
        IssueClearCommands({ fac, eng })
        for _, u in ArmyBrains[T.army]:GetListOfUnits(cats, false) or {} do u:Destroy() end
        T.clear({ mex, fac, eng })
    end
end
