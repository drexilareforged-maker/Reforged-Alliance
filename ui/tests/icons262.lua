-- (ours, 2026-12-29; TODO 262) the icons of one scene for a comparison of screen sizes: the map's symbols from far out, the minimap,
-- the economy panel, the build menu and the orders of an engineer, one picture of the window at each Interface Scale.
-- Options: P262 the pictures' path and first part, S262 the scales ("1,1.5"). Needs the runner's -Callbacks (TestSpawn).
ForkThread(function()
    local failed = 0
    WaitSeconds(4)
    local o = SessionGetScenarioInfo().Options
    local home = GetArmyAvatars()[1]:GetPosition()
    local x, z = home[1] - 42, home[3] + 43
    for i, bp in { 'uel0201', 'uel0202', 'uel0303', 'uel0105', 'ueb2101', 'uea0102', 'ueb1103' } do
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = x + (i - 4) * 20, z = z + (i - 4) * 20, count = 1 } })
    end
    WaitSeconds(2)
    UISelectionByCategory('ENGINEER', false, false, false, false)
    local list = {}
    for _, u in GetSelectedUnits() or {} do if u:GetBlueprint().BlueprintId == 'uel0105' then table.insert(list, u) end end
    SelectUnits(list)
    WaitSeconds(1)
    local function size(name, c)
        if c then LOG(string.format('TEST note: %s %.2f x %.2f at %.2f,%.2f', name, c.Width(), c.Height(), c.Left(), c.Top())) end
    end
    for s in string.gfind(o.S262 or '1', '[^,]+') do
        moho64ui_SetInterfaceScale(tonumber(s)) WaitSeconds(1.5)
        GetCamera('WorldCamera'):SnapTo({ x, home[2], z }, { 0.785, 1.5, 0 }, 260) WaitSeconds(1)
        local d = moho64ui_DeviceState()
        LOG(string.format('TEST note: scale %s frame %dx%d picture %sx%s iconPixel %s drawn %s', s, GetFrame(0):Width(), GetFrame(0):Height(),
            tostring(d.stats and d.stats.width), tostring(d.stats and d.stats.height), tostring(d.world.iconPixel), tostring(d.world.iconsDrawn)))
        -- the world's picture is as large as the window, not the product of the cut-off frame size (2559 at 2560 and 150%)
        for _, c in { { 'width', GetFrame(0):Width() }, { 'height', GetFrame(0):Height() } } do
            local want = math.floor(c[2] * tonumber(s) + 0.5)
            if d.stats and d.stats[c[1]] == want then LOG('TEST ok   ' .. s .. ' ' .. c[1] .. ' ' .. want)
            else failed = failed + 1 LOG('TEST FAIL ' .. s .. ' ' .. c[1] .. ': got ' .. tostring(d.stats and d.stats[c[1]]) .. ', want ' .. want) end
        end
        pcall(function()
            local e = import('/lua/ui/game/economy.lua').GUI
            size('mass icon', e.mass.icon) size('energy icon', e.energy.icon)
        end)
        moho64ui_CaptureForTests(string.format('%s_%s.png', o.P262, s)) WaitSeconds(0.7)
    end
    LOG('TEST done: ' .. failed .. ' failed')
end)
