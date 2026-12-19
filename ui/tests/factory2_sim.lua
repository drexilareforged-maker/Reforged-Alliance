-- PR-53: a factory told to assist another factory helps with its queue (builder factory2, 2026-12-14). TEST ONLY,
-- appended after ui/tests/reforged_q3_kit_sim.lua; the interface's side is ui/tests/factory2.lua (the repeat switch).
-- The original's rule, kept in both modes: the assisting factory takes orders of the other's queue and builds those
-- units itself (the other's head order stays with it, unless its count is above 1 or it is the single order of a
-- repeating queue). Land, air, naval, a support factory (Reforged), a repeating queue, a queue given later, Stop.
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
    -- every unit of `bp` the army has now (to tell the new ones later)
    local function Have(T, bp)
        local s = {}
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories[bp], false) or {} do s[u] = true end
        return s
    end
    local function NewOnes(T, bp, before)
        local out = {}
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories[bp], false) or {} do
            if not before[u] and not u:BeenDestroyed() then table.insert(out, u) end
        end
        return out
    end
    -- what a factory works on, every tick, until rec.stop
    local function Watch(f)
        local rec = { units = {}, n = 0, stop = false, ids = {} }
        ForkThread(function()
            while not rec.stop and Alive(f) do
                local u = f:GetFocusUnit()
                if u and not rec.units[u] then
                    rec.units[u] = true
                    rec.n = rec.n + 1
                    table.insert(rec.ids, u:GetUnitId())
                end
                WaitTicks(1)
            end
        end)
        return rec
    end
    local function QueueCount(f)
        local n = 0
        for _, c in (Alive(f) and f:GetCommandQueue()) or {} do n = n + 1 end
        return n
    end
    -- orders given through the interface, as a player gives them (ui/tests/factory2.lua)
    local function Ui(op, u, o, pos)
        Sync.F2Ui = { { op, u:GetEntityId(), o and o:GetEntityId(), pos } }
    end
    local function Repeat(T, f)
        Ui('repeat', f)
        WaitTicks(5)
    end
    local function Guarding(f)
        for _, c in (Alive(f) and f:GetCommandQueue()) or {} do
            if c.commandType == 15 or c.commandType == 9 or c.commandType == 29 then return true end
        end
        return false
    end
    -- B told to assist A by a right click on A
    local function Assist(T, B, A, label)
        Ui('assist', B, A)
        local ok = T.waitFor(function() return Guarding(B) end, 6)
        T.check(label .. ': the right click gives the factory an assist order of its own', ok, true)
    end
    local function Stop(T, f)
        Ui('stop', f)
        WaitTicks(12)
    end
    -- a place on open water near the start (the naval factory's), or nil
    local function Water(T)
        for r = 30, 200, 10 do
            for k = 0, 15 do
                local a = k * math.pi / 8
                local dx, dz = math.floor(r * math.cos(a)), math.floor(r * math.sin(a))
                local ok = true
                for _, d in { { 0, 0 }, { 12, 0 }, { -12, 0 }, { 0, 12 }, { 0, -12 }, { 24, 0 } } do
                    local x, z = T.origin[1] + dx + d[1], T.origin[3] + dz + d[2]
                    if GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) < 2 then ok = false break end
                end
                if ok then return dx, dz end
            end
        end
    end
    local made = {}
    local function Spawn(T, bp, dx, dz)
        local u = T.spawn(bp, dx, dz)
        if u then table.insert(made, u) end
        return u
    end
    local function Clean(T, bps, before)
        for i, bp in bps do T.clear(NewOnes(T, bp, before[i])) end
        T.clear(made)
        made = {}
        WaitTicks(3)
    end

    -- A queue of `count` units of `unit` on A, B assists A; B builds some of them and the two make `count` together
    local function Shared(T, label, aBp, bBp, unit, count, dx, dz, rate)
        local before = Have(T, unit)
        local A = Spawn(T, aBp, dx, dz)
        local B = Spawn(T, bBp, dx + 12, dz)
        if not (A and B) then T.check(label .. ': both factories made', false, true) return end
        A:SetBuildRate(rate) B:SetBuildRate(rate)
        IssueBuildFactory({ A }, unit, count)
        WaitTicks(3)
        Assist(T, B, A, label)
        local rec = Watch(B)
        local helped = T.waitFor(function() return rec.n > 0 end, 25)
        T.check(label .. ': the assisting factory builds', helped, true)
        T.note(label .. ': the assisting factory builds ' .. table.concat(rec.ids, ' '))
        T.check(label .. ': it builds the queue\'s unit', rec.ids[1], unit)
        T.waitFor(function() return table.getn(NewOnes(T, unit, before)) >= count and not A:GetFocusUnit() and not B:GetFocusUnit() end, 90)
        WaitTicks(20)
        local n = table.getn(NewOnes(T, unit, before))
        T.note(label .. ': units made ' .. n .. ', by the assisting factory ' .. rec.n .. ', A\'s orders left ' .. QueueCount(A))
        T.check(label .. ': the two make the queue\'s number together', n, count)
        T.check(label .. ': the assisting factory made more than one', rec.n >= 2, true)
        rec.stop = true
        Clean(T, { unit }, { before })
    end

    Q3Tests['pr53 1 land'] = function(T)
        Feed(T, 20000)
        Shared(T, 'land', 'ueb0101', 'ueb0101', 'uel0105', 6, -30, -50, 60)
    end

    Q3Tests['pr53 2 air'] = function(T)
        Shared(T, 'air', 'ueb0102', 'ueb0102', 'uea0101', 6, -30, -50, 60)
    end

    Q3Tests['pr53 3 naval'] = function(T)
        local dx, dz = Water(T)
        T.check('naval: open water found', dx ~= nil, true)
        if not dx then return end
        T.note('naval: water at ' .. dx .. ', ' .. dz)
        Shared(T, 'naval', 'ueb0103', 'ueb0103', 'ues0103', 4, dx - 6, dz, 80)
    end

    Q3Tests['pr53 4 support'] = function(T)
        -- (Reforged: a support factory assists its HQ; Vanilla has no support factories: two tech 2 factories)
        local b = (T.reforged and __blueprints['ueb0211']) and 'ueb0211' or 'ueb0201'
        T.note('support: the assisting factory is ' .. b)
        Shared(T, 'support', 'ueb0201', b, 'uel0202', 6, -30, -50, 80)
    end

    Q3Tests['pr53 5 repeating single order'] = function(T)
        local before = Have(T, 'uel0105')
        local A = Spawn(T, 'ueb0101', -30, -50)
        local B = Spawn(T, 'ueb0101', -18, -50)
        A:SetBuildRate(30) B:SetBuildRate(30)
        Repeat(T, A)
        IssueBuildFactory({ A }, 'uel0105', 1)
        WaitTicks(3)
        Assist(T, B, A, 'repeat')
        local rec = Watch(B)
        local helped = T.waitFor(function() return rec.n > 0 end, 25)
        T.check('repeat: the assisting factory builds', helped, true)
        T.check('repeat: it builds the queue\'s unit', rec.ids[1], 'uel0105')
        T.waitFor(function() return rec.n >= 3 end, 60)
        T.note('repeat: by the assisting factory ' .. rec.n .. ', made ' .. table.getn(NewOnes(T, 'uel0105', before)) .. ', A\'s orders ' .. QueueCount(A))
        T.check('repeat: the assisting factory goes on (3 units)', rec.n >= 3, true)
        T.check('repeat: A keeps its order', QueueCount(A), 1)
        rec.stop = true
        Clean(T, { 'uel0105' }, { before })
    end

    Q3Tests['pr53 6 queue given later'] = function(T)
        local before = Have(T, 'uel0105')
        local before2 = Have(T, 'uel0106')
        local A = Spawn(T, 'ueb0101', -30, -50)
        local B = Spawn(T, 'ueb0101', -18, -50)
        A:SetBuildRate(8) B:SetBuildRate(30)
        Assist(T, B, A, 'later')
        local rec = Watch(B)
        WaitTicks(30)
        T.check('later: an idle factory gives nothing to build', rec.n, 0)
        IssueBuildFactory({ A }, 'uel0105', 1)
        WaitTicks(50)
        T.note('later: one order of one unit: the assisting factory builds ' .. rec.n .. ' (the head order is the first factory\'s)')
        IssueBuildFactory({ A }, 'uel0106', 4)
        local helped = T.waitFor(function() return rec.n > 0 end, 25)
        T.check('later: orders added later are built by the assisting factory', helped, true)
        T.note('later: the assisting factory builds ' .. table.concat(rec.ids, ' '))
        T.check('later: it builds the added order\'s unit', rec.ids[1], 'uel0106')
        rec.stop = true
        Clean(T, { 'uel0105', 'uel0106' }, { before, before2 })
    end

    Q3Tests['pr53 7 stop'] = function(T)
        local before = Have(T, 'uel0105')
        local A = Spawn(T, 'ueb0101', -30, -50)
        local B = Spawn(T, 'ueb0101', -18, -50)
        A:SetBuildRate(10) B:SetBuildRate(10)
        IssueBuildFactory({ A }, 'uel0105', 20)
        WaitTicks(3)
        Assist(T, B, A, 'stop')
        local rec = Watch(B)
        T.waitFor(function() return rec.n > 0 end, 25)
        T.check('stop: the assisting factory builds', rec.n > 0, true)
        -- Stop on the assisting factory: it stops and stays stopped
        Stop(T, B)
        local n = rec.n
        T.check('stop: the assisting factory stops at once', B:GetFocusUnit() == nil, true)
        WaitTicks(60)
        T.check('stop: and starts nothing more', rec.n == n and B:GetFocusUnit() == nil, true)
        T.check('stop: A goes on with its queue', A:GetFocusUnit() ~= nil, true)
        -- assisting again, then Stop on A: nothing left to take
        Assist(T, B, A, 'stop again')
        T.waitFor(function() return B:GetFocusUnit() ~= nil end, 25)
        T.check('stop: assisting again it builds', B:GetFocusUnit() ~= nil, true)
        Stop(T, A)
        B:SetBuildRate(300)
        WaitTicks(40)
        local m = rec.n
        WaitTicks(60)
        T.check('stop: after A\'s Stop the assisting factory starts nothing more', rec.n == m and B:GetFocusUnit() == nil, true)
        rec.stop = true
        Clean(T, { 'uel0105' }, { before })
    end

    -- (factory3) a factory given Assist on another factory can still be given its own rally point by a right click on the ground
    Q3Tests['pr53 8 rally point after assist'] = function(T)
        local A = Spawn(T, 'ueb0101', -30, -50)
        local B = Spawn(T, 'ueb0101', -18, -50)
        A:SetBuildRate(10) B:SetBuildRate(10)
        IssueBuildFactory({ A }, 'uel0105', 6)
        WaitTicks(3)
        Assist(T, B, A, 'rally')
        local bp = B:GetPosition()
        local want = { bp[1] + 14, bp[2], bp[3] + 22 }
        Ui('rally', B, nil, want)
        local rp
        local ok = T.waitFor(function()
            rp = B:GetRallyPoint()
            return rp and VDist2(rp[1], rp[3], want[1], want[3]) < 4
        end, 8)
        T.note('rally: point ' .. (rp and (math.floor(rp[1]) .. ', ' .. math.floor(rp[3])) or 'none') .. ', wanted ' .. math.floor(want[1]) .. ', ' .. math.floor(want[3]))
        T.check('rally: the right click on the ground sets the assisting factory\'s own rally point', ok, true)
        WaitTicks(10)
        T.check('rally: and the factory still assists', Guarding(B), true)
        Clean(T, { 'uel0105' }, { Have(T, 'uel0105') })
    end
end
