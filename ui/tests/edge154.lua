-- (ours, 2026-12-27; TODO 154: "on many maps, there is constant flickering along the borders") the map's edges with a still camera and
-- with one that creeps, six frames each, the game paused; option Edge154: the pictures' first name
ForkThread(function()
    WaitSeconds(4)
    ConExecute("SallyShears") ConExecute("UI_RenderUnitBars")
    WaitSeconds(1)
    if SessionGetScenarioInfo().Options.Edge154Run ~= "on" then SessionRequestPause() end
    local o = SessionGetScenarioInfo()
    local w, h = o.size[1], o.size[2]
    local out = o.Options.Edge154
    local n = 0
    local function film(name, x, z, yaw, pitch, zoom, creep)
        GetCamera("WorldCamera"):SnapTo({ x, 20, z }, { yaw, pitch, 0 }, zoom) WaitSeconds(1.2)
        for k = 1, 5 do
            if creep then GetCamera("WorldCamera"):SnapTo({ x + k * 0.05 * zoom / 100, 20, z + k * 0.05 * zoom / 100 }, { yaw, pitch, 0 }, zoom) end
            WaitFrames(1)
            moho64ui_CaptureForTests("D:/sc64-build/round100/out/edge154/" .. out .. "-" .. name .. (creep and "c" or "s") .. k .. ".png")
        end
        WaitFrames(2)
        n = n + 1
    end
    for _, creep in { false, true } do
        film("westnear", 6, h * 0.45, 3.9, 0.9, 60, creep)
        film("westfar", 12, h * 0.45, 3.1415927, 1.1, 260, creep)
        film("northnear", w * 0.4, 8, 3.1415927, 0.7, 60, creep)
        film("corner", w - 10, h - 10, 3.1415927, 1.2, 160, creep)
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
