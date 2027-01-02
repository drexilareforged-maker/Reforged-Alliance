-- Reforged's queued upgrades (task AQ item 2, 2026-12-11): Shift-clicks through the construction panel's click handler
-- queue a line with its missing steps first, a repeat adds nothing, a plain click while an upgrade is under way goes
-- behind it, the upgrade tab's marks, the commander works through the queue by itself, Stop empties the list, the
-- slot question (Yes: the removal first; No: nothing), an upgrade that cannot start ends at once and the next order
-- runs, and one started while paused draws nothing. In a Vanilla game the click is the game's own. Run as
-- tools/reforged_tests.ps1's game (three armies, cheats on, TestSpawn; the UEF commander), once as it is and once
-- with ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is
-- "TEST done: <n> failed".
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
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local E = import('/moho64ui/reforged/enhance.lua')
    local C = import('/lua/ui/game/construction.lua')
    local UIUtil = import('/lua/ui/uiutil.lua')
    local EC = import('/lua/enhancementcommon.lua')
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local id = cdr:GetEntityId()
    local home = cdr:GetPosition()
    local function fitted(slot) return (EC.GetEnhancements(id) or {})[slot] end
    local function orders()
        local out = {}
        for _, c in cdr:GetCommandQueue() or {} do table.insert(out, tostring(c.type)) end
        return table.concat(out, " ")
    end
    local function firstId()
        local q = cdr:GetCommandQueue() or {}
        return q[1] and tostring(q[1].ID)
    end
    local function click(upgrade, shift)
        C.OnClickHandler({ Data = { type = 'enhancement', id = upgrade } }, { Left = true, Shift = shift and true or nil })
        WaitSeconds(0.3)
    end
    local function stop()
        IssueUnitCommand({ cdr }, "UNITCOMMAND_Stop")
        WaitSeconds(0.5)
    end
    -- the build-queue strip as last shown with our upgrades ("" when the game's own shows), and how many of the
    -- strip's shown buttons are upgrades
    local function strip() return C.ReforgedStripData and E.StripText(C.ReforgedStripData) or "" end
    local function stripButtons()
        local n = 0
        for _, c in (C.controls and C.controls.secondaryChoices and C.controls.secondaryChoices.Items or {}) do
            if c.Data and c.Data.type == 'reforgedenh' and not c:IsHidden() then n = n + 1 end
        end
        return n
    end
    -- the economy for the upgrades
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ueb1301', x = home[1] - 50, z = home[3] - 40, count = 4, dx = 10 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ueb1302', x = home[1] - 50, z = home[3] - 55, count = 3, dx = 4 } })
    WaitSeconds(2)
    SelectUnits({ cdr })
    WaitSeconds(0.5)

    if vanilla then
        check("Vanilla: the click is not taken here", E.Click({ type = 'enhancement', id = 'LeftPod' }, { Shift = true }, { cdr }), false)
        click('LeftPod', true)
        check("Vanilla: the game's own click orders the upgrade", orders(), "Script")
        check("Vanilla: nothing in our list", E.QueuedText(cdr), "")
        check("Vanilla: the game's own queue strip", strip(), "")
        stop()
        SelectUnits(nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- 1. Shift and the right pod: the left pod first, by itself
    click('RightPod', true)
    check("Shift-click on the right pod: the left pod queued before it", E.QueuedText(cdr), "LeftPod RightPod")
    check("two orders", orders(), "Script Script")
    -- 2. Shift and the cannon: behind them
    click('HeavyAntiMatterCannon', true)
    check("Shift-click on the cannon: behind", E.QueuedText(cdr), "LeftPod RightPod HeavyAntiMatterCannon")
    -- 3. Shift and the right pod again: nothing more
    click('RightPod', true)
    check("the right pod again: nothing added", E.QueuedText(cdr), "LeftPod RightPod HeavyAntiMatterCannon")
    check("still three orders", orders(), "Script Script Script")
    -- 3b. the build-queue strip: the three upgrades, first to last, each a button of its own
    check("the queue strip: the upgrades in order", strip(), "U:LeftPod U:RightPod U:HeavyAntiMatterCannon")
    check("the strip's upgrade buttons", stripButtons(), 3)
    -- 3c. a power generator with Shift behind them (the game's build mode and a click): the strip shows it after the
    --     upgrades, by itself (the orders changed)
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local CM = import('/lua/ui/game/commandmode.lua')
    GetCamera("WorldCamera"):SnapTo(home, nil, 60)
    WaitSeconds(0.5)
    CM.StartCommandMode('build', { name = 'ueb1101' })
    WaitSeconds(0.3)
    local s = view:Project({ home[1] - 12, home[2], home[3] - 12 })   -- (up and to the left: at +12, +12 the click lands on the construction panel at 1280x720)
    moho64ui_MouseMove(s.x, s.y)
    WaitSeconds(0.3)
    moho64ui_MouseButton("Left", true, s.x, s.y, "Shift")
    moho64ui_MouseButton("Left", false, s.x, s.y, "Shift")
    WaitSeconds(0.3)
    CM.EndCommandMode(true)
    WaitSeconds(1)
    check("a power generator behind the upgrades", orders(), "Script Script Script BuildMobile")
    LOG("TEST note: the strip after the build: " .. strip())
    check("the queue strip shows it after them", strip(), "U:LeftPod U:RightPod U:HeavyAntiMatterCannon 1xueb1101")
    -- 4. under way: a plain click goes behind, the left pod goes on
    WaitSeconds(2)
    check("the left pod under way: busy", E.Busy(cdr), true)
    local first = firstId()
    click('AdvancedEngineering', false)
    check("a plain click while busy: behind", E.QueuedText(cdr), "LeftPod RightPod HeavyAntiMatterCannon AdvancedEngineering")
    check("the left pod's order still first", firstId(), first)
    WaitSeconds(1)
    check("the queue strip: the engineering behind the power generator", strip(), "U:LeftPod U:RightPod U:HeavyAntiMatterCannon 1xueb1101 U:AdvancedEngineering")
    -- 5. the upgrade tab's marks for the left arm: the queued engineering 4th, its next step choosable, the other
    --    left-arm upgrade ruled out by it
    local bp = cdr:GetBlueprint().Enhancements
    local items = {}
    -- (the balance table removes the UEF commander's DamageStablization in Reforged; Vanilla's game never gets here)
    check("Reforged: the UEF commander has no DamageStablization", bp.DamageStablization, nil)
    for _, name in { 'AdvancedEngineering', 'T3Engineering', 'DamageStablization' } do
        if bp[name] then table.insert(items, { type = 'enhancement', id = name, Disabled = true }) end
    end
    E.Adjust(items, cdr)
    local marks = {}
    for _, it in items do table.insert(marks, it.id .. "=" .. tostring(it.ReforgedQueued) .. "/" .. tostring(it.Disabled)) end
    check("the tab's marks", table.concat(marks, " "), "AdvancedEngineering=4/false T3Engineering=nil/false")
    -- 6. the pods fitted one after the other, by themselves
    local waited = 0
    while waited < 150 and fitted('Back') ~= 'RightPod' do
        WaitSeconds(1)
        waited = waited + 1
    end
    LOG("TEST note: both pods after " .. waited .. " s")
    check("both pods fitted in turn", fitted('Back'), 'RightPod')
    check("the queue moved on: the cannon now", E.QueuedText(cdr), "HeavyAntiMatterCannon AdvancedEngineering")
    WaitSeconds(1)
    check("the queue strip moved on too", strip(), "U:HeavyAntiMatterCannon 1xueb1101 U:AdvancedEngineering")
    -- 7. Stop: the list is empty
    stop()
    check("Stop: no orders", orders(), "")
    check("Stop: the list empty", E.QueuedText(cdr), "")
    WaitSeconds(1)
    check("Stop: the game's own queue strip again", strip(), "")
    -- 8. the slot question: the back holds the pods, the shield asked for
    local asked = nil
    local QuickDialogBefore = UIUtil.QuickDialog
    UIUtil.QuickDialog = function(parent, text, yesText, yes, noText, no)
        asked = text
        if no then no() end
        return nil
    end
    click('Shield', false)
    check("No: asked", asked ~= nil, true)
    check("No: nothing queued", orders(), "")
    UIUtil.QuickDialog = function(parent, text, yesText, yes, noText, no)
        asked = text
        if yes then yes() end
        return nil
    end
    asked = nil
    click('Shield', false)
    check("Yes: asked", asked ~= nil, true)
    -- (the removal takes a moment only: it may be done already, the back slot then empty)
    local q = E.QueuedText(cdr)
    LOG("TEST note: after Yes: " .. q .. "; the back slot: " .. tostring(fitted('Back')))
    check("Yes: the pods' removal, then the shield", q == "RightPodRemove Shield" or (q == "Shield" and fitted('Back') == nil), true)
    asked = nil
    click('ShieldGeneratorField', true)
    check("the shield's next step with Shift: not asked again (the removal is queued)", asked, nil)
    q = E.QueuedText(cdr)
    check("and queued behind", q == "RightPodRemove Shield ShieldGeneratorField" or q == "Shield ShieldGeneratorField", true)
    UIUtil.QuickDialog = QuickDialogBefore
    waited = 0
    while waited < 20 and fitted('Back') == 'RightPod' do
        WaitSeconds(0.5)
        waited = waited + 1
    end
    check("the removal done: the back slot free (or the shield under way)", fitted('Back'), nil)
    stop()
    -- 9. an upgrade that cannot start (its prerequisite missing) ends at once; the next order runs
    IssueUnitCommand({ cdr }, "UNITCOMMAND_Script", { TaskName = "EnhanceTask", Enhancement = "T3Engineering" }, true)
    IssueUnitCommand({ cdr }, "UNITCOMMAND_Script", { TaskName = "EnhanceTask", Enhancement = "LeftPod" }, false)
    check("two orders given straight", orders(), "Script Script")
    WaitSeconds(2)
    check("the one that cannot start ended: one left", orders(), "Script")
    check("nothing fitted on the left arm", fitted('LCH'), nil)
    stop()
    -- 10. started while paused: nothing drawn until unpaused
    SetPaused({ cdr }, true)
    WaitSeconds(0.3)
    IssueUnitCommand({ cdr }, "UNITCOMMAND_Script", { TaskName = "EnhanceTask", Enhancement = "LeftPod" }, true)
    WaitSeconds(2.5)
    local econ = cdr:GetEconData() or {}
    LOG(string.format("TEST note: paused: energy %s requested %s", tostring(econ.energyConsumed), tostring(econ.energyRequested)))
    check("paused: no energy drawn", (econ.energyConsumed or 0) == 0, true)
    SetPaused({ cdr }, false)
    WaitSeconds(2)
    econ = cdr:GetEconData() or {}
    LOG(string.format("TEST note: unpaused: energy %s", tostring(econ.energyConsumed)))
    check("unpaused: energy drawn", (econ.energyConsumed or 0) > 0, true)
    stop()

    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
