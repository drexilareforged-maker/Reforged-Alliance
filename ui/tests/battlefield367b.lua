-- (TODO 367, test only) the other marks: each ping, where shots land, ships and planes, night, the other factions' own buildings. Options: RIPictures, Look.
ForkThread(function()
    WaitSeconds(2)
    local o = SessionGetScenarioInfo().Options or {}
    local home = GetArmyAvatars()[1]:GetPosition()
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local failed, passed = 0, 0
    local function check(what, good, got) if good then passed = passed + 1 LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. " got " .. tostring(got)) end end
    local function shot(name) moho64ui_CaptureForTests(o.RIPictures .. "-" .. name .. ".png") WaitSeconds(0.4) end
    local function put(army, bp, a, b, n, step) SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = bp, x = home[1] + a, z = home[3] + b, count = n or 1, dx = step or 3, dz = 0 } }) end
    local function at(a, b) return { home[1] + a, home[2], home[3] + b } end
    local function xy(w) local p = view:Project(w) return p[1] or p.x, p[2] or p.y end
    local function look(a, b, zoom, pitch) GetCamera('WorldCamera'):SnapTo(at(a, b), { 3.14159, pitch or 0.95, 0 }, zoom) WaitSeconds(0.6) end
    local on = o.Look == '1'
    local letter = ({ 'e', 'a', 'r', 's' })[GetArmiesTable().armiesTable[GetFocusArmy()].faction + 1]
    local pre = letter == 's' and 'xs' or 'u' .. letter
    ConExecute('WLD_GameSpeed 10') while GameTick() < 600 do WaitSeconds(0.1) end ConExecute('WLD_GameSpeed 0')
    import('/lua/ui/game/gamemain.lua').HideGameUI('on')
    put(1, pre .. 'l0103', -8, 14, 3, 3) put(1, pre .. 'a0102', 4, 15, 3, 3) put(1, 'url0303', 12, 4) put(1, 'ueb2305', -14, 2)
    WaitSeconds(2) look(0, 7, 42)
    for _, kind in { 'alert', 'attack', 'move' } do
        local data = table.merged({ Owner = 0, Type = kind, Location = at(0, 6) }, import('/lua/ui/game/ping.lua').PingTypes[kind]) SimCallback({ Func = 'SpawnPing', Args = data })
        WaitSeconds(1.3) shot('ping_' .. kind)
        check('the sign of a ping ' .. kind, (view.ReforgedBattlefieldPing ~= nil) == on, view.ReforgedBattlefieldPing) WaitSeconds(5.2)
        check('its sign gone', not view.ReforgedBattlefieldPing or IsDestroyed(view.ReforgedBattlefieldPing), 'still there')
    end
    local cm = import('/lua/ui/game/commandmode.lua')
    local function aim(cat, order, w, name)
        UISelectionByCategory(cat, false, true, false, false) WaitSeconds(0.4)
        cm.StartCommandMode('order', { name = order, cursor = order }) local x, y = xy(w) moho64ui_MouseMove(x - 3, y) WaitSeconds(0.2) moho64ui_MouseMove(x, y) WaitSeconds(0.5) shot(name)
        local p = moho64ui_Cursor() check('pointer for ' .. name, (string.find(tostring(p), 'Reforged%-Battlefield') ~= nil) == on, p) cm.EndCommandMode(true) WaitSeconds(0.2)
    end
    aim(pre .. 'l0103', 'RULEUCC_Attack', at(-2, 2), 'aim_artillery') aim(pre .. 'a0102', 'RULEUCC_Attack', at(4, 4), 'planes')
    look(0, 7, 110) aim('ueb2305', 'RULEUCC_Nuke', at(4, 4), 'aim_nuke') look(0, 7, 42)
    SelectUnits(GetArmyAvatars()) WaitSeconds(0.4)
    local own = pre .. 'b0101'
    cm.StartCommandMode('build', { name = own }) local x, y = xy(at(-4, 4)) moho64ui_MouseMove(x - 3, y) WaitSeconds(0.2) moho64ui_MouseMove(x, y) WaitSeconds(0.5) shot('own_site')
    for i, w in { at(-4, 4), at(6, -4) } do local a, b = xy(w) moho64ui_Key(306, 'Shift', 'down') moho64ui_MouseMove(a - 3, b) WaitSeconds(0.15) moho64ui_MouseMove(a, b) WaitSeconds(0.15) moho64ui_MouseButton('Left', true, a, b, 'Shift') moho64ui_MouseButton('Left', false, a, b, 'Shift') WaitSeconds(0.3) end
    cm.EndCommandMode(true) moho64ui_Key(306, '', 'up') WaitSeconds(0.5) shot('own_planned') look(6, -2, 20) shot('own_close')
    LOG("TEST done: " .. failed .. " failed, " .. passed .. " passed")
end)
