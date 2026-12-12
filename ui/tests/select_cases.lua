-- The mouse's selection over many cases (a player's report on ui-56, 2026-12-11: "Units often fail to be selected").
-- Exploratory: every miss is logged with where it was ("TEST miss ..."), and the checks count them per part. Cases:
-- a click on units of each size (scout, tank, siege bot, engineer, experimental), on an aircraft over land, on tanks
-- under a shield bubble and beside walls, on a factory with a unit being built in it, each on its place on the ground,
-- its middle and near its top, at four heights of the camera (the last with strategic icons); a box over a mixed group;
-- a double click; a small slip of the mouse while clicking (a press and release a few pixels apart); then the same at
-- interface scales 1.25 and 1.5 and with the strategic icons at 200%; the Options' Selection Threshold rows (part 4).
-- And a sweep of the screen for controls that take
-- the mouse over the world without showing anything. Run in a window never shown (the camera moves only in one):
-- work/bugs2/run_test.ps1 -Window -Callbacks -ThreeArmies. The last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function idOf(u) return u and u:GetBlueprint().BlueprintId or 'none' end
local function selection()
    local sel = GetSelectedUnits() or {}
    if table.getn(sel) == 0 then return 'none' end
    if table.getn(sel) == 1 then return sel[1]:GetEntityId() end
    return table.getn(sel) .. ' units'
end
local function spawn(bp, x, z, count, dx, dz)
    SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = x, z = z, count = count or 1, dx = dx or 0, dz = dz or 0 } }, false)
end
local function own(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
local function describe(c)
    if not c then return 'nil' end
    local name = c.GetName and c:GetName() or '?'
    return string.format('%s [%d,%d - %d,%d] depth %s', tostring(name), c.Left(), c.Top(), c.Right(), c.Bottom(), tostring(c.Depth and c.Depth()))
end

ForkThread(function()
    WaitSeconds(6)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cam = GetCamera('WorldCamera')
    local cdr = GetArmyAvatars() and GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local function underView(c)
        while c do
            if c == view then return true end
            c = c.GetParent and c:GetParent() or nil
        end
        return false
    end
    -- 0. the screen: what takes a click at each point of the world view (a step of 16 pixels)
    local function sweep(label)
        local seen, order = {}, {}
        local points, others = 0, 0
        for y = view.Top() + 8, view.Bottom() - 8, 16 do
            for x = view.Left() + 8, view.Right() - 8, 16 do
                points = points + 1
                local c = moho64ui_ControlAt(x, y)
                if c and not underView(c) then
                    others = others + 1
                    local key = describe(c)
                    if not seen[key] then seen[key] = 0; table.insert(order, key) end
                    seen[key] = seen[key] + 1
                end
            end
        end
        LOG(string.format("TEST note: %s: of %d points over the world view, %d take another control:", label, points, others))
        for _, k in order do LOG("TEST note:   " .. seen[k] .. " points: " .. k) end
    end
    sweep('the sweep at the start')
    -- 0b. Reforged's economy panel takes a click only where it shows (its back, as far as the buttons reach, and the
    -- buttons), not over the world beside it (its group is 300 pixels wide whatever shows). (EconomyButtons: the
    -- extractor upgrade fix's helper; without it this part is skipped.)
    local hud = import('/moho64ui/reforged/hud.lua')
    local up1, up2 = nil, nil
    if hud.EconomyButtons then up1, up2 = hud.EconomyButtons() end
    if up1 then
        local g = up1:GetParent()
        local y = math.floor((g.Top() + g.Bottom()) / 2)
        LOG(string.format("TEST note: the economy panel: group %s, back %s, buttons %s and %s", describe(g), describe(g.back), describe(up1), describe(up2)))
        if up1:IsHidden() then
            LOG("TEST note: the panel's buttons are hidden (no extractor of their tier yet)")
        else
            check("the economy panel's first button takes a click on it", moho64ui_ControlAt(math.floor((up1.Left() + up1.Right()) / 2), y) == up1, true)
        end
        check("the economy panel's back takes a click on it", moho64ui_ControlAt(g.back.Left() + 2, y) == g.back, true)
        local beyond = math.max(g.back.Right(), up2.Right()) + 4
        if beyond < g.Right() - 1 then
            check("beside the panel's back, inside its group, the world takes the click", underView(moho64ui_ControlAt(beyond, y)), true)
        else
            LOG("TEST note: the panel's back reaches the group's right edge now: nothing beside it to click")
        end
    else
        LOG("TEST note: no economy panel buttons to look at")
    end

    -- 1. the cases
    local home = cdr:GetPosition()
    local ax, az = home[1] - 30, home[3] + 30
    local kinds = {
        { 'uel0101', 'a scout' }, { 'uel0201', 'a tank' }, { 'uel0303', 'a siege bot' }, { 'uel0105', 'an engineer' },
    }
    for i, k in kinds do spawn(k[1], ax + (i - 1) * 8, az) end
    spawn('uel0401', ax + 44, az)                   -- an experimental
    spawn('uea0102', ax + 8, az + 10)               -- an aircraft
    spawn('ueb4202', ax, az + 26)                   -- a shield generator, two tanks under its bubble
    spawn('uel0201', ax + 6, az + 22, 2, 0, 8)
    spawn('ueb5101', ax + 20, az + 22, 6, 0, 1)     -- a wall, a tank beside it
    spawn('uel0201', ax + 23, az + 25)
    spawn('ueb0101', ax + 40, az + 26)              -- a land factory, then a tank built in it
    WaitSeconds(4)
    local factory = own('FACTORY LAND STRUCTURE')[1]
    if factory then
        SelectUnits({ factory })
        IssueBlueprintCommand('UNITCOMMAND_BuildFactory', 'uel0101', 1)
        SelectUnits(nil)
    end
    WaitSeconds(3)
    local mobile = own('MOBILE')
    local cases = {}
    for _, u in mobile do
        local id = idOf(u)
        if id ~= 'uel0001' and not u:IsInCategory('POD') then
            local p = u:GetPosition()
            local name = id
            for _, k in kinds do if k[1] == id then name = k[2] end end
            if id == 'uea0102' then name = 'an aircraft' elseif id == 'uel0401' then name = 'an experimental' end
            if id == 'uel0201' and p[3] > az + 15 then name = p[1] > ax + 15 and 'a tank beside a wall' or 'a tank under a shield' end
            table.insert(cases, { u = u, name = name })
        end
    end
    if factory then table.insert(cases, { u = factory, name = 'the factory building' }) end
    check("the cases are made", table.getn(cases) >= 9, true)
    LOG("TEST note: " .. table.getn(cases) .. " cases")

    local function press(x, y, x2, y2, modifiers)
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.05)
        moho64ui_MouseButton('Left', true, x, y, modifiers)
        if x2 then
            moho64ui_MouseMove((x + x2) / 2, (y + y2) / 2)
            WaitSeconds(0.03)
            moho64ui_MouseMove(x2, y2)
        else
            x2, y2 = x, y
        end
        WaitSeconds(0.03)
        moho64ui_MouseButton('Left', false, x2, y2, modifiers)
        WaitSeconds(0.15)
    end
    local function screenOf(at)
        local s = view:Project(at)
        return view.Left() + s.x, view.Top() + s.y
    end
    local function onScreen(x, y)
        return x > view.Left() + 4 and x < view.Right() - 4 and y > view.Top() + 4 and y < view.Bottom() - 4
    end
    -- each case at the camera's height: a click on its place, its middle, near its top (not where a panel of the
    -- interface lies over the world: those are counted apart); returns misses, tries
    local function clicks(label, zoom, slip)
        local cx, cz = ax + 20, az + 12
        cam:SnapTo({ cx, home[2], cz }, nil, zoom)
        WaitSeconds(1.0)
        local misses, tries, covered = 0, 0, 0
        for _, c in cases do
            local u = c.u
            if not u:IsDead() then
                local p = u:GetPosition()
                local bp = u:GetBlueprint()
                local h = (bp.SizeY or 1)
                local parts = { { 'place', p }, { 'middle', { p[1], p[2] + h * 0.5, p[3] } }, { 'top', { p[1], p[2] + h * 0.85, p[3] } } }
                for _, part in parts do
                    local x, y = screenOf(part[2])
                    local over = onScreen(x, y) and moho64ui_ControlAt(x, y)
                    if over and not underView(over) then
                        covered = covered + 1
                    elseif onScreen(x, y) then
                        SelectUnits(nil)
                        WaitSeconds(0.05)
                        if slip then press(x, y, x + slip, y + slip * 0.5) else press(x, y) end
                        tries = tries + 1
                        local got = selection()
                        if got ~= u:GetEntityId() then
                            misses = misses + 1
                            local sel = GetSelectedUnits() or {}
                            LOG(string.format("TEST miss %s: %s, its %s at %.0f,%.0f: got %s (%s); under the mouse %s",
                                label, c.name, part[1], x, y, got, sel[1] and idOf(sel[1]) or '-', describe(moho64ui_ControlAt(x, y))))
                        end
                    end
                end
            end
        end
        LOG(string.format("TEST note: %s: %d misses in %d clicks (%d places under a panel, not clicked)", label, misses, tries, covered))
        return misses, tries
    end
    local function round(label)
        for _, zoom in { 35, 70, 140 } do
            local m, t = clicks(label .. ', camera ' .. zoom, zoom)
            check(label .. ": clicks hit at camera height " .. zoom .. " (" .. t .. " clicks)", m, 0)
        end
        local m, t = clicks(label .. ', camera 320 (icons)', 320)
        check(label .. ": clicks hit with the strategic icons (" .. t .. " clicks)", m, 0)
        -- ([selection] a Reforged game lets a click slip twice the Selection Threshold: ui_ClickSlipPixels 20)
        m, t = clicks(label .. ', camera 70, a 6 pixel slip', 70, 6)
        check(label .. ": a click whose mouse slips 6 pixels still selects (" .. t .. " clicks)", m, 0)
        -- a box over the first group (scout, tank, siege bot, engineer): the engineer's priority (3) is passed over
        cam:SnapTo({ ax + 12, home[2], az }, nil, 70)
        WaitSeconds(1.0)
        local x0, y0 = screenOf({ ax - 6, home[2], az - 6 })
        local x1, y1 = screenOf({ ax + 30, home[2], az + 6 })
        SelectUnits(nil)
        press(math.min(x0, x1), math.min(y0, y1), math.max(x0, x1), math.max(y0, y1))
        local got = {}
        for _, u in GetSelectedUnits() or {} do table.insert(got, idOf(u)) end
        table.sort(got)
        check(label .. ": a box over a scout, a tank, a siege bot and an engineer", table.concat(got, ' '), 'uel0101 uel0201 uel0303')
        -- a double click on a tank: the tanks in view
        local tank
        for _, c in cases do if c.name == 'a tank' then tank = c.u end end
        if tank then
            cam:SnapTo({ ax + 20, home[2], az + 12 }, nil, 90)
            WaitSeconds(1.0)
            local x, y = screenOf(tank:GetPosition())
            SelectUnits(nil)
            press(x, y)
            moho64ui_MouseButton('Left', true, x, y, 'Double')
            moho64ui_MouseButton('Left', false, x, y)
            WaitSeconds(0.3)
            local tanks, inView = 0, 0
            for _, u in GetSelectedUnits() or {} do if idOf(u) == 'uel0201' then tanks = tanks + 1 end end
            for _, c in cases do
                if idOf(c.u) == 'uel0201' then
                    local sx, sy = screenOf(c.u:GetPosition())
                    if onScreen(sx, sy) then inView = inView + 1 end
                end
            end
            check(label .. ": a double click on a tank selects the tanks in view (" .. inView .. ")", tanks, inView)
        end
    end
    round('scale 1')
    sweep('the sweep with the cases')
    -- [selection] the original's way (no slip allowed): the same slips miss, as the player's report says
    ConExecute('ui_ClickSlipPixels 0')
    local m0, t0 = clicks('no slip allowed (the original), camera 70, a 6 pixel slip', 70, 6)
    LOG(string.format("TEST note: with no slip allowed (the original's box alone) a 6 pixel slip misses %d of %d", m0, t0))
    check("with no slip allowed the same slips miss (the report's case)", m0 > 0, true)
    import('/moho64ui/reforged/selectthreshold.lua').Start()
    -- a box over bare ground: nothing, whether smaller than the slip allowed or larger (the selection is let go of)
    for _, size in { 0.6, 12 } do
        cam:SnapTo({ ax - 14, home[2], az - 14 }, nil, 70)
        WaitSeconds(1.0)
        local x0, y0 = screenOf({ ax - 14 - size / 2, home[2], az - 14 - size / 2 })
        local x1, y1 = screenOf({ ax - 14 + size / 2, home[2], az - 14 + size / 2 })
        SelectUnits({ cdr })
        WaitSeconds(0.1)
        press(math.min(x0, x1), math.min(y0, y1), math.max(x0, x1), math.max(y0, y1))
        LOG(string.format("TEST note: a box of %.0f x %.0f pixels over bare ground", math.abs(x1 - x0), math.abs(y1 - y0)))
        check(string.format("a box of %.1f map units over bare ground selects nothing", size), selection(), 'none')
    end

    -- 2. the interface's scale
    for _, s in { 1.25, 1.5 } do
        moho64ui_SetInterfaceScale(s)
        WaitSeconds(2)
        view = import('/lua/ui/game/worldview.lua').viewLeft
        LOG(string.format("TEST note: interface scale %.2f: the world view %d x %d", moho64ui_InterfaceScale(), view.Width(), view.Height()))
        round(string.format('scale %.2f', s))
        sweep(string.format('the sweep at scale %.2f', s))
    end
    moho64ui_SetInterfaceScale(1)
    WaitSeconds(2)
    view = import('/lua/ui/game/worldview.lua').viewLeft

    -- 3. the strategic icons at 200%
    ConExecute('ui_StrategicIconScale 2')
    WaitSeconds(1)
    local m, t = clicks('icons 200%, camera 320', 320)
    check("icons at 200%: clicks hit with the strategic icons (" .. t .. " clicks)", m, 0)
    m, t = clicks('icons 200%, camera 500', 500)
    check("icons at 200%: clicks hit further out (" .. t .. " clicks)", m, 0)
    ConExecute('ui_StrategicIconScale 1')

    -- 4. [selectthreshold] the Options' Selection Threshold: a click just beyond the reach at 10 pixels selects at 30
    local T = import('/moho64ui/reforged/selectthreshold.lua')
    check("the threshold at the game's start (no row saved) is 10", T.Wanted(), 10)
    spawn('uel0101', ax - 40, az - 40)
    WaitSeconds(2)
    local lone
    for _, u in own('MOBILE LAND') do
        local p = u:GetPosition()
        if idOf(u) == 'uel0101' and math.abs(p[1] - (ax - 40)) < 4 and math.abs(p[3] - (az - 40)) < 4 then lone = u end
    end
    if lone then
        local p = lone:GetPosition()
        cam:SnapTo({ p[1], p[2], p[3] }, nil, 70)
        WaitSeconds(1.0)
        local x, y = screenOf(p)
        local function hits(dx)
            SelectUnits(nil)
            WaitSeconds(0.05)
            press(x + dx, y)
            return selection() == lone:GetEntityId()
        end
        T.Apply('reforged_select_threshold', 10)
        local edge
        for dx = 0, 80, 2 do
            if not hits(dx) then edge = dx break end
        end
        LOG("TEST note: at 10 pixels the lone scout is missed from " .. tostring(edge) .. " pixels right of its place")
        check("at 10 pixels a click far enough off misses", edge ~= nil, true)
        if edge then
            check("the row at 30 pixels", T.Apply('reforged_select_threshold', 30), 30)
            check("at 30 pixels a click 10 pixels beyond that edge selects the scout", hits(edge + 10), true)
            T.Apply('reforged_select_threshold', 10)
            check("back at 10 pixels the same click misses", hits(edge + 10), false)
        end
    else
        check("a lone scout to click", false, true)
    end
    -- the reclaim row while the reclaim order is chosen; the replay row in a replay
    local CM = import('/lua/ui/game/commandmode.lua')
    local engineer = own('ENGINEER MOBILE LAND TECH1')[1]
    if engineer then SelectUnits({ engineer }) end
    CM.StartCommandMode('order', { name = 'RULEUCC_Reclaim' })
    check("the reclaim order chosen: the reclaim row counts", T.Which(), 'reclaim')
    CM.EndCommandMode(true)
    check("the order ended: the play row again", T.Which(), 'play')
    SelectUnits(nil)
    local RealReplay = _G.SessionIsReplay
    _G.SessionIsReplay = function() return true end
    local which, wanted = T.Which(), T.Wanted()
    _G.SessionIsReplay = RealReplay
    check("in a replay the replay row counts, 20 at first", which .. ' ' .. tostring(wanted), 'replay 20')
    T.Apply()
    LOG("TEST done: " .. failed .. " failed")
end)
