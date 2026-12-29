-- (TODO 239, a player's video) the reclaim button, Shift held, wrecks clicked quickly one after the other: the press misses the wreck and the
-- hand is on its way already, so the press becomes a small box with the wreck in it. The mode must stay while Shift is held; a real box ends it.
ForkThread(function()
    local failed = 0
    local function check(what, got, want) if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end end
    WaitSeconds(3)
    local area, cm = import("/moho64ui/lua/areareclaim.lua"), import("/lua/ui/game/commandmode.lua")
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local acu = GetArmyAvatars()[1]
    SelectUnits({ acu }) WaitSeconds(0.5)
    local p, best = acu:GetPosition(), nil
    for r = 25, 90, 5 do for a = 0, 23 do if not best then
        local x, z = p[1] + r * math.cos(a * 0.2618), p[3] + r * math.sin(a * 0.2618)
        if x > 20 and z > 20 and x < 1000 and z < 1000 and not moho64ui_CanReclaimAt(x, z, 13) then best = { x, z } end
    end end end
    if not best then LOG("TEST FAIL no open ground") return end
    SimCallback({ Func = "ReclaimClick", Args = { x = best[1], z = best[2] } }) WaitSeconds(3)
    local function camera(zoom) GetCamera("WorldCamera"):SnapTo({ best[1], p[2], best[2] }, { 3.1415927, 1.4, 0 }, zoom) WaitSeconds(1.5) end
    local function at(dx, dz) local s = view:Project({ best[1] + dx, p[2], best[2] + dz }) return view.Left() + s.x, view.Top() + s.y end
    local function count() return table.getn(acu:GetCommandQueue() or {}) end
    local function mode() local m = cm.GetCommandMode() return m and m[1] and tostring(m[2] and m[2].name) or "none" end
    -- a press jx, jy pixels away from the end of the drag
    local function drag(x, y, jx, jy, m)
        area.State.sent = nil
        moho64ui_MouseMove(x, y) WaitSeconds(0.2)
        moho64ui_MouseButton("Left", true, x, y, m) WaitSeconds(0.1)
        moho64ui_MouseMove(x + jx, y + jy) WaitSeconds(0.1)
        moho64ui_MouseButton("Left", false, x + jx, y + jy, m) WaitSeconds(0.7)
        LOG(string.format("TEST note: drag %d,%d -> queue %d, mode %s, box %s", jx, jy, count(), mode(), tostring(area.State.sent ~= nil)))
    end
    local function shift(on) moho64ui_Key(306, on and "Shift" or "", on and "down" or "up") WaitSeconds(0.3) end
    local function start() IssueCommand("Stop") WaitSeconds(0.6) SelectUnits({ acu }) cm.EndCommandMode(true) cm.StartCommandMode("order", { name = "RULEUCC_Reclaim" }) WaitSeconds(0.3) end
    LOG("TEST note: view height " .. view.Height() .. ", box from " .. area.Minimum(view, false) .. ", sure from " .. area.Minimum(view, true))
    local x, y
    for _, zoom in { 110, 260 } do
        camera(zoom)
        for _, slip in { 0.8, 1.6 } do
            local px = math.floor(area.Minimum(view, true) * slip)
            local what = "zoom " .. zoom .. ", a slip of " .. px .. " px onto a wreck"
            start() shift(true)
            x, y = at(-6, 0) drag(x - px, y, px, 2, "Shift")
            check(what .. ": the engineer has an order", count() > 0, true)
            check(what .. ": the mode stays with Shift", mode(), "RULEUCC_Reclaim")
            local before = count()
            if mode() ~= "none" then x, y = at(6, 0) drag(x, y, 0, 0, "Shift") end
            check(what .. ": the next click is one more order", count() > before, true)
            shift(false)
            check(what .. ": Shift let go ends the mode", mode(), "none")
        end
    end
    camera(110)
    local px = area.Minimum(view, true)
    start() shift(true) x, y = at(-6, 0) drag(x - px * 2, y - px, px * 4, px * 2, "Shift")
    check("a real box with Shift is an area", area.State.sent ~= nil, true) check("  and ends the mode", mode(), "none") shift(false)
    start() x, y = at(-6, 0) drag(x - px, y, px, 2)
    check("a small box without Shift ends the mode", mode(), "none")
    LOG("TEST done: " .. failed .. " failed")
end)
