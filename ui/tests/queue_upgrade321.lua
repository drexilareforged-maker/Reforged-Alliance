-- [321] (2026-12-31, a player's report) Draggable build queue with a factory upgrade in it: the upgrade is dragged to another
-- place among the units, and a unit across it; nothing may be lost. A paused land factory with two tanks, an engineer, a
-- scout and the upgrade. Run as the other queue test (queue_drag_ui3.lua); needs cheats (TestSpawn), with queue_upgrade321_sim.lua. The last line is
-- "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function shown(factory)
    local t = {}
    for _, e in SetCurrentFactoryForQueueDisplay(factory) or {} do table.insert(t, e.count .. "x" .. e.id) end
    return table.concat(t, " ")
end
local function drag(from, to)
    local construction = import('/lua/ui/game/construction.lua')
    local x1, y1 = construction.ReforgedQueueEntryAt(from)
    local x2, y2 = construction.ReforgedQueueEntryAt(to)
    if not x1 or not x2 then return false end
    moho64ui_MouseMove(x1, y1) WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, x1, y1, "") WaitSeconds(0.1)
    moho64ui_MouseMove((x1 + x2) / 2, (y1 + y2) / 2 - 30) WaitSeconds(0.1)
    moho64ui_MouseMove(x2, y2) WaitSeconds(0.3)
    moho64ui_MouseButton("Left", false, x2, y2, "") WaitSeconds(1.5)
    return true
end

ForkThread(function()
    WaitSeconds(5)
    local QD = import('/moho64ui/reforged/queuedrag.lua')
    import('/lua/user/prefs.lua').SetOption('reforged_queue_drag', 1)
    local p = GetArmyAvatars()[1]:GetPosition()
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb0101', army = GetFocusArmy(), x = p[1] + 24, z = p[3] + 10, count = 1 } }, false)
    WaitSeconds(2)
    UISelectionByCategory('FACTORY', false, false, false, false)
    local factory = (GetSelectedUnits() or {})[1]
    if not factory then check("a factory", false, true) LOG("TEST done: 1 failed") ExitApplication() return end
    SelectUnits({ factory })
    WaitSeconds(0.5)
    SetPaused({ factory }, true)
    for _, o in { { 'uel0201', 2 }, { 'uel0105', 1 }, { 'uel0101', 1 } } do
        IssueBlueprintCommand("UNITCOMMAND_BuildFactory", o[1], o[2])
        WaitSeconds(0.3)
    end
    IssueBlueprintCommand("UNITCOMMAND_Upgrade", "ueb0201", 1, false)
    WaitSeconds(1.5)
    check("the queue", shown(factory), "2xuel0201 1xuel0105 1xuel0101 1xueb0201")
    check("the upgrade's icon is there", drag(4, 2), true)
    LOG("TEST note: refused " .. tostring(QD.State.refused))
    check("the upgrade is second", shown(factory), "2xuel0201 1xueb0201 1xuel0105 1xuel0101")
    drag(4, 2)
    LOG("TEST note: refused " .. tostring(QD.State.refused))
    check("a unit goes across the upgrade", shown(factory), "2xuel0201 1xuel0101 1xueb0201 1xuel0105")
    drag(3, 4)
    LOG("TEST note: refused " .. tostring(QD.State.refused))
    check("the upgrade is last again", shown(factory), "2xuel0201 1xuel0101 1xuel0105 1xueb0201")
    drag(1, 3)
    check("the unit under way stays", shown(factory), "2xuel0201 1xuel0101 1xuel0105 1xueb0201")
    -- the tier 3 upgrade behind the tier 2 one, and a unit only the tier 2 factory builds between them
    local three = "2xuel0201 1xuel0101 1xuel0105 1xueb0201 1xuel0202 1xueb0301"
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0202", 1) WaitSeconds(0.3)
    IssueBlueprintCommand("UNITCOMMAND_Upgrade", "ueb0301", 1, false) WaitSeconds(1.5)
    check("two upgrades and a tier 2 tank", shown(factory), three)
    drag(6, 4)
    check("tier 3 before tier 2: refused", QD.State.refused, "an upgrade before the one it follows")
    drag(5, 3)
    check("the tier 2 tank before its upgrade: refused", QD.State.refused, "needs the upgrade")
    check("nothing was lost", shown(factory), three)
    drag(4, 3)
    check("the tier 2 upgrade a place forward, the rest behind it", shown(factory), "2xuel0201 1xuel0101 1xueb0201 1xuel0105 1xuel0202 1xueb0301")
    -- and it all is built: at work again, the factory ends as tier 3
    SetPaused({ factory }, false)
    local top = 1
    for i = 1, 40 do
        WaitSeconds(1)
        UISelectionByCategory('FACTORY', false, false, false, false)
        local f = (GetSelectedUnits() or {})[1]
        if f then
            if math.mod(i, 5) == 0 then LOG("TEST note: " .. i .. " s: " .. f:GetUnitId() .. " " .. shown(f)) end
            if f:IsInCategory('TECH2') then top = math.max(top, 2) elseif f:IsInCategory('TECH3') then top = 3 end
            if top == 3 and shown(f) == "" then break end
        end
    end
    check("the factory got its tiers", top, 3)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
