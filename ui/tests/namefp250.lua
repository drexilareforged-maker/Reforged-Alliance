-- (ours, 2026-12-29; TODO 250) a quiet game of 70 s for run.ps1 -Fp: its fingerprints beside another program's say whether the names touch
-- the simulation.
ForkThread(function()
    while GetGameTimeSeconds() < 70 do WaitSeconds(0.5) end
    LOG("TEST done: 0 failed") WaitSeconds(1) ExitApplication()
end)
