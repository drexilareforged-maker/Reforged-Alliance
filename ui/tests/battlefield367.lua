-- (TODO 367, test only) Reforged Battlefield on a real battle: every mark once, a picture of each. Options: RIPictures, Look (1 on).
ForkThread(function()
    WaitSeconds(2)
    local o = SessionGetScenarioInfo().Options or {}
    local home = GetArmyAvatars()[1]:GetPosition()
    local UIUtil = import('/lua/ui/uiutil.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local failed, passed = 0, 0
    local function check(what, good, got) if good then passed = passed + 1 LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. " got " .. tostring(got)) end end
    local function shot(name) moho64ui_CaptureForTests(o.RIPictures .. "-" .. name .. ".png") WaitSeconds(0.4) end
    local function put(army, bp, a, b, n, step, yaw) SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = bp, x = home[1] + a, z = home[3] + b, count = n or 1, dx = step or 3, dz = 0, yaw = yaw } }) end
    local function at(a, b) return { home[1] + a, home[2], home[3] + b } end
    local function xy(w) local p = view:Project(w) return p[1] or p.x, p[2] or p.y end
    local function look(a, b, zoom, pitch) GetCamera('WorldCamera'):SnapTo(at(a, b), { 3.14159, pitch or 0.95, 0 }, zoom) WaitSeconds(0.5) end
    local on = o.Look == '1'
    ConExecute('WLD_GameSpeed 10')
    while GameTick() < 600 do WaitSeconds(0.1) end
    ConExecute('WLD_GameSpeed 0')
    import('/lua/ui/game/gamemain.lua').HideGameUI('on')
    look(1, 7, 40)
    put(1, 'uel0201', -14, 15.5, 4, 3, 1.6) put(2, 'url0107', 13, 1.5, 3, 2.6, -1.6) put(1, 'ueb1101', 8, 12, 1)
    WaitSeconds(1)
    UISelectionByCategory('uel0201', false, true, false, false) WaitSeconds(0.2)
    SimCallback({ Func = 'TestDamage', Args = { fraction = 0.6 } }, true) WaitSeconds(0.3)
    local function press(w, button, shift) local x, y = xy(w) local m = shift and 'Shift' or ''
        if shift then moho64ui_Key(306, 'Shift', 'down') end
        moho64ui_MouseMove(x - 4, y) WaitSeconds(0.1) moho64ui_MouseMove(x, y) WaitSeconds(0.1)
        moho64ui_MouseButton(button, true, x, y, m) moho64ui_MouseButton(button, false, x, y, m) WaitSeconds(0.1)
    end
    press(at(3, 12), 'Right') shot('landed') press(at(13, 1.5), 'Right', true) WaitSeconds(0.3) do local x, y = xy(at(-4, 6)) moho64ui_MouseMove(x, y) end SessionRequestPause() WaitSeconds(0.4) shot('orders')
    look(1, 7, 110) shot('orders_far') look(1, 7, 300, 1.4) shot('orders_farther') look(1, 7, 14) look(-9, 15, 14) shot('close') look(1, 7, 40)
    moho64ui_Key(306, '', 'up') WaitSeconds(0.2)
    local picture = moho64ui_Cursor() LOG("POINTER " .. tostring(picture))
    SessionResume() WaitSeconds(0.3)
    SelectUnits(GetArmyAvatars()) WaitSeconds(0.4)
    local cm = import('/lua/ui/game/commandmode.lua')
    local function hover(w, name) cm.StartCommandMode('build', { name = name }) local x, y = xy(w) moho64ui_MouseMove(x - 3, y) WaitSeconds(0.2) moho64ui_MouseMove(x, y) WaitSeconds(0.5) end
    hover(at(-11, 1), 'ueb0101') shot('site') local build = moho64ui_Cursor() check('the pointer while building', (string.find(tostring(build), 'Reforged%-Battlefield') ~= nil) == on, build)
    hover(at(8, 12), 'ueb0101') shot('site_blocked')
    hover(at(10, 12), 'ueb1101') shot('site_beside')
    hover(at(-3, 6), 'ueb1101') press(at(-3, 6), 'Left', true) press(at(-1, 6), 'Left', true) press(at(1, 6), 'Left', true) press(at(-11, 1), 'Left', true)
    cm.StartCommandMode('build', { name = 'ueb0101' }) press(at(-11, 1), 'Left', true) WaitSeconds(0.5) SessionRequestPause() WaitSeconds(0.3) cm.EndCommandMode(true) shot('planned') look(1, 7, 110) shot('planned_far') look(1, 7, 40)
    moho64ui_Key(306, '', 'up') WaitSeconds(0.2) SessionResume() WaitSeconds(0.3)
    for _, order in { 'RULEUCC_Move', 'RULEUCC_Attack', 'RULEUCC_Reclaim', 'RULEUCC_Repair', 'RULEUCC_Guard', 'RULEUCC_Patrol' } do
        cm.StartCommandMode('order', { name = order, cursor = order }) local x, y = xy(at(5, 5)) moho64ui_MouseMove(x - 3, y) WaitSeconds(0.15) moho64ui_MouseMove(x, y) WaitSeconds(0.25)
        local p, hx, hy = moho64ui_Cursor() check('pointer ' .. order, (string.find(tostring(p), 'Reforged%-Battlefield') ~= nil) == on and (not on or hx == 2), tostring(p) .. ' ' .. tostring(hx))
        cm.EndCommandMode(true)
    end
    cm.EndCommandMode(true)
    for i, kind in { 'alert', 'attack', 'move' } do
        local data = table.merged({ Owner = 0, Type = kind, Location = at(-10 + 7 * i, 6) }, import('/lua/ui/game/ping.lua').PingTypes[kind])
        check('ping ' .. kind .. ' goes out as the game\'s own', string.find(data.Ring, '^/game/marker/') ~= nil, data.Ring) SimCallback({ Func = 'SpawnPing', Args = data })
    end
    WaitSeconds(1.2) shot('pings') look(1, 7, 300, 1.4) WaitSeconds(0.6) shot('pings_far') look(1, 7, 40)
    LOG("TEST done: " .. failed .. " failed, " .. passed .. " passed")
end)
