-- (ours, 2026-12-26; TODO 106) runs drones106_sim.lua and ends the game after it
ForkThread(function()
    WaitSeconds(4)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Drones106Done then ended = Sync.Drones106Done end return before() end
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    SimCallback({ Func = 'Drones106', Args = { a = GetFocusArmy(), reforged = not vanilla } }, false)
    WaitSeconds(1)
    SetGameSpeed(10)
    local t = GetGameTimeSeconds()
    while not ended and GetGameTimeSeconds() < t + 900 do WaitSeconds(0.5) end
    LOG("TEST done: " .. (ended and ended .. " failed" or "the time ran out"))
    ExitApplication()
end)
