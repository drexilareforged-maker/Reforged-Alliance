-- Factory queue templates (Q3-ui2, 2026-12-11; ui.md F-ui-077): the option "Factory build queue templates" (Off at first) and
-- the key action `reforged_factory_queue_template` (words, no key); with the option off nothing is saved; with it on the
-- first selected factory's queue (5 light tanks and 1 engineer) is saved as "(1)" with the first unit's icon; another
-- factory selected shows the Templates tab with it, a left click on it gives that factory 5 tanks and 1 engineer;
-- two factories at once both get it; a right click opens the template menu; rename, key (taken by another: refused) and
-- delete; the save button beside the pause button, shown for factories and hidden for the commander; an entry that is an
-- upgrade of the factory is given as an upgrade; the commander alone has no templates tab; a Vanilla game has none of it.
-- Run as the game of tools/reforged_tests.ps1 (three armies, cheats on; TestSpawn), once as it is and once with
-- ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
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
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local C = import('/lua/ui/game/construction.lua')
    local Q = import('/moho64ui/reforged/queuetemplates.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    local function spawn(bp, dx, dz)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = home[1] + dx, z = home[3] + dz, count = 1 } }, false)
    end
    local function find(bp)
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local out = {}
        for _, u in GetSelectedUnits() or {} do
            if u:GetBlueprint().BlueprintId == bp then table.insert(out, u) end
        end
        SelectUnits(nil)
        return out
    end
    local function queueOf(u)
        local q = SetCurrentFactoryForQueueDisplay(u) or {}
        local out = {}
        for _, e in q do table.insert(out, e.id .. 'x' .. e.count) end
        ClearCurrentFactoryForQueueDisplay()
        return table.concat(out, ',')
    end
    local function totals(u)
        local q = SetCurrentFactoryForQueueDisplay(u) or {}
        local sum = {}
        for _, e in q do sum[e.id] = (sum[e.id] or 0) + e.count end
        ClearCurrentFactoryForQueueDisplay()
        return (sum.ual0201 or 0) .. " tanks " .. (sum.ual0105 or 0) .. " engineers"
    end
    local rows = {}
    for _, item in import('/lua/options/options.lua').options.gameplay.items do
        if item.key and item.key ~= '' then rows[item.key] = item end
    end

    spawn('uab0101', 25, 0)
    spawn('uab0101', 25, 12)
    spawn('uab0101', 25, 24)
    WaitSeconds(4)
    local fs = find('uab0101')
    check("three land factories made", table.getn(fs), 3)
    if table.getn(fs) < 3 then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local f1, f2, f3 = fs[1], fs[2], fs[3]
    SelectUnits({ f1, f2, f3 })
    WaitSeconds(0.3)
    SetPaused({ f1, f2, f3 }, true)
    SelectUnits(nil)

    if vanilla then
        check("Vanilla: no key action", actions['reforged_factory_queue_template'], nil)
        check("Vanilla: no option row", rows.reforged_factory_queue_templates, nil)
        Prefs.SetOption('reforged_factory_queue_templates', 1)
        check("Vanilla: the feature is off even with the option set", Q.Enabled(), false)
        SelectUnits({ f1 })
        WaitSeconds(0.3)
        IssueBlueprintCommand("UNITCOMMAND_BuildFactory", 'ual0201', 3)
        WaitSeconds(0.5)
        check("Vanilla: saving does nothing", C.ReforgedSaveFactoryQueue(), false)
        check("Vanilla: nothing saved", table.getn(Q.All()), 0)
        check("Vanilla: no save button", C.controls.reforgedSaveQueue, nil)
        check("Vanilla: no templates tab", C.GetTabByID('templates'):IsDisabled(), true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    check("the key action exists (selection category, Reforged only)",
        actions['reforged_factory_queue_template'] ~= nil and actions['reforged_factory_queue_template'].category == 'selection'
        and actions['reforged_factory_queue_template'].reforgedOnly == true, true)
    check("it has its words", type(descriptions['reforged_factory_queue_template']) == 'string', true)
    check("the option row: Off at first", rows.reforged_factory_queue_templates ~= nil and rows.reforged_factory_queue_templates.default, 0)
    check("the option is off", Q.Enabled(), false)

    -- the option off: nothing is saved
    SelectUnits({ f1 })
    WaitSeconds(0.4)
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", 'ual0201', 5)
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", 'ual0105', 1)
    WaitSeconds(1)
    check("the first factory's queue", queueOf(f1), 'ual0201x5,ual0105x1')
    check("option off: the save does nothing", C.ReforgedSaveFactoryQueue(), false)
    check("option off: nothing saved", table.getn(Q.All()), 0)
    check("option off: no save button", C.controls.reforgedSaveQueue, nil)

    -- on: save it
    Prefs.SetOption('reforged_factory_queue_templates', 1)
    check("the option is on", Q.Enabled(), true)
    SelectUnits(nil)
    WaitSeconds(0.3)
    SelectUnits({ f1 })
    WaitSeconds(0.6)
    local button = C.controls.reforgedSaveQueue
    check("the save button is there and shown for a factory", button ~= nil and not button:IsHidden(), true)
    import('/moho64ui/reforged/queuetemplates.lua').Run('reforged_factory_queue_template')
    WaitSeconds(0.5)
    local saved = Q.All()
    check("one template saved", table.getn(saved), 1)
    check("named (1)", saved[1] and saved[1].name, '(1)')
    check("5 light tanks then 1 engineer", saved[1] and (saved[1].templateData[1][1] .. 'x' .. saved[1].templateData[1][2] .. ','
        .. saved[1].templateData[2][1] .. 'x' .. saved[1].templateData[2][2]), 'ual0201x5,ual0105x1')
    check("its icon is the first unit's", saved[1] and saved[1].icon, 'ual0201')
    -- the save button does the same
    button.OnClick(button, { Left = true })
    WaitSeconds(0.4)
    check("the button saves a second one, named (2)", Q.All()[2] and Q.All()[2].name, '(2)')
    Q.Remove(2)
    check("deleted again", table.getn(Q.All()), 1)

    -- another factory: the tab and a click
    SelectUnits({ f2 })
    WaitSeconds(0.8)
    check("the other factory has no queue", queueOf(f2), '')
    local tab = C.GetTabByID('templates')
    check("the Templates tab is open for the factory", tab ~= false and not tab:IsDisabled(), true)
    C.SetCurrentTechTab(5)
    WaitSeconds(0.6)
    local item = nil
    for _, b in C.controls.choices.Items or {} do
        if b and b.Data and b.Data.type == 'templates' then item = b break end
    end
    check("the template's button is in the tab", item ~= nil, true)
    if item then
        C.OnClickHandler(item, { Left = true })
        WaitSeconds(1)
        check("a left click gave the factory 5 tanks and 1 engineer", queueOf(f2), 'ual0201x5,ual0105x1')
        -- a right click: the template menu
        C.OnClickHandler(item, { Right = true })
        WaitSeconds(0.3)
        check("a right click opens the template menu", item.OptionMenu ~= nil and item.OptionMenu ~= false, true)
        if item.OptionMenu then item.OptionMenu:Destroy() item.OptionMenu = nil end
    end

    -- two factories at once
    SelectUnits({ f1, f3 })
    WaitSeconds(0.8)
    check("the third factory has no queue", queueOf(f3), '')
    Q.Apply(Q.ForBuildable({ 'ual0201', 'ual0105' })[1], { f1, f3 })
    WaitSeconds(1)
    check("two factories at once: the third got the queue", queueOf(f3), 'ual0201x5,ual0105x1')
    check("and the first has it twice over", totals(f1), "10 tanks 2 engineers")

    -- the template list: what a factory can build in full
    check("a template with a unit the factory cannot build is not offered", table.getn(Q.ForBuildable({ 'ual0201' })), 0)
    check("one it can build is", table.getn(Q.ForBuildable({ 'ual0201', 'ual0105', 'uab0101' })), 1)

    -- rename, key, delete
    Q.Add({ { id = 'ual0105', count = 2 } })
    check("a second template named (2)", Q.All()[2] and Q.All()[2].name, '(2)')
    Q.Rename(1, 'tanks')
    check("renamed", Q.All()[1].name, 'tanks')
    check("a key for the first", Q.SetKey(1, 84), true)
    check("the same key for the second is refused", Q.SetKey(2, 84), false)
    check("another key for the second", Q.SetKey(2, 85), true)
    Q.ClearKey(2)
    check("a key cleared", Q.All()[2].key, nil)
    Q.Remove(1)
    check("deleted: one left, the engineers", Q.All()[1].templateData[1][1], 'ual0105')
    Q.Remove(1)

    -- an upgrade entry is an upgrade
    SelectUnits({ f3 })
    WaitSeconds(0.4)
    local n = Q.Apply({ templateData = { { 'uab0201', 1 } } }, { f3 })
    check("an entry that upgrades the factory is given as an upgrade", Q.Last.entries[1][3], 'upgrade')
    check("one entry given", n, 1)

    -- a factory destroyed with its selection while its queue is shown: the queue strip and the save go on without an error
    SelectUnits({ f2 })
    WaitSeconds(0.8)
    check("the second factory alone: its queue is shown", queueOf(f2), "ual0201x5,ual0105x1")
    SimCallback({ Func = 'TestKill', Args = { id = f2:GetEntityId() } })
    local gone = 0
    while not IsDestroyed(f2) and gone < 120 do
        WaitSeconds(0.25)
        gone = gone + 1
    end
    check("the factory is destroyed", IsDestroyed(f2), true)
    local okE, entries = pcall(import('/moho64ui/reforged/queueorders.lua').Entries, f2)
    check("the queue entries of a destroyed factory: no error, none", okE and type(entries) == 'table' and entries[1] == nil, true)
    WaitSeconds(1)
    check("the save with a destroyed selection does nothing", C.ReforgedSaveFactoryQueue(), false)

    -- the commander alone: no tab, no button
    SelectUnits({ cdr })
    WaitSeconds(0.8)
    check("the commander alone: no queue templates tab", C.GetTabByID('templates'):IsDisabled(), true)
    check("and the save button is hidden", C.controls.reforgedSaveQueue:IsHidden(), true)
    Prefs.SetOption('reforged_factory_queue_templates', 0)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
