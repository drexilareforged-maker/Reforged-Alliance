-- ui8sacu (2026-12-19, J12 / A11): upgrades for several support commanders (and commanders) at once. Reforged: with five support
-- commanders selected (a plain one, three presets of the same faction, a Cybran one) the upgrade tab is open although the game
-- opens it for one unit only; the selection is arranged so the biggest group of one kind comes first; each icon counts the units
-- that will start the upgrade and the ones that have it; one click on Shield orders it for the plain one alone (the heavy one has
-- it, the bubble one has it and more, the intel one holds another upgrade in the slot, the Cybran has no such upgrade), and the
-- simulation really starts it for that one only; a second click orders nothing more; two commanders: the tab is open too. A
-- Vanilla game: the tab stays shut, no counts, no orders. Run as tools/reforged_tests.ps1's game (three armies, cheats on,
-- TestSpawn) with ui/tests/ui8sacu_group_sim.lua as the sim test file (SacuCheck), once as it is and once with ReforgedMode =
-- 'vanilla'; headless is enough, "-Window" for the labels. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is
-- "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
local function pick(set)
    local out = {}
    for _, u in ours('ALLUNITS') do
        if set[string.lower(u:GetBlueprint().BlueprintId)] then table.insert(out, u) end
    end
    return out
end
local function queueLen(u) return table.getn(u:GetCommandQueue() or {}) end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local E = import('/moho64ui/reforged/enhance.lua')
    local C = import('/lua/ui/game/construction.lua')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local function spawn(bp, i)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = home[1] + 6 + 3 * i, z = home[3] + 12, count = 1 } }, false)
    end
    SimCallback({ Func = 'TestResources', Args = { army = 1, seconds = 300, mass = 200, energy = 4000 } }, false)
    -- the five (Vanilla has no presets: the plain one, the Cybran and two more plain ones)
    local bps = vanilla and { 'uel0301', 'uel0301', 'uel0301', 'url0301' }
        or { 'uel0301', 'uel0301_rf_heavy', 'uel0301_rf_bubble', 'uel0301_rf_intel', 'url0301' }
    for i, bp in bps do spawn(bp, i) end
    WaitSeconds(4)
    local set = {}
    for _, bp in bps do set[bp] = true end
    local sel = pick(set)
    check("the support commanders made", table.getn(sel), table.getn(bps))
    SelectUnits(sel)
    WaitSeconds(1)

    if vanilla then
        check("Vanilla: the upgrade tab stays shut for several units", C.controls.enhancementTab:IsDisabled(), true)
        check("Vanilla: our click is not taken (the game's own handles it)", E.Click({ id = 'Shield', type = 'enhancement' }, {}, sel), false)
        local grew = 0
        for _, u in sel do grew = grew + table.getn(u:GetCommandQueue() or {}) end
        check("Vanilla: no unit was given an order", grew, 0)
        C.controls.enhancementTab:SetCheck(true)
        WaitSeconds(0.3)
        local marked = 0
        for _, d in C.controls.choices.DisplayData or {} do
            if d.ReforgedGroup then marked = marked + 1 end
        end
        check("Vanilla: no icon carries a group count", marked, 0)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- the arrangement: the Cybran first in the list, then the first of the biggest group (a preset counts as its plain unit)
    local byBp = {}
    for _, u in sel do byBp[string.lower(u:GetBlueprint().BlueprintId)] = u end
    local list = { byBp['url0301'], byBp['uel0301'], byBp['uel0301_rf_heavy'], byBp['uel0301_rf_bubble'], byBp['uel0301_rf_intel'] }
    local arranged = E.Arrange(list)
    check("the arrangement puts a UEF one first (4 of 5 are UEF kind)", string.lower(arranged[1]:GetBlueprint().BlueprintId), 'uel0301')
    check("and keeps all five", table.getn(arranged), 5)
    check("the list given is not changed", list[1] == byBp['url0301'], true)
    check("a list that starts right is returned as it is", E.Arrange(arranged) == arranged, true)

    -- the tab
    check("the upgrade tab is open with five selected", C.controls.enhancementTab:IsDisabled(), false)
    C.controls.enhancementTab:SetCheck(true)
    WaitSeconds(0.3)
    local back = C.GetTabByID('Back')
    if back then back:SetCheck(true) end
    WaitSeconds(0.3)
    local function item(id)
        for _, d in C.controls.choices.DisplayData or {} do
            if d.type == 'enhancement' and d.id == id then return d end
        end
    end
    local shield, field = item('Shield'), item('ShieldGeneratorField')
    check("the Shield icon is listed", shield ~= nil, true)
    check("the Shield Generator Field icon is listed", field ~= nil, true)
    local g = shield and shield.ReforgedGroup
    check("Shield: counted for the group", g ~= nil, true)
    if g then
        check("Shield: one will start it (the plain one)", g.take, 1)
        check("Shield: two have it (the heavy one; the bubble one has it and more)", g.have, 2)
        check("Shield: two are left out (another upgrade in the slot; a Cybran)", g.skip, 2)
        check("Shield: of five", g.total, 5)
    end
    local f = field and field.ReforgedGroup
    if f then
        check("Field: two will start it (the plain one, the heavy one: its step first)", f.take, 2)
        check("Field: one has it", f.have, 1)
    end
    check("Shield is not disabled", shield and shield.Disabled, false)
    -- the RU/EN words on the icon
    local control = nil
    for _, c in C.controls.choices.Items or {} do
        if c.Data and c.Data.id == 'Shield' then control = c end
    end
    if control then
        check("the icon's mark: x1", control.ReforgedGroupTake and control.ReforgedGroupTake:GetText(), 'x1')
        check("the icon's mark: has 2", control.ReforgedGroupHave and control.ReforgedGroupHave:GetText(), 'has 2')
    else
        LOG("TEST note: the icon's control was not found (the grid's Items)")
    end

    -- one click
    local before = {}
    for _, u in sel do before[u:GetEntityId()] = queueLen(u) end
    if control then C.OnClickHandler(control, {}) else E.Click(shield, {}, GetSelectedUnits()) end
    WaitSeconds(0.3)
    local lg = E.Last and E.Last.group
    check("the click's tally: started 1, had 2, skipped 2", lg and (lg.take .. ' ' .. lg.have .. ' ' .. lg.skip), '1 2 2')
    local plain = byBp['uel0301']
    check("the plain one has an upgrade order", queueLen(plain), before[plain:GetEntityId()] + 1)
    for _, bp in { 'uel0301_rf_heavy', 'uel0301_rf_bubble', 'uel0301_rf_intel', 'url0301' } do
        local u = byBp[bp]
        check(bp .. " has no new order", queueLen(u), before[u:GetEntityId()])
    end
    WaitSeconds(3)
    SimCallback({ Func = 'SacuCheck', Args = { army = 1, expect = {
        { bp = 'uel0301', enhancing = true, queue = 1 },
        { bp = 'uel0301_rf_heavy', enhancing = false, queue = 0 },
        { bp = 'uel0301_rf_bubble', enhancing = false, queue = 0 },
        { bp = 'uel0301_rf_intel', enhancing = false, queue = 0 },
        { bp = 'url0301', enhancing = false, queue = 0 },
    } } }, false)
    WaitSeconds(1)

    -- a second click on the same upgrade orders nothing more
    SelectUnits(sel)
    WaitSeconds(0.5)
    local plainQueue = queueLen(plain)
    E.Click(shield, {}, GetSelectedUnits())
    WaitSeconds(0.3)
    lg = E.Last and E.Last.group
    check("a second click: started 0, had 3, skipped 2", lg and (lg.take .. ' ' .. lg.have .. ' ' .. lg.skip), '0 3 2')
    check("and the plain one's queue is as it was", queueLen(plain), plainQueue)

    -- the tab's icons now count the plain one among those that have it
    C.controls.enhancementTab:SetCheck(true)
    WaitSeconds(0.3)
    shield = item('Shield')
    g = shield and shield.ReforgedGroup
    check("Shield now: nobody left to start it, three have it", g and (g.take .. ' ' .. g.have), '0 3')
    check("Shield now shows as taken", shield and shield.Selected, true)

    -- two units that both take the next step: each gets its own steps (the plain one has Shield queued, the heavy one fitted)
    local heavy = byBp['uel0301_rf_heavy']
    SelectUnits({ plain, heavy })
    WaitSeconds(0.7)
    C.controls.enhancementTab:SetCheck(true)
    WaitSeconds(0.3)
    field = item('ShieldGeneratorField')
    g = field and field.ReforgedGroup
    check("two selected: both will start the Field", g and (g.take .. ' ' .. g.have), '2 0')
    E.Click(field, {}, GetSelectedUnits())
    WaitSeconds(0.3)
    lg = E.Last and E.Last.group
    check("the click: started 2", lg and lg.take, 2)
    check("the plain one now holds Shield and the Field", queueLen(plain), 2)
    check("the heavy one holds the Field alone", queueLen(heavy), 1)
    WaitSeconds(3)
    SimCallback({ Func = 'SacuCheck', Args = { army = 1, expect = {
        { bp = 'uel0301', enhancing = true, queue = 2 },
        { bp = 'uel0301_rf_heavy', enhancing = true, queue = 1 },
    } } }, false)
    WaitSeconds(1)

    -- the commanders: two of them (the player's own and a second one)
    SelectUnits(nil)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0001', army = 1, x = home[1] - 12, z = home[3] + 12, count = 1 } }, false)
    WaitSeconds(2)
    local two = pick({ uel0001 = true })
    check("two commanders", table.getn(two), 2)
    SelectUnits(two)
    WaitSeconds(0.7)
    check("the upgrade tab is open for two commanders", C.controls.enhancementTab:IsDisabled(), false)
    C.controls.enhancementTab:SetCheck(true)
    WaitSeconds(0.3)
    local tab = C.GetTabByID('LCH')
    if tab then tab:SetCheck(true) end
    WaitSeconds(0.3)
    local adv = item('AdvancedEngineering')
    check("the commanders' Advanced Engineering is listed", adv ~= nil, true)
    check("both will start it", adv and adv.ReforgedGroup and adv.ReforgedGroup.take, 2)
    E.Click(adv, {}, GetSelectedUnits())
    WaitSeconds(0.3)
    lg = E.Last and E.Last.group
    check("the click: started 2", lg and lg.take, 2)
    for i, u in two do check("commander " .. i .. " has the upgrade order", queueLen(u) >= 1, true) end

    -- one unit: the game's own way (no counts, the question for a taken slot is the game's)
    SelectUnits({ plain })
    WaitSeconds(0.7)
    check("one support commander: the tab is open (as the game has it)", C.controls.enhancementTab:IsDisabled(), false)
    E.Click(item('Shield') or shield, {}, GetSelectedUnits())
    check("one unit: no group tally", E.Last and E.Last.group, nil)

    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
