-- Building, assisting and factory roll-off (builder fact, 2026-12-11; clean-room F-sim-301, 304, 313). TEST ONLY,
-- appended after ui/tests/reforged_q3_kit_sim.lua (see there).
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

-- the player's storage kept full while a check runs
local rich = 0
local function Rich(T, on)
    if not on then
        rich = rich + 1
        return
    end
    rich = rich + 1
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

local function Focus(u)
    if not Alive(u) then return nil end
    return u:GetFocusUnit()
end

-- a prop made at (dx, dz) from the player's commander
local function Prop(T, bp, dx, dz)
    local p = T.pos(dx, dz)
    return CreateProp(p, bp)
end

-- a wreck that takes long to reclaim (a tech 2 power generator's), at (dx, dz)
local function BigWreck(T, dx, dz)
    local g = T.spawn('ueb1201', dx, dz)
    WaitTicks(2)
    g:Kill(nil, 'Normal', 0)
    local p = T.pos(dx, dz)
    local found = nil
    -- (a structure's wreck comes at the end of its death, some ticks later)
    T.waitFor(function()
        for _, e in GetReclaimablesInRect(p[1] - 3, p[3] - 3, p[1] + 3, p[3] + 3) or {} do
            if IsProp(e) and not e:BeenDestroyed() and e.AssociatedBP then found = e end
        end
        return found ~= nil
    end, 8)
    return found
end

-- stops the engineers, then removes them and the props
local function Done(T, units, props)
    local live = {}
    for _, u in units do if Alive(u) then table.insert(live, u) end end
    if live[1] then IssueClearCommands(live) end
    WaitTicks(2)
    T.clear(units)
    for _, p in props or {} do
        if p and not p:BeenDestroyed() then p:Destroy() end
    end
end

-- an engineer at (dx, dz) at `share` of its health
local function Engineer(T, dx, dz, share)
    local e = T.spawn('uel0105', dx, dz)
    if share then e:SetHealth(e, e:GetMaxHealth() * share) end
    return e
end

Q3Tests['building 1 assist a build'] = function(T)
    Rich(T, true)
    local e = Engineer(T, 12, 30, 0.2)
    local a1 = Engineer(T, 15, 30)
    local a2 = Engineer(T, 18, 30)
    IssueGuard({ a1, a2 }, e)
    T.waitFor(function() return Focus(a1) == e and Focus(a2) == e end, 5)
    T.note('assisters repairing the damaged builder before it builds: ' .. tostring(Focus(a1) == e) .. ' ' .. tostring(Focus(a2) == e))
    IssueBuildMobile({ e }, T.pos(12, 40), 'ueb1101', {})
    local s = nil
    T.waitFor(function()
        local f = Focus(e)
        if f and f:GetUnitId() == 'ueb1101' then s = f end
        return s ~= nil
    end, 15)
    T.check('the builder started its power generator', s ~= nil, true)
    if not s then
        T.clear({ e, a1, a2 })
        Rich(T, false)
        return
    end
    local h0 = e:GetHealth()
    local joined = T.waitFor(function() return Focus(a1) == s and Focus(a2) == s end, 2)
    if T.reforged then
        T.check('both assisters work on the structure within 2 s of its start', joined, true)
        WaitSeconds(2)
        T.near('the builder is not repaired meanwhile (health share)', e:GetHealth() / e:GetMaxHealth(), h0 / e:GetMaxHealth(), 0.001)
        T.check('the assisters guard the builder again afterwards', a1:GetGuardedUnit() == e and a2:GetGuardedUnit() == e, true)
    else
        -- (the engine's guard task already moves a guard onto its builder's structure, in both modes)
        T.note('Vanilla: the assisters on the structure within 2 s: ' .. tostring(joined) .. ', on the builder: ' .. tostring(Focus(a1) == e or Focus(a2) == e))
    end
    T.clear({ e, a1, a2, s })
    Rich(T, false)
end

Q3Tests['building 2 assist a reclaim'] = function(T)
    -- a healthy builder: its idle assister is left to the engine (only repairing assisters are sent by the script);
    -- the engine's guard takes it to the reclaim in both modes
    local e = Engineer(T, 12, 30)
    local a1 = Engineer(T, 15, 30)
    IssueGuard({ a1 }, e)
    local rock = BigWreck(T, 12, 37)
    T.check('a wreck to reclaim', rock ~= nil, true)
    IssueReclaim({ e }, rock)
    T.waitFor(function() return Alive(e) and e:IsUnitState('Reclaiming') end, 8)
    local both = T.waitFor(function() return a1:IsUnitState('Reclaiming') end, 8)
    T.note('the idle assister reclaims with the builder (the engine guard): ' .. tostring(both))
    T.check('it still assists the builder', a1:GetGuardedUnit() == e, true)
    Done(T, { e, a1 }, { rock })
    -- a damaged builder: its assisters repair it, then it reclaims
    e = Engineer(T, 12, 30, 0.2)
    a1 = Engineer(T, 15, 30)
    local a2 = Engineer(T, 9, 30)  -- (the builder's other side: from (18, 30) it found no way to the wreck past the first one)
    IssueGuard({ a1, a2 }, e)
    T.waitFor(function() return Focus(a1) == e and Focus(a2) == e end, 5)
    rock = BigWreck(T, 12, 37)
    IssueReclaim({ e }, rock)
    T.waitFor(function() return Alive(e) and e:IsUnitState('Reclaiming') end, 8)
    local h0 = e:GetHealth()
    local joined = T.waitFor(function()
        return a1:IsUnitState('Reclaiming') and a2:IsUnitState('Reclaiming')
    end, 8)
    if T.reforged then
        T.check('the repairing assisters reclaim the wreck within 8 s (their walk included)', joined, true)
        WaitSeconds(2)
        T.near('the reclaiming builder is not repaired meanwhile (health share)', e:GetHealth() / e:GetMaxHealth(), h0 / e:GetMaxHealth(), 0.001)
        rock:Destroy()
        local back = T.waitFor(function() return a1:GetGuardedUnit() == e and a2:GetGuardedUnit() == e end, 3)
        T.check('the wreck gone, they assist the builder again', back, true)
    else
        T.check('Vanilla: the assisters keep repairing the builder', Focus(a1) == e or Focus(a2) == e, true)
    end
    Done(T, { e, a1, a2 }, { rock })
end

Q3Tests['building 3 repair a builder'] = function(T)
    Rich(T, true)
    local e = Engineer(T, 12, 30, 0.2)
    local r = Engineer(T, 16, 30)
    IssueBuildMobile({ e }, T.pos(12, 40), 'ueb1101', {})
    local s = nil
    T.waitFor(function()
        local f = Focus(e)
        if f and f:GetUnitId() == 'ueb1101' then s = f end
        return s ~= nil
    end, 15)
    T.check('the builder started its power generator', s ~= nil, true)
    if not s then
        T.clear({ e, r })
        Rich(T, false)
        return
    end
    local h0 = e:GetHealth()
    IssueRepair({ r }, e)
    local switched = T.waitFor(function() return Focus(r) == s end, 12)
    T.note('the repairer works on: ' .. tostring(Focus(r) == s and 'the structure' or Focus(r) == e and 'the engineer' or Focus(r)))
    if T.reforged then
        T.check('a repair order on a building engineer works on its structure (within 12 s, its walk included)', switched, true)
        T.near('the building engineer is not repaired meanwhile (health share)', e:GetHealth() / e:GetMaxHealth(), h0 / e:GetMaxHealth(), 0.001)
        -- (a finished factory is no engineer: a repair order on it repairs it)
        local f = T.spawn('ueb0101', -20, 30)
        f:SetHealth(f, f:GetMaxHealth() * 0.5)
        IssueBuildFactory({ f }, 'uel0105', 1)
        local r2 = Engineer(T, -14, 30)
        WaitSeconds(1)
        IssueRepair({ r2 }, f)
        T.check('a repair order on a building factory repairs the factory', T.waitFor(function() return Focus(r2) == f end, 5), true)
        T.clear({ f, r2 })
    else
        T.check('Vanilla: the repairer repairs the engineer', T.waitFor(function() return Focus(r) == e end, 3), true)
    end
    T.clear({ e, r, s })
    Rich(T, false)
end

Q3Tests['building 4 paused reclaim and build'] = function(T)
    local e = Engineer(T, 12, 30)
    local tree = BigWreck(T, 12, 36)
    IssueReclaim({ e }, tree)
    T.waitFor(function() return Alive(e) and e:IsUnitState('Reclaiming') end, 8)
    WaitTicks(5)
    e:SetPaused(true)
    WaitTicks(2)
    local f0 = (tree and not tree:BeenDestroyed()) and tree:GetFractionComplete() or -1
    WaitSeconds(5)
    local f1 = (tree and not tree:BeenDestroyed()) and tree:GetFractionComplete() or -1
    T.check('a paused engineer reclaims nothing in 5 s (the wreck is there)', f0 >= 0 and f1 >= 0, true)
    T.near('a paused engineer reclaims nothing in 5 s (what is left)', f1, f0, 0.0001)
    e:SetPaused(false)
    local went = T.waitFor(function() return tree:BeenDestroyed() or tree:GetFractionComplete() < f0 - 0.01 end, 10)
    T.check('unpaused, the reclaim goes on', went, true)
    IssueClearCommands({ e })
    WaitTicks(2)
    if tree and not tree:BeenDestroyed() then tree:Destroy() end
    -- a paused engineer given a build does not start it
    Rich(T, true)
    e:SetPaused(true)
    IssueBuildMobile({ e }, T.pos(12, 40), 'ueb1101', {})
    WaitSeconds(5)
    local f = Focus(e)
    T.check('a paused engineer starts no structure in 5 s', f == nil, true)
    e:SetPaused(false)
    T.check('unpaused, it starts the structure', T.waitFor(function() local g = Focus(e) return g ~= nil and g:GetUnitId() == 'ueb1101' end, 10), true)
    local s = Focus(e)
    T.clear({ e, s })
    Rich(T, false)
end

-- One factory's queue of `n` tanks with its rally point `far` ahead: the beats from each tank's finish to the next
-- tank's start, and the first command of each finished tank.
local function Queue(T, dx, far, n, out)
    local f = T.spawn('ueb0101', dx, 30)
    WaitTicks(2)
    IssueClearFactoryCommands({ f })
    IssueFactoryRallyPoint({ f }, T.pos(dx, 30 + far))
    IssueBuildFactory({ f }, 'uel0201', n)
    local cur, finished, started = nil, {}, {}
    local made = {}
    for i = 1, 1200 do
        if not Alive(f) then break end
        local u = f.UnitBeingBuilt
        if Alive(u) and u ~= cur and u:IsBeingBuilt() then
            cur = u
            table.insert(started, GetGameTick())
            table.insert(made, u)
        end
        if cur and Alive(cur) and not cur:IsBeingBuilt() and not cur.ReforgedQ3Done then
            cur.ReforgedQ3Done = true
            table.insert(finished, GetGameTick())
        end
        if table.getn(finished) >= n then break end
        WaitTicks(1)
    end
    local gaps = {}
    for i = 1, table.getn(finished) - 1 do
        if started[i + 1] then table.insert(gaps, started[i + 1] - finished[i]) end
    end
    out.gaps = gaps
    out.n = table.getn(finished)
    out.made = made
    out.f = f
end

local function Mean(list)
    local s, n = 0, 0
    for _, v in list do
        s = s + v
        n = n + 1
    end
    return n > 0 and s / n or -1
end

Q3Tests['building 5 factory roll-off'] = function(T)
    Rich(T, true)
    local near, far = {}, {}
    local d1, d2 = false, false
    ForkThread(function() Queue(T, -30, 12, 5, near) d1 = true end)
    ForkThread(function() Queue(T, 30, 80, 5, far) d2 = true end)
    T.waitFor(function() return d1 and d2 end, 150)
    T.check('both factories finished 5 tanks', near.n == 5 and far.n == 5, true)
    local mn, mf = Mean(near.gaps or {}), Mean(far.gaps or {})
    T.note(string.format('beats from a finish to the next start: near %.1f, far %.1f', mn, mf))
    if T.reforged then
        T.check('the gap does not depend on the rally point (at most 2 beats apart)', math.abs(mn - mf) <= 2, true)
        T.check('the pad is free within 12 beats of a finish (near)', mn >= 0 and mn <= 12, true)
        T.check('the pad is free within 12 beats of a finish (far)', mf >= 0 and mf <= 12, true)
    end
    local list = {}
    for _, o in { near, far } do
        for _, u in o.made or {} do table.insert(list, u) end
        table.insert(list, o.f)
    end
    T.clear(list)
    Rich(T, false)
end
