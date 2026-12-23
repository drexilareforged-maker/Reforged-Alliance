-- (TEST ONLY, fix-ui3, TODO 30 "click click bug", sheet No. 122: with the reclaim order chosen, a couple of clicks end the mode and the
-- mouse then shows Assist) The commander selected, the reclaim mode, a click on a friendly generator with the hand moving between press and
-- release, with and without Shift held, and a real box dragged on from the generator. Logs the mode and the queue after each.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function queue(u)
    local t = {}
    for _, c in (u and u:GetCommandQueue() or {}) do table.insert(t, tostring(c.type)) end
    return table.concat(t, ",")
end
local function modeText(cm)
    local m = cm.GetCommandMode()
    if not m or not m[1] then return "none" end
    return m[1] .. ":" .. tostring(m[2] and m[2].name)
end
ForkThread(function()
    WaitSeconds(16)
    local area = import("/moho64ui/lua/areareclaim.lua")
    local cm = import("/lua/ui/game/commandmode.lua")
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local acu = GetArmyAvatars()[1]
    local p = acu:GetPosition()
    local army = GetFocusArmy()
    local spots = { { p[1] + 7, p[2], p[3] + 3 }, { p[1] + 7, p[2], p[3] - 3 }, { p[1] - 7, p[2], p[3] + 3 } }
    for _, s in spots do
        SimCallback({ Func = "TestSpawn", Args = { army = army, bp = "ueb1101", x = s[1], z = s[3], count = 1 } })
    end
    WaitSeconds(2)
    GetCamera("WorldCamera"):SnapTo(p, nil, 50)
    WaitSeconds(1)
    local gens = {}
    UISelectionByCategory("STRUCTURE", false, false, false, false)
    for _, u in GetSelectedUnits() or {} do table.insert(gens, u) end
    SelectUnits(nil)
    LOG("TEST note: " .. table.getn(gens) .. " friendly structures; box minimum " .. tostring(area.State.minimum))
    local function screenOf(u)
        local at = view:Project(u:GetPosition())
        return at.x, at.y
    end
    -- press on the generator, the hand moves (jx, jy) pixels, release; returns what is left
    local function click(u, jx, jy, shift)
        SelectUnits({ acu })
        WaitSeconds(0.3)
        cm.EndCommandMode(true)
        cm.StartCommandMode("order", { name = "RULEUCC_Reclaim" })
        WaitSeconds(0.3)
        local x, y = screenOf(u)
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.3)
        local m = shift and "Shift" or nil
        if shift then moho64ui_Key(306, "Shift", "down") WaitSeconds(0.2) end
        area.State.sent = nil
        moho64ui_MouseButton("Left", true, x, y, m)
        WaitSeconds(0.1)
        if jx ~= 0 or jy ~= 0 then moho64ui_MouseMove(x + jx, y + jy) WaitSeconds(0.1) end
        moho64ui_MouseButton("Left", false, x + jx, y + jy, m)
        WaitSeconds(0.5)
        local held = modeText(cm)
        if shift then moho64ui_Key(306, "", "up") WaitSeconds(0.3) end
        WaitSeconds(0.5)
        local r = { held = held, after = modeText(cm), queue = queue(acu), box = area.State.sent ~= nil }
        LOG(string.format("TEST note: jitter %d,%d%s -> mode held %s, after %s, queue [%s], box %s", jx, jy, shift and " Shift" or "", r.held, r.after, r.queue, tostring(r.box)))
        cm.EndCommandMode(true)
        IssueCommand("Stop")
        WaitSeconds(0.5)
        return r
    end
    local g = gens[1]
    local r
    r = click(g, 0, 0, false)
    check("a click on a friendly generator reclaims it", r.queue, "Reclaim")
    check("no box for a still click", r.box, false)
    r = click(g, 10, 10, false)
    check("10 px of hand movement is a click: reclaim ordered", r.queue, "Reclaim")
    r = click(g, 18, 18, false)
    check("18 px of hand movement on a unit is still a click (fix-ui3): reclaim ordered", r.queue, "Reclaim")
    check("...and no box was sent", r.box, false)
    r = click(g, 30, 25, false)
    check("30 px of hand movement on a unit is still a click (fix-ui3)", r.queue, "Reclaim")
    r = click(g, 18, 18, true)
    check("Shift: 18 px on a unit is a click, the mode stays while Shift is held", r.held, "order:RULEUCC_Reclaim")
    check("Shift: the click's order was given", r.queue, "Reclaim")
    r = click(g, 0, 0, true)
    check("Shift: a still click keeps the mode while Shift is held", r.held, "order:RULEUCC_Reclaim")
    r = click(g, 120, 0, false)
    check("a real drag from a unit (120 px) is a box", r.box, true)
    check("a box ends the mode, as it always did", r.after, "none")
    LOG("TEST done: " .. failed .. " failed")
end)
