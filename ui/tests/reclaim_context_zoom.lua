-- (TEST ONLY, fix-ui, sheet No. 115) the right click's order over a field of trees and wrecks at several camera heights: how often it is Reclaim, and
-- the left click in the reclaim mode. Hidden window (live picking) + test callbacks (TestSpawn).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local pictures = (GetCommandLineArg("/u6_pictures", 1) or {})[1]
local function shot(name)
    if pictures and moho64ui_CaptureForTests then WaitSeconds(0.5) moho64ui_CaptureForTests(pictures .. "_" .. name .. ".png") WaitSeconds(0.5) end
end
ForkThread(function()
    WaitSeconds(6)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local army = GetFocusArmy()
    SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = 'uel0105', x = home[1] + 6, z = home[3] + 6, count = 1 } })
    WaitSeconds(3)
    UISelectionByCategory('ENGINEER', false, false, false, false)
    local eng
    for _, u in GetSelectedUnits() or {} do if u:GetBlueprint().BlueprintId == 'uel0105' then eng = u end end
    check("an engineer", eng ~= nil, true)
    SelectUnits({ eng })
    WaitSeconds(0.5)
    -- the densest stretch of props near the base: samples on a grid, a prop within 6 map units
    local best, bx, bz = -1, home[1], home[3]
    for gx = -120, 120, 12 do
        for gz = -120, 120, 12 do
            local n = 0
            for dx = -8, 8, 4 do for dz = -8, 8, 4 do
                if moho64ui_ReclaimableAt(home[1] + gx + dx, home[3] + gz + dz, 1.0) then n = n + 1 end
            end end
            if n > best then best, bx, bz = n, home[1] + gx, home[3] + gz end
        end
    end
    LOG(string.format("TEST note: densest spot %.0f,%.0f with %d of 25 samples on a prop", bx, bz, best))
    local cam = GetCamera('WorldCamera')
    local W, H = view.Width(), view.Height()
    local function sweep(zoom)
        cam:SnapTo({ bx, home[2], bz }, { 0, 1.0, 0 }, zoom)
        WaitSeconds(0.5)
        local reclaim, move, other, total = 0, 0, 0, 0
        local cursorReclaim = 0
        for i = 1, 12 do
            for j = 1, 6 do
                local x, y = view.Left() + W * (i / 13), view.Top() + H * (0.15 + 0.7 * j / 7)
                moho64ui_MouseMove(x, y)
                WaitSeconds(0.04)
                local o = view:GetRightMouseButtonOrder()
                total = total + 1
                if o == 'RULEUCC_Reclaim' then reclaim = reclaim + 1 elseif o == 'RULEUCC_Move' then move = move + 1 else other = other + 1 end
                local tex = moho64ui_Cursor and moho64ui_Cursor() or ''
                if string.find(string.lower(tostring(tex)), 'reclaim', 1, true) then cursorReclaim = cursorReclaim + 1 end
            end
        end
        LOG(string.format("TEST note: zoom %d: %d points, Reclaim %d, Move %d, other %d, reclaim cursor %d", zoom, total, reclaim, move, other, cursorReclaim))
        return reclaim, total
    end
    local R = {}
    for _, z in { 40, 80, 120, 150, 200, 300, 500, 800 } do
        local r, t = sweep(z)
        R[z] = r
        if z == 40 or z == 300 then shot('z' .. z) end
    end
    -- the report: a right click to MOVE over a prop-dense field, high up, is a move
    for _, z in { 200, 300, 500, 800 } do check("zoom " .. z .. ": a right click over the field gives no reclaim order", R[z], 0) end
    for _, z in { 40, 80, 120, 150 } do check("zoom " .. z .. ": close in the pick still gives Reclaim over props", R[z] > 0, true) end
    -- the reclaim MODE (its key) is not limited by the height: a left click on a prop at zoom 500 reclaims it; a right click on it moves
    local function queueTypes(u)
        local t = {}
        for _, c in (u and u:GetCommandQueue() or {}) do table.insert(t, c.type) end
        return table.concat(t, " ")
    end
    local pr
    for dx = -20, 20, 2 do for dz = -20, 20, 2 do
        if not pr then pr = moho64ui_ReclaimableAt(bx + dx, bz + dz, 0.8) end
    end end
    check("a prop found to click on", pr ~= nil, true)
    if pr then
        local pos = { pr.x, home[2], pr.z }
        cam:SnapTo(pos, { 0, 1.0, 0 }, 500)
        WaitSeconds(0.6)
        local sp = view:Project(pos)
        local x, y = view.Left() + sp.x, view.Top() + sp.y
        -- (the height of the prop's drawn box above the ground: aim a few pixels up the screen)
        SelectUnits({ eng })
        WaitSeconds(0.3)
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.2)
        LOG("TEST note: at zoom 500 over the prop the right click's order would be " .. tostring(view:GetRightMouseButtonOrder()))
        moho64ui_MouseButton("Right", true, x, y) moho64ui_MouseButton("Right", false, x, y)
        WaitSeconds(0.8)
        LOG("TEST note: after a right click at zoom 500 the engineer's orders: " .. queueTypes(eng))
        check("zoom 500: the right click on the prop is a move, not a reclaim", string.sub(queueTypes(eng), 1, 7) ~= 'Reclaim', true)
        IssueCommand("UNITCOMMAND_Stop")
        WaitSeconds(0.5)
        import('/lua/ui/game/commandmode.lua').StartCommandMode('order', { name = 'RULEUCC_Reclaim' })
        WaitSeconds(0.3)
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.2)
        moho64ui_MouseButton("Left", true, x, y) moho64ui_MouseButton("Left", false, x, y)
        WaitSeconds(0.8)
        LOG("TEST note: after a left click in the reclaim mode at zoom 500 the engineer's orders: " .. queueTypes(eng))
        check("zoom 500: the reclaim mode's left click on the prop reclaims it", string.sub(queueTypes(eng), 1, 7), 'Reclaim')
    end
    LOG("TEST done: " .. failed .. " failed")
end)
