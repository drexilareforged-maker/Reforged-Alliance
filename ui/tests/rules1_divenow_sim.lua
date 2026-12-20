-- TEST ONLY (builder rules1, 2026-12-19; players' report 15.12 no. 25 "if a naval unit is ordered to surface or submerge while it
-- is in motion, the order will be ignored"): the simulation's side of the plain Dive / Surface click. Reforged: IssueDiveNow
-- turns a submarine to the other layer at once, the Move it is on goes on to the same place, a second call turns it back, a
-- unit that is not a submarine and a unit between the layers are left alone, the queued IssueDive still waits behind the
-- Move (Shift). Vanilla: IssueDiveNow does nothing (the original has no such order). Appended after reforged_q3_kit_sim.lua
-- (-SimTest); both modes run it, the lines that differ by mode say so.
local function Dist(u, x, z)
    local p = u:GetPosition()
    return VDist2(p[1], p[3], x, z)
end

local function Other(layer) return layer == 'Sub' and 'Water' or 'Sub' end

-- (a submarine made in the water starts on the layer the game gives it: whichever, the checks turn it over from there)
Q3Tests['dn 1 a submarine on the move dives and surfaces at once'] = function(T)
    local x, z = 16, 16
    local gx = x + 70
    local sub = CreateUnitHPR('ues0203', T.army, x, GetSurfaceHeight(x, z), z, 0, 1.5708, 0)
    WaitSeconds(2)
    local layer0 = sub:GetCurrentLayer()
    T.check('the submarine starts on a water layer', layer0 == 'Sub' or layer0 == 'Water', true)
    IssueMove({ sub }, { gx, GetSurfaceHeight(gx, z), z })
    WaitSeconds(2)
    local x1 = sub:GetPosition()[1]
    local n = IssueDiveNow and IssueDiveNow({ sub }) or -1
    T.check('IssueDiveNow takes the submarine ' .. (T.reforged and '(Reforged)' or '(Vanilla: nothing)'), n, T.reforged and 1 or 0)
    if not T.reforged then
        WaitSeconds(3)
        T.check('Vanilla: the layer is not changed', sub:GetCurrentLayer(), layer0)
        T.check('Vanilla: the queue is the Move alone', table.getn(sub:GetCommandQueue()), 1)
        T.clear({ sub })
        return
    end
    T.check('the order queue is still the Move alone', table.getn(sub:GetCommandQueue()), 1)
    T.check('it turns over while the Move goes on', T.waitFor(function() return sub:GetCurrentLayer() == Other(layer0) end, 20), true)
    T.check('... the Move has not ended', table.getn(sub:GetCommandQueue()), 1)
    WaitSeconds(1)
    local x2 = sub:GetPosition()[1]
    T.check('... and it keeps moving to the goal (x went on)', x2 > x1 + 3, true)
    -- and back while moving
    n = IssueDiveNow({ sub })
    T.check('the second call turns it back', n, 1)
    T.check('it is back on its first layer while the Move goes on', T.waitFor(function() return sub:GetCurrentLayer() == layer0 end, 20), true)
    T.check('the Move is still its only order', table.getn(sub:GetCommandQueue()), 1)
    T.check('the Move ends at the goal', T.waitFor(function() return table.getn(sub:GetCommandQueue()) == 0 end, 60), true)
    T.check('... the submarine is at the goal', Dist(sub, gx, z) < 4, true)
    T.clear({ sub })
end

Q3Tests['dn 2 other cases'] = function(T)
    local x, z = 16, 40
    local sub = CreateUnitHPR('ues0203', T.army, x, GetSurfaceHeight(x, z), z, 0, 1.5708, 0)
    local sub2 = CreateUnitHPR('ues0203', T.army, x, GetSurfaceHeight(x, z + 12), z + 12, 0, 1.5708, 0)
    local tank = T.spawn('uel0201', 20, 40)
    WaitSeconds(2)
    if not T.reforged then T.clear({ sub, sub2, tank }) return end
    local l1, l2 = sub:GetCurrentLayer(), sub2:GetCurrentLayer()
    -- a land unit: nothing
    T.check('a tank is left alone', IssueDiveNow({ tank }), 0)
    -- the first one turns over alone
    IssueDiveNow({ sub })
    T.check('the first turns over', T.waitFor(function() return sub:GetCurrentLayer() == Other(l1) end, 20), true)
    -- a mixed list: each submarine turns over from where it is, the tank is left out
    T.check('a mixed list: both submarines take it', IssueDiveNow({ sub, sub2, tank }), 2)
    T.check('the first turns back', T.waitFor(function() return sub:GetCurrentLayer() == l1 end, 20), true)
    T.check('the second turns over', T.waitFor(function() return sub2:GetCurrentLayer() == Other(l2) end, 20), true)
    -- between the layers: left alone
    IssueDiveNow({ sub })
    WaitTicks(2)
    T.check('a unit between the layers is left alone', IssueDiveNow({ sub }), 0)
    T.check('... then it is on the other layer', T.waitFor(function() return sub:GetCurrentLayer() == Other(l1) end, 20), true)
    -- the queued Dive (Shift) is the game's own: behind the Move
    IssueClearCommands({ sub })
    local layer0 = sub:GetCurrentLayer()
    IssueMove({ sub }, { x + 50, GetSurfaceHeight(x + 50, z), z })
    WaitSeconds(1)
    IssueDive({ sub })
    T.check('the queued Dive is behind the Move', table.getn(sub:GetCommandQueue()), 2)
    WaitSeconds(2)
    T.check('... and waits for it (the layer is not changed)', sub:GetCurrentLayer(), layer0)
    IssueClearCommands({ sub })
    T.clear({ sub, sub2, tank })
end
