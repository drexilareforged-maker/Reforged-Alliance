-- (TODO 348, 2027-01-01) Build Bar Rows: the build icons in up to three rows while they do not fit in one. Run with -Callbacks and -Prefs "reforged_ui_scale = 1.75" at a size where they do not fit
-- (r112/rows348.sh). SHOT348 (in front of this file): pictures for the eye (a folder and a name). Last line "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function Shot(name) if rawget(_G, 'SHOT348') then WaitSeconds(0.7) moho64ui_CaptureForTests(SHOT348 .. name .. '.png') WaitSeconds(0.4) end end
ForkThread(function()
    WaitSeconds(5)
    local C = import('/lua/ui/game/construction.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    local p = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(p, nil, 200)
    for i, id in { 'ueb0301', 'uel0309' } do SimCallback({ Func = 'TestSpawn', Args = { bp = id, army = GetFocusArmy(), x = p[1] + 14 * i, z = p[3] + 12, count = 1 } }, false) end
    WaitSeconds(2)
    local K = C.controls
    local T = import('/moho64ui/reforged/targetmenu/main.lua')
    local g = K.choices
    local function Shown() local n = 0 for _, i in g.Items do if not i:IsHidden() then n = n + 1 end end return n end
    local function Rows() local seen, n = {}, 0 for _, i in g.Items do local t = math.floor(i.Top() + 0.5) if not i:IsHidden() and not seen[t] then seen[t] = true n = n + 1 end end return n end
    local function Set(n) Prefs.SetOption('reforged_build_rows', n) C.ReforgedRowsAgain() WaitSeconds(0.3) end
    local function Inside()
        for _, i in g.Items do if not i:IsHidden() and (i.Left() < g.Left() - 1 or i.Right() > g.Right() + 1 or i.Top() < g.Top() - 1 or i.Bottom() > g.Bottom() + 1) then return false end end
        return true
    end
    local function Apart()   -- no two icons over each other, none over the queue or a tab
        for a, i in g.Items do
            for b, j in g.Items do
                if a < b and i.Left() < j.Right() - 0.5 and j.Left() < i.Right() - 0.5 and i.Top() < j.Bottom() - 0.5 and j.Top() < i.Bottom() - 0.5 then return 'icons ' .. a .. ' and ' .. b end
            end
            local h = T.Head and T.Head()
            if h and not h:IsHidden() and i.Left() < h.Right() and h.Left() < i.Right() and i.Top() < h.Bottom() and h.Top() < i.Bottom() then return 'icon ' .. a .. ' under the target label' end
            if i.Bottom() > K.secondaryChoices.Top() + 0.5 then return 'icon ' .. a .. ' over the queue' end
            for _, t in K.tabs do if i.Left() < t.Right() - 0.5 and t.Left() < i.Right() - 0.5 and i.Top() < t.Bottom() - 4 and t.Top() < i.Bottom() - 0.5 then return 'icon ' .. a .. ' over a tab' end end
        end
        return 'free'
    end
    SelectUnits({ cdr }) WaitSeconds(1)
    local all, one = table.getn(g.DisplayData), Shown()
    local top, tab = g.Top(), nil
    for _, t in K.tabs do tab = tab or t.Top() end
    LOG('TEST note: ' .. all .. ' build icons, ' .. one .. ' fit in one row; frame ' .. GetFrame(0).Width() .. ' x ' .. GetFrame(0).Height())
    check("at first one row, as the original", Rows(), 1)
    Shot('1')
    if vanilla then
        Prefs.SetOption('reforged_build_rows', 3) g:CalcVisible() WaitSeconds(0.3)
        check("Vanilla: one row whatever the option says", Rows(), 1)
        LOG("TEST done: " .. failed .. " failed") ExitApplication() return
    end
    for n = 2, 3 do
        Set(n)
        local want = math.min(n, math.ceil(all / one))
        check(n .. " rows: so many rows show", Rows(), want)
        if all > one then check(n .. " rows: more icons than before", Shown() > one, true) end
        check(n .. " rows: the last row ends where the one row did", math.abs(g.Bottom() - top - 50) < 1, true)
        check(n .. " rows: every icon inside", Inside(), true)
        check(n .. " rows: nothing over anything", Apart(), 'free')
        local last = g.Items[table.getn(g.Items)]
        local x, y = last.Left() + last.Width() / 2, last.Top() + last.Height() / 2
        local id = last.Data.id
        moho64ui_MouseMove(x, y) moho64ui_MouseButton('Left', true, x, y) moho64ui_MouseButton('Left', false, x, y) WaitSeconds(0.3)
        local mode = import('/lua/ui/game/commandmode.lua').GetCommandMode()
        check(n .. " rows: a click on the last icon takes its unit", mode[2] and mode[2].name, id)
        import('/lua/ui/game/commandmode.lua').EndCommandMode(true)
        Shot(tostring(n))
    end
    -- the wheel goes to the end, a row at a time
    Set(2)
    local i2 = g.Items[2]
    local x, y = i2.Left() + 10, i2.Top() + 10
    if all > Shown() then
        for i = 1, 20 do moho64ui_MouseWheel(x, y, -1) end
        WaitSeconds(0.3)
        check("the wheel reaches the last icon", g.Items[table.getn(g.Items)].Data == g.DisplayData[all], true)
        check("... still two rows", Rows(), 2)
        for i = 1, 20 do moho64ui_MouseWheel(x, y, 1) end
        WaitSeconds(0.3)
        check("... and back", g.top, 1)
    end
    -- other selections: an engineer of tier 3, a factory, a building without anything to build, and the commander's upgrades
    UISelectionByCategory('ENGINEER * TECH3', false, false, false, false) WaitSeconds(0.8)
    LOG('TEST note: the engineer: ' .. table.getn(g.DisplayData) .. ' icons, ' .. Rows() .. ' row(s)')
    check("an engineer: nothing over anything", Apart(), 'free')
    Shot('engineer')
    UISelectionByCategory('FACTORY', false, false, false, false) WaitSeconds(0.8)
    for i = 1, 6 do IssueBlueprintCommand("UNITCOMMAND_BuildFactory", math.mod(i, 2) == 0 and 'uel0303' or 'uel0304', 1) end
    WaitSeconds(1)
    LOG('TEST note: the factory: ' .. table.getn(g.DisplayData) .. ' icons, ' .. Rows() .. ' row(s)')
    check("a factory: nothing over anything", Apart(), 'free')
    Shot('factory')
    SelectUnits({ cdr }) WaitSeconds(0.6)
    K.enhancementTab:SetCheck(true) WaitSeconds(0.6)
    check("the upgrades: nothing over anything", Apart(), 'free')
    LOG('TEST note: the upgrades: ' .. table.getn(g.DisplayData) .. ' icons, ' .. Rows() .. ' row(s)')
    Shot('upgrades')
    K.selectionTab:SetCheck(true) WaitSeconds(0.6)
    check("the selection tab: nothing over anything", Apart(), 'free')
    Shot('selection')
    K.constructionTab:SetCheck(true) WaitSeconds(0.6)
    SelectUnits(nil) WaitSeconds(0.5)
    local hidden = true
    for _, part in (K.ReforgedRowsPanel or { parts = {} }).parts do for _, b in part do if not b:IsHidden() then hidden = false end end end
    check("nothing selected: no panel stays", hidden, true)
    SelectUnits({ cdr }) WaitSeconds(0.6)
    -- back to one: as it was
    Set(1)
    check("back to one row: so many icons as at first", Shown(), one)
    check("... at the same place", g.Top(), top)
    local t1
    for _, t in K.tabs do t1 = t1 or t.Top() end
    check("... the tabs too", t1, tab)
    Shot('back')
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
