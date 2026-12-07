-- Orders for a factory's queued units, by a real click on the queue (ours, 2026-12-03): /moho64ui/reforged/queueorders.lua and the simulation's
-- ReforgedQueueOrders. A land factory with a move rally at A; two tanks then two light bots queued; Alt and a left
-- click on the bots' queue item, then a left click on the ground at B. The tanks must follow the factory's rally to A,
-- the bots go to B. Run by tools/reforged_tests.ps1 -Test reforged_queueorders.lua -Frames 9000 (cheats on, the test
-- callback TestSpawn).
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function made(bp, category)
    UISelectionByCategory(category, false, false, false, false)
    local found = {}
    for _, u in GetSelectedUnits() or {} do
        if u:GetBlueprint().BlueprintId == bp then table.insert(found, u) end
    end
    SelectUnits(nil)
    return found
end
local function dist(u, p)
    local q = u:GetPosition()
    local dx, dz = q[1] - p[1], q[3] - p[3]
    return math.sqrt(dx * dx + dz * dz)
end
local function click(button, x, y)
    moho64ui_MouseMove(x, y)
    WaitSeconds(0.2)
    moho64ui_MouseButton(button, true, x, y, "")
    moho64ui_MouseButton(button, false, x, y, "")
    WaitSeconds(0.6)
end

ForkThread(function()
    WaitSeconds(5)
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local p = GetArmyAvatars()[1]:GetPosition()
    local spot = { p[1] + 24, p[2], p[3] + 4 }
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb0101', army = 1, x = spot[1], z = spot[3], count = 1 } }, false)
    WaitSeconds(2)
    local factory = made("ueb0101", "FACTORY")[1]
    check("a land factory is made", factory ~= nil, true)
    if not factory then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    GetCamera("WorldCamera"):SnapTo(spot, nil, 110)
    WaitSeconds(0.5)
    local A = { spot[1] - 30, spot[2], spot[3] + 22 }
    local B = { spot[1] + 30, spot[2], spot[3] + 24 }
    -- the factory's rally: a right click at A
    SelectUnits({ factory })
    WaitSeconds(0.5)
    local sa = view:Project(A)
    click("Right", sa.x, sa.y)
    -- the queue: two tanks, then two light bots
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0201", 2)
    WaitSeconds(0.3)
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0106", 2)
    WaitSeconds(1)
    local q = SetCurrentFactoryForQueueDisplay(factory) or {}
    local shown = {}
    for _, e in q do table.insert(shown, e.count .. "x" .. e.id) end
    check("the factory's queue", table.concat(shown, " "), "2xuel0201 2xuel0106")
    -- Alt and a left click on the bots' item (the panel's own handler), then a left click at B
    -- (a real click: the mouse on the queue's second item, Alt and the left button, as a player does it)
    local construction = import('/lua/ui/game/construction.lua')
    local qx, qy = construction.ReforgedQueueItemAt(2)
    check("the queue's second item shows on the panel", qx ~= nil, true)
    if not qx then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    LOG(string.format("TEST note: the queue's second item at %d, %d", qx, qy))
    moho64ui_MouseMove(qx, qy)
    WaitSeconds(0.3)
    moho64ui_MouseButton("Left", true, qx, qy, "Alt")
    moho64ui_MouseButton("Left", false, qx, qy, "Alt")
    WaitSeconds(0.5)
    check("the order mode is ours", import('/moho64ui/reforged/queueorders.lua').IsActive(), true)
    local sb = view:Project(B)
    click("Left", sb.x, sb.y)
    check("the queue untouched", table.concat((function()
        local t = {}
        for _, e in SetCurrentFactoryForQueueDisplay(factory) or {} do table.insert(t, e.count .. "x" .. e.id) end
        return t
    end)(), " "), "2xuel0201 2xuel0106")
    -- the four built (about a minute and a half), and a little time to walk
    WaitSeconds(110)
    local tanks = made("uel0201", "LAND")
    local bots = made("uel0106", "LAND")
    check("two tanks made", table.getn(tanks), 2)
    check("two light bots made", table.getn(bots), 2)
    for i, u in tanks do
        LOG(string.format("TEST note: tank %d %.0f from A, %.0f from B", i, dist(u, A), dist(u, B)))
        check("tank " .. i .. " went to the factory's rally (A)", dist(u, A) < 12, true)
    end
    for i, u in bots do
        LOG(string.format("TEST note: bot %d %.0f from A, %.0f from B", i, dist(u, A), dist(u, B)))
        check("light bot " .. i .. " went to its own orders (B)", dist(u, B) < 12, true)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
