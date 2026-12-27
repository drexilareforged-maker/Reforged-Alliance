-- (ours, 2026-12-27) pictures straight down of the marks of nuke160_sim.lua: the place itself is the middle of each picture
ForkThread(function()
    WaitSeconds(4)
    ConExecute("SallyShears") ConExecute("ren_ShowStrategicIcons 0") ConExecute("UI_RenderUnitBars")
    local laid, hits, done, before = nil, {}, nil, _G.OnSync
    _G.OnSync = function()
        if Sync.Nuke160 then laid = Sync.Nuke160 end
        if Sync.Nuke160Hit then local h = Sync.Nuke160Hit h.t = GetGameTimeSeconds() table.insert(hits, h) end
        if Sync.Nuke160Done then done = true end
        return before()
    end
    SimCallback({ Func = 'Nuke160', Args = { a = GetFocusArmy() } }, false)
    local function shot(s, name)
        GetCamera("WorldCamera"):SnapTo({ s.x, s.y, s.z }, { 3.1415927, 1.5607, 0 }, 90) WaitSeconds(0.4)
        moho64ui_CaptureForTests("D:/sc64-build/round100/out/nuke160/" .. name .. ".png") WaitSeconds(0.2)
    end
    while not laid do WaitSeconds(0.1) end
    for _, s in laid do shot(s, s.name) end
    ConExecute("wld_GameSpeed 10")
    while not done do WaitSeconds(0.1) end
    ConExecute("wld_GameSpeed 0")
    for _, h in hits do shot(h, h.name) end
    LOG("TEST done: 0 failed") ExitApplication()
end)
