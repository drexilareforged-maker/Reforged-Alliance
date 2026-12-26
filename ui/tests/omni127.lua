-- (ours, 2026-12-26; TODO 127) runs omni127_sim.lua's cases and ends the game when they are over
ForkThread(function()
    WaitSeconds(4)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Omni127Done then ended = true end return before() end
    SimCallback({ Func = 'Omni127', Args = { a = 1, b = 2, c = 3 } }, false)
    WaitSeconds(1)
    SetGameSpeed(20)
    local t = GetGameTimeSeconds()
    while not ended and GetGameTimeSeconds() < t + 2400 do WaitSeconds(0.5) end
    LOG("TEST done: " .. (ended and "all cases ran" or "the time ran out"))
    ExitApplication()
end)
