-- Reforged's target priorities (ours, 2026-12-11; clean room: /moho64ui/reforged/targeting.lua
-- and targeting_sim.lua): snipe mode on the Attack button's right click and its key, the marks on the button, the type
-- under the cursor first, back to default, and what a weapon then shoots first. Run by the test runner
-- (work/tgt/tools/run_test_tgt.ps1 -Callbacks -TestCallbacks -ThreeArmies): a game on Seton's Clutch, cheats on, the
-- test callbacks TestSpawn (tools/reforged_tests.ps1's) and TestTargetWatch / TestPrioKeys / TestLimitedLists /
-- TestNoDamageNear (work/tgt/tools/test_callbacks_tgt.lua) in a scratch copy of the fixes; no build has them.
-- The scene: our tech 1 point defense; an enemy tech 1 point defense 8 away and an enemy tech 2 extractor 12 away. Its
-- own list (MOBILE, STRUCTURE DEFENSE, ..., ALLUNITS) makes it shoot the point defense first; snipe mode (tech 2
-- extractors before defenses) and "the type under the cursor" on the extractor make it shoot the extractor first.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the sim's own checks log theirs; the last line is "TEST done: <n> failed".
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
local function ofKind(list, bp)
    local found = {}
    for _, u in list do
        if u:GetBlueprint().BlueprintId == bp then table.insert(found, u) end
    end
    return found
end

ForkThread(function()
    WaitSeconds(5)
    local T = import('/moho64ui/reforged/targeting.lua')
    local orders = import('/lua/ui/game/orders.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    local S = { home[1] + 40, home[2], home[3] }
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ueb2101', x = S[1], z = S[3], count = 1 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = S[1] - 34, z = S[3] + 4, count = 3 } })
    WaitSeconds(2)
    local pd = ofKind(ours('STRUCTURE DEFENSE'), 'ueb2101')[1]
    local tanks = ofKind(ours('LAND MOBILE'), 'uel0201')
    check("our point defense and three tanks are made", (pd and 1 or 0) .. " " .. table.getn(tanks), "1 3")
    if not pd or table.getn(tanks) < 3 then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    GetCamera('WorldCamera'):SnapTo(S, nil, 70)
    WaitSeconds(0.5)
    check("a new unit is on its default set", T.KeyOf(pd), 'default')

    -- 1. the weapon's own list first: the enemy point defense before the extractor
    SelectUnits({ pd })
    WaitSeconds(0.3)
    SimCallback({ Func = 'TestTargetWatch', Args = { ticks = 50, want = 'urb2101', what = "default: our point defense shoots the enemy point defense first" } }, true)
    SimCallback({ Func = 'TestSpawn', Args = { army = 3, bp = 'urb2101', x = S[1] + 8, z = S[3], count = 1 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 3, bp = 'urb1202', x = S[1], z = S[3] + 12, count = 1 } })
    -- (the fight must last the test: nothing there takes damage)
    WaitSeconds(0.2)
    SimCallback({ Func = 'TestNoDamageNear', Args = { x = S[1], z = S[3], r = 20 } })
    WaitSeconds(6)

    -- 2. snipe mode by a right click on the Attack button
    SelectUnits({ pd })
    WaitSeconds(0.5)
    local button = orders.ReforgedSnipeShown and orders.ReforgedSnipeShown()
    check("the point defense selected: the Attack button is there, not marked", button, 'none')
    local tips = import('/lua/ui/help/tooltips.lua').Tooltips
    check("the Attack button's tip tells of the right click", tips['reforged_attack'] ~= nil and string.find(tips['reforged_attack'].description or '', 'Right click') ~= nil, true)
    -- a right click on the button itself, as the mouse gives it
    local button = orders.ReforgedAttackButtonForTests()
    if not button then
        check("the Attack button is there to click", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local function click(which)
        local x, y = button.Left() + button.Width() / 2, button.Top() + button.Height() / 2
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.2)
        moho64ui_MouseButton(which, true, x, y)
        moho64ui_MouseButton(which, false, x, y)
        WaitSeconds(0.3)
    end
    T.Sent = false
    click("Right")
    WaitSeconds(1)
    check("a right click on Attack sends snipe", T.Sent and T.Sent.Preset, 'snipe')
    check("the point defense is in snipe mode", T.KeyOf(pd), 'snipe')
    check("the Attack button wears the red mark", orders.ReforgedSnipeShown(), 'all')
    SimCallback({ Func = 'TestPrioKeys', Args = { want = 'snipe', what = "the simulation has it in snipe mode" } }, true)
    SimCallback({ Func = 'TestTargetWatch', Args = { ticks = 50, want = 'urb1202', what = "snipe: our point defense shoots the tech 2 extractor first" } }, true)
    WaitSeconds(6)
    T.Sent = false
    local function modeName()
        local m = CM.GetCommandMode()
        return m[1] == 'order' and m[2] and m[2].name or tostring(m[1])
    end
    LOG("TEST note: before the left click: checked " .. tostring(button:IsChecked()) .. ", mode " .. modeName())
    do
        local x, y = button.Left() + button.Width() / 2, button.Top() + button.Height() / 2
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.2)
        moho64ui_MouseButton("Left", true, x, y)
        WaitSeconds(0.1)
        LOG("TEST note: the left press: checked " .. tostring(button:IsChecked()) .. ", mode " .. modeName())
        moho64ui_MouseButton("Left", false, x, y)
        WaitSeconds(0.3)
        LOG("TEST note: the left release: checked " .. tostring(button:IsChecked()) .. ", mode " .. modeName())
    end
    check("a left click on Attack stays the Attack order mode", (function()
        local m = CM.GetCommandMode()
        local name = m[1] == 'order' and m[2] and m[2].name or tostring(m[1])
        CM.EndCommandMode(true)
        return name
    end)(), 'RULEUCC_Attack')
    check("and the left click sent no set", T.Sent and T.Sent.Preset or 'none', 'none')

    -- 3. a mixed selection: the question mark; the key's toggle puts every one in snipe mode, again takes them out
    SelectUnits({ pd, tanks[1], tanks[2], tanks[3] })
    WaitSeconds(0.5)
    check("some in snipe mode: the Attack button wears the question mark", orders.ReforgedSnipeShown(), 'mixed')
    check("the key action is known", import('/lua/keymap/keymapper.lua').GetKeyActions()['reforged_target_snipe'] ~= nil, true)
    local acts = import('/lua/keymap/keymapper.lua').GetKeyActions()
    check("the hovered one's Shift twin does what it does", acts['shift_reforged_target_hovered'] and
        acts['shift_reforged_target_hovered'].action, acts['reforged_target_hovered'] and acts['reforged_target_hovered'].action)
    T.ToggleSnipe()
    WaitSeconds(1)
    check("the toggle on a mixed selection: every one in snipe mode", T.SnipeState({ pd, tanks[1], tanks[2], tanks[3] }), 'all')
    check("and the button shows it", orders.ReforgedSnipeShown(), 'all')
    SimCallback({ Func = 'TestPrioKeys', Args = { want = 'snipe', what = "the simulation: the four in snipe mode" } }, true)
    T.ToggleSnipe()
    WaitSeconds(1)
    check("the toggle again: every one back to default", T.SnipeState({ pd, tanks[1], tanks[2], tanks[3] }), 'none')
    SimCallback({ Func = 'TestPrioKeys', Args = { want = 'default', what = "the simulation: the four back to default" } }, true)
    WaitSeconds(0.5)

    -- 4. the type under the cursor: the enemy extractor
    -- (the Attack order mode the left click above left on ended first; the camera over the extractor, the mouse tried
    -- on it and a little round it until the game's rollover names it)
    SelectUnits({ pd })
    import('/lua/ui/game/commandmode.lua').EndCommandMode(true)
    local E = { S[1], S[2], S[3] + 12 }
    GetCamera('WorldCamera'):SnapTo(E, nil, 60)
    WaitSeconds(0.5)
    local info
    for _, d in { { 0, 0 }, { 0, -0.8 }, { 0.8, 0 }, { -0.8, 0 }, { 0, 0.8 }, { 0, -1.6 } } do
        local p = view:Project({ E[1] + d[1], E[2], E[3] + d[2] })
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        WaitSeconds(0.4)
        info = GetRolloverInfo()
        if info and info.blueprintId and string.lower(info.blueprintId) == 'urb1202' then break end
    end
    check("the mouse is on the enemy extractor", info and info.blueprintId and string.lower(info.blueprintId), 'urb1202')
    T.PrioritizeHovered()
    WaitSeconds(1)
    check("the point defense's set: the extractor's type", T.KeyOf(pd), 'unit:urb1202')
    SimCallback({ Func = 'TestTargetWatch', Args = { ticks = 50, want = 'urb1202', what = "the type under the cursor: our point defense shoots the extractor first" } }, true)
    WaitSeconds(6)
    -- nothing under the cursor: nothing happens
    local sky = view:Project({ S[1] - 20, S[2], S[3] - 20 })
    moho64ui_MouseMove(view.Left() + sky.x, view.Top() + sky.y)
    WaitSeconds(0.4)
    T.Sent = false
    local sent = T.PrioritizeHovered()
    check("nothing under the cursor: nothing sent", (sent and 'sent' or 'none') .. ' ' .. tostring(T.Sent), 'none false')

    -- 5. back to default: the enemy point defense first again
    SelectUnits({ pd })
    T.Default()
    WaitSeconds(1)
    check("back to default", T.KeyOf(pd), 'default')
    SimCallback({ Func = 'TestTargetWatch', Args = { ticks = 50, want = 'urb2101', what = "back to default: our point defense shoots the enemy point defense first again" } }, true)
    WaitSeconds(6)
    -- the same set again: nothing changes (no sync)
    local before = T.Received
    T.Default()
    WaitSeconds(1)
    check("the same set again changes nothing", T.Received, before)

    -- 6. the lists themselves (the simulation's checks)
    SelectUnits({ tanks[1] })
    SimCallback({ Func = 'TestLimitedLists', Args = {} }, true)
    WaitSeconds(1)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
