-- Reclaiming a wreck, a rock or a tree by pointing at it (a player's report of 2026-12-09, a player: "it's still quite
-- difficult to target wreckage in order to start reclaiming it. I mean having the reclaim icon automatically appear in
-- place of the mouse cursor when I hover over a reclaimable object, so that I can collect it right away"). With a
-- builder selected the pointer over any part of a wreck's drawn shape gives the reclaim order and cursor, and a right
-- click there orders the reclaim (maui/worldview.cpp, render/prop_pick.cpp, [reclaimhover]); the same for rocks and
-- trees; a living unit in front still wins; with no builder selected nothing changes. Several zoom levels and camera
-- angles. Before the fix only the few pixels round the middle of the wreck's place on the ground counted (its prop's
-- box is the default wreck's 0.3 x 0.5 times the unit's draw scale, a few hundredths of a world unit), and the ground
-- under the pointer lies behind whatever stands up from it.
-- Needs the live window's picking (a hidden window: work/reclaim/run_test.ps1 -Window -Callbacks) and the test
-- callbacks (TestSpawn, and work/reclaim/test_callbacks.lua's TestBreakTrees). Run at interface scale 100% and 200% (-Scale 2).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end
local function queueTypes(u)
    local t = {}
    for _, c in (u and u:GetCommandQueue() or {}) do table.insert(t, c.type) end
    return table.concat(t, " ")
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
local function ofKind(list, bp)
    for _, u in list do
        if u:GetBlueprint().BlueprintId == bp then return u end
    end
end

ForkThread(function()
    WaitSeconds(5)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local RL = import('/moho64ui/reforged/reclaimlabels.lua')
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        return done()
    end
    local scale = moho64ui_InterfaceScale and moho64ui_InterfaceScale() or 1
    LOG(string.format("TEST note: interface scale %s, view %d x %d", tostring(scale), view.Width(), view.Height()))
    local home = cdr:GetPosition()
    local enemy = 2

    -- the pointer at a place of the world, as a player moves it there; what a right click would order and the cursor
    local function pointAt(at)
        local p = view:Project(at)
        local x, y = view.Left() + p.x, view.Top() + p.y
        if not (p.x > 2 and p.y > 2 and p.x < view.Width() - 2 and p.y < view.Height() - 2) then return nil end
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.12)
        local tex = moho64ui_Cursor and moho64ui_Cursor() or ''
        return view:GetRightMouseButtonOrder(), tostring(tex), x, y
    end
    local function look(at, heading, pitch, zoom)
        GetCamera('WorldCamera'):SnapTo(at, { heading, pitch, 0 }, zoom)
        WaitSeconds(0.35)
    end
    -- a place on the map with no tree, rock or wreck within `r`
    local function clearSpot(fromX, fromZ, r)
        for ring = 0, 6 do
            for k = 0, 7 do
                local a = k * math.pi / 4
                local x, z = fromX + math.cos(a) * ring * 12, fromZ + math.sin(a) * ring * 12
                if not moho64ui_ReclaimableAt(x, z, r) then return x, z end
                if ring == 0 then break end
            end
        end
    end

    -- the scene: an engineer, an own tank, and the wrecks of three enemy tanks of three sizes on clear ground
    local kinds = { 'uel0201', 'uel0202', 'xsl0303' }
    local sx, sz = clearSpot(home[1] + 30, home[3] + 20, 14)
    check("a clear stretch of ground near the commander", sx ~= nil, true)
    if not sx then return done() end
    for i, bp in kinds do
        SimCallback({ Func = 'TestSpawn', Args = { army = enemy, bp = bp, x = sx + (i - 2) * 9, z = sz, count = 1, kill = true } })
    end
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0105', x = sx, z = sz - 14, count = 1 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = sx - 20, z = sz - 14, count = 1 } })
    WaitSeconds(6)
    local engineer = ofKind(ours('ENGINEER'), 'uel0105')
    local tank = ofKind(ours('LAND'), 'uel0201')
    check("an engineer and a tank of ours", engineer ~= nil and tank ~= nil, true)
    if not (engineer and tank) then return done() end
    local wrecks = {}
    for i, bp in kinds do
        local w = moho64ui_ReclaimableAt(sx + (i - 2) * 9, sz, 3)
        local t = w and RL.Told(w.idText)
        if w and t and string.find(string.lower(w.blueprint), 'wreck', 1, true) then
            local b = __blueprints[bp]
            table.insert(wrecks, { name = bp .. "'s wreck", id = w.idText, x = w.x, y = t[3], z = w.z,
                hx = (b.SizeX or 1) * 0.5, hy = b.SizeY or 1, hz = (b.SizeZ or 1) * 0.5, mass = w.mass })
            LOG(string.format("TEST note: %s's wreck %s at %.1f %.1f %.1f, mass %.1f, box %.2f x %.2f x %.2f", bp, w.idText, w.x, t[3], w.z,
                w.mass or -1, b.SizeX or 1, b.SizeY or 1, b.SizeZ or 1))
        end
    end
    check("the three tanks' wrecks lie there", table.getn(wrecks), 3)

    -- points of a box standing at (x, y, z): its middle half way up, its four sides half way up, its top, its lower
    -- corners (seven tenths of the way out: on the drawn shape for a wreck, whose model is at least its unit's box)
    local function boxPoints(o)
        local m = o.y + o.hy * 0.5
        return {
            { 'its middle', { o.x, m, o.z } },
            { 'its left side', { o.x - 0.7 * o.hx, m, o.z } },
            { 'its right side', { o.x + 0.7 * o.hx, m, o.z } },
            { 'its near end', { o.x, m, o.z - 0.7 * o.hz } },
            { 'its far end', { o.x, m, o.z + 0.7 * o.hz } },
            { 'its top', { o.x, o.y + o.hy * 0.9, o.z } },
            { 'a low corner', { o.x - 0.7 * o.hx, o.y + o.hy * 0.15, o.z - 0.7 * o.hz } },
            { 'the other low corner', { o.x + 0.7 * o.hx, o.y + o.hy * 0.15, o.z + 0.7 * o.hz } },
        }
    end
    -- the views: close and low, close from above, middle, far (zoom), several headings
    local views = {
        { 'close, low', 0.0, 0.55, 22 }, { 'close, from above', 2.2, 1.3, 22 }, { 'middle, low', 1.0, 0.7, 45 },
        { 'middle, steep', 4.0, 1.1, 45 }, { 'far', 0.0, 1.0, 80 }, { 'far, turned', 3.0, 0.8, 80 },
    }

    -- 1. a builder selected: over every point of every wreck, from every view, the reclaim order and cursor
    SelectUnits({ engineer })
    WaitSeconds(0.3)
    local function sweep(things, label)
        for _, v in views do
            local hits, misses, cursors, total, missed = 0, 0, 0, 0, {}
            for _, o in things do
                look({ o.x, o.y, o.z }, v[2], v[3], v[4])
                for _, pt in boxPoints(o) do
                    local order, tex = pointAt(pt[2])
                    if order ~= nil or tex ~= nil then
                        total = total + 1
                        if order == 'RULEUCC_Reclaim' then hits = hits + 1 else misses = misses + 1 table.insert(missed, o.name .. ' ' .. pt[1] .. ' (' .. tostring(order) .. ')') end
                        if string.find(string.lower(tex), 'reclaim', 1, true) then cursors = cursors + 1 end
                    end
                end
            end
            LOG(string.format("TEST note: %s, %s: %d of %d points give Reclaim, %d the reclaim cursor%s", label, v[1], hits, total, cursors,
                table.getn(missed) > 0 and ('; not: ' .. table.concat(missed, ', ')) or ''))
            check(label .. ", " .. v[1] .. ": the pointer over any part of it gives Reclaim", total > 0 and hits == total, true)
            check(label .. ", " .. v[1] .. ": and the reclaim cursor", total > 0 and cursors == total, true)
        end
    end
    sweep(wrecks, "wrecks")

    -- beside a wreck (well clear of it, nothing else there): still a move
    do
        local o = wrecks[2] or wrecks[1]
        if o then
            look({ o.x, o.y, o.z }, 0.0, 1.0, 45)
            local off = o.hz + 3.5
            local clear = not moho64ui_ReclaimableAt(o.x, o.z - off, 1.5)
            local order = pointAt({ o.x, o.y, o.z - off })
            LOG("TEST note: " .. string.format("%.1f", off) .. " in front of the wreck: " .. tostring(order) .. (clear and '' or ' (something else lies there)'))
            if clear then check("beside the wreck, on clear ground: a move", order, 'RULEUCC_Move') end
        end
    end

    -- 2. a right click on a wreck's side (not its middle) orders the reclaim of that wreck
    do
        local o = wrecks[3] or wrecks[1]
        if o then
            look({ o.x, o.y, o.z }, 1.0, 0.7, 30)
            local _, _, x, y = pointAt({ o.x + 0.6 * o.hx, o.y + o.hy * 0.6, o.z + 0.3 * o.hz })
            if x then
                moho64ui_MouseButton("Right", true, x, y)
                moho64ui_MouseButton("Right", false, x, y)
            end
            WaitSeconds(0.6)
            local q = queueTypes(engineer)
            LOG("TEST note: the engineer's orders after a right click on the wreck's side: " .. q)
            check("a right click on the wreck's side: the engineer reclaims", string.sub(q, 1, 7), 'Reclaim')
            local head = (engineer:GetCommandQueue() or {})[1]
            local p = head and head.position
            check("aimed at that wreck", head ~= nil and head.type == 'Reclaim' and p ~= nil and math.abs(p[1] - o.x) < 0.6 and math.abs(p[3] - o.z) < 0.6, true)
            IssueCommand("UNITCOMMAND_Stop")
            WaitSeconds(0.4)
        end
    end

    -- 3. a living unit in front wins: our tank over a wreck gives the tank's order, not Reclaim
    do
        local o = wrecks[1]
        if o then
            SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = o.x, z = o.z, count = 1 } })
            WaitSeconds(1.5)
            look({ o.x, o.y, o.z }, 0.0, 0.9, 30)
            local order = pointAt({ o.x, o.y + 0.3, o.z })
            check("our tank standing on a wreck: the pointer on it gives the tank's order (guard), not Reclaim", order, 'RULEUCC_Guard')
        end
    end

    -- 4. no builder selected: nothing changes (the tank: a move; nothing selected: no order)
    do
        local o = wrecks[2] or wrecks[1]
        if o then
            SelectUnits({ tank })
            WaitSeconds(0.3)
            look({ o.x, o.y, o.z }, 0.0, 0.9, 30)
            local order = pointAt({ o.x, o.y + o.hy * 0.5, o.z })
            check("a tank selected over a wreck: a move, as before", order, 'RULEUCC_Move')
            SelectUnits(nil)
            WaitSeconds(0.3)
            order = pointAt({ o.x, o.y + o.hy * 0.5, o.z })
            check("nothing selected over a wreck: no order, as before", order, nil)
            SelectUnits({ engineer })
            WaitSeconds(0.3)
        end
    end

    -- 5. rocks and trees near the start. The map's tree groups near the commander are broken into their single trees
    -- first (as a battle breaks them: TestBreakTrees), since a single tree is the small one hard to point at; then a
    -- walk over the ground round the commander finds the props, and the three biggest rocks and three single trees whose
    -- drawn shapes are clear of others are pointed at.
    SimCallback({ Func = 'TestBreakTrees', Args = { x0 = home[1] - 70, z0 = home[3] - 70, x1 = home[1] + 70, z1 = home[3] + 70 } })
    WaitSeconds(3)
    local found = { tree = {}, rock = {} }
    local seen = {}
    for ring = 1, 16 do
        for k = 0, ring * 6 - 1 do
            local a = k * 2 * math.pi / (ring * 6)
            local x, z = home[1] + math.cos(a) * ring * 4, home[3] + math.sin(a) * ring * 4
            local w = moho64ui_ReclaimableAt(x, z, 2)
            if w and not seen[w.idText] then
                seen[w.idText] = true
                local low = string.lower(w.blueprint)
                local kind = string.find(low, '/trees/', 1, true) and 'tree' or (string.find(low, '/rocks/', 1, true) and 'rock') or nil
                if kind == 'tree' and string.find(low, '/groups/', 1, true) then kind = nil end  -- (single trees only)
                local b = __blueprints[low] or __blueprints[w.blueprint] or {}
                local t = RL.Told(w.idText)
                -- (single props whose drawn shape is clear of others: nothing else within 3 of it)
                if kind and t and table.getn(found[kind]) < 12 then
                    local alone = true
                    for dx = -3, 3, 3 do
                        for dz = -3, 3, 3 do
                            local o = moho64ui_ReclaimableAt(w.x + dx, w.z + dz, 0.5)
                            if o and o.idText ~= w.idText then alone = false end
                        end
                    end
                    if alone then
                        table.insert(found[kind], { name = kind .. ' ' .. w.blueprint, id = w.idText, x = w.x, y = t[3], z = w.z,
                            size = (b.SizeX or 0) * (b.SizeZ or 0), sizes = string.format("%.2f x %.2f x %.2f", b.SizeX or -1, b.SizeY or -1, b.SizeZ or -1),
                            hx = math.max(0.2, (b.SizeX or 1) * 0.5), hy = kind == 'tree' and 1.2 or math.max(0.3, b.SizeY or 0.5), hz = math.max(0.2, (b.SizeZ or 1) * 0.5),
                            mass = w.mass })
                    end
                end
            end
        end
    end
    -- (the three biggest rocks by their box; the first three single trees)
    table.sort(found.rock, function(p, q) return p.size > q.size end)
    for _, kind in { 'tree', 'rock' } do
        while table.getn(found[kind]) > 3 do table.remove(found[kind]) end
        for _, o in found[kind] do
            LOG(string.format("TEST note: %s at %.1f %.1f, mass %.1f, box %s", o.name, o.x, o.z, o.mass or -1, o.sizes))
        end
    end
    check("single trees near the start (their groups broken)", table.getn(found.tree) > 0, true)
    if table.getn(found.tree) > 0 then
        -- (a tree's points: its trunk from near the ground to the height of a small tree)
        local saved = boxPoints
        boxPoints = function(o)
            return {
                { 'its trunk, low', { o.x, o.y + 0.3, o.z } }, { 'its trunk', { o.x, o.y + 0.8, o.z } },
                { 'its trunk, higher', { o.x, o.y + 1.2, o.z } },
            }
        end
        sweep(found.tree, "single trees")
        boxPoints = saved
    end
    if table.getn(found.rock) > 0 then
        sweep(found.rock, "rocks")
    else
        LOG("TEST note: no rock near the start to point at")
    end

    SelectUnits(nil)
    done()
end)
