-- (ours, 2026-12-26; TODO 94) a picture of the edge of what the army has seen: with the lobby's Fog of War at "unexplored" the land it
-- has never seen is all but black. Run with -Options FogOfWar=unexplored and FogOfWar=explored.
ForkThread(function()
    WaitSeconds(6)
    local home = GetArmyAvatars()[1]:GetPosition()
    LOG("TEST note: FogOfWar " .. tostring(SessionGetScenarioInfo().Options.FogOfWar))
    GetCamera('WorldCamera'):SnapTo(home, nil, 160)
    WaitSeconds(3)
    moho64ui_CaptureForTests("D:/sc64-build/f94/pics/fog94-" .. tostring(SessionGetScenarioInfo().Options.FogOfWar) .. ".png")
    WaitSeconds(1)
    LOG("TEST done: 0 failed")
    ExitApplication()
end)
