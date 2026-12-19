-- PR-62: engineering drones come back to their carrier when its job is finished or cancelled (builder factory2,
-- 2026-12-14). TEST ONLY, appended after ui/tests/reforged_q3_kit_sim.lua. The UEF commander's drone (UEA0001), the
-- support commander's (UEA0003) and a drone of the lobby's drones option on a Cybran commander (UEA0001, its parent
-- set as SimCallbacks.lua's ReforgedDrone does it). Reforged: back within 4 of the carrier in 3 seconds; Vanilla (the
-- original's rule: the guard stays within twice its build distance): the distances are noted only. A drone given the
-- guard of another unit keeps it.
do
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
    local function Feed(T, ticks)
        local brain = ArmyBrains[T.army]
        brain:GiveStorage('ENERGY', 90000)
        brain:GiveStorage('MASS', 30000)
        ForkThread(function()
            for i = 1, ticks do
                brain:GiveResource('ENERGY', 90000)
                brain:GiveResource('MASS', 30000)
                WaitTicks(1)
            end
        end)
    end
    local function Dist(a, b)
        local p, q = a:GetPosition(), b:GetPosition()
        return VDist2(p[1], p[3], q[1], q[3])
    end
    local function Pods(T, bp, before)
        local out = {}
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories[bp], false) or {} do
            if not before[u] and Alive(u) then table.insert(out, u) end
        end
        return out
    end
    local function Have(T, bp)
        local s = {}
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories[bp], false) or {} do s[u] = true end
        return s
    end
    -- the carrier builds a generator at (dx, dz) from it; the drone (guarding it) helps; then the job is finished
    -- (finish = true) or cancelled by a Stop; the drone's distance to the carrier 3 s later
    local function Job(T, label, carrier, drone, dx, dz, finish)
        local p = carrier:GetPosition()
        local site = { p[1] + dx, GetTerrainHeight(p[1] + dx, p[3] + dz), p[3] + dz }
        -- (factory3: the second job of the support commander's case had a site nothing could be built on: the carrier's
        --  order was dropped at once; the first site that takes the generator is used)
        for _, o in { { dx, dz }, { -dx, dz }, { dz, dx }, { 0, 14 }, { 0, -14 }, { 14, 0 }, { -14, 0 } } do
            local c = { p[1] + o[1], GetTerrainHeight(p[1] + o[1], p[3] + o[2]), p[3] + o[2] }
            if ArmyBrains[T.army]:CanBuildStructureAt('ueb1101', c) then site = c break end
        end
        carrier:SetBuildRate(3)
        IssueBuildMobile({ carrier }, site, 'ueb1101', {})
        local helped = T.waitFor(function() return drone:GetFocusUnit() ~= nil end, 25)
        T.check(label .. ': the drone helps with the job', helped, true)
        if not helped then
            local q = drone:GetCommandQueue() or {}
            local c = carrier:GetCommandQueue() or {}
            T.note(string.format('%s: NOT helping: drone first cmd %s (n=%d) guard=%s focus=%s moving=%s | carrier focus=%s building=%s cmds=%d first=%s dist %.1f',
                label, tostring(q[1] and q[1].commandType), table.getn(q), tostring(drone:GetGuardedUnit() == carrier), tostring(drone:GetFocusUnit()),
                tostring(drone:IsUnitState('Moving')), tostring(carrier:GetFocusUnit() ~= nil), tostring(carrier:IsUnitState('Building')),
                table.getn(c), tostring(c[1] and c[1].commandType), Dist(drone, carrier)))
        end
        local job = carrier:GetFocusUnit()
        WaitTicks(10)
        local far = Dist(drone, carrier)
        if finish then
            carrier:SetBuildRate(2000)
            T.waitFor(function() return not carrier:GetFocusUnit() end, 15)
        else
            IssueClearCommands({ carrier })
        end
        -- (factory3: the drone has to wait out the idle second and then fly; asked for up to 12 s, and the time noted)
        local t0 = GetGameTimeSeconds()
        T.waitFor(function() return Dist(drone, carrier) <= 4 end, 12)
        local d = Dist(drone, carrier)
        T.note(string.format('%s: drone %.1f from its carrier at the job, %.1f after %.1f s once it %s', label, far, d,
            GetGameTimeSeconds() - t0, finish and 'was finished' or 'was cancelled'))
        if T.reforged then T.check(label .. ': the drone is back at its carrier (within 4)', d <= 4, true) end
        WaitTicks(20)
        local d2 = Dist(drone, carrier)
        if T.reforged then T.check(label .. ': and stays there', d2 <= 4, true) end
        if job and Alive(job) then job:Destroy() end
        return d
    end

    Q3Tests['pr62 1 commander drone'] = function(T)
        Feed(T, 6000)
        local cdr = ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]
        local before = Have(T, 'uea0001')
        cdr:CreateEnhancement('LeftPod')
        WaitTicks(5)
        local drone = Pods(T, 'uea0001', before)[1]
        T.check('commander: the drone is made', drone ~= nil, true)
        if not drone then return end
        IssueGuard({ drone }, cdr)
        WaitTicks(20)
        Job(T, 'commander finished', cdr, drone, 14, 6, true)
        Job(T, 'commander cancelled', cdr, drone, -14, 6, false)
        -- a repair job
        local gen = T.spawn('ueb1101', 12, -8)
        gen:SetHealth(gen, gen:GetMaxHealth() * 0.2)
        cdr:SetBuildRate(3)
        IssueRepair({ cdr }, gen)
        local helped = T.waitFor(function() return drone:GetFocusUnit() ~= nil end, 25)
        T.check('commander repair: the drone helps', helped, true)
        gen:SetHealth(gen, gen:GetMaxHealth())
        T.waitFor(function() return Dist(drone, cdr) <= 4 end, 12)
        local d = Dist(drone, cdr)
        T.note(string.format('commander repair: drone %.1f from its carrier after the repair ended', d))
        if T.reforged then T.check('commander repair: the drone is back (within 4)', d <= 4, true) end
        -- the guard of another unit given by the player: kept
        IssueClearCommands({ drone })
        IssueGuard({ drone }, gen)
        WaitTicks(40)
        T.check('commander: a drone told to guard another unit keeps that order', drone:GetGuardedUnit() == gen, true)
        T.clear({ gen })
        drone:Kill()
        WaitTicks(5)
    end

    Q3Tests['pr62 2 support commander drone'] = function(T)
        local scu = T.spawn('uel0301', -24, -30)
        WaitTicks(5)
        local before = Have(T, 'uea0003')
        scu:CreateEnhancement('Pod')
        WaitTicks(5)
        local drone = Pods(T, 'uea0003', before)[1]
        T.check('support commander: the drone is made', drone ~= nil, true)
        if not drone then T.clear({ scu }) return end
        IssueGuard({ drone }, scu)
        WaitTicks(20)
        Job(T, 'support commander finished', scu, drone, 14, -6, true)
        Job(T, 'support commander cancelled', scu, drone, -14, 6, false)
        T.clear({ drone, scu })
        WaitTicks(5)
    end

    Q3Tests['pr62 3 drones option'] = function(T)
        -- (a Cybran commander's drone, made as the drones option's callback makes it)
        local acu = T.spawn('url0001', 24, -30)
        WaitTicks(5)
        local p = acu:GetPosition()
        local drone = CreateUnitHPR('UEA0001', T.army, p[1], p[2] + 2, p[3], 0, 0, 0)
        if not acu.NotifyOfPodDeath then acu.NotifyOfPodDeath = function(self, podName) end end
        drone:SetParent(acu, 'ReforgedDrone1')
        drone:SetCreator(acu)
        drone:AddBuildRestriction(categories.UEF)
        IssueGuard({ drone }, acu)
        WaitTicks(20)
        -- (a Cybran generator: the drone builds nothing of the UEF's)
        local function CJob(label, dx, dz, finish)
            local q = acu:GetPosition()
            local site = { q[1] + dx, GetTerrainHeight(q[1] + dx, q[3] + dz), q[3] + dz }
            acu:SetBuildRate(3)
            IssueBuildMobile({ acu }, site, 'urb1101', {})
            local helped = T.waitFor(function() return drone:GetFocusUnit() ~= nil end, 25)
            T.check(label .. ': the drone helps with the job', helped, true)
            local job = acu:GetFocusUnit()
            WaitTicks(10)
            if finish then
                acu:SetBuildRate(2000)
                T.waitFor(function() return not acu:GetFocusUnit() end, 15)
            else
                IssueClearCommands({ acu })
            end
            local t0 = GetGameTimeSeconds()
            T.waitFor(function() return Dist(drone, acu) <= 4 end, 12)
            local d = Dist(drone, acu)
            T.note(string.format('%s: drone %.1f from its carrier %.1f s after the job ended', label, d, GetGameTimeSeconds() - t0))
            if T.reforged then T.check(label .. ': the drone is back at its carrier (within 4)', d <= 4, true) end
            if job and Alive(job) then job:Destroy() end
        end
        CJob('drones option finished', 14, 6, true)
        CJob('drones option cancelled', -14, 6, false)
        T.clear({ drone, acu })
        WaitTicks(5)
    end
end
