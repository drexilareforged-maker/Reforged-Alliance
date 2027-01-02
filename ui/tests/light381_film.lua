
-- (TODO 381, test only) the moving light filmed: Part=battle (build menu, order buttons, map symbols) or menus (options, game menu). Options: RIPictures, Part, Shots
ForkThread(function()
    WaitSeconds(4)
    local o = SessionGetScenarioInfo().Options or {}
    local home = GetArmyAvatars()[1]:GetPosition()
    local failed = 0
    local function film(name, n)
        for i = 1, n do
            moho64ui_CaptureForTests(string.format("%s-%s-%02d.png", o.RIPictures, name, i))
            LOG(string.format("FILM %s %02d %.3f", name, i, GetSystemTimeSeconds()))
            WaitFrames(1)
        end
    end
    local function put(bp, a, b, n, step) SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = home[1] + a, z = home[3] + b, count = n or 1, dx = step or 3, dz = 0 } }) end
    local function try(what, f) local ok, r = pcall(f) if not ok then failed = failed + 1 end LOG("TEST " .. (ok and "ok   " or "FAIL ") .. what .. (ok and "" or ": " .. tostring(r))) end
    put('ueb1302', -14, 6) put('ueb1202', -14, 16) put('ueb1301', -26, 18) put('ueb0301', 10, 18) put('ueb4301', -4, 24) put('ueb2304', 2, 26)
    put('uel0303', -12, -14, 6, 4) put('uel0304', -12, -19, 4, 5) put('uel0205', 6, -19, 4, 4) put('uel0309', -8, 10, 3, 4) put('uel0401', 20, -10) put('uea0303', -6, -8, 5, 4)
    WaitSeconds(3)
    ConExecute('WLD_GameSpeed 0')
    local n = tonumber(o.Shots) or 20
    if o.Part == 'battle' then
        GetCamera('WorldCamera'):SnapTo({ home[1], home[2], home[3] + 2 }, { 3.14159, 1.1, 0 }, 62) WaitSeconds(1)
        try('engineers', function() UISelectionByCategory('uel0309', false, false, false, false) end) WaitSeconds(1) film('build', n)
        GetCamera('WorldCamera'):SnapTo({ home[1], home[2], home[3] + 2 }, { 3.14159, 1.5, 0 }, 260) WaitSeconds(1) film('map', n)
    else
        GetCamera('WorldCamera'):SnapTo({ home[1], home[2], home[3] + 2 }, { 3.14159, 1.1, 0 }, 62) SelectUnits(GetArmyAvatars()) WaitSeconds(1)
        try('tab', function() import('/lua/ui/game/tabs.lua').ToggleTab('main') end) WaitSeconds(1.5) film('tab', n)
        try('options', function() import('/lua/ui/dialogs/options.lua').CreateDialog(GetFrame(0)) end) WaitSeconds(1.5) film('options', n)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
