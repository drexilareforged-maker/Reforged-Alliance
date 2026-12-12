-- Reforged's own features on the original game's scripts (ours, 2026-12-01): the colours 11 to 20 and the world's
-- colours, the attack-move button and its order mode, the reclaim labels, and Share on defeat. Run by
-- tools/reforged_tests.ps1: a game on Seton's Clutch with three armies (1 the player, colour 3; 2 an allied Reforged AI,
-- colour 15; 3 an enemy Rush AI, colour 2), cheats on, ReforgedShare = 'allies', and a scratch copy of the fixes with two
-- test callbacks that no build has (TestSpawn: units made, or made and killed for their wrecks; TestDefeat).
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
local function near(a, b, within) return type(a) == 'number' and math.abs(a - b) < within end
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
    local found = {}
    for _, u in list do
        if u:GetBlueprint().BlueprintId == bp then table.insert(found, u) end
    end
    return found
end

ForkThread(function()
    WaitSeconds(5)
    local CM = import('/lua/ui/game/commandmode.lua')
    local orders = import('/lua/ui/game/orders.lua')
    local AM = import('/moho64ui/reforged/attackmove.lua')
    local RL = import('/moho64ui/reforged/reclaimlabels.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local function click(button, at, mods)
        local p = view:Project(at)
        local x, y = view.Left() + p.x, view.Top() + p.y
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.1)
        moho64ui_MouseButton(button, true, x, y, mods)
        moho64ui_MouseButton(button, false, x, y, mods)
    end
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, nil, 90)
    WaitSeconds(0.5)

    -- 1. the colours: twenty in the game's lists, and the world's picture handed each army's own
    local GC = import('/lua/GameColors.lua').GameColors
    check("the game's colour lists hold twenty", table.getn(GC.PlayerColors) .. " " .. table.getn(GC.ArmyColors), "20 20")
    check("number 15 is ours, white", string.lower(GC.ArmyColors[15]), "fff4f4f4")
    local armies = GetArmiesTable().armiesTable
    check("army 2 (colour 15) has it", string.lower(armies[2].color or ''), "fff4f4f4")
    local models = moho64ui_ModelColors()
    -- (the game's Lua keeps numbers as 32-bit floats: a colour comes back to within 256)
    check("the world's picture is handed a colour for each army", table.getn(models) >= 3, true)
    check("army 1, colour 3 (the original's blue), is drawn blue, not grey", near(models[1], 4279442643, 512), true)
    check("army 3, colour 2 (the original's DarkGreen, a colour name), is drawn dark green", near(models[3], 4278215680, 512), true)
    check("army 2, colour 15 (ours), is drawn white", near(models[2], 4294243572, 512), true)

    -- 2. the attack-move button
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    local cmdOrders, cmdToggles = GetUnitCommandData({ cdr })
    LOG("TEST note: the commander's orders " .. table.concat(cmdOrders or {}, " ") .. "; toggles " .. table.concat(cmdToggles or {}, " "))
    local button = orders.ReforgedAttackMoveButton()
    check("the commander selected: the orders panel has the attack-move button", button ~= nil, true)
    check("its tooltip names it", import('/lua/ui/help/tooltips.lua').Tooltips['reforged_attack_move'].title, 'Attack-Move')
    check("a key action for it", import('/lua/keymap/keyactions.lua').keyActions['reforged_attack_move'] ~= nil, true)
    IssueCommand("UNITCOMMAND_Stop")
    WaitSeconds(0.3)
    if button then
        button:OnClick({ Left = true })
        WaitSeconds(0.2)
        check("its click starts the attack-move's order mode", AM.IsActive(), true)
        check("and the button shows pressed", button:IsChecked(), true)
    else
        AM.Start()
    end
    local to = { home[1] - 14, home[2], home[3] - 6 }
    click("Left", to)
    WaitSeconds(0.6)
    check("a click on the ground: the commander's order is an aggressive move", queueTypes(cdr), "AggressiveMove")
    local q = (cdr:GetCommandQueue() or {})[1]
    check("to the place clicked", q ~= nil and near(q.position[1], to[1], 3) and near(q.position[3], to[3], 3), true)
    check("and the mode has ended", AM.IsActive(), false)
    button = orders.ReforgedAttackMoveButton()
    check("the button no longer pressed", button ~= nil and button:IsChecked(), false)
    -- with Shift: queued, the mode stays until Shift is let go
    IssueCommand("UNITCOMMAND_Stop")
    WaitSeconds(0.3)
    AM.Start()
    moho64ui_Key(306, "Shift", "down")
    WaitSeconds(0.2)
    click("Left", { home[1] - 10, home[2], home[3] + 8 }, "Shift")
    WaitSeconds(0.4)
    check("with Shift held the mode stays after a click", AM.IsActive(), true)
    click("Left", { home[1] + 12, home[2], home[3] + 8 }, "Shift")
    WaitSeconds(0.6)
    check("two clicks with Shift: two aggressive moves, queued", queueTypes(cdr), "AggressiveMove AggressiveMove")
    moho64ui_Key(306, "", "up")
    WaitSeconds(0.4)
    check("Shift let go: the mode ends", AM.IsActive(), false)
    IssueCommand("UNITCOMMAND_Stop")
    WaitSeconds(0.3)
    -- the key action's way again, and again to end it
    AM.Start()
    check("Start() again while it is on ends it", (function() AM.Start() return AM.IsActive() end)(), false)
    -- a tank of ours gets it too; a selection that cannot attack does not
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = home[1] + 16, z = home[3] + 4, count = 1 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0105', x = home[1] + 16, z = home[3] - 6, count = 1 } })
    WaitSeconds(1.5)
    local tank = ofKind(ours('LAND'), 'uel0201')[1]
    local engineer = ofKind(ours('LAND'), 'uel0105')[1]
    check("a tank and an engineer of ours are made", (tank and 1 or 0) .. " " .. (engineer and 1 or 0), "1 1")
    if tank then
        SelectUnits({ tank })
        WaitSeconds(0.4)
        check("a tank selected: the button", orders.ReforgedAttackMoveButton() ~= nil, true)
    end
    if engineer then
        SelectUnits({ engineer })
        WaitSeconds(0.4)
        check("an engineer selected (it cannot attack): no button", orders.ReforgedAttackMoveButton() == nil, true)
    end
    SelectUnits(nil)
    WaitSeconds(0.3)

    -- 3. the reclaim labels
    check("the simulation has told of the map's rocks and trees", RL.Count() > 0, true)
    LOG("TEST note: " .. RL.Count() .. " props told of at the start")
    local spot = { home[1] + 8, home[2], home[3] + 8 }
    SimCallback({ Func = 'TestSpawn', Args = { army = 3, bp = 'uel0201', x = spot[1], z = spot[3], count = 3, kill = true } })
    WaitSeconds(8)
    local wrecks = 0   -- (the wrecks' own mass: the Reforged rules value a wreck by its tech, so it differs by mode)
    for dx = 0, 6, 3 do
        local w = moho64ui_ReclaimableAt(spot[1] + dx, spot[3], 3)
        if w and w.mass then wrecks = wrecks + w.mass end
        local t = w and RL.Told(w.idText)
        LOG("TEST note: at +" .. dx .. ": " .. (w and (w.blueprint .. " " .. w.idText .. " mass " .. tostring(w.mass)) or "nothing") ..
            "; told " .. (t and string.format("%.1f", t[1]) or "nothing"))
    end
    SimCallback({ Func = 'TestProbe', Args = { x = spot[1] + 3, z = spot[3], r = 5 } })
    WaitSeconds(0.3)
    local n, mass = RL.MassNear(spot[1] + 6, spot[3], 14)
    LOG(string.format("TEST note: near the killed tanks %d props told, %.1f mass", n, mass))
    check("three enemy tanks killed beside the commander: their wrecks are told of, with their mass", n >= 3 and mass > 60, true)
    check("no labels before Ctrl and Shift are held", RL.Showing(), false)
    moho64ui_Key(306, "Shift", "down")
    moho64ui_Key(308, "Shift Ctrl", "down")
    WaitSeconds(0.6)
    check("Ctrl and Shift held: the labels show", RL.Showing(), true)
    -- (the wrecks' mass is in the labels over them: close up each its own, from higher up one for all, summed with
    -- the trees around them as the zoom has it)
    local function around(radius)
        local mass, labels = 0, 0
        for _, s in RL.Shown() do
            local dx, dz = s[2] - (spot[1] + 3), s[4] - spot[3]
            if dx * dx + dz * dz < radius * radius then mass, labels = mass + s[1], labels + 1 end
        end
        return labels, mass
    end
    local labelsOver, over = around(12)
    local closeLabels, closeMass = around(40)
    LOG(string.format("TEST note: close up, %d labels over the wrecks with %.1f mass; %d within 40 with %.1f; %d shown",
        labelsOver, over, closeLabels, closeMass, RL.LabelCount()))
    check("the labels over the wrecks hold their mass", labelsOver >= 1 and wrecks > 60 and over >= wrecks - 0.5, true)
    -- from higher up: fewer labels round them, for at least the same mass
    GetCamera('WorldCamera'):SnapTo(home, nil, 260)
    WaitSeconds(0.6)
    local farLabels, farMass = around(40)
    LOG(string.format("TEST note: from higher up, %d labels within 40 with %.1f mass; %d shown", farLabels, farMass, RL.LabelCount()))
    -- ([reclaimoverlay] game fix 42: counted for the mass, as the view close up shows only part of the 40 round them,
    -- so from higher up more of the circle, and more labels in it, can be in view while each label holds more)
    -- [ui3] (closer in than the combining zoom a prop of a few trees has no label and each wreck its own; from higher up
    -- the props share one label a square of the map, the trees' mass in it. So labels per mass is no measure: the labels
    -- over the wrecks, and what the 40 round them stand for, are)
    local farOver = around(12)
    local props40 = RL.MassNear(spot[1] + 3, spot[3], 40)
    LOG(string.format("TEST note: from higher up, %d labels over the wrecks (close up %d), %d props within 40", farOver, labelsOver, props40))
    check("from higher up, the props round them share fewer labels, the wrecks' mass in them",
        farLabels >= 1 and farMass >= wrecks - 0.5 and farOver <= labelsOver and farLabels < props40, true)
    GetCamera('WorldCamera'):SnapTo(home, nil, 90)
    WaitSeconds(0.3)
    LOG("TEST note: " .. RL.LabelCount() .. " labels shown")
    moho64ui_Key(308, "Shift", "up")
    moho64ui_Key(306, "", "up")
    WaitSeconds(0.4)
    check("both let go: the labels go", RL.Showing(), false)
    RL.ToggleAlways()
    WaitSeconds(0.4)
    check("the key action: the labels all the time", RL.Showing(), true)
    RL.ToggleAlways()
    WaitSeconds(0.4)
    check("and again: only with the keys", RL.Showing(), false)
    -- a wreck partly reclaimed tells what is left when the reclaim stops
    local wreck
    for dx = 0, 6, 3 do
        local w = moho64ui_ReclaimableAt(spot[1] + dx, spot[3], 3)
        if not wreck and w and string.find(string.lower(w.blueprint), 'wreck', 1, true) then wreck = w end
    end
    local before = wreck and RL.Told(wreck.idText)
    check("a wreck there, told of", before ~= nil, true)
    if wreck and before then
        SelectUnits({ cdr })
        GetCamera('WorldCamera'):SnapTo({ wreck.x, home[2], wreck.z }, nil, 60)
        WaitSeconds(0.4)
        click("Right", { wreck.x, home[2], wreck.z })
        WaitSeconds(0.5)
        LOG("TEST note: the commander's orders after the right click on it: " .. queueTypes(cdr))
        WaitSeconds(4.5)
        IssueCommand("UNITCOMMAND_Stop")
        WaitSeconds(0.6)
        local after = RL.Told(wreck.idText)
        LOG(string.format("TEST note: the wreck %s had %.1f mass, now %s", wreck.idText, before[1], after and string.format("%.1f", after[1]) or "gone"))
        check("reclaimed for a while: it tells of less mass, or is gone", after == nil or after[1] < before[1], true)
        SelectUnits(nil)
    end

    -- 4. Share on defeat: the allied AI's units come to the player (the commander stays and dies with it)
    SimCallback({ Func = 'TestSpawn', Args = { army = 2, bp = 'uel0201', x = home[1] - 30, z = home[3] + 20, count = 3 } })
    WaitSeconds(1.5)
    local before = table.getn(ours('ALLUNITS'))
    local tanksBefore = table.getn(ofKind(ours('LAND'), 'uel0201'))
    SimCallback({ Func = 'TestDefeat', Args = { army = 2 } })
    WaitSeconds(2)
    local after = table.getn(ours('ALLUNITS'))
    local tanksAfter = table.getn(ofKind(ours('LAND'), 'uel0201'))
    LOG(string.format("TEST note: our units %d before the ally's defeat, %d after; tanks %d, %d", before, after, tanksBefore, tanksAfter))
    check("the allied army is defeated", GetArmiesTable().armiesTable[2].outOfGame, true)
    check("its three tanks are ours now", tanksAfter - tanksBefore, 3)
    check("and the rest of its army too, but not its commander", after - before >= 3 and table.getn(GetArmyAvatars()) == 1, true)

    LOG("TEST done: " .. failed .. " failed")
end)
