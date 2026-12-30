-- (TODO 154, a player's video of 2026-12-29: with Map Edge = Machinery the far wall of the frame goes dark and light from frame to frame, the camera
-- still and low) eight neighbouring frames of the edges seen from near the ground, each faction's frame, the camera creeping by a fiftieth of a unit in all (nothing
-- else in the picture moves by it, but every place worked out from the depth is rounded anew each frame), with the temporal upscaler (/edge154_off: without it as well; /edge154_area <units>: the
-- playable part that much smaller than the map);
-- /edge154_turn: instead of it the camera turned once round in the map's middle, each view with the fog of war and with it lifted: it never lies on the walls, so
-- both must show them alike. The samples are the profile's, taken when the picture is made (a console command in the game comes too late):
-- run.sh ... -Prefs "antialiasing = 4" for the turn (and = 0), "antialiasing = 0" for the flicker (with more the temporal upscaler is not drawn, and nothing shakes);
-- /edge154 <the pictures' first name>; judged by horizon154.py. For SCMP_009 (on maps with other ground in those rows the counts say nothing)
ForkThread(function()
    WaitSeconds(4)
    -- (never SallyShears here: it lifts the fog of war, and the fault is the fog's)
    ConExecute("UI_RenderUnitBars") ConExecute("UI_RenderIcons")
    local out = (GetCommandLineArg("/edge154", 1) or {})[1]
    local size = SessionGetScenarioInfo().size
    local w, h = size[1], size[2]
    local cam = GetCamera("WorldCamera")
    local less = tonumber((GetCommandLineArg("/edge154_area", 1) or {})[1])
    if less then SyncPlayableRect({ less, less, w - less, h - less }) WaitSeconds(1) end
    if GetCommandLineArg("/edge154_turn", 0) then
        ConExecute("remaster_temporal_upscale 0")
        import('/lua/ui/uiutil.lua').UpdateWorldBorderState('uef', true)
        local x, z = w * 0.5, h * 0.5
        local view = import('/lua/ui/game/worldview.lua').viewLeft
        -- (where the walls stand in the picture, told to the judge: the strip from 2 to 9 above their feet at 48 places of each edge, those before the eye; "-" where ground hides them)
        local function Hidden(turn, a, y, b)
            local ex, ey, ez = x - math.sin(turn) * 300 * math.cos(0.3), moho64ui_TerrainHeightAt(x, z) + 300 * math.sin(0.3), z - math.cos(turn) * 300 * math.cos(0.3)
            for k = 1, 79 do
                local t = k / 80
                if moho64ui_TerrainHeightAt(ex + (a - ex) * t, ez + (b - ez) * t) + 3 > ey + (y - ey) * t then return true end
            end
        end
        local function Walls(n, turn)
            for edge, e in { { 0, 0, w, 0 }, { 0, h, w, h }, { 0, 0, 0, h }, { w, 0, w, h } } do
                local line = "WALL " .. n .. " " .. edge
                for i = 0, 47 do
                    local a, b = e[1] + (e[3] - e[1]) * i / 47, e[2] + (e[4] - e[2]) * i / 47
                    if (a - x) * math.sin(turn) + (b - z) * math.cos(turn) > 100 then
                        local foot = math.max(moho64ui_TerrainHeightAt(a, b), 17.5)  -- (the sea of SCMP_009)
                        if Hidden(turn, a, foot + 2, b) then line = line .. " -" continue end
                        local low, high = view:Project({ a, foot + 2, b }), view:Project({ a, foot + 9, b })
                        line = line .. string.format(" %.0f,%.1f,%.1f", low.x or low[1], high.y or high[2], low.y or low[2])
                    end
                end
                LOG(line)
            end
        end
        for n = 0, 89 do
            local turn = n * 0.07 - 3.13
            cam:SnapTo({ x, moho64ui_TerrainHeightAt(x, z), z }, { turn, 0.3, 0 }, 300)
            WaitSeconds(n == 0 and 3 or 0.4)
            Walls(n, turn)
            moho64ui_CaptureForTests(out .. "-fog_" .. string.format("%02d", n) .. ".png") WaitFrames(3)
            ConExecute("SallyShears") WaitSeconds(0.4)
            moho64ui_CaptureForTests(out .. "-free_" .. string.format("%02d", n) .. ".png") WaitFrames(3)
            ConExecute("SallyShears")
        end
        LOG("TEST done: 0 failed") ExitApplication()
        return
    end
    for _, temporal in GetCommandLineArg("/edge154_off", 0) and { 0, 1 } or { 1 } do
        ConExecute("remaster_temporal_upscale " .. temporal)
        for _, skin in { 'uef', 'aeon', 'cybran', 'seraphim' } do
            import('/lua/ui/uiutil.lua').UpdateWorldBorderState(skin, true)
            for i, v in { { 0.66, 0.35, 0, 0.12, 40 }, { 0.3, 0.7, 0.8, 0.12, 40 }, { 0.2, 0.2, 3.9, 0.3, 200 },
                -- (the edge from above, near: no bright line may lie along it)
                { 0.998, 0.45, 3.1415927, 1.4, 12 } } do
                local x, z = w * v[1], h * v[2]
                cam:SnapTo({ x, moho64ui_TerrainHeightAt(x, z), z }, { v[3], v[4], 0 }, v[5])
                WaitSeconds(i == 1 and 2.5 or 1.5)
                cam:MoveTo({ x + 0.02, moho64ui_TerrainHeightAt(x, z), z + 0.02 }, { v[3], v[4], 0 }, v[5], 4) WaitSeconds(0.3)
                for n = 0, 7 do
                    WaitFrames(1)
                    moho64ui_CaptureForTests(out .. "-t" .. temporal .. skin .. i .. "_" .. n .. ".png")
                end
                WaitSeconds(0.7)  -- (the pictures are written a little later: the camera stays for them)
            end
        end
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
