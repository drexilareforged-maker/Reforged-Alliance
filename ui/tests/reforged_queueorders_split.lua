-- Alt and a right click on a queue entry: one more of it at the queue's end, an entry of its own (ours, 2026-12-03;
-- the user: "Example would be engineer, tank, engineer. This allows me to give different directions to different
-- engineers being built in the queue"). A factory with a rally at A; an engineer then a tank queued; Alt and a right
-- click on the engineer twice: engineer, tank, engineer, engineer, four entries; Alt and a left click on the third
-- (point B) and on the fourth (point C). The first engineer and the tank go to A, the others to B and to C.
-- tools/reforged_tests.ps1 -Test reforged_queueorders_split.lua -Frames 14000.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else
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
local function click(button, x, y, mods)
    moho64ui_MouseMove(x, y)
    WaitSeconds(0.2)
    moho64ui_MouseButton(button, true, x, y, mods or "")
    moho64ui_MouseButton(button, false, x, y, mods or "")
    WaitSeconds(0.6)
end

ForkThread(function()
    WaitSeconds(5)
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local construction = import('/lua/ui/game/construction.lua')
    local p = GetArmyAvatars()[1]:GetPosition()
    local spot = { p[1] + 24, p[2], p[3] + 4 }
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb0101', army = 1, x = spot[1], z = spot[3], count = 1 } }, false)
    WaitSeconds(2)
    local factory = made("ueb0101", "FACTORY")[1]
    check("a land factory is made", factory ~= nil, true)
    if not factory then LOG("TEST done: " .. failed .. " failed") return end
    GetCamera("WorldCamera"):SnapTo(spot, nil, 110)
    WaitSeconds(0.5)
    local A = { spot[1] - 30, spot[2], spot[3] + 22 }
    local B = { spot[1] + 30, spot[2], spot[3] + 24 }
    local C = { spot[1] + 4, spot[2], spot[3] - 22 }
    SelectUnits({ factory })
    WaitSeconds(0.5)
    local sa = view:Project(A)
    click("Right", sa.x, sa.y)
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0105", 1)
    WaitSeconds(0.3)
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0201", 1)
    WaitSeconds(1)
    check("the queue: an engineer, a tank", construction.ReforgedQueueShown(), "1xuel0105 1xuel0201")
    -- Alt and a right click on the engineer, twice (the second time on the new last entry)
    local x1, y1 = construction.ReforgedQueueEntryAt(1)
    click("Right", x1, y1, "Alt")
    WaitSeconds(1.5)
    check("after one Alt and right click: engineer, tank, engineer", construction.ReforgedQueueShown(), "1xuel0105 1xuel0201 1xuel0105")
    local x3, y3 = construction.ReforgedQueueEntryAt(3)
    click("Right", x3, y3, "Alt")
    WaitSeconds(1.5)
    check("after the second: engineer, tank, engineer, engineer (apart)", construction.ReforgedQueueShown(), "1xuel0105 1xuel0201 1xuel0105 1xuel0105")
    -- Alt and a left click on the third, then B; on the fourth, then C
    local Q = import('/moho64ui/reforged/queueorders.lua')
    x3, y3 = construction.ReforgedQueueEntryAt(3)
    click("Left", x3, y3, "Alt")
    check("the order mode for the third", Q.IsActive(), true)
    local sb = view:Project(B)
    click("Left", sb.x, sb.y)
    local x4, y4 = construction.ReforgedQueueEntryAt(4)
    click("Left", x4, y4, "Alt")
    check("the order mode for the fourth", Q.IsActive(), true)
    local sc = view:Project(C)
    LOG(string.format("TEST note: B on the screen at %d, %d; C at %d, %d", sb.x, sb.y, sc.x, sc.y))
    click("Left", sc.x, sc.y)
    WaitSeconds(130)
    local engs = made("uel0105", "ENGINEER")
    local tanks = made("uel0201", "LAND")
    check("three engineers made", table.getn(engs), 3)
    check("one tank made", table.getn(tanks), 1)
    local atA, atB, atC = 0, 0, 0
    for i, u in engs do
        LOG(string.format("TEST note: engineer %d %.0f from A, %.0f from B, %.0f from C", i, dist(u, A), dist(u, B), dist(u, C)))
        if dist(u, A) < 12 then atA = atA + 1 elseif dist(u, B) < 12 then atB = atB + 1 elseif dist(u, C) < 12 then atC = atC + 1 end
    end
    check("one engineer at the rally (A)", atA, 1)
    check("one engineer at its own point (B)", atB, 1)
    check("one engineer at its own point (C)", atC, 1)
    for _, u in tanks do check("the tank at the rally (A)", dist(u, A) < 12, true) end
    LOG("TEST done: " .. failed .. " failed")
end)
