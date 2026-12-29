-- (ours, 2026-12-29; PR-36) runs patrolrock36_sim.lua's cases and ends the game when they are over
ForkThread(function()
    WaitSeconds(4)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Rock36Done then ended = true end return before() end
    SimCallback({ Func = 'Rock36', Args = { a = 1 } }, false)
    WaitSeconds(1)
    SetGameSpeed(20)
    local t = GetGameTimeSeconds()
    while not ended and GetGameTimeSeconds() < t + 1500 do WaitSeconds(0.5) end
    LOG("TEST done: " .. (ended and "all cases ran" or "the time ran out"))
    ExitApplication()
end)
