-- (TODO 346, a player's wish of 2027-01-01) the mouse wheel over the build icons and over the queue: it moves through them while not all fit, and the map stays as it is; with all in
-- view, with the option off or in a Vanilla game it zooms the map. Run with -Callbacks, -Size 1280x720 and -Prefs "reforged_ui_scale = 1.75" (r112/t.sh).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(5)
    local C = import('/lua/ui/game/construction.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cam = GetCamera('WorldCamera')
    local cdr = GetArmyAvatars()[1]
    local p = cdr:GetPosition()
    cam:SnapTo(p, nil, 200)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb0101', army = GetFocusArmy(), x = p[1] + 20, z = p[3] + 12, count = 1 } }, false)
    WaitSeconds(2)
    local function Grid(name) return C.controls[name] end
    local function Shown(g) local n = 0 for _, i in g.Items do if not i:IsHidden() then n = n + 1 end end return n end
    -- (what lies under a place: a gap between the kinds is narrower than an icon, so after a notch it need not be the same item)
    local function Under(g, x, y) for _, i in g.Items do if not i:IsHidden() and i.Data and i.Data.id and x >= i.Left() and x < i.Right() and y >= i.Top() and y < i.Bottom() then return i.Data.id end end end
    local function Mid(c) return c.Left() + c.Width() / 2, c.Top() + c.Height() / 2 end
    local function Turn(x, y, n) moho64ui_MouseMove(x, y); moho64ui_MouseWheel(x, y, n); WaitSeconds(0.2) end
    SelectUnits({ cdr })
    WaitSeconds(1)
    local g = Grid('choices')
    local all, shown = table.getn(g.DisplayData), Shown(g)
    LOG('TEST note: ' .. all .. ' build icons, ' .. shown .. ' fit; ' .. (vanilla and 'Vanilla' or 'Reforged'))
    check("not all the build icons fit", all > shown, true)
    local x, y = Mid(g.Items[2])
    local zoom = cam:GetTargetZoom()
    local first = Under(g, x, y)
    Turn(x, y, -1)
    if vanilla then
        check("Vanilla: the icons stay", g.top, 1)
        check("Vanilla: the map zooms", cam:GetTargetZoom() ~= zoom, true)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end
    local step = math.max(1, math.floor(shown / 3))
    check("a notch towards you: a third of the row on", g.top, 1 + step)
    check("another unit is under the pointer", first ~= nil and Under(g, x, y) ~= first, true)
    local D = import('/lua/ui/game/unitviewdetail.lua')
    check("its panel shows", D.View and not D.View:IsHidden(), true)
    for i = 1, 40 do moho64ui_MouseWheel(x, y, -1) end
    WaitSeconds(0.3)
    local last = g.Items[Shown(g)]
    check("many notches: the last icon is there", last.Data == g.DisplayData[table.getn(g.DisplayData)], true)
    check("... and the map has not zoomed", cam:GetTargetZoom(), zoom)
    for i = 1, 40 do moho64ui_MouseWheel(x, y, 1) end
    WaitSeconds(0.3)
    check("back to the first", g.top, 1)
    check("... the map as it was", cam:GetTargetZoom(), zoom)
    -- an arrow at the end of the row
    local ax, ay = Mid(C.controls.scrollMax)
    Turn(ax, ay, -1)
    check("over the arrow: the same", g.top, 1 + step)
    Turn(ax, ay, 1)
    -- a click on an icon after the wheel builds what it shows
    Turn(x, y, -1)
    local want = Under(g, x, y)
    moho64ui_MouseButton('Left', true, x, y); moho64ui_MouseButton('Left', false, x, y)
    WaitSeconds(0.3)
    local mode = import('/lua/ui/game/commandmode.lua').GetCommandMode()
    check("a click takes the unit it shows now", want ~= nil and mode[2] and mode[2].name, want or 'an icon')
    import('/lua/ui/game/commandmode.lua').EndCommandMode(true)
    -- the option off: the map's
    Prefs.SetOption('reforged_wheel_build_bar', 0)
    local top = g.top
    zoom = cam:GetTargetZoom()
    Turn(x, y, 1)
    check("the option off: the icons stay", g.top, top)
    check("... and the map zooms", cam:GetTargetZoom() ~= zoom, true)
    Prefs.SetOption('reforged_wheel_build_bar', 1)
    -- the queue of a factory: many different entries
    UISelectionByCategory('FACTORY', false, false, false, false)
    WaitSeconds(1)
    local f = GetSelectedUnits()
    for i = 1, 14 do IssueBlueprintCommand("UNITCOMMAND_BuildFactory", math.mod(i, 2) == 0 and 'uel0201' or 'uel0106', 1) end
    WaitSeconds(2)
    SelectUnits(nil); WaitSeconds(0.3); SelectUnits(f); WaitSeconds(1)
    local q = Grid('secondaryChoices')
    local nq, sq = table.getn(q.DisplayData or {}), Shown(q)
    LOG('TEST note: ' .. nq .. ' entries in the queue, ' .. sq .. ' fit')
    check("not the whole queue fits", nq > sq, true)
    local qx, qy = Mid(q.Items[1])
    zoom = cam:GetTargetZoom()
    Turn(qx, qy, -1)
    check("over the queue: the queue moves", q.top > 1, true)
    check("... the build icons do not", Grid('choices').top, 1)
    check("... and the map does not zoom", cam:GetTargetZoom(), zoom)
    -- a row that fits: the map's
    SelectUnits({ cdr }); WaitSeconds(0.5)
    g = Grid('choices')
    local kept = g.DisplayData
    g.DisplayData = { kept[1], kept[2] }; g.top = 1; g:CalcVisible()
    zoom = cam:GetTargetZoom()
    x, y = Mid(g.Items[1])
    Turn(x, y, 1)
    check("all in view: the map zooms, as before", cam:GetTargetZoom() ~= zoom, true)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
