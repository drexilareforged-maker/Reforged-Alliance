-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-075) Draggable build queue (/moho64ui/reforged/queuedrag.lua and our hook of
-- /lua/ui/game/construction.lua). Run by work/ui3/checks/run_ui3_test.sh (three armies, hidden window, TestSpawn makes the
-- factory): a paused land factory with a queue of two tanks, an engineer, a scout and a light bot; the real mouse presses the
-- scout's icon in the queue row, moves, and lets go on another icon. Option off: nothing moves. Option on: the entry moves
-- (the unit under way never does), a click without moving adds one, a right click takes one, the mark shows while dragging; Alt and
-- a left click on a build icon clears the queue but the unit under way; a tech 3 support factory upgrade is kept. With
-- -Options 'ReforgedMode=vanilla': the drag does nothing, the option is absent.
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
local function shown(factory)
    local q = SetCurrentFactoryForQueueDisplay(factory) or {}
    local t = {}
    for _, e in q do table.insert(t, e.count .. "x" .. e.id) end
    return table.concat(t, " ")
end
local function drag(from, to, mods)
    local construction = import('/lua/ui/game/construction.lua')
    local x1, y1 = construction.ReforgedQueueEntryAt(from)
    local x2, y2 = construction.ReforgedQueueEntryAt(to)
    if not x1 or not x2 then return false end
    moho64ui_MouseMove(x1, y1)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, x1, y1, mods or "")
    WaitSeconds(0.1)
    moho64ui_MouseMove((x1 + x2) / 2, (y1 + y2) / 2 - 30)
    WaitSeconds(0.1)
    moho64ui_MouseMove(x2, y2)
    WaitSeconds(0.3)
    return true
end
local function release(k)
    local x, y = import('/lua/ui/game/construction.lua').ReforgedQueueEntryAt(k)
    -- (let go where the pointer is: the last entry's place is the pointer's)
    return x, y
end

ForkThread(function()
    WaitSeconds(5)
    local Prefs = import('/lua/user/prefs.lua')
    local QD = import('/moho64ui/reforged/queuedrag.lua')
    local construction = import('/lua/ui/game/construction.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        done()
        return
    end
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local p = cdr:GetPosition()
    local army = GetFocusArmy()
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb0101', army = army, x = p[1] + 24, z = p[3] + 10, count = 1 } }, false)
    WaitSeconds(2)
    UISelectionByCategory('FACTORY', false, false, false, false)
    local factory
    for _, u in GetSelectedUnits() or {} do
        local q = u:GetPosition()
        if math.abs(q[3] - (p[3] + 10)) < 3 then factory = u end
    end
    check("a factory was made", factory ~= nil, true)
    if not factory then done() return end
    SelectUnits({ factory })
    WaitSeconds(0.5)
    SetPaused({ factory }, true)
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0201", 2)
    WaitSeconds(0.3)
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0105", 1)
    WaitSeconds(0.3)
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0101", 1)
    WaitSeconds(0.3)
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0106", 1)
    WaitSeconds(1.5)
    local start = "2xuel0201 1xuel0105 1xuel0101 1xuel0106"
    check("the queue", shown(factory), start)
    check("the panel shows the four entries", construction.ReforgedQueueEntryAt(4) ~= nil, true)
    check("the option row exists in Reforged only", (function()
        local opt = import('/lua/options/options.lua')
        for _, row in opt.options.ui.items do if row.key == 'reforged_queue_drag' then return true end end
        return false
    end)(), not vanilla)

    -- the option off (the game's own button): pressed, moved onto another entry, let go: nothing changes
    Prefs.SetOption('reforged_queue_drag', 0)
    if drag(4, 2) then
        local x, y = release(2)
        moho64ui_MouseButton("Left", false, x, y, "")
        WaitSeconds(1.2)
    end
    -- (the game's own press on a build icon adds one to that entry, in both modes: the scout has two now)
    local start2 = "2xuel0201 1xuel0105 1xuel0101 2xuel0106"
    check("option off: only the game's own press adds one", shown(factory), start2)
    check("option off: no mark", QD.MarkShown(), false)

    Prefs.SetOption('reforged_queue_drag', 1)
    -- the option on: the scout (4) is dragged onto the second entry (the engineer)
    local began = QD.State.begins
    check("drag: the entries are there", drag(4, 2), true)
    check("drag: the press began a drag", QD.State.begins, vanilla and began or began + 1)
    check("drag: the mark shows while the button is held", QD.MarkShown(), not vanilla)
    check("drag: the mark is over the second entry", QD.State.target and QD.State.target.id or false, (not vanilla) and "uel0105" or false)
    local x2, y2 = release(2)
    moho64ui_MouseButton("Left", false, x2, y2, "")
    WaitSeconds(1.5)
    check("drag: no mark after the drop", QD.MarkShown(), false)
    check("drag: the scout is second now", shown(factory), vanilla and "2xuel0201 1xuel0105 1xuel0101 3xuel0106" or "2xuel0201 2xuel0106 1xuel0105 1xuel0101")
    local now = shown(factory)

    -- the unit under way (entry 1) is never moved
    if drag(1, 3) then
        local x, y = release(3)
        moho64ui_MouseButton("Left", false, x, y, "")
        WaitSeconds(1.2)
    end
    -- (Reforged: a drag of the first entry changes nothing; the original: its press adds one to it)
    check("the first entry stays first", shown(factory), vanilla and "3xuel0201 1xuel0105 1xuel0101 3xuel0106" or now)
    now = shown(factory)

    -- a click without moving adds one (the game's click), a right click takes one
    local x3, y3 = construction.ReforgedQueueEntryAt(3)
    moho64ui_MouseMove(x3, y3)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, x3, y3, "")
    moho64ui_MouseButton("Left", false, x3, y3, "")
    WaitSeconds(1.2)
    local after = shown(factory)
    check("a click adds one to the entry", after, vanilla and "3xuel0201 1xuel0105 2xuel0101 3xuel0106" or "2xuel0201 2xuel0106 2xuel0105 1xuel0101")
    moho64ui_MouseButton("Right", true, x3, y3, "")
    moho64ui_MouseButton("Right", false, x3, y3, "")
    WaitSeconds(1.2)
    check("a right click takes one", shown(factory), now)

    -- Alt and a left click on a build icon: the queue away but the unit under way, then the unit
    local bx, by = construction.ReforgedBuildIconAt('uel0105')
    check("the engineer's build icon shows", bx ~= nil, true)
    if bx then
        moho64ui_MouseMove(bx, by)
        WaitSeconds(0.2)
        moho64ui_MouseButton("Left", true, bx, by, "Alt")
        moho64ui_MouseButton("Left", false, bx, by, "Alt")
        WaitSeconds(1.5)
        check("Alt and a click: queue cleared but the unit under way", shown(factory), vanilla and (now .. " 1xuel0105") or "1xuel0201 1xuel0105")
    end

    -- the tech 3 support factory upgrade is kept
    check("a tech 3 support factory upgrade is kept", QD.KeepEntry('ueb0311'), not vanilla)
    check("an HQ is not", QD.KeepEntry('ueb0301'), false)
    check("a tank is not", QD.KeepEntry('uel0201'), false)

    -- the repeat button: on only when every selected factory repeats
    if not vanilla then
        SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb0101', army = army, x = p[1] + 24, z = p[3] + 30, count = 1 } }, false)
        WaitSeconds(2)
        UISelectionByCategory('FACTORY', false, false, false, false)
        local both = GetSelectedUnits() or {}
        check("two factories selected", table.getn(both) >= 2, true)
        local a, b
        for _, u in both do
            if u == factory then a = u else b = u end
        end
        if a and b then
            a:ProcessInfo('SetRepeatQueue', 'true')
            b:ProcessInfo('SetRepeatQueue', 'false')
            WaitSeconds(1)
            SelectUnits({ a, b })
            WaitSeconds(1)
            check("repeat on for one of two: the button is off", import('/lua/ui/game/construction.lua').ReforgedRepeatChecked(), false)
            b:ProcessInfo('SetRepeatQueue', 'true')
            WaitSeconds(1)
            SelectUnits({ a })
            WaitSeconds(0.5)
            SelectUnits({ a, b })
            WaitSeconds(1)
            check("repeat on for both: the button is on", import('/lua/ui/game/construction.lua').ReforgedRepeatChecked(), true)
        end
    end
    done()
end)
