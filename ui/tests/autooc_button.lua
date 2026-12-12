-- Reforged's automatic overcharge button (Q3-ui2, 2026-12-11; clean-room F-sim-214): the orders panel's Auto button for a
-- selection with a commander (the second overcharge weapon, the balance package), its click through the order
-- ReforgedAutoOvercharge, and the button following the simulation's word (Sync.ReforgedAutoOC). A selection with no such
-- unit gets none; a Vanilla game gets none. Run as tools/reforged_tests.ps1's game (the commander, an engineer and a
-- factory of army 1), once as it is and once with ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or
-- "TEST FAIL ..."; the last line is "TEST done: <n> failed".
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
    WaitSeconds(6)
    local orders = import("/lua/ui/game/orders.lua")
    local AutoOC = import('/moho64ui/reforged/autooc.lua')
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local tip = import('/lua/ui/help/tooltips.lua').Tooltips['reforged_auto_overcharge']
    check("the tooltip", tip ~= nil and tip.title, 'Automatic Overcharge')

    SelectUnits({ cdr })
    WaitSeconds(1)
    local cmdOrders, cmdToggles = GetUnitCommandData({ cdr })
    LOG("TEST note: the commander's orders " .. table.concat(cmdOrders or {}, " ") .. "; toggles " .. table.concat(cmdToggles or {}, " "))
    local button = orders.ReforgedAutoOverchargeButton()
    if vanilla then
        check("Vanilla: the commander has no automatic weapon", AutoOC.Capable(cdr), false)
        check("Vanilla: no Auto button", button == nil, true)
        SelectUnits(nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the commander has the automatic weapon", AutoOC.Capable(cdr), true)
    check("the commander selected: the orders panel has the Auto button", button ~= nil, true)
    check("the attack-move button is there too", orders.ReforgedAttackMoveButton() ~= nil, true)
    if not button then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("off at first (the button not pressed)", button:IsChecked(), false)
    check("off at first (nothing heard)", AutoOC.IsOn(cdr), false)
    check("the state of the selection: none", AutoOC.StateOf({ cdr }), 'none')

    button:OnClick({ Left = true })
    local waited = 0
    while not AutoOC.IsOn(cdr) and waited < 5 do WaitSeconds(0.1); waited = waited + 0.1 end
    WaitSeconds(0.3)
    check("a click: the order asked for on", AutoOC.Sent, true)
    check("the simulation says it is on", AutoOC.IsOn(cdr), true)
    check("the state of the selection: all", AutoOC.StateOf({ cdr }), 'all')
    button = orders.ReforgedAutoOverchargeButton()
    check("the button shows pressed", button ~= nil and button:IsChecked(), true)

    -- a new selection: the button is made again and still shows it
    SelectUnits(nil)
    WaitSeconds(0.5)
    check("nothing selected: no Auto button", orders.ReforgedAutoOverchargeButton() == nil, true)
    SelectUnits({ cdr })
    WaitSeconds(0.8)
    button = orders.ReforgedAutoOverchargeButton()
    check("selected again: the button, pressed", button ~= nil and button:IsChecked(), true)

    button:OnClick({ Left = true })
    waited = 0
    while AutoOC.IsOn(cdr) and waited < 5 do WaitSeconds(0.1); waited = waited + 0.1 end
    WaitSeconds(0.3)
    check("a second click: the order asked for off", AutoOC.Sent, false)
    check("the simulation says it is off", AutoOC.IsOn(cdr), false)
    button = orders.ReforgedAutoOverchargeButton()
    check("the button shows released", button ~= nil and button:IsChecked(), false)

    -- units without the weapon get no button, and a click's order reaches only units that have it
    local ebp = string.sub(cdr:GetBlueprint().BlueprintId, 1, 2) .. 'l0105'
    SimCallback({ Func = 'TestSpawn', Args = { bp = ebp, army = 1, x = cdr:GetPosition()[1] + 8, z = cdr:GetPosition()[3] + 8, count = 1 } }, false)
    WaitSeconds(3)
    UISelectionByCategory("ENGINEER", false, false, false, false)
    local engineers = {}
    for _, u in GetSelectedUnits() or {} do
        if not u:IsInCategory('COMMAND') and not u:IsInCategory('SUBCOMMANDER') then table.insert(engineers, u) end
    end
    SelectUnits(nil)
    if engineers[1] then
        check("an engineer has no automatic weapon", AutoOC.Capable(engineers[1]), false)
        SelectUnits({ engineers[1] })
        WaitSeconds(0.8)
        check("an engineer selected: no Auto button", orders.ReforgedAutoOverchargeButton() == nil, true)
        SelectUnits({ cdr, engineers[1] })
        WaitSeconds(0.8)
        check("the commander and an engineer: the button", orders.ReforgedAutoOverchargeButton() ~= nil, true)
        check("it counts only the commander", table.getn(AutoOC.CapableOf({ cdr, engineers[1] })), 1)
    else
        LOG("TEST note: no engineer on the map")
    end
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
