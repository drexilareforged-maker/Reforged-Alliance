-- (TODO 214) points 1, 5, 6: the name at the start, the spawn window's Tech Level lists, the target priority menu after a new selection
ForkThread(function()
    local failed = 0
    local function check(what, got, want) if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end end
    local function shot(n) moho64ui_CaptureForTests("D:/sc64-build/round105/h/panels/out/" .. n .. ".bmp") WaitSeconds(0.5) end
    WaitSeconds(4)
    -- 1: the names
    local RS = import('/moho64ui/reforged/revealstarts.lua')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, { 3.1415927, 1.2, 0 }, 60) WaitSeconds(1)
    LOG("TEST note: starts " .. table.getn(RS.Starts()) .. ", labels " .. RS.Labels() .. ", own custom name " .. tostring(cdr:GetCustomName()) .. ", time " .. GetGameTimeSeconds())
    check("start names: shown", RS.Shown(), true)
    check("start names: one for every army but the player's own", RS.Labels(), table.getn(RS.Starts()) - 1)
    check("the commander's own name is there", cdr:GetCustomName() ~= nil, true)
    shot('names')
    -- 5: the spawn window
    local F = import('/lua/ui/dialogs/createunitfilters.lua').Filters
    local tech
    for _, f in F do if f.key == 'tech' then tech = f end end
    local cats = { t1 = 'TECH1', t2 = 'TECH2', t3 = 'TECH3', t4 = 'EXPERIMENTAL' }
    local ids = EntityCategoryGetUnitList(categories.ALLUNITS) table.sort(ids)
    local bad, none, all = {}, {}, 0
    for _, id in ids do
        all = all + 1
        local is, has = '', ''
        for _, c in tech.choices do
            if c.sortFunc(id) then is = is .. c.key end
            if EntityCategoryContains(categories[cats[c.key]], id) then has = has .. c.key end
        end
        if has == '' and is ~= '' then table.insert(none, id .. ':' .. is)
        elseif is ~= has then table.insert(bad, id .. ':' .. (is == '' and '-' or is) .. '>' .. has) end
    end
    LOG("TEST note: units " .. all .. ", wrong level " .. table.getn(bad) .. ", in a list without having a level " .. table.getn(none))
    for i = 1, table.getn(bad), 40 do local p = {} for k = i, math.min(i + 39, table.getn(bad)) do table.insert(p, bad[k]) end LOG("TEST wrong: " .. table.concat(p, ' ')) end
    for i = 1, table.getn(none), 40 do local p = {} for k = i, math.min(i + 39, table.getn(none)) do table.insert(p, none[k]) end LOG("TEST nolevel: " .. table.concat(p, ' ')) end
    check("spawn window: units under a wrong level", table.getn(bad), 0)
    local M = import('/lua/ui/dialogs/createunit.lua')
    M.CreateDialog(300, 80) WaitSeconds(0.5)
    local d = M.ReforgedDialogForTests()
    local G = rawget(M, 'filterGroups')
    LOG("TEST note: window " .. tostring(d and true) .. ", groups " .. tostring(G and table.getn(G)))
    if G then
        local function pick(g, key) for _, i in G[g].items do if i.filterKey == key then i:SetCheck(true) end end G[g].check:SetCheck(true) end
        pick(2, 'uef') pick(5, 't3') M.RefreshList() WaitSeconds(0.5)
        local s, wrong = {}, 0
        for _, l in d.unitEntries do if not l:IsHidden() then table.insert(s, l.unitID) if not EntityCategoryContains(categories.TECH3, l.unitID) then wrong = wrong + 1 end end end
        LOG("TEST note: UEF T3 lines: " .. table.concat(s, ' '))
        check("spawn window, UEF T3: lines that are not T3", wrong, 0)
        shot('spawn')
    end
    if d then d:Destroy() end
    -- 6: the target priority menu
    local TM = import('/moho64ui/reforged/targetmenu/main.lua')
    SimCallback({ Func = "Panels1", Args = {} }) WaitSeconds(3)
    UISelectionByCategory("MOBILE LAND TECH1 DIRECTFIRE", false, false, false, false) WaitSeconds(0.6)
    local tanks = GetSelectedUnits() or {}
    LOG("TEST note: tanks " .. table.getn(tanks))
    local function isOpen() local b = TM.MenuButton('default') return b and not IsDestroyed(b) and not b:IsHidden() and true or false end
    local function open(units) SelectUnits(units) WaitSeconds(0.6) if not isOpen() then TM.ToggleMenu() end WaitSeconds(0.6) end
    open(tanks) check("menu: stays open with the same selection", isOpen(), true)
    check('menu: a preset is given', TM.Use('Units', false) and true or false, true) WaitSeconds(1) check("menu: stays open after a preset", isOpen(), true)
    SelectUnits(nil) WaitSeconds(0.6) check("menu: closed with nothing selected", isOpen(), false)
    SelectUnits(tanks) WaitSeconds(0.6) check("menu: still closed when the unit is selected again", isOpen(), false) shot('menu')
    open(tanks) SelectUnits({ cdr }) WaitSeconds(0.6) check("menu: closed when another unit is selected", isOpen(), false)
    open({ tanks[1], tanks[2] }) SelectUnits({ tanks[1] }) WaitSeconds(0.6) check("menu: closed when a unit is taken out", isOpen(), false)
    open(tanks)
    SimCallback({ Func = "Panels1Kill", Args = {} }) WaitSeconds(2.5)
    LOG("TEST note: tanks left " .. table.getn(GetSelectedUnits() or {}))
    check("menu: stays open when a unit of the group dies", isOpen(), true)
    LOG("TEST done: " .. failed .. " failed")
end)
