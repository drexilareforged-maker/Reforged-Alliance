-- (ours, 2026-12-27; TODO 159) pictures of the shot from the side as it leaves the gun
ForkThread(function()
    WaitSeconds(3)
    ConExecute("SallyShears") ConExecute("UI_RenderUnitBars")
    local at, shot, before = nil, 0, _G.OnSync
    _G.OnSync = function() if Sync.Shot159At then at = Sync.Shot159At end if Sync.Shot159 then shot = Sync.Shot159 end return before() end
    local a = GetFocusArmy()
    SimCallback({ Func = 'Shot159', Args = { a = a, b = a == 1 and 2 or 1 } }, false)
    while not at do WaitSeconds(0.05) end
    local function look() GetCamera("WorldCamera"):SnapTo({ at.x + 4, at.y + 1.2, at.z }, { 3.1415927, 0.2, 0 }, 11) end
    local bp = SessionGetScenarioInfo().Options.Shot159
    look()
    ConExecute("wld_GameSpeed -6")  -- (a beat of a tenth of a second lasts about 0.4)
    -- (the third shot is made at tick 88: pictures from just before it on, their time in the name)
    while GetGameTimeSeconds() < 12.65 do look() WaitFrames(1) end
    local n = 0
    while GetGameTimeSeconds() < 13.35 and n < 90 do
        n = n + 1
        look() WaitFrames(1)
        moho64ui_CaptureForTests("D:/sc64-build/round100/out/shot159/" .. bp .. "-t" .. n .. ".png")
        LOG(string.format("TEST picture %d at %.3f", n, GetGameTimeSeconds()))
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
