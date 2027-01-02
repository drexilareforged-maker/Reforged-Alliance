
-- (TODO 381, test only) what the moving light costs: the same paused view with the build menu (Part=battle) or the options open, off and on in turns
ForkThread(function()
    WaitSeconds(4)
    local o = SessionGetScenarioInfo().Options or {}
    local home = GetArmyAvatars()[1]:GetPosition()
    local function put(bp, a, b, n, step) SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = home[1] + a, z = home[3] + b, count = n or 1, dx = step or 3, dz = 0 } }) end
    put('ueb0301', 10, 18) put('uel0303', -12, -14, 6, 4) put('uel0205', 6, -19, 4, 4) put('uel0309', -8, 10, 3, 4) put('uea0303', -6, -8, 5, 4)
    WaitSeconds(3) ConExecute('WLD_GameSpeed 0')
    GetCamera('WorldCamera'):SnapTo({ home[1], home[2], home[3] + 2 }, { 3.14159, 1.2, 0 }, o.Part == 'map' and 260 or 62) WaitSeconds(0.5)
    UISelectionByCategory('uel0309', false, false, false, false) WaitSeconds(1)
    if o.Part == 'menus' then import('/lua/ui/game/tabs.lua').ToggleTab('main') WaitSeconds(1) import('/lua/ui/dialogs/options.lua').CreateDialog(GetFrame(0)) WaitSeconds(1.5) end
    local sum, n = { 0, 0, 0 }, { 0, 0, 0 }
    for round = 1, 12 do
        local k = math.mod(round, 3)
        ConExecute('ui_IconEffects ' .. tostring(k)) WaitSeconds(0.4)
        local t0 = GetSystemTimeSeconds()
        local last = t0
        while last - t0 < 3 do WaitFrames(1) n[k + 1] = n[k + 1] + 1 last = GetSystemTimeSeconds() end
        sum[k + 1] = sum[k + 1] + last - t0
    end
    LOG(string.format("TEST ok   speed %s: off %.3f ms, selected only %.3f ms, on %.3f ms a frame (%d, %d, %d frames)", tostring(o.Part), sum[1] / n[1] * 1000, sum[2] / n[2] * 1000, sum[3] / n[3] * 1000, n[1], n[2], n[3]))
    LOG("TEST done: 0 failed")
end)
