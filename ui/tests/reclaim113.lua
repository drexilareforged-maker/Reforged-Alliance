-- (ours, 2026-12-26; TODO 113) runs reclaim113_sim.lua
ForkThread(function()
    WaitSeconds(4)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Reclaim113Done then ended = true end return before() end
    SimCallback({ Func = 'Reclaim113', Args = { a = GetFocusArmy(), b = 3 } }, false)
    WaitSeconds(1) SetGameSpeed(10)
    local t = GetGameTimeSeconds()
    while not ended and GetGameTimeSeconds() < t + 400 do WaitSeconds(0.5) end
    LOG("TEST done: " .. (ended and "all ran" or "the time ran out")) ExitApplication()
end)
