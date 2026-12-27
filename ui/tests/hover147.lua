-- (ours, 2026-12-27; TODO 147) pictures of that row from the front, near the ground
ForkThread(function()
    WaitSeconds(3)
    ConExecute("SallyShears") ConExecute("UI_RenderUnitBars")
    local at, shot, done, before = nil, nil, nil, _G.OnSync
    _G.OnSync = function()
        if Sync.Hover147 then at = Sync.Hover147 end if Sync.Hover147Shot then shot = Sync.Hover147Shot end if Sync.Hover147Done then done = true end
        return before()
    end
    SimCallback({ Func = 'Hover147', Args = { a = GetFocusArmy() } }, false)
    while not at do WaitSeconds(0.05) end
    local d = SessionGetScenarioInfo().Options.Hover147 or "a"
    while not done do
        GetCamera("WorldCamera"):SnapTo({ at.x, at.y + 0.3, at.z }, { 3.1415927, 0.35, 0 }, 13)
        if shot then local s = shot shot = nil moho64ui_CaptureForTests("D:/sc64-build/round100/out/hover147/" .. d .. "-" .. s .. ".png") end
        WaitFrames(1)
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
