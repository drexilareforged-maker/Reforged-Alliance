-- (TODO 214) the reclaim button with Shift held: wrecks clicked one after the other by a hand that moves; misses on bare ground; real boxes
ForkThread(function()
    local failed, GROUNDY = 0, nil
    local function check(what, got, want) if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end end
    WaitSeconds(3)
    local area, cm = import("/moho64ui/lua/areareclaim.lua"), import("/lua/ui/game/commandmode.lua")
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local acu = GetArmyAvatars()[1]
    SelectUnits({ acu }) WaitSeconds(0.5)
    local p = acu:GetPosition()
    -- open ground away from the commander: nothing to reclaim within 13 units
    local best
    for r = 25, 90, 5 do for a = 0, 23 do if not best then
        local x, z = p[1] + r * math.cos(a * 0.2618), p[3] + r * math.sin(a * 0.2618)
        if x > 20 and z > 20 and x < 1000 and z < 1000 and not moho64ui_CanReclaimAt(x, z, 13) then best = { x, z } end
    end end end
    if not best then LOG("TEST FAIL no open ground") return end
    LOG(string.format("TEST note: commander %.0f,%.0f open ground %.0f,%.0f", p[1], p[3], best[1], best[2]))
    SimCallback({ Func = "ReclaimClick", Args = { x = best[1], z = best[2] } }) WaitSeconds(3)
    GetCamera("WorldCamera"):SnapTo({ best[1], p[2], best[2] }, { 3.1415927, 1.4, 0 }, 110) WaitSeconds(1.5)
    local function at(dx, dz) local x, z = best[1] + dx, best[2] + dz
        local s = view:Project({ x, GROUNDY or p[2], z }) return view.Left() + s.x, view.Top() + s.y end
    for i, d in { -6, 0, 6 } do check("wreck " .. i .. " is there", moho64ui_CanReclaimAt(best[1] + d, best[2], 0.5), true) end
    local function count() return table.getn(acu:GetCommandQueue() or {}) end
    local function mode() local m = cm.GetCommandMode() return m and m[1] and tostring(m[2] and m[2].name) or "none" end
    local function press(x, y, jx, jy, m)
        area.State.sent = nil
        moho64ui_MouseMove(x, y) WaitSeconds(0.2)
        moho64ui_MouseButton("Left", true, x, y, m) WaitSeconds(0.1)
        if jx ~= 0 or jy ~= 0 then moho64ui_MouseMove(x + jx, y + jy) WaitSeconds(0.1) end
        moho64ui_MouseButton("Left", false, x + jx, y + jy, m) WaitSeconds(0.6)
        LOG(string.format("TEST note: move %d,%d -> queue %d, mode %s, box %s", jx, jy, count(), mode(), tostring(area.State.sent ~= nil)))
        return area.State.sent ~= nil
    end
    local function start() IssueCommand("Stop") WaitSeconds(0.6) SelectUnits({ acu }) cm.EndCommandMode(true) cm.StartCommandMode("order", { name = "RULEUCC_Reclaim" }) WaitSeconds(0.3) end
    local function shift(on) moho64ui_Key(306, on and "Shift" or "", on and "down" or "up") WaitSeconds(0.2) end
    local x, y

    start() shift(true)
    x, y = at(-6, 0) press(x, y, 0, 0, "Shift") check("a still click takes wreck 1", count(), 1)
    x, y = at(0, 0) check("wreck 2 with 20 px of movement: no box", press(x, y, 20, 3, "Shift"), false)
    check("  its order is in the queue", count(), 2) check("  the mode stays", mode(), "RULEUCC_Reclaim")
    local before = count()
    x, y = at(3, 7) check("bare ground with 23 px of movement: no box", press(x, y, 5, 23, "Shift"), false)
    check("  the mode stays", mode(), "RULEUCC_Reclaim")
    LOG("TEST note: queue after the miss " .. count() .. ", before " .. before)
    before = count()
    x, y = at(6, 0) press(x, y, 0, 20, "Shift") check("wreck 3 is taken after the miss", count(), before + 1)
    shift(false)

    start() x, y = at(6, 0) check("without Shift: 20 px on a wreck is a click", press(x, y, 20, 0), false)
    check("  one order", count(), 1) check("  the mode ends", mode(), "none")
    start() x, y = at(-9, -4) local x2, y2 = at(9, 4) check("a real box over the wrecks is an area", press(x, y, x2 - x, y2 - y), true)
    check("  it hunts", count() > 0, true) check("  the mode ends", mode(), "none")
    start() x, y = at(6, 0) x2, y2 = at(-9, 4) check("a real box begun on a wreck is an area", press(x, y, x2 - x, y2 - y), true)
    start() x, y = at(-4.2, -2.2) x2, y2 = at(-6, 0)
    LOG(string.format("TEST note: small box %.0f,%.0f", x2 - x, y2 - y))
    check("a small box from bare ground onto a wreck is an area", press(x, y, x2 - x, y2 - y), true)
    start() x, y = at(3, 7) check("without Shift: an empty small box says so, as before", press(x, y, 5, 23), true)
    LOG("TEST done: " .. failed .. " failed")
end)
