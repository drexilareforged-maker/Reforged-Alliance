-- Wrecks: rebuilding on a wreck, which deaths leave one, its value, place and reclaim time, shots and damage (builder
-- fact, 2026-12-11; clean-room F-sim-305, 316 to 319). TEST ONLY, appended after ui/tests/reforged_q3_kit_sim.lua.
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

-- the wrecks of blueprint `id` within r of place p
local function Wrecks(p, r, id)
    local out = {}
    for _, e in GetReclaimablesInRect(p[1] - r, p[3] - r, p[1] + r, p[3] + r) or {} do
        if IsProp(e) and not e:BeenDestroyed() and e.AssociatedBP and (not id or string.lower(e.AssociatedBP) == id) then
            table.insert(out, e)
        end
    end
    return out
end

local function KillAll(list)
    for _, e in list do
        if e and not e:BeenDestroyed() then e:Destroy() end
    end
end

-- what a wreck's reclaim still gives
local function MassLeft(w)
    return (w.MassReclaim or 0) * math.min(1, w:GetFractionComplete())
end

-- the unit an engineer starts at place p (nil after `seconds`)
local function BuiltAt(T, e, p, id, seconds)
    local u = nil
    T.waitFor(function()
        local f = Alive(e) and e:GetFocusUnit()
        if f and f:GetUnitId() == id then u = f end
        return u ~= nil
    end, seconds)
    return u
end

-- a finished structure `id` built by engineer e at place p
local function Build(T, e, p, id)
    IssueBuildMobile({ e }, p, id, {})
    local u = BuiltAt(T, e, p, id, 15)
    if u then T.waitFor(function() return not Alive(u) or not u:IsBeingBuilt() end, 30) end
    return u
end

Q3Tests['wrecks 1 rebuild on a wreck'] = function(T)
    Rich(T, true)
    local e = T.spawn('uel0105', -12, 24)
    local site = T.pos(-12, 32)
    local g = Build(T, e, site, 'ueb1101')
    T.check('the first power generator is built', Alive(g) and not g:IsBeingBuilt(), true)
    if not Alive(g) then
        T.clear({ e })
        Rich(T, false)
        return
    end
    local at = g:GetPosition()
    at = { at[1], at[2], at[3] }
    local bp = g:GetBlueprint()
    local full = bp.Economy.BuildCostMass * (bp.Wreckage.MassMult or 0)
    g:Kill(nil, 'Normal', 0)
    WaitTicks(5)
    local w = Wrecks(at, 1, 'ueb1101')[1]
    T.check('the generator left a wreck', w ~= nil, true)
    if not w then
        T.clear({ e })
        Rich(T, false)
        return
    end
    if T.reforged then T.near('a tech 1 wreck holds 0.9 of cost x MassMult', MassLeft(w) / full, 0.9, 0.001) end
    -- rebuilt on the full wreck
    local want = MassLeft(w) / full * 0.5
    IssueBuildMobile({ e }, at, 'ueb1101', {})
    local n = BuiltAt(T, e, at, 'ueb1101', 15)
    T.check('the rebuild started', n ~= nil, true)
    if n then
        local share = n:GetHealth() / n:GetMaxHealth()
        if T.reforged then
            T.near('rebuilt on a full wreck: the head start in health', share, want, 0.03)
        else
            T.check('Vanilla: no head start (health share under 0.05)', share < 0.05, true)
        end
        WaitTicks(3)
        if T.reforged then
            T.check('the wreck is gone', w:BeenDestroyed(), true)
        else
            T.note('Vanilla: the wreck is gone: ' .. tostring(w:BeenDestroyed()))
        end
        T.waitFor(function() return not Alive(n) or not n:IsBeingBuilt() end, 30)
    end
    -- rebuilt on a part-reclaimed wreck
    if T.reforged and Alive(n) then
        n:Kill(nil, 'Normal', 0)
        WaitTicks(5)
        w = Wrecks(at, 1, 'ueb1101')[1]
        T.check('the second generator left a wreck', w ~= nil, true)
        if w then
            local m0 = MassLeft(w)
            IssueReclaim({ e }, w)
            T.waitFor(function() return w:BeenDestroyed() or MassLeft(w) <= m0 * 0.55 end, 30)
            IssueClearCommands({ e })
            WaitTicks(2)
            local left = (not w:BeenDestroyed()) and MassLeft(w) or 0
            T.check('the wreck is part reclaimed', left > 0 and left < m0 * 0.6, true)
            want = left / full * 0.5
            IssueBuildMobile({ e }, at, 'ueb1101', {})
            n = BuiltAt(T, e, at, 'ueb1101', 15)
            if n then
                T.near('rebuilt on a part-reclaimed wreck: the smaller head start', n:GetHealth() / n:GetMaxHealth(), want, 0.03)
                T.waitFor(function() return not Alive(n) or not n:IsBeingBuilt() end, 30)
            else
                T.check('the second rebuild started', false, true)
            end
        end
    end
    T.clear({ e, n })
    KillAll(Wrecks(at, 2))
    Rich(T, false)
end

-- a deep water place near the player's start (nil when none is found)
local function Water(T)
    local o = T.origin
    for r = 40, 400, 20 do
        for a = 0, 15 do
            local x, z = o[1] + r * math.cos(a * math.pi / 8), o[3] + r * math.sin(a * math.pi / 8)
            local w, h = GetMapSize()
            if x > 10 and z > 10 and x < w - 10 and z < h - 10 and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > 4 then
                return { x, GetSurfaceHeight(x, z), z }
            end
        end
    end
    return nil
end

Q3Tests['wrecks 2 which deaths'] = function(T)
    -- a structure on the water whose blueprint does not list that layer for its wreck
    local pick = nil
    for _, id in { 'ueb0103', 'ueb3102', 'ueb2109', 'uab0103', 'urb0103', 'xsb0103' } do
        local bp = __blueprints[id]
        if bp and bp.Wreckage and bp.Wreckage.Blueprint and not (bp.Wreckage.WreckageLayers or {}).Water then
            pick = id
            break
        end
    end
    local sea = Water(T)
    T.note('water structure without the Water layer: ' .. tostring(pick) .. ', sea ' .. tostring(sea and math.floor(sea[1])) .. ' ' .. tostring(sea and math.floor(sea[3])))
    if pick and sea then
        local u = CreateUnitHPR(pick, T.army, sea[1], sea[2], sea[3], 0, 0, 0)
        WaitTicks(5)
        T.note('its layer: ' .. tostring(Alive(u) and u:GetCurrentLayer()))
        u:Kill(nil, 'Normal', 0)
        WaitSeconds(3)
        local ws = Wrecks(sea, 4, pick)
        if T.reforged then
            T.check('a finished structure dying on an unlisted layer leaves a wreck', ws[1] ~= nil, true)
            if ws[1] then
                local p = ws[1]:GetPosition()
                -- (F-sim-564: only aircraft and ships go to the ground; a structure keeps the game's place, the surface)
                T.near('its wreck lies on the water surface', p[2], GetSurfaceHeight(p[1], p[3]), 0.05)
            end
        else
            T.check('Vanilla: no wreck on an unlisted layer', ws[1] == nil, true)
        end
        KillAll(ws)
    end
    -- the Kennel drone leaves none
    local d = T.spawn('xea3204', 20, -20)
    local at = d:GetPosition()
    at = { at[1], at[2], at[3] }
    WaitTicks(2)
    if Alive(d) then
        local q = d:GetPosition()
        at = { q[1], q[2], q[3] }
        d:Kill(nil, 'Normal', 0)
    end
    WaitSeconds(6)
    if T.reforged then T.check('a drone leaves no wreck', Wrecks(at, 15, 'xea3204')[1] == nil, true) end
    KillAll(Wrecks(at, 15, 'xea3204'))
    -- a structure at 90 % and a tank at 60 %: none, one
    Rich(T, true)
    local e = T.spawn('uel0105', 20, 14)
    IssueBuildMobile({ e }, T.pos(20, 20), 'ueb1101', {})
    local s = BuiltAt(T, e, T.pos(20, 20), 'ueb1101', 15)
    if s then
        T.waitFor(function() return not Alive(s) or s:GetFractionComplete() >= 0.9 end, 30)
        local sp = s:GetPosition()
        sp = { sp[1], sp[2], sp[3] }
        T.note(string.format('the structure killed at %.2f built', s:GetFractionComplete()))
        s:Kill(nil, 'Normal', 0)
        WaitSeconds(3)
        if T.reforged then T.check('a structure killed at 90 % built leaves no wreck', Wrecks(sp, 3, 'ueb1101')[1] == nil, true) end
        KillAll(Wrecks(sp, 3))
    end
    T.clear({ e })
    local f = T.spawn('ueb0101', 30, 20)
    IssueBuildFactory({ f }, 'uel0201', 1)
    local t = nil
    T.waitFor(function()
        local u = f.UnitBeingBuilt
        if Alive(u) and u:GetFractionComplete() >= 0.6 then t = u end
        return t ~= nil
    end, 40)
    if t then
        local tp = t:GetPosition()
        tp = { tp[1], tp[2], tp[3] }
        T.note(string.format('the tank killed at %.2f built', t:GetFractionComplete()))
        t:Kill(nil, 'Normal', 0)
        WaitSeconds(2)
        if T.reforged then T.check('a tank killed at 60 % built leaves a wreck', Wrecks(tp, 4, 'uel0201')[1] ~= nil, true) end
        KillAll(Wrecks(tp, 4))
    end
    T.clear({ f })
    Rich(T, false)
end

Q3Tests['wrecks 3 value, time, damage and place'] = function(T)
    -- overkilled by half: the value halved, the reclaim time multiplier doubled and not cut
    local t = T.spawn('uel0201', -24, 20)
    WaitTicks(2)
    local bp = t:GetBlueprint()
    t:SetMaxHealth(t:GetMaxHealth() * 2)
    t:SetHealth(t, t:GetMaxHealth())
    local mh = t:GetMaxHealth()
    -- (no wreck in the game holds energy: the tank's EnergyMult is set to 0.5 for this death alone)
    local em = bp.Wreckage.EnergyMult
    bp.Wreckage.EnergyMult = 0.5
    t:Kill(nil, 'Normal', 0.5)
    WaitTicks(5)
    bp.Wreckage.EnergyMult = em
    local w = Wrecks(T.pos(-24, 20), 2, 'uel0201')[1]
    T.check('the overkilled tank left a wreck', w ~= nil, true)
    if w and T.reforged then
        local full = bp.Economy.BuildCostMass * (bp.Wreckage.MassMult or 0) * 0.9
        T.near('half overkilled: half the value', w.MassReclaim / full, 0.5, 0.001)
        T.near('reclaim time multiplier x 2, not cut by the overkill', w.ReclaimTimeMassMult, 2 * (bp.Wreckage.ReclaimTimeMultiplier or 1), 0.001)
        local efull = bp.Economy.BuildCostEnergy * 0.5
        T.near('energy: no tech share; half overkilled: half', w.EnergyReclaim / efull, 0.5, 0.001)
        T.near('its most energy: no tech share', w.MaxEnergyReclaim / efull, 1, 0.001)
        T.note('the tank had its max health doubled to ' .. mh)
        T.near("wreck max health = the blueprint's max health x HealthMult", w:GetMaxHealth(),
            (bp.Defense.MaxHealth or bp.Defense.Health) * (bp.Wreckage.HealthMult or 1), 0.01)
        -- damage: the value follows the health share, the cuts kept
        local m0 = w.MassReclaim
        Damage(nil, w:GetPosition(), w, w:GetMaxHealth() * 0.5, 'Normal')
        WaitTicks(2)
        T.near('half its health: half the value it had', w.MassReclaim, m0 * w:GetHealth() / w:GetMaxHealth(), 0.01)
        Damage(nil, w:GetPosition(), w, w:GetMaxHealth(), 'Normal')
        WaitTicks(2)
        T.check('no health left: the wreck is gone', w:BeenDestroyed(), true)
    end
    KillAll(Wrecks(T.pos(-24, 20), 3))
    -- a wreck outside the playable area is moved inside it
    if T.reforged then
        local md = ScenarioInfo.MapData
        local before = md.PlayableRect
        local o = T.origin
        md.PlayableRect = { math.floor(o[1] - 30), math.floor(o[3] - 30), math.floor(o[1] + 30), math.floor(o[3] + 30) }
        local u = T.spawn('uel0201', 36, 0)
        WaitTicks(2)
        u:Kill(nil, 'Normal', 0)
        WaitTicks(5)
        md.PlayableRect = before
        local ws = Wrecks(T.pos(33, 0), 6, 'uel0201')
        T.check('one wreck made', ws[1] ~= nil, true)
        if ws[1] then T.near('the wreck is moved to the playable edge', ws[1]:GetPosition()[1], math.floor(o[1] + 30), 0.01) end
        KillAll(ws)
    end
end

Q3Tests['wrecks 4 shots pass through'] = function(T)
    -- a field of tank wrecks between UEF artillery and an enemy generator
    for i = 0, 5 do
        for j = 0, 2 do
            local u = T.spawn('uel0201', -6 + i * 2.5, 44 + j * 3)
            u:Kill(nil, 'Normal', 0)
        end
    end
    WaitTicks(10)
    local n = table.getn(Wrecks(T.pos(0, 47), 10, 'uel0201'))
    T.note('wrecks in the field: ' .. n)
    local target = T.spawn('ueb1101', 0, 56, T.enemy)
    local guns = {}
    for i = 0, 2 do table.insert(guns, T.spawn('uel0103', -3 + i * 3, 36)) end
    WaitTicks(5)
    local h0 = target:GetHealth()
    IssueAttack(guns, target)
    WaitSeconds(15)
    local hit = (not Alive(target)) or target:GetHealth() < h0
    T.check('artillery shells reach the target behind the wrecks', hit, true)
    T.clear(guns)
    T.clear({ target })
    KillAll(Wrecks(T.pos(0, 47), 14))
end
