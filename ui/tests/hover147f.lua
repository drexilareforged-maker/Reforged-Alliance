-- (ours, 2026-12-27; TODO 147) pictures of the engineer's first beats
ForkThread(function()
    WaitSeconds(3)
    ConExecute("SallyShears") ConExecute("UI_RenderUnitBars")
    local at, born, done, before = nil, nil, nil, _G.OnSync
    _G.OnSync = function()
        if Sync.Hover147 then at = Sync.Hover147 end if Sync.Hover147Birth then born = Sync.Hover147Birth end if Sync.Hover147Done then done = true end
        return before()
    end
    SimCallback({ Func = 'Hover147', Args = { a = GetFocusArmy() } }, false)
    while not at do WaitSeconds(0.05) end
    local d, last = SessionGetScenarioInfo().Options.Hover147f, -1
    while not done do
        GetCamera("WorldCamera"):SnapTo({ at.x, at.y + 1, at.z + 2 }, { 3.1415927, 0.45, 0 }, 13)
        if born and born > last then last = born moho64ui_CaptureForTests("D:/sc64-build/round100/out/hover147/" .. d .. "-" .. born .. ".png") end
        WaitFrames(1)
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
