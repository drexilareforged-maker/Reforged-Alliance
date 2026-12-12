-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-067) The build menu's selection tab in a Reforged game: its order, the idle builders
-- and the quick deselection (/moho64ui/reforged/selecttab.lua, our hook of /lua/ui/game/construction.lua). Run by
-- work/ui3/checks/run_test_ui3.ps1 -Test selection_tab_ui3.lua -ThreeArmies -Callbacks (cheats on; TestSpawn makes the units): the
-- player's units (12 light assault bots, 2 medium tanks, 2 interceptors, 2 mass extractors, 3 engineers) are selected and
-- the game's own FormatData (our hook around it) is asked for the tab: land, air, structures, builders, each from tech 1
-- up, a gap between; with fake units, the low-fuel aircraft after the rest and the builders with nothing to do last, as
-- "idle", with the option; then a right click on a kind's button (the game's OnClickHandler): 1 unit out of the
-- selection with Shift, 5 with Ctrl, 10 with both, all of the kind with neither, and all with the option off.
-- With -Options 'ReforgedMode=vanilla': the game's own tab (no gaps, no change of the click).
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

ForkThread(function()
    WaitSeconds(6)
    local Prefs = import('/lua/user/prefs.lua')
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
    local function spawn(bp, n, dz)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = army, x = p[1] + 12, z = p[3] + dz, count = n, dx = 2 } }, false)
    end
    spawn('uel0106', 12, 12)
    spawn('uel0202', 2, 20)
    spawn('uea0102', 2, 28)
    spawn('ueb1101', 2, 36)
    spawn('uel0105', 3, 44)
    WaitSeconds(4)

    local function setOption(key, v)
        local all = Prefs.GetFromCurrentProfile('options') or {}
        all[key] = v
        Prefs.SetToCurrentProfile('options', all)
    end
    local function selectOurs()
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local list = {}
        for _, u in GetSelectedUnits() or {} do
            if u ~= cdr then table.insert(list, u) end
        end
        SelectUnits(list)
        return list
    end
    local function describe(items)
        local out = {}
        for _, e in items do
            if e.type == 'spacer' then table.insert(out, '|')
            else table.insert(out, string.upper(e.id) .. (e.idle and '*' or '') .. (e.lowFuel and '!' or '')) end
        end
        return table.concat(out, ' ')
    end

    local list = selectOurs()
    check("the helper made 21 units", table.getn(list), 21)
    WaitSeconds(1)

    -- 1. the order
    setOption('reforged_selection_idle', 0)
    local items = construction.FormatData(list, 'selection')
    local text = describe(items)
    LOG("TEST note: the tab " .. text)
    if vanilla then
        local gaps = 0
        for _, e in items do if e.type == 'spacer' then gaps = gaps + 1 end end
        check("Vanilla: the game's own tab, no gaps", gaps, 0)
        check("  one button for each kind of unit", table.getn(items), 5)
    else
        check("the tab: land, air, structures, builders; tech 1 up", text, 'UEL0106 UEL0202 | UEA0102 | UEB1101 | UEL0105')
        check("  the button of the bots has all 12", items[1] and table.getn(items[1].units), 12)
    end

    -- 2. fake units: low fuel and idle builders
    if not vanilla then
        local function fake(idle) return { IsIdle = function() return idle end } end
        local stacks = {
            { type = 'unitstack', id = 'uel0105', units = { fake(true), fake(false), fake(true) } },
            { type = 'unitstack', id = 'uea0102', units = { fake(false) }, lowFuel = true },
            { type = 'unitstack', id = 'uel0106', units = { fake(false) } },
            { type = 'unitstack', id = 'xsl0101', units = { fake(false) } },
        }
        local tab = import('/moho64ui/reforged/selecttab.lua')
        setOption('reforged_selection_idle', 0)
        check("builders mixed, the option off: one button", describe(tab.Arrange(stacks)), 'UEL0106 XSL0101 | UEL0105 | UEA0102!')
        setOption('reforged_selection_idle', 1)
        local arranged = tab.Arrange(stacks)
        check("the option on: the idle builders last, marked", describe(arranged), 'UEL0106 XSL0101 | UEL0105 | UEA0102! | UEL0105*')
        check("  2 idle", arranged[table.getn(arranged)] and table.getn(arranged[table.getn(arranged)].units), 2)
        check("  1 busy", arranged[4] and table.getn(arranged[4].units), 1)
        setOption('reforged_selection_idle', 0)
    end

    -- 3. the right click
    local function clickKind(id, modifiers)
        list = selectOurs()
        WaitSeconds(1)
        local item
        for _, e in construction.FormatData(list, 'selection') do
            if e.id == id then item = e end
        end
        modifiers.Right = true
        construction.OnClickHandler({ Data = item }, modifiers)
        WaitSeconds(0.5)
        return table.getn(GetSelectedUnits() or {})
    end
    setOption('reforged_selection_deselect', 1)
    if vanilla then
        check("Vanilla: Shift + right click takes all the bots out", clickKind('uel0106', { Shift = true }), 9)
    else
        check("Shift + right click: 1 bot out", clickKind('uel0106', { Shift = true }), 20)
        check("Ctrl + right click: 5 out", clickKind('uel0106', { Ctrl = true }), 16)
        check("Ctrl + Shift + right click: 10 out", clickKind('uel0106', { Ctrl = true, Shift = true }), 11)
        check("neither: all the bots (the game's own)", clickKind('uel0106', {}), 9)
        check("Ctrl on the 2 tanks: just them, 2 out", clickKind('uel0202', { Ctrl = true }), 19)
        setOption('reforged_selection_deselect', 0)
        check("the option off: Shift takes all the bots out", clickKind('uel0106', { Shift = true }), 9)
        setOption('reforged_selection_deselect', 1)
    end
    -- 4. the real buttons: the engineers (all idle) with the option on: a button marked "idle"
    if not vanilla then
        setOption('reforged_selection_idle', 1)
        UISelectionByCategory('ENGINEER', false, false, false, false)
        local engineers = {}
        for _, u in GetSelectedUnits() or {} do
            if u ~= cdr then table.insert(engineers, u) end
        end
        SelectUnits(engineers)
        WaitSeconds(2)
        local tab = construction.controls and construction.controls.selectionTab
        if tab then tab:SetCheck(true); WaitSeconds(1.5) end
        local marked = 0
        local choices = construction.controls and construction.controls.choices
        for _, button in (choices and choices.Items) or {} do
            if button.ReforgedIdle and button.ReforgedIdle:GetText() == 'idle' then marked = marked + 1 end
        end
        check("the engineers' button is marked idle", marked, 1)
        setOption('reforged_selection_idle', 0)
    end
    SelectUnits(nil)
    done()
end)
