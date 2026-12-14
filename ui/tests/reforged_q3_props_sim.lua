-- Props and construction (builder fact, 2026-12-11; clean-room F-sim-320). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. Whether the placement test lets a power generator stand on a tree, a wreck, a rock
-- and a small prop that holds the occupancy grid, and what becomes of a tree and a rock under a structure an engineer
-- starts.
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
local function Cats(bp)
    local out = {}
    for _, c in (bp and bp.Categories) or {} do table.insert(out, tostring(c)) end
    return table.concat(out, ' ')
end

-- the props near the commander (within r): trees (no wreck, name with "tree"), rocks (name with "rock"), others
local function Near(T, r)
    local o = T.origin
    local trees, rocks = {}, {}
    for _, p in GetReclaimablesInRect(o[1] - r, o[3] - r, o[1] + r, o[3] + r) or {} do
        if IsProp(p) and not p:BeenDestroyed() and not p.AssociatedBP then
            local bp = p:GetBlueprint()
            local id = string.lower(bp.BlueprintId or '')
            if string.find(id, 'tree') then table.insert(trees, p)
            elseif string.find(id, 'rock') or string.find(id, 'boulder') then table.insert(rocks, p) end
        end
    end
    return trees, rocks
end

Q3Tests['props 1 placement over props'] = function(T)
    local brain = ArmyBrains[T.army]
    local trees, rocks = Near(T, 120)
    T.note(string.format('props within 120: %d trees, %d rocks', table.getn(trees), table.getn(rocks)))
    local function Try(what, p)
        if not p then
            T.note(what .. ': none found')
            return
        end
        local at = p:GetPosition()
        local bp = p:GetBlueprint()
        local fp = bp.Footprint or {}
        T.note(string.format('%s %s (mass %s, caps %s, categories %s): a T1 power generator may stand on it: %s', what,
            tostring(bp.BlueprintId), tostring(p.MassReclaim), tostring(fp.OccupancyCaps), Cats(bp),
            tostring(brain:CanBuildStructureAt('ueb1101', { at[1], at[2], at[3] }))))
        return brain:CanBuildStructureAt('ueb1101', { at[1], at[2], at[3] })
    end
    local okTree = Try('tree', trees[1])
    local okRock = Try('rock', rocks[1])
    -- (the engine's placement test, engine-b1: a Reforged site with a prop of OBSTRUCTSBUILDING on it is refused; the
    -- balance table gives the category to the heavy props and the tree groups)
    local function Kept(p) return p and string.find(Cats(p:GetBlueprint()), 'OBSTRUCTSBUILDING') ~= nil end
    if T.reforged then
        -- [wreck2] (2026-12-13, PR-42) a reclaimable one no longer refuses (the build reclaims it first); only an
        -- unreclaimable one does
        local function Rc(p) return string.find(' ' .. Cats(p:GetBlueprint()) .. ' ', ' RECLAIMABLE ') ~= nil end
        if Kept(trees[1]) then T.check('a tree group with OBSTRUCTSBUILDING: taken when reclaimable, else refused', okTree, Rc(trees[1])) end
        if Kept(rocks[1]) then T.check('a rock with OBSTRUCTSBUILDING: taken when reclaimable, else refused', okRock, Rc(rocks[1])) end
    end
    local caps = nil
    for _, r in rocks do
        local fp = r:GetBlueprint().Footprint
        if fp and fp.OccupancyCaps and fp.OccupancyCaps > 0 then caps = r break end
    end
    local okCaps = Try('rock holding the grid', caps)
    if caps then T.check('a rock that holds the grid still refuses a structure', okCaps, false) end
    -- a small prop that holds the grid (OccupancyCaps 3), made on open ground
    local lp = nil
    for _, c in { { -30, -50 }, { -20, -40 }, { 40, -50 }, { -40, 40 }, { 40, 40 }, { -50, 0 }, { 50, 0 }, { 0, 50 } } do
        local q = T.pos(c[1], c[2])
        if not lp and brain:CanBuildStructureAt('ueb1101', q) then lp = q end
    end
    lp = lp or T.pos(-30, -30)
    local free0 = brain:CanBuildStructureAt('ueb1101', lp)
    T.note("the street light's spot before it: a T1 power generator may stand there: " .. tostring(free0))
    local light = CreateProp(lp, '/env/aeon/props/aeon_street_light_prop.bp')
    WaitTicks(2)
    local okLight = Try('street light', light)
    if T.reforged then T.check('a small prop that held the grid (0.5 mass) no longer refuses a structure', okLight, true)
    else T.check('Vanilla: the street light (300 mass) refuses a structure', okLight, false) end
    if light and not light:BeenDestroyed() then light:Destroy() end
    -- a wreck
    T.note("the wreck's spot before: a T1 power generator may stand there: " .. tostring(brain:CanBuildStructureAt('ueb1101', T.pos(30, -30))))
    local g = T.spawn('ueb1201', 30, -30)
    WaitTicks(2)
    g:Kill(nil, 'Normal', 0)
    local w = nil
    T.waitFor(function()
        local p = T.pos(30, -30)
        for _, e in GetReclaimablesInRect(p[1] - 3, p[3] - 3, p[1] + 3, p[3] + 3) or {} do
            if IsProp(e) and not e:BeenDestroyed() and e.AssociatedBP then w = e end
        end
        return w ~= nil
    end, 8)
    WaitTicks(10)
    -- (a unit's wreck is the default wreck blueprint, which carries no OBSTRUCTSBUILDING in the table: it does not refuse; the engine's own wreck test, reforged_engine_sim, gives the category to every wreck blueprint)
    T.note('a wreck refuses a structure (10 ticks after it was made): ' .. tostring(not Try('wreck', w)))
    -- an engineer starts a power generator on a prop: a single tree (none of the categories) goes in Reforged; a tree
    -- group or rock with OBSTRUCTSBUILDING (or the balance's earlier REFORGEDBLOCKSBUILD) is not crushed by the start
    -- (Reader R-q3 Q13): it stays, or the builder reclaims it first (the engine clears an OBSTRUCTSBUILDING prop off the
    -- site by reclaim before it builds, in both modes). The placement test refuses the site (checked above), so a
    -- player's click on such a spot is turned down by the cursor; only a script order gets as far as the clearing.
    local function HasKeep(p)
        for _, c in p:GetBlueprint().Categories or {} do
            if c == 'OBSTRUCTSBUILDING' or c == 'REFORGEDBLOCKSBUILD' or c == 'INVULNERABLE' then return true end
        end
        return false
    end
    local function Caps0(p)
        local fp = p:GetBlueprint().Footprint
        return not (fp and fp.OccupancyCaps and fp.OccupancyCaps > 0)
    end
    local function StartOn(p)
        local at = p:GetPosition()
        local o = T.origin
        local e = T.spawn('uel0105', at[1] - o[1] + 6, at[3] - o[3])
        local reclaimed = false
        local was = p.OnReclaimed
        p.OnReclaimed = function(self, by)
            reclaimed = true
            if was then return was(self, by) end
        end
        IssueBuildMobile({ e }, { at[1], at[2], at[3] }, 'ueb1101', {})
        local started, early = nil, false
        T.waitFor(function()
            local f = Alive(e) and e:GetFocusUnit()
            if f and f:GetUnitId() == 'ueb1101' then started = f end
            -- (gone before the structure began: a tree group the engineer walked through breaks up, the original's)
            if not started and p:BeenDestroyed() then early = true end
            return started ~= nil
        end, 20)
        WaitTicks(5)
        local gone = p:BeenDestroyed()
        T.clear({ e, started })
        return started ~= nil, gone, early, reclaimed
    end
    local single, rockKept, groupKept = nil, nil, nil
    for _, t in trees do
        if not single and not t:BeenDestroyed() and not HasKeep(t) and Caps0(t) then single = t end
        if not groupKept and not t:BeenDestroyed() and HasKeep(t) and Caps0(t) then groupKept = t end
    end
    for _, r in rocks do
        if not rockKept and not r:BeenDestroyed() and HasKeep(r) and Caps0(r) then rockKept = r end
    end
    if single then
        local id = single:GetBlueprint().BlueprintId
        local started, gone = StartOn(single)
        T.note('a single tree ' .. tostring(id) .. ': construction started ' .. tostring(started) .. ', the tree ' .. (gone and 'gone' or 'still there'))
        if T.reforged then T.check('a single tree under a structure started on land is gone', gone, true)
        else T.check('Vanilla: the tree stays', gone, false) end
    else
        T.note('no single tree without the category near the start')
    end
    if rockKept then
        local id = rockKept:GetBlueprint().BlueprintId
        local started, gone, early, reclaimed = StartOn(rockKept)
        T.note('a rock with the category ' .. tostring(id) .. ': construction started ' .. tostring(started) .. ', the rock '
            .. (reclaimed and 'reclaimed by the builder' or (gone and 'gone' or 'still there')))
        T.check('a rock with OBSTRUCTSBUILDING under a structure is not crushed (stays or reclaimed)', gone and not reclaimed, false)
    else
        T.note('no rock with the category near the start')
    end
    if groupKept then
        local id = groupKept:GetBlueprint().BlueprintId
        local started, gone, early, reclaimed = StartOn(groupKept)
        T.note('a tree group with the category ' .. tostring(id) .. ': construction started ' .. tostring(started) .. ', the group '
            .. (reclaimed and 'reclaimed by the builder' or (early and 'broken up before the start (walked through)' or (gone and 'gone' or 'still there'))))
        if not early then T.check('a tree group with OBSTRUCTSBUILDING under a structure is not crushed (stays or reclaimed)', gone and not reclaimed, false) end
    else
        T.note('no tree group with the category near the start')
    end
    if w and not w:BeenDestroyed() then w:Destroy() end
    T.check('the survey ran', true, true)
end
