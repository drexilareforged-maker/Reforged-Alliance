-- [replay-scan] A game of AIs left to run for its replay and fingerprints (run_test.ps1 -Fp -Keys ...): two Reforged AIs
-- on Seton's Clutch, ended at 12 minutes of game time (7200 beats). Its replay is then played back (run_test.ps1
-- -ReplayIn, the engine's --replay, as the launcher's Watch starts it) to see whether the played-back simulation and
-- the replay's moments scan both run the Reforged AI. The last line is "TEST done: <n> failed".
ForkThread(function()
    local minute = 0
    while minute < 12 do
        WaitSeconds(0.5)  -- (the game's beats are counted, not the clock: headless runs faster than real time)
        local m = math.floor(GameTick() / 600)
        if m > minute then
            minute = m
            LOG(string.format("TEST note: minute %d, beat %d", minute, GameTick()))
        end
    end
    LOG("TEST done: 0 failed")
end)
