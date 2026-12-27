-- (ours, 2026-12-27; TODO 148) a drawn frame's time with four finenesses of the ground's mesh, in turns, at three distances
-- (needs a build whose sharpening row moves the mesh: MEASURE148, taken out again after the measuring)
ForkThread(function()
    WaitSeconds(3)
    for _, zoom in { 1600, 700, 200 } do
        GetCamera("WorldCamera"):SnapTo({ 440, 20, 512 }, { 3.1415927, 1.5, 0 }, zoom) WaitSeconds(1.5)
        local all = {}
        for round = 1, 6 do
            for _, q in { 6, 4, 3, 2 } do
                ConExecute("remaster_sharpen " .. ((q - 1) / 10)) WaitFrames(3)
                for i = 1, 10 do moho64ui_PixelAt(800, 400) end
                WaitFrames(1)
                local t = GetSystemTimeSeconds()
                -- (a frame counts for a quarter of a second at the most: the draws in small lots)
                for lot = 1, 10 do
                    for i = 1, 10 do moho64ui_PixelAt(700 + i, 400) end
                    WaitFrames(1)
                end
                all[q] = all[q] or {}
                table.insert(all[q], (GetSystemTimeSeconds() - t) * 10)
            end
        end
        for _, q in { 6, 4, 3, 2 } do
            table.sort(all[q])
            LOG(string.format("TEST note zoom %d quad %d: middle %.2f ms, least %.2f, most %.2f", zoom, q, (all[q][3] + all[q][4]) / 2, all[q][1], all[q][6]))
        end
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
