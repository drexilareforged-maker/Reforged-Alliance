-- (ours, 2026-12-27; TODO 149) pictures of each from the side
ForkThread(function()
    WaitSeconds(3)
    ConExecute("SallyShears") ConExecute("UI_RenderUnitBars")
    local shot, done, before = nil, nil, _G.OnSync
    _G.OnSync = function() if Sync.Air149 then shot = Sync.Air149 end if Sync.Air149Done then done = true end return before() end
    SimCallback({ Func = 'Air149', Args = { a = GetFocusArmy() } }, false)
    local out = SessionGetScenarioInfo().Options.Air149Out
    while not done do
        if shot then
            local s = shot shot = nil
            for k = 1, 3 do
                local u = GetUnitById(s.id)
                if u then
                    local p = u:GetPosition()
                    local h = p[2] - s.g  -- (the camera looks at the ground: past the aircraft, from above)
                    GetCamera("WorldCamera"):SnapTo({ p[1] - 1, p[2] - h, p[3] - h / 2.57 }, { 3.1415927, 1.2, 0 }, h / 0.932 + 13)
                end
                WaitFrames(1)
            end
            moho64ui_CaptureForTests("D:/sc64-build/round100/out/air149/" .. out .. "-" .. s.name .. ".png")
        end
        WaitFrames(1)
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
