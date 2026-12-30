-- (ours, 2026-12-30) an AI game watched to the tick of the game option WatchTo, as fast as it goes (GameSpeed adjustable)
ForkThread(function()
    WaitSeconds(2)
    SetGameSpeed(10)
    local last = tonumber(SessionGetScenarioInfo().Options.WatchTo) or 9000
    while GameTick() < last do WaitFrames(5) end
    LOG('TEST done: tick ' .. GameTick())
    ExitApplication()
end)
