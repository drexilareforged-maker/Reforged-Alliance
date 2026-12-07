-- [supcom-fork] Area reclaim, the box and the hunt (ui/data/lua/areareclaim.lua, data/fixes/hook/lua/SimCallbacks.lua):
-- in the reclaim mode a left drag draws a box; on release the commander hunts the props under it, one order at a time,
-- always the nearest; never a unit; Stop ends the hunt, another order ends it; a click without a drag stays the one
-- reclaim order; a drag outside the reclaim mode sends nothing. The commander reclaims the map's own rocks and trees
-- near its start. Run it as the game test (--session with a skirmish session, --game-lua this file), --frames 60000.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function queue(u)
    local t = {}
    for _, c in (u and u:GetCommandQueue() or {}) do table.insert(t, c) end
    return t
end
local function reclaims(u)
    local n = 0
    for _, c in queue(u) do if c.type == "Reclaim" then n = n + 1 end end
    return n
end
-- (the interface's queue entries: ID, type, position; the scanned prop at an order's place, if any)
local function propAt(found, c)
    local at = c and c.position
    if not at then return nil end
    local best, bestD = nil, 1.0
    for _, r in found do
        local d = math.sqrt((r.x - at[1]) * (r.x - at[1]) + (r.z - at[3]) * (r.z - at[3]))
        if d <= bestD then best, bestD = r, d end
    end
    return best
end

local function drag(x0, y0, x1, y1, mods)
    moho64ui_MouseMove(x0, y0)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, x0, y0, mods)
    for k = 1, 6 do
        moho64ui_MouseMove(x0 + (x1 - x0) * k / 6, y0 + (y1 - y0) * k / 6)
        WaitSeconds(0.05)
    end
end

ForkThread(function()
    -- (16 s: on the original's scripts the commander's first order of the game, given at 12 s, was dropped at once)
    WaitSeconds(16)
    local area = import("/moho64ui/lua/areareclaim.lua")
    local commandmode = import("/lua/ui/game/commandmode.lua")
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local acu = GetArmyAvatars()[1]
    local p = acu:GetPosition()

    -- the props near the start, by the engine's own search (points 3 apart)
    local found, seen = {}, {}
    for dx = -36, 36, 3 do
        for dz = -36, 36, 3 do
            local r = moho64ui_ReclaimableAt(p[1] + dx, p[3] + dz, 1.5)
            if r and not seen[r.idText] then
                seen[r.idText] = true
                table.insert(found, r)
            end
        end
    end
    LOG("TEST note: " .. table.getn(found) .. " props within 36 of the commander")
    check("there are props near the start to test with", table.getn(found) > 3, true)

    -- friendly buildings under the box, which the hunt must leave alone (with CheatsEnabled: the game's cheat
    -- callback, as attackmove.lua makes its units; without, this part is skipped)
    local army = GetFocusArmy()
    local spawnAt = { { p[1] + 6, p[2], p[3] + 4, "ueb1103" }, { p[1] - 5, p[2], p[3] - 6, "ueb1101" } }
    for _, s in spawnAt do
        SimCallback({ Func = "CheatSpawnUnit", Args = { army = army, pos = { s[1], s[2], s[3] }, bpId = s[4], count = 1, yaw = 0 } })
    end
    WaitSeconds(2)
    local buildings = {}
    UISelectionByCategory("STRUCTURE", false, false, false, false)
    for _, u in GetSelectedUnits() or {} do table.insert(buildings, u) end
    SelectUnits(nil)
    LOG("TEST note: " .. table.getn(buildings) .. " friendly buildings under the box (an extractor and a generator when cheats are on)")

    -- (zoomed out: on the original's scripts the ground within 10 of the start holds a single prop's middle; this box
    -- covers about 40 x 40)
    GetCamera("WorldCamera"):SnapTo(p, nil, 200)
    WaitSeconds(0.6)
    SelectUnits({ acu })
    WaitSeconds(0.3)

    -- 1. a box round the commander in the reclaim mode
    commandmode.StartCommandMode("order", { name = "RULEUCC_Reclaim" })
    WaitSeconds(0.3)
    local c = view:Project(p)
    local e = view:Project({ p[1] + 20, p[2], p[3] })
    local hw = math.min(math.abs(e.x - c.x), 200)   -- (the box stays clear of the screen's panels)
    local x0, y0, x1, y1 = c.x - hw, c.y - hw, c.x + hw, c.y + hw
    LOG(string.format("TEST note: the box %d,%d to %d,%d on the screen", x0, y0, x1, y1))
    drag(x0, y0, x1, y1)
    check("the press starts the drag", area.State.dragging, true)
    local box = area.State.box
    check("a box is drawn", box and math.abs((box[3] - box[1]) - 2 * hw) < 2, true)
    moho64ui_MouseButton("Left", false, x1, y1)
    WaitSeconds(1.5)
    check("the drag has ended", area.State.dragging, false)
    -- (2026-12-01: on the original's scripts the box stayed on the screen, its bitmaps never destroyed)
    check("the box is gone from the screen", area.State.shown, false)
    check("the area went to the simulation with four corners", area.State.sent and table.getn(area.State.sent.Corners), 4)
    check("one reclaim order at a time", reclaims(acu), 1)
    check("the reclaim mode ended (no Shift)", not (commandmode.GetCommandMode() or {})[1], true)

    -- the first target: the nearest prop under the box (of those the scan found)
    local g = {}
    for _, s in { { x0, y0 }, { x1, y0 }, { x1, y1 }, { x0, y1 } } do
        local w = UnProject(view, s)
        table.insert(g, { w[1], w[3] })
    end
    local function inside(x, z)
        local sign = 0
        for i = 1, 4 do
            local a, b = g[i], g[math.mod(i, 4) + 1]
            local cr = (b[1] - a[1]) * (z - a[2]) - (b[2] - a[2]) * (x - a[1])
            if cr ~= 0 then
                local s = cr > 0 and 1 or -1
                if sign == 0 then sign = s elseif s ~= sign then return false end
            end
        end
        return true
    end
    local nearest, nearestD = nil, nil
    for _, r in found do
        if inside(r.x, r.z) then
            local d = math.sqrt((r.x - p[1]) * (r.x - p[1]) + (r.z - p[3]) * (r.z - p[3]))
            if not nearestD or d < nearestD then nearest, nearestD = r, d end
        end
    end
    -- 2. the hunt goes on: target after target, each a prop (the engine's own search finds a tree, rock or wreck at the
    -- order's place; a unit is none of those), each near the one before (nearest first), inside the box
    local places, steps, notProps, nonReclaim, outside, gone = {}, {}, 0, 0, 0, 0
    local lastX, lastZ = nil, nil
    for k = 1, 40 do
        for _, c in queue(acu) do
            if c.type ~= "Reclaim" then nonReclaim = nonReclaim + 1 end
            local at = c.position
            if at then
                local key = string.format("%.1f,%.1f", at[1], at[3])
                if not places[key] then
                    places[key] = true
                    table.insert(places, key)
                    -- (a small tree is gone within a few ticks, so the engine's search may no longer find it; what
                    -- matters is that the order is no unit's: the only unit under the box is the commander itself)
                    if not moho64ui_ReclaimableAt(at[1], at[3], 0.6) then
                        gone = gone + 1
                        local a = acu:GetPosition()
                        if math.sqrt((a[1] - at[1]) * (a[1] - at[1]) + (a[3] - at[3]) * (a[3] - at[3])) < 1 then notProps = notProps + 1 end
                    end
                    for _, b in buildings do
                        local bp = b:GetPosition()
                        if math.sqrt((bp[1] - at[1]) * (bp[1] - at[1]) + (bp[3] - at[3]) * (bp[3] - at[3])) < 1 then notProps = notProps + 1 end
                    end
                    if not inside(at[1], at[3]) then outside = outside + 1 end
                    if lastX then table.insert(steps, math.sqrt((at[1] - lastX) * (at[1] - lastX) + (at[3] - lastZ) * (at[3] - lastZ))) end
                    lastX, lastZ = at[1], at[3]
                end
            end
        end
        WaitSeconds(0.5)
    end
    table.sort(steps)
    local median = steps[math.floor((table.getn(steps) + 1) / 2)] or 0
    LOG(string.format("TEST note: %d targets in 20 s (%d gone before the check saw them); the median step from one to the next %.1f",
        table.getn(places), gone, median))
    check("the hunt takes target after target", table.getn(places) >= 5, true)
    check("never a unit: not the commander, not the friendly buildings under the box", notProps, 0)
    local standing = 0
    for _, b in buildings do if not b:IsDead() then standing = standing + 1 end end
    check("the friendly buildings under the box still stand", standing, table.getn(buildings))
    check("every target lies under the box", outside, 0)
    check("each next target near the last (nearest first)", median < 6, true)
    check("only reclaim orders", nonReclaim, 0)
    check("one order at a time", reclaims(acu) <= 1, true)

    -- 3. Stop ends the hunt
    IssueCommand("Stop")
    WaitSeconds(2.5)
    check("Stop ends the hunt: the queue stays empty", table.getn(queue(acu)), 0)

    -- 3b. (ui-4) With Shift the box ends the reclaim mode too, and the press that begins a box gives no order of its own:
    -- a Shift box begun on bare ground (the user's game of 2026-11-28: the mode stayed, the next click gave one reclaim),
    -- then one begun on a friendly building (before, the press reclaimed it: the order stayed queued before the hunt).
    -- (moho64ui_MouseButton's Shift is the event's only: IsKeyDown says no, so FAF's beat would end a mode after an order)
    local function onScreen(at) local s = view:Project(at) return s.x, s.y end
    local function ordersAt(at)
        local n = 0
        for _, c in queue(acu) do
            local q = c.position
            if q and math.sqrt((q[1] - at[1]) * (q[1] - at[1]) + (q[3] - at[3]) * (q[3] - at[3])) < 1.5 then n = n + 1 end
        end
        return n
    end
    GetCamera("WorldCamera"):SnapTo(p, nil, 90)
    WaitSeconds(0.6)
    commandmode.StartCommandMode("order", { name = "RULEUCC_Reclaim" })
    WaitSeconds(0.3)
    drag(x0, y1 - 60, x0 + 120, y1, "Shift")
    moho64ui_MouseButton("Left", false, x0 + 120, y1, "Shift")
    WaitSeconds(1.5)
    check("a Shift box ends the reclaim mode (back to selecting)", not (commandmode.GetCommandMode() or {})[1], true)
    if buildings[1] then
        IssueCommand("Stop")
        WaitSeconds(1)
        local at = buildings[1]:GetPosition()
        local bx, by = onScreen(at)
        commandmode.StartCommandMode("order", { name = "RULEUCC_Reclaim" })
        WaitSeconds(0.3)
        drag(bx, by, bx + 90, by + 90, "Shift")
        moho64ui_MouseButton("Left", false, bx + 90, by + 90, "Shift")
        WaitSeconds(1.5)
        check("a box begun on a friendly building gives no order on it", ordersAt(at), 0)
        check("the reclaim mode ended after that box too", not (commandmode.GetCommandMode() or {})[1], true)
        WaitSeconds(2)
        check("the building still stands", not buildings[1]:IsDead(), true)
    end

    -- 4. another order ends it too: a new hunt in another place (the first box is bare by now), then a move
    local far, farD = nil, -1
    for _, r in found do
        local d = (r.x - p[1]) * (r.x - p[1]) + (r.z - p[3]) * (r.z - p[3])
        if d > farD then far, farD = r, d end
    end
    local there = { far.x, p[2], far.z }
    GetCamera("WorldCamera"):SnapTo(there, nil, 90)
    WaitSeconds(0.6)
    c = view:Project(there)
    commandmode.StartCommandMode("order", { name = "RULEUCC_Reclaim" })
    WaitSeconds(0.3)
    drag(c.x - hw, c.y - hw, c.x + hw, c.y + hw)
    moho64ui_MouseButton("Left", false, c.x + hw, c.y + hw)
    WaitSeconds(1.5)
    check("a second hunt starts", reclaims(acu), 1)
    -- (a move by the Move mode and a left click, so that no prop under the cursor makes it a reclaim)
    commandmode.StartCommandMode("order", { name = "RULEUCC_Move" })
    WaitSeconds(0.3)
    local m = { c.x + 40, c.y + 40 }
    moho64ui_MouseMove(m[1], m[2])
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, m[1], m[2])
    moho64ui_MouseButton("Left", false, m[1], m[2])
    WaitSeconds(3)
    local q = queue(acu)
    check("a move order takes over: no reclaim order is added", reclaims(acu), 0)
    LOG("TEST note: the queue after the move: " .. table.getn(q) .. (q[1] and (" " .. tostring(q[1].type)) or ""))

    -- 5. a click on a prop without a drag: the one reclaim order, as always (a prop the engine still finds)
    IssueCommand("Stop")
    WaitSeconds(1)
    area.State.sent = nil
    local pick = nil
    for _, r in found do
        if not pick and moho64ui_ReclaimableAt(r.x, r.z, 0.5) and not inside(r.x, r.z) then pick = r end
    end
    pick = pick or far
    GetCamera("WorldCamera"):SnapTo({ pick.x, p[2], pick.z }, nil, 90)
    WaitSeconds(0.6)
    commandmode.StartCommandMode("order", { name = "RULEUCC_Reclaim" })
    WaitSeconds(0.3)
    local one = view:Project({ pick.x, p[2], pick.z })
    moho64ui_MouseMove(one.x, one.y)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, one.x, one.y)
    moho64ui_MouseButton("Left", false, one.x, one.y)
    WaitSeconds(1.5)
    check("a click sends no area", area.State.sent, nil)
    check("a click on a prop: one reclaim order", reclaims(acu), 1)
    check("a click ends the reclaim mode (no Shift)", not (commandmode.GetCommandMode() or {})[1], true)

    -- 6. outside the reclaim mode a left drag sends nothing (the selection box is the view's)
    commandmode.EndCommandMode(true)
    GetCamera("WorldCamera"):SnapTo(p, nil, 90)
    WaitSeconds(0.6)
    drag(x0, y0, x1, y1)
    moho64ui_MouseButton("Left", false, x1, y1)
    WaitSeconds(0.8)
    check("outside the reclaim mode a drag sends nothing", area.State.sent, nil)

    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(1)
    ExitApplication()
end)
