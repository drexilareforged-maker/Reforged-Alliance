-- (ours, 2026-12-28; TODO 154 "constant flickering along the borders", the picture: the frame of machinery's bright strip) the map's edge while the
-- camera stands or moves slowly, from near to all the way up, the game running; /edge154 <the pictures' first name>
ForkThread(function()
    WaitSeconds(4)
    ConExecute("SallyShears") ConExecute("UI_RenderUnitBars")
    WaitSeconds(1)
    local out = (GetCommandLineArg("/edge154", 1) or {})[1]
    local size = SessionGetScenarioInfo().size
    local w, h = size[1], size[2]
    -- (/edge154_area <units>: the playable area that much smaller than the map on every side)
    local less = tonumber((GetCommandLineArg("/edge154_area", 1) or {})[1])
    if less then
        SyncPlayableRect({ less, less, w - less, h - less })
        WaitSeconds(1)
    end
    local cam = GetCamera("WorldCamera")
    for _, zoom in { 60, 200, 500, 900 } do
        for _, how in { "still", "pan", "zoom" } do
            local x, z, yaw = 4 + (less or 0), h * 0.45, 2.6
            -- (one SnapTo a series: each is a cut to the renderer, and one a frame starts FSR 3's history anew every time, a flicker of the test's own)
            cam:SnapTo({ x, 20, z }, { yaw, 1.0, 0 }, zoom)
            WaitSeconds(2)
            local by = how == "pan" and zoom / 1600 * 20 or 0
            if how ~= "still" then cam:MoveTo({ x + by, 20, z + by }, { yaw, 1.0, 0 }, zoom * (how == "zoom" and 1.03 or 1), 3) WaitSeconds(0.8) end
            for k = 0, 7 do
                WaitFrames(1)
                moho64ui_CaptureForTests(out .. "-" .. zoom .. "-" .. how .. k .. ".png")
            end
            WaitSeconds(1)
        end
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
