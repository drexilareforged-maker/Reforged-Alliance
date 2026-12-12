-- Reforged's orders spread over a selection in a Vanilla game (ours, 2026-12-11; /moho64ui/reforged/distribute.lua):
-- none of it. The keys G and Shift-G stay unbound, the key actions are not offered, the Assist button's right click
-- does nothing more than the game's own and keeps the game's tip, the module sends nothing, and the simulation takes
-- no such order even when it is sent straight to it. Run by the test runner (work/tgt/tools/run_test_tgt.ps1
-- -Callbacks -TestCallbacks -ThreeArmies -Options 'ReforgedMode=vanilla'); the test callbacks TestSpawn, TestIssue and
-- TestQueueCheck in a scratch copy of the fixes. The last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

ForkThread(function()
    WaitSeconds(5)
    check("the game is a Vanilla one", import('/moho64ui/reforged/mode.lua').Vanilla(), true)
    local D = import('/moho64ui/reforged/distribute.lua')
    local orders = import('/lua/ui/game/orders.lua')
    local KM = import('/lua/keymap/keymapper.lua')
    local map = KM.GetCurrentKeyMap()
    check("G is not ours", map['G'] == 'reforged_distribute_orders', false)
    check("nor Shift-G", map['Shift-G'] == 'reforged_distribute_orders_shift', false)
    local actions = KM.GetKeyActions()
    for _, a in { 'reforged_distribute_orders', 'reforged_distribute_orders_shift', 'reforged_distribute_hovered', 'reforged_copy_orders', 'reforged_distribute_assisters',
              'shift_reforged_distribute_hovered', 'shift_reforged_copy_orders', 'shift_reforged_distribute_assisters' } do
        check("the action " .. a .. " is not offered", actions[a], nil)
    end

    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = home[1] + 10, z = home[3] + 10, count = 2, dx = 4 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0307', x = home[1] + 10, z = home[3] + 16, count = 1 } })
    WaitSeconds(2)
    UISelectionByCategory('LAND MOBILE TECH1 DIRECTFIRE', false, false, false, false)
    local tanks = GetSelectedUnits() or {}
    check("two tanks", table.getn(tanks), 2)
    local A, B = tanks[1], tanks[2]
    if not (A and B) then LOG("TEST done: " .. (failed + 1) .. " failed") return end
    SelectUnits({ A })
    WaitSeconds(0.3)
    SimCallback({ Func = 'TestIssue', Args = { kind = 'move', points = { { home[1] + 30, home[3] }, { home[1] + 40, home[3] }, { home[1] + 50, home[3] } }, clear = true } }, true)
    WaitSeconds(0.5)

    -- the module itself sends nothing
    D.Sent, D.Said = false, false
    D.DistributeNearest(false)
    D.CopyHovered()
    D.DistributeAssisters()
    check("the module sends nothing", D.Sent, false)

    -- sent straight to the simulation: taken by nobody
    SelectUnits({ B })
    WaitSeconds(0.3)
    SimCallback({ Func = 'ReforgedCopyOrders', Args = { Source = A:GetEntityId(), Clear = true } }, true)
    SelectUnits({ A, B })
    WaitSeconds(0.3)
    SimCallback({ Func = 'ReforgedDistributeOrders', Args = { Source = A:GetEntityId(), Clear = true } }, true)
    WaitSeconds(1)
    SelectUnits({ B })
    WaitSeconds(0.3)
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 2, min = 0, max = 0, what = "Vanilla: the other tank got no orders copied nor distributed" } }, true)
    SelectUnits({ A })
    WaitSeconds(0.3)
    SimCallback({ Func = 'TestQueueCheck', Args = { kind = 2, min = 3, max = 3, what = "Vanilla: the first keeps its three" } }, true)
    WaitSeconds(0.5)

    -- the Assist button: the game's own tip, a right click the game's own
    UISelectionByCategory('LAND MOBILE', false, false, false, false)
    local sel = GetSelectedUnits() or {}
    WaitSeconds(0.6)
    local guard = orders.ReforgedGuardButtonForTests and orders.ReforgedGuardButtonForTests()
    check("the Assist button is there", guard ~= nil, true)
    if guard then
        check("its tip is the game's own", guard._curHelpText == 'reforged_assist', false)
        local x, y = guard.Left() + guard.Width() / 2, guard.Top() + guard.Height() / 2
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.2)
        moho64ui_MouseButton("Right", true, x, y)
        moho64ui_MouseButton("Right", false, x, y)
        WaitSeconds(1)
        check("a right click says nothing of assisters", D.Said, false)
        check("and keeps the selection", table.getn(GetSelectedUnits() or {}), table.getn(sel))
        import('/lua/ui/game/commandmode.lua').EndCommandMode(true)
    end
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
