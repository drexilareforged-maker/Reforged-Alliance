-- (ours, 2026-12-30; TODO 295, 296) a picture of the Debug Spawn window with many players (Pic295 = the file). It judges nothing.
ForkThread(function()
    WaitSeconds(5)
    import('/lua/ui/dialogs/createunit.lua').CreateDialog(300, 60) WaitSeconds(1)
    moho64ui_CaptureForTests(SessionGetScenarioInfo().Options.Pic295) WaitFrames(3)
    LOG("TEST done: 0 failed") ExitApplication()
end)
