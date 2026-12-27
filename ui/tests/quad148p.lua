-- (ours, 2026-12-27) does the measuring row move the mesh? the same view at 6 and 2, taken out again after the measuring
ForkThread(function()
    WaitSeconds(3)
    GetCamera("WorldCamera"):SnapTo({ 440, 20, 512 }, { 3.1415927, 1.5, 0 }, 1600) WaitSeconds(1.5)
    for _, q in { 6, 2 } do
        ConExecute("remaster_sharpen " .. ((q - 1) / 10)) WaitSeconds(0.5)
        moho64ui_CaptureForTests("D:/sc64-build/round100/out/shore148/m" .. q .. ".png") WaitFrames(3)
    end
    LOG("TEST done: 0 failed") ExitApplication()
end)
