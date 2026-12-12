-- Wreck placement and hit box (builder fact, 2026-12-11; clean-room F-sim-564, with F-sim-318). TEST ONLY, appended
-- after ui/tests/reforged_q3_kit_sim.lua.
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

-- the wrecks of blueprint `id` within r of place p
local function WrecksNear(p, r, id)
    local out = {}
    for _, e in GetReclaimablesInRect(p[1] - r, p[3] - r, p[1] + r, p[3] + r) or {} do
        if IsProp(e) and not e:BeenDestroyed() and e.AssociatedBP and (not id or string.lower(e.AssociatedBP) == id) then
            table.insert(out, e)
        end
    end
    return out
end

local function Clear(list)
    for _, e in list do
        if e and not e:BeenDestroyed() then e:Destroy() end
    end
end

local function Copy(p) return { p[1], p[2], p[3] } end

-- a box's centre and half heights
local function Box(e)
    local b = e:GetCollisionExtents()
    if not b then return nil end
    return { (b.Min[1] + b.Max[1]) / 2, (b.Min[2] + b.Max[2]) / 2, (b.Min[3] + b.Max[3]) / 2, (b.Max[2] - b.Min[2]) / 2 }
end

-- the nearest deep water to the player's start (at least `depth` deep), or nil
local function Water(T, depth)
    for r = 20, 240, 10 do
        for a = 0, 35 do
            local x = T.origin[1] + r * math.cos(a * 0.1745)
            local z = T.origin[3] + r * math.sin(a * 0.1745)
            if GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > depth then return { x, z } end
        end
    end
    return nil
end

local function Rich(T)
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 20000)
    brain:GiveStorage('MASS', 5000)
    local feed = { on = true }
    ForkThread(function()
        while feed.on do
            brain:GiveResource('ENERGY', 20000)
            brain:GiveResource('MASS', 5000)
            WaitTicks(1)
        end
    end)
    return feed
end

-- F-sim-564: the wreck's box is the unit's own, where the unit was
Q3Tests['wreckbox 1 the hit box of a land wreck'] = function(T)
    for i, id in { 'uel0303', 'uel0201', 'xsl0303' } do
        local u = T.spawn(id, -30 + i * 12, -20)
        WaitTicks(5)
        local ub, at = Box(u), Copy(u:GetPosition())
        u:Kill(nil, 'Normal', 0)
        local w = nil
        T.waitFor(function()
            w = WrecksNear(at, 3, id)[1]
            return w ~= nil
        end, 5)
        T.check(id .. ': a wreck', w ~= nil, true)
        if w and ub then
            local wb = Box(w)
            T.note(string.format('%s: unit box centre y %.3f (half %.3f), wreck box centre y %.3f (half %.3f), wreck at y %.3f',
                id, ub[2], ub[4], wb[2], wb[4], w:GetPosition()[2]))
            if T.reforged then
                T.near(id .. ": the wreck box's centre is the unit's (height)", wb[2], ub[2], 0.05)
                T.near(id .. ": and its height", wb[4], ub[4], 0.05)
                T.near(id .. ": and its place (x)", wb[1], ub[1], 0.1)
                T.near(id .. ": and its place (z)", wb[3], ub[3], 0.1)
            end
        end
        Clear(WrecksNear(at, 4))
    end
end

-- F-sim-564: a unit under construction leaves its wreck where it is
Q3Tests['wreckbox 2 a unit killed in its factory'] = function(T)
    local feed = Rich(T)
    for i, set in { { 'ueb0102', 'uea0102' }, { 'ueb0101', 'uel0201' } } do
        local f = T.spawn(set[1], -20 + i * 25, 30)
        WaitTicks(3)
        IssueBuildFactory({ f }, set[2], 1)
        local u = nil
        T.waitFor(function()
            local b = f.UnitBeingBuilt
            if Alive(b) and b:GetFractionComplete() >= 0.6 then u = b end
            return u ~= nil
        end, 40)
        T.check(set[2] .. ' in its factory at 60 %', u ~= nil, true)
        if u then
            local at = Copy(u:GetPosition())
            local ground = GetTerrainHeight(at[1], at[3]) + GetTerrainTypeOffset(at[1], at[3])
            u:Kill(nil, 'Normal', 0)
            local w = nil
            T.waitFor(function()
                w = WrecksNear(at, 3, set[2])[1]
                return w ~= nil
            end, 5)
            if T.reforged then T.check(set[2] .. ': a wreck', w ~= nil, true) end
            if w then
                local wy = w:GetPosition()[2]
                T.note(string.format('%s killed at y %.3f (ground %.3f): its wreck at y %.3f', set[2], at[2], ground, wy))
                if T.reforged then T.near(set[2] .. ': the wreck stays at the unit\'s height', wy, at[2], 0.05) end
            end
            Clear(WrecksNear(at, 4))
        end
        T.clear({ f })
    end
    feed.on = false
end

-- F-sim-564 and 318 (with the falling package's sinking, F-sim-373): which wrecks go to the ground under the water; an
-- aircraft that fell lies flat
Q3Tests['wreckbox 3 water and fallen aircraft'] = function(T)
    local sea = Water(T, 4)
    if not sea then
        T.note('no deep water near the start: the water checks are skipped')
    else
        local x, z = sea[1], sea[2]
        local floor, surface = GetTerrainHeight(x, z), GetSurfaceHeight(x, z)
        T.note(string.format('water at %.1f, %.1f: floor %.2f, surface %.2f', x, z, floor, surface))
        -- a structure on the water: its wreck stays on the surface (only aircraft and ships go to the ground)
        local so = CreateUnitHPR('ueb3102', T.army, x, surface, z, 0, 0, 0)
        WaitTicks(5)
        local at = Copy(so:GetPosition())
        so:Kill(nil, 'Normal', 0)
        local w = nil
        T.waitFor(function()
            w = WrecksNear(at, 3, 'ueb3102')[1]
            return w ~= nil
        end, 5)
        -- (the original leaves none on a layer its blueprint does not list: Vanilla a note)
        if T.reforged then T.check('the sonar on the water leaves a wreck', w ~= nil, true)
        else T.note('Vanilla: the sonar on the water leaves a wreck: ' .. tostring(w ~= nil)) end
        if w then
            local wy = w:GetPosition()[2]
            T.note(string.format('the sonar at y %.2f: its wreck at y %.2f', at[2], wy))
            if T.reforged then T.check('a structure on the water: its wreck on the surface', wy > surface - 0.5, true) end
        end
        Clear(WrecksNear(at, 4))
        -- a hovering tank killed on the water sinks: its wreck on the sea floor
        local h = CreateUnitHPR('uel0203', T.army, x, surface, z, 0, 0, 0)
        WaitTicks(10)
        at = Copy(h:GetPosition())
        T.note('the hover tank is on the layer ' .. tostring(h:GetCurrentLayer()))
        h:Kill(nil, 'Normal', 0)
        w = nil
        T.waitFor(function()
            w = WrecksNear(at, 6, 'uel0203')[1]
            return w ~= nil
        end, 30)
        if T.reforged then
            T.check('the hover tank leaves a wreck', w ~= nil, true)
            if w then
                local p = w:GetPosition()
                T.note(string.format("the hover tank's wreck at y %.2f (floor %.2f)", p[2], GetTerrainHeight(p[1], p[3])))
                T.check('its wreck lies on the sea floor', p[2] < GetTerrainHeight(p[1], p[3]) + 1, true)
            end
        end
        Clear(WrecksNear(at, 7))
    end
    -- a gunship shot down over the land lies flat
    local g = T.spawn('uea0203', 0, -45)
    WaitTicks(40)
    local at = Copy(g:GetPosition())
    g:Kill(nil, 'Normal', 0)
    local w = nil
    T.waitFor(function()
        w = WrecksNear(at, 30, 'uea0203')[1]
        return w ~= nil
    end, 25)
    T.check('the gunship over the land leaves a wreck', w ~= nil, true)
    if w then
        local q = w:GetOrientation()
        local up = 1 - 2 * (q[1] * q[1] + q[3] * q[3])
        T.note(string.format('the fallen gunship\'s wreck: up %.3f', up))
        if T.reforged then T.check('a fallen aircraft lies flat', up > 0.999, true) end
    end
    Clear(WrecksNear(at, 31))
end
