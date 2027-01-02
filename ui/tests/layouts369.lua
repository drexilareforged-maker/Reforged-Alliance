-- (TODO 369, test only) the three layouts: each picture with a builder, a factory with a queue, a unit under the mouse
ForkThread(function()
    WaitSeconds(3)
    local o = SessionGetScenarioInfo().Options or {}
    local UIUtil = import('/lua/ui/uiutil.lua')
    local Rows = tonumber(o.Rows)
    if Rows then import('/lua/user/prefs.lua').SetOption('reforged_build_rows', Rows) end
    local function check(what, good, got) if good then LOG("TEST ok   " .. what) else LOG("TEST FAIL " .. what .. " got " .. tostring(got)) end end
    local function shot(name) moho64ui_CaptureForTests(o.RIPictures .. "-" .. name .. ".png") WaitSeconds(0.4) end
    local home = GetArmyAvatars()[1]:GetPosition()
    local fac = ({ 'e', 'a', 'r', 's' })[GetArmiesTable().armiesTable[1].faction + 1]
    local pre = fac == 's' and 'xs' or 'u' .. fac
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = pre .. 'l0105', x = home[1] + 6, z = home[3] + 6, count = 3 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = pre .. 'b0101', x = home[1] - 8, z = home[3] + 8, count = 1 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = pre .. 'b1103', x = home[1] + 12, z = home[3] - 8, count = 2 } })
    WaitSeconds(2)
    local con, ord, mfd = import('/lua/ui/game/construction.lua').controls, import('/lua/ui/game/orders.lua').controls, import('/lua/ui/game/multifunction.lua').controls
    local function over(a, b) return a.Left() < b.Right() - 1 and b.Left() < a.Right() - 1 and a.Top() < b.Bottom() - 1 and b.Top() < a.Bottom() - 1 end
    local function rect(c) return math.floor(c.Left()) .. ',' .. math.floor(c.Top()) .. ' ' .. math.floor(c.Right()) .. ',' .. math.floor(c.Bottom()) end
    local function inside(c) local f = GetFrame(0) return c.Left() >= -1 and c.Top() >= -1 and c.Right() <= f.Width() + 12 and c.Bottom() <= f.Height() + 12 end
    moho64ui_MouseMove(900, 500)
    for i, want in { 'bottom', 'left', 'right', 'bottom', 'right', 'left', 'bottom' } do
        if i > 1 then ConExecute(i > 4 and 'UI_RotateLayout -' or 'UI_RotateLayout +') WaitSeconds(0.6) end
        check(i .. ' layout ' .. want, UIUtil.currentLayout == want, UIUtil.currentLayout)
        SelectUnits(GetArmyAvatars()) WaitSeconds(0.6)
        check(i .. ' build panel shows', not con.constructionGroup:IsHidden() and inside(con.constructionGroup) and con.choices.Items[3] and not con.choices.Items[3]:IsHidden(), rect(con.constructionGroup))
        check(i .. ' orders show', not ord.bg:IsHidden() and inside(ord.bg), rect(ord.bg))
        check(i .. ' orders clear of build panel', not over(ord.bg, con.minBG) and not over(ord.bg, con.maxBG), rect(ord.bg) .. ' / ' .. rect(con.minBG))
        check(i .. ' orders clear of pings', not over(ord.bg, mfd.bg), rect(ord.bg) .. ' / ' .. rect(mfd.bg))
        local eco = import('/moho64ui/reforged/hud.lua').EconomyPanel()
        if eco and not eco:IsHidden() and (want ~= 'bottom' or o.Look == '1') then check(i .. ' extractor line clear of pings', not over(eco.back, mfd.bg), rect(eco.back) .. ' / ' .. rect(mfd.bg)) end
        if i <= 3 then
            shot(want .. '-acu')
            local b = con.choices.Items[2] moho64ui_MouseMove(b.Left() + 20, b.Top() + 20) WaitSeconds(0.9) shot(want .. '-detail')
            moho64ui_MouseMove(900, 500) WaitSeconds(0.3)
            UISelectionByCategory('FACTORY', false, true, false, false) WaitSeconds(0.5)
            for k = 1, 2 do local b = con.choices.Items[k] moho64ui_MouseMove(b.Left() + 20, b.Top() + 20) WaitSeconds(0.1)
                moho64ui_MouseButton('Left', true, b.Left() + 20, b.Top() + 20, '') moho64ui_MouseButton('Left', false, b.Left() + 20, b.Top() + 20, '') WaitSeconds(0.3) end
            local p = import('/lua/ui/game/worldview.lua').viewLeft:Project(home) moho64ui_MouseMove((p[1] or p.x) - 3, p[2] or p.y) WaitSeconds(0.1) moho64ui_MouseMove(p[1] or p.x, p[2] or p.y)
            WaitSeconds(1) check(i .. ' the queue', table.getn(con.secondaryChoices.Items) >= 1, 0) shot(want .. '-fac')
            moho64ui_MouseMove(900, 500)
            SelectUnits(nil)
        end
    end
    -- the keys themselves (317 Up, 319 Down)
    for _, k in { { 317, 'left' }, { 317, 'right' }, { 319, 'left' }, { 319, 'bottom' } } do
        moho64ui_Key(k[1], 'Alt', '', k[1] == 317 and 38 or 40) WaitSeconds(0.6)
        check('Alt and key ' .. k[1] .. ' gives ' .. k[2], UIUtil.currentLayout == k[2], UIUtil.currentLayout)
    end
    LOG("TEST done")
end)
