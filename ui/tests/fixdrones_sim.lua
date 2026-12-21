-- PR-62 again (builder fix-drones, 2026-12-21): engineering drones come back to their carrier and land on it, in every
-- case the players meet. TEST ONLY, appended after ui/tests/reforged_q3_kit_sim.lua (a Reforged game and a Vanilla one:
-- Vanilla is the original's rule, and must pass the same checks).
-- The UEF commander's drone (UEA0001), the support commander's (UEA0003) and a Kennel's (XEA3204) sit on the carrier
-- (docked: a drone within 1.2 of its carrier) and, when a job of the carrier ends, fly back and dock. The
-- lobby's drones option gives a drone to any commander; that drone has no dock and guards its carrier: within 4.
-- Each case starts after a Stop of the drone (the player's: the drone is docked again).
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
    local function Have(T, bp)
        local s = {}
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories[bp], false) or {} do s[u] = true end
        return s
    end
    local function Pods(T, bp, before)
        local out = {}
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories[bp], false) or {} do
            if not before[u] and Alive(u) then table.insert(out, u) end
        end
        return out
    end
    local function Qs(u)
        local s = {}
        for _, c in u:GetCommandQueue() or {} do table.insert(s, tostring(c.commandType)) end
        return table.concat(s, ',')
    end
    local function Site(T, carrier, dx, dz, bp)
        local p = carrier:GetPosition()
        for _, o in { { dx, dz }, { -dx, dz }, { dz, dx }, { 0, 14 }, { 0, -14 }, { 14, 0 }, { -14, 0 } } do
            local c = { p[1] + o[1], GetTerrainHeight(p[1] + o[1], p[3] + o[2]), p[3] + o[2] }
            if ArmyBrains[T.army]:CanBuildStructureAt(bp or 'ueb1101', c) then return c end
        end
        return { p[1] + dx, GetTerrainHeight(p[1] + dx, p[3] + dz), p[3] + dz }
    end
    -- the drone has landed: within `r` of its carrier and, when r is below 3 (a dock), on the engine's own order
    -- for it, AssistCommander (29)
    local function Landed(drone, carrier, r)
        return Alive(drone) and Dist(drone, carrier) <= r and (r >= 3 or Qs(drone) == '29')
    end
    local function Back(T, label, drone, carrier, r, secs)
        local t0 = GetGameTimeSeconds()
        -- (landed and staying so for 3 s: a drone that docks while a job is still ending may leave once more)
        T.waitFor(function()
            if not Landed(drone, carrier, r) then return false end
            for i = 1, 30 do
                WaitTicks(1)
                if not Landed(drone, carrier, r) then return false end
            end
            return true
        end, secs)
        local d = Alive(drone) and Dist(drone, carrier) or -1
        T.note(string.format('%s: drone %.1f from its carrier %.1f s after the job ended (q=[%s])', label, d,
            GetGameTimeSeconds() - t0, Alive(drone) and Qs(drone) or '-'))
        T.check(label .. ': the drone is back at its carrier (within ' .. string.format('%.1f', r) .. ')', Landed(drone, carrier, r), true)
        WaitTicks(30)
        T.check(label .. ': and stays there', Landed(drone, carrier, r), true)
    end
    -- the carrier's job and the drone's help
    local function Helps(T, label, drone)
        local helped = T.waitFor(function() return Alive(drone) and drone:GetFocusUnit() ~= nil end, 25)
        T.check(label .. ': the drone helps with the job', helped, true)
        return helped
    end
    -- a new case starts with the drone docked: the player's Stop on it
    local function Reset(T, drone, carrier, r)
        IssueClearCommands({ drone })
        T.waitFor(function() return Alive(drone) and Dist(drone, carrier) <= r end, 30)
        WaitTicks(10)
    end

    -- the cases of one carrier (r: the radius that counts as home; fast: true when the carrier can have its build rate
    -- set)
    local function Cases(T, name, carrier, drone, r, pick)
        local army = T.army
        local function On(k) return not pick or pick[k] end
        carrier:SetBuildRate(3)
        if On(1) then
        -- 1: the job is finished
        Reset(T, drone, carrier, r)
        IssueBuildMobile({ carrier }, Site(T, carrier, 14, 6), 'ueb1101', {})
        Helps(T, name .. ' finished', drone)
        local job = carrier:GetFocusUnit()
        WaitTicks(10)
        carrier:SetBuildRate(2000)
        T.waitFor(function() return not carrier:GetFocusUnit() end, 15)
        carrier:SetBuildRate(3)
        Back(T, name .. ' finished', drone, carrier, r, 15)
        end
        if On(2) then
        -- 2: the job is cancelled by a Stop
        Reset(T, drone, carrier, r)
        IssueBuildMobile({ carrier }, Site(T, carrier, -14, 6), 'ueb1101', {})
        Helps(T, name .. ' cancelled', drone)
        WaitTicks(10)
        local half = carrier:GetFocusUnit()
        IssueClearCommands({ carrier })
        if not T.reforged and half and Alive(half) then half:Destroy() end   -- (Reforged: the half-built unit stays; the original's drone finishes it first)
        Back(T, name .. ' cancelled', drone, carrier, r, 15)
        end
        if On(3) then
        -- 3: the carrier walks away in the middle of the job: the drone is with it on the way (within 20 of it) and home
        -- when it stops
        Reset(T, drone, carrier, r)
        IssueBuildMobile({ carrier }, Site(T, carrier, 14, -8), 'ueb1101', {})
        Helps(T, name .. ' walks away', drone)
        WaitTicks(10)
        local p = carrier:GetPosition()
        IssueClearCommands({ carrier })
        IssueMove({ carrier }, { p[1] - 28, p[2], p[3] - 22 })
        T.waitFor(function() return Alive(carrier) and not carrier:IsUnitState('Moving') and Dist(carrier, { GetPosition = function() return p end }) > 20 end, 60)
        local far = Dist(drone, carrier)
        T.note(string.format('%s walks away: drone %.1f from the carrier as it stops', name, far))
        T.check(name .. ' walks away: the drone is with its carrier (within 20)', far <= 20, true)
        Back(T, name .. ' walks away', drone, carrier, r, 20)
        end
        if On(4) then
        -- 4: a repair
        Reset(T, drone, carrier, r)
        local pc = carrier:GetPosition()
        local gen = CreateUnitHPR('ueb1101', army, pc[1] + 10, GetTerrainHeight(pc[1] + 10, pc[3] - 8), pc[3] - 8, 0, 0, 0)
        gen:SetHealth(gen, gen:GetMaxHealth() * 0.2)
        IssueRepair({ carrier }, gen)
        Helps(T, name .. ' repair', drone)
        gen:SetHealth(gen, gen:GetMaxHealth())
        Back(T, name .. ' repair', drone, carrier, r, 15)
        if Alive(gen) then gen:Destroy() end
        end
        if On(5) then
        -- 5: a reclaim (of the repaired generator)
        Reset(T, drone, carrier, r)
        carrier:SetBuildRate(3)
        local pc = carrier:GetPosition()
        local gen = CreateUnitHPR('ueb1101', army, pc[1] + 10, GetTerrainHeight(pc[1] + 10, pc[3] - 8), pc[3] - 8, 0, 0, 0)
        IssueReclaim({ carrier }, gen)
        T.waitFor(function() return carrier:IsUnitState('Reclaiming') end, 15)
        WaitTicks(10)
        carrier:SetBuildRate(2000)
        T.waitFor(function() return not Alive(gen) end, 20)
        carrier:SetBuildRate(3)
        Back(T, name .. ' reclaim', drone, carrier, r, 20)
        end
        if On(6) then
        -- 6: the carrier assists another engineer's job and then is told Stop
        Reset(T, drone, carrier, r)
        local pe = carrier:GetPosition()
        local eng = CreateUnitHPR('uel0105', army, pe[1] + 6, GetTerrainHeight(pe[1] + 6, pe[3] + 14), pe[3] + 14, 0, 0, 0)
        eng:SetBuildRate(3)
        IssueBuildMobile({ eng }, Site(T, eng, 10, 10), 'ueb1101', {})
        T.waitFor(function() return eng:GetFocusUnit() ~= nil end, 25)
        IssueGuard({ carrier }, eng)
        T.waitFor(function() return carrier:GetFocusUnit() ~= nil end, 25)
        Helps(T, name .. ' assists an engineer', drone)
        WaitTicks(10)
        local half = eng:GetFocusUnit()
        IssueClearCommands({ carrier })
        IssueClearCommands({ eng })
        if not T.reforged and half and Alive(half) then half:Destroy() end
        Back(T, name .. ' assists an engineer', drone, carrier, r, 20)
        T.clear({ eng })
        end
        if On(7) then
        -- 7: the player sent the drone to guard another unit; the carrier's next job takes it back
        Reset(T, drone, carrier, r)
        local other = T.spawn('ueb1101', -12, -12)
        IssueClearCommands({ drone })
        IssueGuard({ drone }, other)
        WaitTicks(30)
        IssueBuildMobile({ carrier }, Site(T, carrier, 14, 6), 'ueb1101', {})
        -- (Reforged only: the original's drone keeps the guard the player gave it)
        if T.reforged then
            Helps(T, name .. ' guard given', drone)
            WaitTicks(10)
            local half = carrier:GetFocusUnit()
            IssueClearCommands({ carrier })
            if not T.reforged and half and Alive(half) then half:Destroy() end
            Back(T, name .. ' guard given', drone, carrier, r, 20)
        end
        T.clear({ other })
        end
        if On(8) then
        -- 8: the player gave the drone an order of its own (it builds a generator); when done it is back
        Reset(T, drone, carrier, r)
        IssueClearCommands({ drone })
        drone:SetBuildRate(3000)
        IssueBuildMobile({ drone }, Site(T, carrier, -16, -10), 'ueb1101', {})
        T.waitFor(function() return Alive(drone) and drone:GetFocusUnit() ~= nil end, 25)
        T.waitFor(function() return not Alive(drone) or not drone:GetFocusUnit() end, 25)
        Back(T, name .. ' own job', drone, carrier, r, 20)
        end
        if On(9) then
        -- 9: a move order the drone was given by the player ends: it goes home
        Reset(T, drone, carrier, r)
        IssueClearCommands({ drone })
        local pm = carrier:GetPosition()
        IssueMove({ drone }, { pm[1] + 25, pm[2], pm[3] + 25 })
        T.waitFor(function() return Alive(drone) and Dist(drone, carrier) > 20 end, 20)
        T.waitFor(function() return Alive(drone) and (drone:GetCommandQueue() or {})[1] == nil or Qs(drone) == '29' end, 20)
        Back(T, name .. ' own move', drone, carrier, r, 25)
        end
        if On(12) then
        -- 12: two jobs in a row (the carrier walks from one to the next), then nothing left
        Reset(T, drone, carrier, r)
        carrier:SetBuildRate(40)
        IssueBuildMobile({ carrier }, Site(T, carrier, 14, 6), 'ueb1101', {})
        IssueBuildMobile({ carrier }, Site(T, carrier, -22, -16), 'ueb1101', {})
        T.waitFor(function() return Alive(drone) and drone:GetFocusUnit() ~= nil end, 25)
        T.waitFor(function() return not carrier:GetFocusUnit() and (carrier:GetCommandQueue() or {})[1] == nil end, 60)
        carrier:SetBuildRate(3)
        Back(T, name .. ' two jobs', drone, carrier, r, 25)
        end
        if On(13) and T.reforged then
        -- 13: an engineer told to guard the drone helps with the drone's job (the hook of the drone's script sends it to
        -- repair what the drone helps build; Reforged only)
        Reset(T, drone, carrier, r)
        local pg = carrier:GetPosition()
        local guard = CreateUnitHPR('uel0105', army, pg[1] + 6, GetTerrainHeight(pg[1] + 6, pg[3] + 14), pg[3] + 14, 0, 0, 0)
        IssueGuard({ guard }, drone)
        WaitTicks(20)
        IssueBuildMobile({ carrier }, Site(T, carrier, 14, 6), 'ueb1101', {})
        Helps(T, name .. ' engineer guarding the drone', drone)
        -- (told to repair what the drone builds, or already helping it: a small job can be done before it gets there)
        local follows = T.waitFor(function()
            if not Alive(guard) then return false end
            local first = (guard:GetCommandQueue() or {})[1]
            return guard:GetFocusUnit() ~= nil or (first ~= nil and first.commandType == 20)
        end, 25)
        T.check(name .. ' engineer guarding the drone: it helps with the drone\'s job', follows, true)
        WaitTicks(10)
        local half = carrier:GetFocusUnit()
        IssueClearCommands({ carrier })
        IssueClearCommands({ guard })
        if not T.reforged and half and Alive(half) then half:Destroy() end
        Back(T, name .. ' engineer guarding the drone', drone, carrier, r, 20)
        T.clear({ guard })
        end
        if On(14) and T.reforged then
        -- 14: the player sent the drone to guard its carrier (right click on it): when the carrier's job is over it goes
        -- back to the dock (Reforged only: the original's drone keeps that guard)
        Reset(T, drone, carrier, r)
        IssueClearCommands({ drone })
        IssueGuard({ drone }, carrier)
        WaitTicks(20)
        IssueBuildMobile({ carrier }, Site(T, carrier, -14, 6), 'ueb1101', {})
        Helps(T, name .. ' guard of the carrier', drone)
        WaitTicks(10)
        local half = carrier:GetFocusUnit()
        IssueClearCommands({ carrier })
        if not T.reforged and half and Alive(half) then half:Destroy() end
        Back(T, name .. ' guard of the carrier', drone, carrier, r, 20)
        end
        carrier:SetBuildRate(1)
    end

    -- (a pick file appended after this one, FD_PICK = { cdr = { case numbers }, scu = { ... }, kennel = true, option = true },
    --  limits a run to some cases; read when the checks run)
    local PICK = nil
    local function Want(k) return not PICK or PICK[k] end
    local function ReadPick()
        local ok, v = pcall(function() return FD_PICK end)
        PICK = ok and v or nil
        if PICK then
            for _, k in { 'cdr', 'scu' } do
                if type(PICK[k]) == 'table' and not PICK[k].set then
                    local set = { set = true }
                    for _, n in PICK[k] do set[n] = true end
                    PICK[k] = set
                end
            end
        end
    end

    Q3Tests['fd 1 commander drone'] = function(T)
        ReadPick()
        if not Want('cdr') then return end
        Feed(T, 30000)
        local cdr = ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]
        local before = Have(T, 'uea0001')
        cdr:CreateEnhancement('LeftPod')
        WaitTicks(5)
        local drone = Pods(T, 'uea0001', before)[1]
        T.check('commander: the drone is made', drone ~= nil, true)
        if not drone then return end
        WaitTicks(30)
        Cases(T, 'commander', cdr, drone, 1.2, PICK and PICK.cdr ~= true and PICK.cdr or nil)
        -- 10: an enhancement of the carrier
        if not PICK or (PICK.cdr ~= true and PICK.cdr[10]) then
            IssueClearCommands({ drone })
            WaitTicks(60)
            cdr:SetBuildRate(3)
            IssueScript({ cdr }, { TaskName = 'EnhanceTask', Enhancement = 'AdvancedEngineering' })
            T.waitFor(function() return cdr:IsUnitState('Enhancing') end, 20)
            WaitTicks(20)
            cdr:SetBuildRate(3000)
            T.waitFor(function() return not cdr:IsUnitState('Enhancing') end, 40)
            Back(T, 'commander enhancement', drone, cdr, 1.2, 25)
            cdr:SetBuildRate(1)
        end
    end

    Q3Tests['fd 2 support commander drone'] = function(T)
        ReadPick()
        if not Want('scu') then return end
        Feed(T, 30000)
        local scu = T.spawn('uel0301', -24, -30)
        WaitTicks(5)
        local before = Have(T, 'uea0003')
        scu:CreateEnhancement('Pod')
        WaitTicks(5)
        local drone = Pods(T, 'uea0003', before)[1]
        T.check('support commander: the drone is made', drone ~= nil, true)
        if not drone then T.clear({ scu }) return end
        WaitTicks(30)
        Cases(T, 'support commander', scu, drone, 1.2, PICK and PICK.scu ~= true and PICK.scu or nil)
        T.clear({ drone, scu })
        WaitTicks(5)
    end

    -- a Kennel's drone (XEA3204) helps the engineer building beside the Kennel and docks again
    Q3Tests['fd 3 kennel drone'] = function(T)
        ReadPick()
        if not Want('kennel') then return end
        Feed(T, 30000)
        local k = T.spawn('xeb0104', 40, -30)
        T.waitFor(function() return k.PodData and k.PodData.PodOne and k.PodData.PodOne.PodHandle end, 10)
        local pod = k.PodData and k.PodData.PodOne and k.PodData.PodOne.PodHandle
        T.check('kennel: the drone is made', pod ~= nil and Alive(pod), true)
        if not pod or not Alive(pod) then T.clear({ k }) return end
        WaitTicks(40)
        local eng = T.spawn('uel0105', 46, -22)
        eng:SetBuildRate(3)
        IssueBuildMobile({ eng }, Site(T, eng, 8, 8), 'ueb1101', {})
        local helped = T.waitFor(function() return pod:GetFocusUnit() ~= nil end, 25)
        if T.reforged then T.check('kennel: the drone helps the engineer', helped, true) end
        WaitTicks(10)
        local half = eng:GetFocusUnit()
        IssueClearCommands({ eng })
        if half and Alive(half) then half:Destroy() end
        Back(T, 'kennel cancelled', pod, k, 2.5, 25)
        eng:SetBuildRate(3)
        IssueBuildMobile({ eng }, Site(T, eng, -8, 8), 'ueb1101', {})
        T.waitFor(function() return pod:GetFocusUnit() ~= nil end, 25)
        WaitTicks(10)
        eng:SetBuildRate(2000)
        T.waitFor(function() return not eng:GetFocusUnit() end, 20)
        Back(T, 'kennel finished', pod, k, 2.5, 25)
        T.clear({ eng, pod, k })
        WaitTicks(5)
    end

    -- the lobby's drones option on a Cybran commander (a drone made as SimCallbacks.lua's ReforgedDrone makes it: it
    -- guards its carrier and has no dock)
    Q3Tests['fd 4 drones option'] = function(T)
        ReadPick()
        if not Want('option') or not T.reforged then return end   -- (the option is Reforged's own)
        Feed(T, 30000)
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
        acu:SetBuildRate(3)
        local function CJob(label, dx, dz, finish)
            local q = acu:GetPosition()
            IssueBuildMobile({ acu }, { q[1] + dx, GetTerrainHeight(q[1] + dx, q[3] + dz), q[3] + dz }, 'urb1101', {})
            Helps(T, label, drone)
            WaitTicks(10)
            if finish then
                acu:SetBuildRate(2000)
                T.waitFor(function() return not acu:GetFocusUnit() end, 15)
                acu:SetBuildRate(3)
            else
                IssueClearCommands({ acu })
            end
            Back(T, label, drone, acu, 4, 15)
        end
        CJob('drones option finished', 14, 6, true)
        CJob('drones option cancelled', -14, 6, false)
        -- the carrier walks away in the middle of a job
        local q = acu:GetPosition()
        IssueBuildMobile({ acu }, { q[1] + 14, GetTerrainHeight(q[1] + 14, q[3] - 8), q[3] - 8 }, 'urb1101', {})
        Helps(T, 'drones option walks away', drone)
        WaitTicks(10)
        IssueClearCommands({ acu })
        IssueMove({ acu }, { q[1] - 28, q[2], q[3] - 22 })
        T.waitFor(function() return Alive(acu) and not acu:IsUnitState('Moving') and Dist(acu, drone) < 1000 and
            VDist2(acu:GetPosition()[1], acu:GetPosition()[3], q[1], q[3]) > 20 end, 60)
        local far = Dist(drone, acu)
        T.note(string.format('drones option walks away: drone %.1f from the carrier as it stops', far))
        T.check('drones option walks away: the drone is with its carrier (within 20)', far <= 20, true)
        Back(T, 'drones option walks away', drone, acu, 4, 15)
        T.clear({ drone, acu })
        WaitTicks(5)
    end
end
