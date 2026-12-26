-- (ours, 2026-12-26; TODO 84) starts dual_build_sim.lua's scene and ends the game after it
ForkThread(function()
    WaitSeconds(5)
    local a = GetFocusArmy()
    SimCallback({ Func = 'DualBuild', Args = { a = a, b = a == 1 and 2 or 1 } }, false)
    WaitSeconds(3)
    SetGameSpeed(10)
    local t = GetGameTimeSeconds()
    while GetGameTimeSeconds() < t + 230 do WaitSeconds(0.5) end
    LOG("TEST done: see the notes")
    ExitApplication()
end)
