-- Reforged's target priorities in a Vanilla game (ours, 2026-12-11; /moho64ui/reforged/targeting.lua): none of it.
-- The Attack button's right click does nothing more than the game's own, the button keeps the game's tip and wears no
-- mark, the key actions are not offered, the module sends nothing, and the simulation takes no such order even when it
-- is sent straight to it. Run by the test runner (work/tgt/tools/run_test_tgt.ps1 -Callbacks -TestCallbacks
-- -ThreeArmies -Options 'ReforgedMode=vanilla'); the test callbacks TestSpawn and TestPrioKeys in a scratch copy of the
-- fixes. The last line is "TEST done: <n> failed".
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
    local T = import('/moho64ui/reforged/targeting.lua')
    local orders = import('/lua/ui/game/orders.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = home[1] + 10, z = home[3] + 10, count = 2 } })
    WaitSeconds(2)
    UISelectionByCategory('LAND MOBILE TECH1 DIRECTFIRE', false, false, false, false)
    local tanks = GetSelectedUnits() or {}
    check("two tanks selected", table.getn(tanks), 2)
    WaitSeconds(0.5)
    local button = orders.ReforgedAttackButtonForTests and orders.ReforgedAttackButtonForTests()
    check("the Attack button is there", button ~= nil, true)
    if button then
        check("the Attack button keeps the game's own tip", button._curHelpText, 'attack')
        T.Sent = false
        local x, y = button.Left() + button.Width() / 2, button.Top() + button.Height() / 2
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.2)
        moho64ui_MouseButton("Right", true, x, y)
        moho64ui_MouseButton("Right", false, x, y)
        WaitSeconds(1)
        check("a right click sends no target priority", T.Sent, false)
        check("and shows no mark", button.ReforgedSnipe == nil and button.ReforgedSnipeState == nil, true)
        local m = CM.GetCommandMode()
        check("a right click is the game's own: the Attack order mode", m[1] == 'order' and m[2] and m[2].name, 'RULEUCC_Attack')
        CM.EndCommandMode(true)
    end
    check("the module sends nothing", T.ToggleSnipe(), false)
    check("the snipe key action is not offered", import('/lua/keymap/keymapper.lua').GetKeyActions()['reforged_target_snipe'], nil)
    check("nor the hovered one", import('/lua/keymap/keymapper.lua').GetKeyActions()['reforged_target_hovered'], nil)
    check("nor the reset", import('/lua/keymap/keymapper.lua').GetKeyActions()['reforged_target_default'], nil)
    check("nor the hovered one's Shift twin", import('/lua/keymap/keymapper.lua').GetKeyActions()['shift_reforged_target_hovered'], nil)
    -- sent straight to the simulation: taken by nobody
    SimCallback({ Func = 'ReforgedTargetPriority', Args = { Preset = 'snipe' } }, true)
    WaitSeconds(1)
    SimCallback({ Func = 'TestPrioKeys', Args = { want = 'default', what = "Vanilla: the simulation takes no target priority" } }, true)
    WaitSeconds(1)
    check("nothing came back from the simulation", T.Received, 0)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
