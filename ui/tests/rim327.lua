-- (TODO 327, a player's video of 2026-12-31: with Map Edge = Machinery and ray tracing star shapes lay on the frame's glowing strip and flickered) The
-- strip along the left and the lower edge from above, the camera still, at two zooms (the bounce light's probes 16 and 32 apart), the game paused, eight
-- neighbouring frames each and one without ray tracing, which has nothing of the probes: what differs from it along the strip is the fault. Where the strip lies in the picture is told to the judge: its two sides at 33 places along each piece.
-- /rim327 <the pictures' first name>; judged by rim327.py. For dry maps whose edge lies near the strip's height (SCMP_007, SCMP_026), with
-- -Options "RemasterMapEdge=frame;RemasterWeather=none" -Prefs "remaster_ray_tracing = 1;remaster_temporal_upscale = 1"
ForkThread(function()
    WaitSeconds(3)
    ConExecute("UI_RenderUnitBars") ConExecute("UI_RenderIcons")
    local out = (GetCommandLineArg("/rim327", 1) or {})[1]
    local size = SessionGetScenarioInfo().size
    local w, h = size[1], size[2]
    local cam = GetCamera("WorldCamera")
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    import('/lua/ui/uiutil.lua').UpdateWorldBorderState('uef', true)
    -- (the frame stands at the middle of the ground's heights, its size goes with the map's: the strip lies 2.43 under that, 1.1 to 8.1 outside the edge)
    local low, high = 1e9, -1e9
    for z = 0, h, 2 do for x = 0, w, 2 do
        local y = moho64ui_TerrainHeightAt(x, z)
        low, high = math.min(low, y), math.max(high, y)
    end end
    local scale, top = w / 512, (low + high) / 2 - 2.4287 * w / 512
    while GetGameTimeSeconds() < 15 do WaitSeconds(0.2) end  -- (the start's red light is over)
    SessionRequestPause()  -- (the clouds' shadows stand still)
    local n = 0
    for _, distance in { 170, 100 } do for edge = 1, 2 do for _, part in { 0.3, 0.7 } do
        n = n + 1
        local x, z, heading = 12, h * part, 3.1415927
        if edge == 2 then x, z, heading = w * part, h - 12, 0 end
        cam:SnapTo({ x, moho64ui_TerrainHeightAt(x, z), z }, { heading, 1.35, 0 }, distance)
        WaitSeconds(3.5) WaitFrames(400)  -- (it settles over frames: at 45 a second 3.5 s left up to 180 places at the strip's edges, in ui-111 too)
        local line = "STRIP " .. n .. " " .. edge .. " " .. distance
        for k = -16, 16 do
            local along = (edge == 1 and z or x) + k * distance / 40
            for _, off in { 1.4, 7.8 } do
                local at = edge == 1 and { -off * scale, top, along } or { along, top, h + off * scale }
                local p = view:Project(at)
                line = line .. string.format(" %.1f,%.1f", p.x or p[1], p.y or p[2])
            end
        end
        LOG(line)
        for f = 0, 7 do WaitFrames(1) moho64ui_CaptureForTests(out .. "-" .. string.format("%02d_%d", n, f) .. ".png") end
        WaitSeconds(1)
        ConExecute("remaster_ray_tracing 0") WaitSeconds(1.5) WaitFrames(200)
        moho64ui_CaptureForTests(out .. "-" .. string.format("%02d_off", n) .. ".png") WaitSeconds(0.7)
        ConExecute("remaster_ray_tracing 1")
    end end end
    LOG("TEST done: 0 failed") ExitApplication()
end)
