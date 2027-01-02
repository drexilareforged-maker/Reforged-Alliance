-- (ours, 2026-12-29; TODO 252) a mixed group's move held (in formation), clicked (plain) and as an attack-move: do the units keep together
-- (formation252_sim.lua logs it); and the shape of the formation changed by a left click while the right button is held (the
-- original: 0x83e620, the next shape of the list), shown and then taken by the units.
ForkThread(function()
    WaitSeconds(3)
    local bad, scene, ended = 0, nil, nil
    local function check(what, ok, more) if not ok then bad = bad + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(more)) end
    local before = _G.OnSync
    _G.OnSync = function() if Sync.Form252 then scene = Sync.Form252 end if Sync.Form252End then ended = Sync.Form252End end return before() end
    local function Sim(what, more) local a = more or {} a.what = what a.army = GetFocusArmy() SimCallback({ Func = 'Form252', Args = a }, false) end
    LOG('TEST note: vanilla ' .. tostring(import('/moho64ui/reforged/mode.lua').Vanilla()))
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    -- rows (across the way) and the most in a row, of places { x, z }, the way at (dx, dz)
    local function shape(list, dx, dz, room)
        local ways = {}
        for _, g in list do table.insert(ways, g.x * dx + g.z * dz) end
        table.sort(ways, function(a, b) return a > b end)
        local rows, most, now, at = 0, 0, 0, nil
        for _, w in ways do
            if not at or at - w > room then rows = rows + 1 now = 0 at = w end
            now = now + 1 most = math.max(most, now)
        end
        return rows .. ' rows, most in a row ' .. most
    end
    local function units() local u = {} for _, id in scene.ids do table.insert(u, GetUnitById(id)) end return u end
    local function group(what)
        scene = nil Sim(what) while not scene do WaitSeconds(0.1) end WaitSeconds(1)
        SelectUnits(units())
        GetCamera('WorldCamera'):SnapTo(scene.to, nil, 90) WaitSeconds(1.5)
        local p = view:Project(scene.to)
        moho64ui_MouseMove(p.x - 6, p.y) WaitSeconds(0.1) moho64ui_MouseMove(p.x, p.y) WaitSeconds(0.2)
        return p
    end
    local function ghosts() local out = {} local all = moho64ui_HandedGhosts() for _, g in all do table.insert(out, g) end return out end
    local function button(which, down, p) moho64ui_MouseButton(which, down, p.x, p.y) end
    local function same(a, b)
        if table.getn(a) ~= table.getn(b) then return false end
        for i, g in a do local hit = false for _, h in b do if VDist2(g.x, g.z, h.x, h.z) < 0.3 then hit = true end end if not hit then return false end end
        return true
    end
    -- (TODO 347: -Options F252Button=Middle: the same with the middle button, which does it in a Reforged game only)
    local WHICH = ((SessionGetScenarioInfo() or {}).Options or {}).F252Button or 'Left'
    -- hold; `clicks` left clicks while held; the shape shown after each
    local function hold(p, clicks, what)
        button('Right', true, p) WaitSeconds(clicks > 0 and 0.2 or 1)
        if clicks > 0 then WaitSeconds(0.8) end
        local shown, dx, dz = { ghosts() }, scene.dx or 0, scene.dz or 1
        LOG('TEST shape ' .. what .. ' as pressed: ' .. table.getn(shown[1]) .. ' places, ' .. shape(shown[1], dx, dz, 1))
        for i = 1, clicks do
            button(WHICH, true, p) WaitSeconds(0.1) button(WHICH, false, p) WaitSeconds(0.5)
            shown[i + 1] = ghosts()
            LOG('TEST shape ' .. what .. ' after left click ' .. i .. ': ' .. table.getn(shown[i + 1]) .. ' places, ' .. shape(shown[i + 1], dx, dz, 1))
        end
        check(what .. ': the selection stays', table.getn(GetSelectedUnits() or {}) == table.getn(scene.ids), table.getn(GetSelectedUnits() or {}))
        button('Right', false, p) WaitSeconds(0.4)
        return shown
    end
    local function run(name)
        ended = nil Sim('log', { name = name })
        while not ended do WaitSeconds(0.3) end
        LOG('TEST shape at the end of ' .. name .. ': ' .. shape(ended, scene.dx, scene.dz, 1.5))
    end
    local function order(want) local c = (units()[1]:GetCommandQueue() or {})[1] LOG('TEST note: the order is ' .. tostring(c and c.type) .. ' (' .. want .. ')') return c and c.type end
    -- (F252Only=clicks: only the changes of the shape, two minutes in place of ten)
    local p = group('group')
    if ((SessionGetScenarioInfo() or {}).Options or {}).F252Only ~= 'clicks' then
    LOG('TEST note: the stretch is level within ' .. scene.level)
    hold(p, 0, 'land') check('held: a formation move', order('FormMove') == 'FormMove', '') run('held')
    p = group('group') button('Right', true, p) WaitSeconds(0.1) button('Right', false, p) WaitSeconds(0.4)
    order('Move') run('plain')
    p = group('group') moho64ui_MouseButton('Right', true, p.x, p.y, 'Alt') WaitSeconds(1) moho64ui_MouseButton('Right', false, p.x, p.y, 'Alt') WaitSeconds(0.4)
    check('Alt held: the formation attack-move', order('FormAggressiveMove') == 'FormAggressiveMove', '') run('alt held')
    p = group('group') moho64ui_MouseButton('Right', true, p.x, p.y, 'Alt') WaitSeconds(0.1) moho64ui_MouseButton('Right', false, p.x, p.y, 'Alt') WaitSeconds(0.4)
    check('Alt clicked: the plain attack-move', order('AggressiveMove') == 'AggressiveMove', '')
    p = group('group') moho64ui_MouseButton('Right', true, p.x, p.y, 'Ctrl') WaitSeconds(0.1) moho64ui_MouseButton('Right', false, p.x, p.y, 'Ctrl') WaitSeconds(0.4)
    check('Ctrl clicked: a formation move', order('FormMove') == 'FormMove', '') run('ctrl')
    -- Ctrl and Alt together: the attack-move still, a group's the formation's (in Reforged that press draws on the map: painting off)
    local Prefs = import('/lua/user/prefs.lua')
    local paint = Prefs.GetOption('reforged_map_paint')
    Prefs.SetOption('reforged_map_paint', 0)
    for _, alone in { false, true } do for _, secs in { 0.1, 1 } do
        p = group('group')
        if alone then SelectUnits({ units()[1] }) WaitSeconds(0.3) end
        moho64ui_MouseButton('Right', true, p.x, p.y, 'Ctrl+Alt') WaitSeconds(secs) moho64ui_MouseButton('Right', false, p.x, p.y, 'Ctrl+Alt') WaitSeconds(0.6)
        local want = alone and 'AggressiveMove' or 'FormAggressiveMove'
        local got = order(want)
        check('Ctrl and Alt, ' .. (alone and 'one unit' or 'the group') .. ', ' .. secs .. ' s: ' .. want, got == want, got)
        if not alone and secs < 1 then run('ctrl alt') end
    end end
    Prefs.SetOption('reforged_map_paint', paint == nil and 1 or paint)
    -- the Move by its button or key and a left click, with Ctrl: the group's formation move too; without Ctrl and for one unit the plain one
    for _, c in { { 'Ctrl', false, 'FormMove' }, { nil, false, 'Move' }, { 'Ctrl', true, 'Move' } } do
        p = group('group')
        if c[2] then SelectUnits({ units()[1] }) WaitSeconds(0.3) end
        import('/lua/ui/game/commandmode.lua').StartCommandMode('order', { name = 'RULEUCC_Move' }) WaitSeconds(0.3)
        moho64ui_MouseButton('Left', true, p.x, p.y, c[1]) WaitSeconds(0.1) moho64ui_MouseButton('Left', false, p.x, p.y, c[1]) WaitSeconds(0.6)
        import('/lua/ui/game/commandmode.lua').EndCommandMode(true)
        local got = order(c[3])
        check('the Move button, left click, ' .. tostring(c[1]) .. ', ' .. (c[2] and 'one unit' or 'the group') .. ': ' .. c[3], got == c[3], got)
        if c[1] and not c[2] then run('ctrl left') end
    end
    p = group('group') Sim('formaggressive', { to = scene.to }) WaitSeconds(0.4) order('FormAggressiveMove, by script') run('formaggressive')
    end
    p = group('group') local s = hold(p, 1, 'land')
    check('a left click while the right button is held changes the shape', not same(s[1], s[2]), '')
    order('FormMove') if ((SessionGetScenarioInfo() or {}).Options or {}).F252Only ~= 'clicks' then run('held second shape') end
    -- (the shape stays chosen for the next order, as the original's, and a second click comes back to the first)
    p = group('group') local t = hold(p, 1, 'land again')
    check('the next order starts with the shape chosen last', same(t[1], s[2]) and not same(t[1], s[1]), '')
    check('one more click: the first shape again', same(t[2], s[1]) and not same(t[2], s[2]), '')
    for _, k in { 'ships', 'planes' } do p = group(k) local g = hold(p, 2, k) LOG('TEST note: ' .. k .. ' the shapes differ: ' .. tostring(not same(g[1], g[2])) .. ', third is the first: ' .. tostring(same(g[1], g[3]))) end
    LOG('TEST done: ' .. bad .. ' failed') ExitApplication()
end)
