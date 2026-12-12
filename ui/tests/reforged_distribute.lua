-- Reforged's orders spread over a selection (ours, 2026-12-11; clean room:
-- /moho64ui/reforged/distribute.lua and distribute_sim.lua): distribute orders (the key G; the unit nearest the mouse),
-- attack orders with every target backed up, move orders in batches, the unit under the cursor's orders, copying the
-- orders of the unit under the cursor, the support units spread over the selection by a right click on the Assist
-- button, and Ctrl-Assist Copies Orders. Run by the test runner (work/tgt/tools/run_test_tgt.ps1 -Callbacks
-- -TestCallbacks -ThreeArmies): a game on Seton's Clutch, cheats on, the test callbacks TestSpawn (tools/
-- reforged_tests.ps1's) and TestIssue / TestQueueCheck (work/tgt/tools/test_callbacks_tgt.lua) in a
-- scratch copy of the fixes; no build has them. The simulation's checks log their own TEST lines.
-- The last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
-- our units of that blueprint within r of (x, z)
local function near(bp, x, z, r)
    local out = {}
    for _, u in ours('ALLUNITS') do
        local p = u:GetPosition()
        if u:GetBlueprint().BlueprintId == bp and (p[1] - x) * (p[1] - x) + (p[3] - z) * (p[3] - z) <= r * r then
            table.insert(out, u)
        end
    end
    table.sort(out, function(a, b) return tonumber(a:GetEntityId()) < tonumber(b:GetEntityId()) end)
    return out
end
local function join(a, b)
    local out = {}
    for _, u in a do table.insert(out, u) end
    for _, u in b do table.insert(out, u) end
    return out
end

ForkThread(function()
    WaitSeconds(5)
    local D = import('/moho64ui/reforged/distribute.lua')
    local orders = import('/lua/ui/game/orders.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    -- toward the enemy (Seton's Clutch) and across
    local d = { -0.694, 0.720 }
    local p = { 0.720, 0.694 }
    local function at(along, across) return home[1] + along * d[1] + across * p[1], home[3] + along * d[2] + across * p[2] end
    -- the mouse on a unit (moving ones too: up to six tries, until the rollover names it), the camera above it first
    local function mouseOn(u)
        local x, y
        local at0 = u:GetPosition()
        GetCamera('WorldCamera'):SnapTo({ at0[1], at0[2], at0[3] }, { math.atan2(d[1], d[2]), 1.3, 0 }, 90)
        WaitSeconds(0.3)
        for try = 1, 6 do
            local pos = u:GetPosition()
            local s = view:Project({ pos[1], pos[2], pos[3] })
            x, y = view.Left() + s.x, view.Top() + s.y
            moho64ui_MouseMove(x, y)
            WaitSeconds(0.3)
            local info = GetRolloverInfo()
            if info and info.entityId == u:GetEntityId() then return x, y end
        end
        LOG("TEST note: the mouse did not find unit " .. u:GetEntityId())
        return x, y
    end
    local cx, cz = at(25, 0)
    GetCamera('WorldCamera'):SnapTo({ cx, home[2], cz }, { math.atan2(d[1], d[2]), 1.3, 0 }, 150)

    -- the actions in the Key Bindings' orders; their keys are the hotkey presets' (hotkeys.lua), by name: G and Shift-G in
    -- the Community preset, Shift-Z in Hotbuild, where a tree has those presets (else the action is run by its text)
    local KM = import('/lua/keymap/keymapper.lua')
    local actions = KM.GetKeyActions()
    for _, a in { 'reforged_distribute_orders', 'reforged_distribute_orders_shift', 'reforged_distribute_hovered', 'reforged_copy_orders', 'reforged_distribute_assisters',
              'shift_reforged_distribute_hovered', 'shift_reforged_copy_orders', 'shift_reforged_distribute_assisters' } do
        check("the action " .. a .. " is among the orders", actions[a] and actions[a].category, 'orders')
    end
    for _, a in { 'reforged_distribute_hovered', 'reforged_copy_orders', 'reforged_distribute_assisters' } do
        check("the Shift twin of " .. a .. " does what it does", actions['shift_' .. a] and actions['shift_' .. a].action,
            actions[a] and actions[a].action)
    end
    local H = import('/moho64ui/reforged/hotkeys.lua')
    local presetKeys = rawget(H, 'PresetKeys')
    local presetBefore = H.Preset()
    local keyed = false
    if presetKeys and H.Presets.community then
        local put = presetKeys('community')
        check("the Community preset: G distributes orders", put['G'], 'reforged_distribute_orders')
        check("the Community preset: Shift-G too", put['Shift-G'], 'reforged_distribute_orders_shift')
        check("the Hotbuild preset: Shift-Z", presetKeys('hotbuild')['Shift-Z'], 'reforged_distribute_orders_shift')
        H.SetPreset('community')
        WaitSeconds(0.5)
        keyed = KM.GetCurrentKeyMap()['G'] == 'reforged_distribute_orders'
        check("in the Community preset the game's key map has G", keyed, true)
    else
        LOG("TEST note: this tree has no Community preset (the key presets come with their own patch): the action is run by its text")
    end

    -- 1. attack orders: four bombers, ten enemy power generators on our radar, attacked through their blips
    local rx, rz = at(0, -20)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ueb3101', x = rx, z = rz, count = 1 } })
    local ex, ez = at(75, 0)
    for i = 1, 10 do
        local x, z = at(75, (i - 5.5) * 7)
        SimCallback({ Func = 'TestSpawn', Args = { army = 3, bp = 'urb1101', x = x, z = z, count = 1 } })
    end
    local bx, bz = at(10, 25)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uea0103', x = bx, z = bz, count = 4, dx = 3 * d[1], dz = 3 * d[2] } })
    WaitSeconds(3)
    local bombers = near('uea0103', bx, bz, 20)
    check("four bombers", table.getn(bombers), 4)
    SelectUnits(bombers)
    WaitSeconds(0.3)
    SimCallback({ Func = 'TestIssue', Args = { kind = 'attack', bp = 'urb1101', army = 3, x = ex, z = ez, r = 50, blip = true, clear = true } }, true)
    WaitSeconds(1)
    mouseOn(bombers[1])
    D.Sent, D.Said = false, false
    if keyed then moho64ui_Key("g") else ConExecute(actions['reforged_distribute_orders'].action) end
    WaitSeconds(1)
    if keyed then H.SetPreset(presetBefore) end
    check("the key G (or its action) sent the order to distribute", D.Sent and D.Sent.Func, 'ReforgedDistributeOrders')
    local fromBomber = false
    for _, b in bombers do if D.Sent and D.Sent.Args.Source == b:GetEntityId() then fromBomber = true end end
    check("from a bomber near the mouse (they take off: the ground under the cursor moves)", fromBomber, true)
    check("and said so", D.Said, "Distributing orders")
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 10, min = 10, max = 10, distinctFirst = true, cover = 10,
        what = "attack: each bomber has the ten targets, each its own first" } }, true)
    WaitSeconds(1)

    -- 2. move orders in batches: eight moves over four tanks (two each), then two moves over six tanks (three each)
    local tx, tz = at(-15, -15)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = tx, z = tz, count = 4, dx = 3 * p[1], dz = 3 * p[2] } })
    WaitSeconds(2)
    local tanks = near('uel0201', tx, tz, 15)
    check("four tanks", table.getn(tanks), 4)
    SelectUnits(tanks)
    WaitSeconds(0.3)
    local points = {}
    for i = 1, 8 do
        local x, z = at(-30, -40 + i * 8)
        table.insert(points, { x, z })
    end
    SimCallback({ Func = 'TestIssue', Args = { kind = 'move', points = points, clear = true } }, true)
    WaitSeconds(1)
    mouseOn(tanks[1])
    D.DistributeNearest(true)
    WaitSeconds(1)
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 2, min = 2, max = 2, distinctFirst = true, cover = 8,
        what = "move: eight moves over four tanks, two each" } }, true)
    WaitSeconds(0.5)
    local t2x, t2z = at(-15, 15)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = t2x, z = t2z, count = 6, dx = 3 * p[1], dz = 3 * p[2] } })
    WaitSeconds(2)
    local six = near('uel0201', t2x + 7.5 * p[1], t2z + 7.5 * p[2], 10)  -- (the line's middle: the four above may pass by)
    check("six tanks", table.getn(six), 6)
    SelectUnits(six)
    WaitSeconds(0.3)
    local mx1, mz1 = at(-35, 0)
    local mx2, mz2 = at(-35, 30)
    SimCallback({ Func = 'TestIssue', Args = { kind = 'move', points = { { mx1, mz1 }, { mx2, mz2 } }, clear = true } }, true)
    WaitSeconds(1)
    mouseOn(six[1])
    D.DistributeNearest(false)
    WaitSeconds(1)
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 2, min = 1, max = 1, cover = 2,
        what = "move: two moves over six tanks, one each, both taken" } }, true)
    WaitSeconds(0.5)

    -- 3. the unit under the cursor: its orders spread (the four tanks again, the source the third; eight new points well
    -- away from where the tanks have got to, so none reaches its first point before the check)
    SelectUnits(tanks)
    WaitSeconds(0.3)
    local points3 = {}
    for i = 1, 8 do
        local x, z = at(5, -40 + i * 8)
        table.insert(points3, { x, z })
    end
    SimCallback({ Func = 'TestIssue', Args = { kind = 'move', points = points3, clear = true } }, true)
    WaitSeconds(1)
    mouseOn(tanks[3])
    D.Sent = false
    D.DistributeHovered()
    WaitSeconds(1)
    check("the unit under the cursor is the source", D.Sent and D.Sent.Args.Source, tanks[3]:GetEntityId())
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 2, min = 2, max = 2, distinctFirst = true, cover = 8,
        what = "the hovered unit's eight moves over four tanks, two each" } }, true)
    WaitSeconds(0.5)

    -- 4. copy the orders of the unit under the cursor: an engineer with three builds; two others copy them
    local gx, gz = at(-10, 40)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0105', x = gx, z = gz, count = 3, dx = 4 * d[1], dz = 4 * d[2] } })
    WaitSeconds(2)
    local engineers = near('uel0105', gx, gz, 15)
    check("three engineers", table.getn(engineers), 3)
    local A = engineers[1]
    SelectUnits({ A })
    WaitSeconds(0.3)
    local sites = {}
    for i = 1, 3 do
        local x, z = at(-25, 40 + i * 6)
        table.insert(sites, { x, z })
    end
    SimCallback({ Func = 'TestIssue', Args = { kind = 'build', bp = 'ueb1101', points = sites, clear = true } }, true)
    WaitSeconds(1)
    SelectUnits({ engineers[2], engineers[3] })
    WaitSeconds(0.3)
    mouseOn(A)
    D.Sent, D.Said = false, false
    D.CopyHovered()
    WaitSeconds(1)
    check("copy: said so", D.Said, "Copying orders")
    check("copy: the source is the engineer under the cursor", D.Sent and D.Sent.Args.Source, A:GetEntityId())
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 8, min = 3, max = 3, cover = 3,
        what = "copy: the two engineers have the three builds" } }, true)
    WaitSeconds(0.5)
    -- nothing of ours under the cursor: nothing copied
    local sky = view:Project({ home[1] + 5, home[2], home[3] - 60 })
    moho64ui_MouseMove(view.Left() + sky.x, view.Top() + sky.y)
    WaitSeconds(0.3)
    D.Sent = false
    D.CopyHovered()
    check("copy with nothing under the cursor: nothing sent", D.Sent, false)
    check("and said so", D.Said, "Can not copy orders")

    -- 5. support units: six tanks and two mobile shields; a right click on the Assist button
    local sx, sz = at(-5, 10)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0307', x = sx, z = sz, count = 2, dx = 3 * p[1], dz = 3 * p[2] } })
    WaitSeconds(2)
    local shields = near('uel0307', sx, sz, 10)
    check("two mobile shields", table.getn(shields), 2)
    SelectUnits(join(six, shields))
    WaitSeconds(0.6)
    local guard = orders.ReforgedGuardButtonForTests and orders.ReforgedGuardButtonForTests()
    check("the Assist button is there", guard ~= nil, true)
    if guard then
        local tips = import('/lua/ui/help/tooltips.lua').Tooltips
        check("its tip tells of the right click", guard._curHelpText == 'reforged_assist' and tips['reforged_assist'] ~= nil, true)
        local x, y = guard.Left() + guard.Width() / 2, guard.Top() + guard.Height() / 2
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.2)
        D.Said = false
        moho64ui_MouseButton("Right", true, x, y)
        moho64ui_MouseButton("Right", false, x, y)
        WaitSeconds(1)
    end
    check("the right click said so", D.Said, "2 assisters assisting 6 units")
    local sel = GetSelectedUnits() or {}
    local shieldsLeft = 0
    for _, u in sel do if u:GetBlueprint().BlueprintId == 'uel0307' then shieldsLeft = shieldsLeft + 1 end end
    check("only the six tanks stay selected", table.getn(sel) .. " " .. shieldsLeft, "6 0")
    SelectUnits(shields)
    WaitSeconds(0.3)
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 15, min = 3, max = 3, distinctFirst = true, cover = 6,
        what = "assisters: each shield guards three tanks of its own" } }, true)
    WaitSeconds(0.5)

    -- 6. Ctrl-Assist Copies Orders: two new engineers told to assist A with Ctrl held copy its builds
    local OL = import('/lua/options/optionslogic.lua')
    local now = OL.GetCurrent()
    now.reforged_ctrl_assist_copy = 1
    OL.SetCurrent(now)
    local hx, hz = at(-10, 55)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0105', x = hx, z = hz, count = 2, dx = 4 * d[1], dz = 4 * d[2] } })
    WaitSeconds(2)
    local copiers = near('uel0105', hx, hz, 8)
    check("two more engineers", table.getn(copiers), 2)
    SelectUnits(copiers)
    WaitSeconds(0.3)
    local ax, ay = mouseOn(A)
    D.Sent = false
    moho64ui_Key(308, "Ctrl", "down")
    WaitSeconds(0.2)
    moho64ui_MouseButton("Right", true, ax, ay, "Ctrl")
    moho64ui_MouseButton("Right", false, ax, ay, "Ctrl")
    WaitSeconds(0.3)
    moho64ui_Key(308, "", "up")
    WaitSeconds(1)
    check("Ctrl and assist on an engineer: its orders copied", D.Sent and D.Sent.Func .. " " .. tostring(D.Sent.Args.Clear), 'ReforgedCopyOrders true')
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 15, min = 0, max = 0, what = "Ctrl-assist: no assist order left" } }, true)
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 8, min = 1, max = 3, what = "Ctrl-assist: the builds copied" } }, true)
    WaitSeconds(0.5)
    -- the option off: an ordinary assist
    now = OL.GetCurrent()
    now.reforged_ctrl_assist_copy = 0
    OL.SetCurrent(now)
    SelectUnits(copiers)
    WaitSeconds(0.3)
    ax, ay = mouseOn(A)
    D.Sent = false
    moho64ui_Key(308, "Ctrl", "down")
    WaitSeconds(0.2)
    moho64ui_MouseButton("Right", true, ax, ay, "Ctrl")
    moho64ui_MouseButton("Right", false, ax, ay, "Ctrl")
    WaitSeconds(0.3)
    moho64ui_Key(308, "", "up")
    WaitSeconds(1)
    check("the option off: no copy", D.Sent, false)

    -- 7. nothing to distribute
    SelectUnits(copiers)
    SimCallback({ Func = 'TestIssue', Args = { kind = 'move', points = {}, clear = true } }, true)
    WaitSeconds(1)
    mouseOn(copiers[1])
    D.Sent, D.Said = false, false
    D.DistributeNearest(false)
    check("no orders: nothing sent", D.Sent, false)
    check("and said so", D.Said, "No orders to distribute")
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
