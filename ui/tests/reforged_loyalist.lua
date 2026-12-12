-- The Loyalist (url0303) in a Reforged game (builder bal, 2026-12-11; clean-room clarifications.md section 6): the
-- sim's checks are ui/tests/reforged_loyalist_sim.lua (a test-only callback, TestLoyalist, its runner adds to a
-- scratch copy of the fixes); this script starts them, waits for the end and counts the sim's results in the log.
-- Run: work/bal/tools/fact_tests_bal.ps1 -Test reforged_loyalist.lua -SimTest reforged_loyalist_sim.lua (a game with
-- cheats on a scratch profile; -Options 'ReforgedMode=vanilla' for the Vanilla game).
ForkThread(function()
    WaitSeconds(5)
    local done = false
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestLoyalist == 'done' then done = true end
    end
    SimCallback({ Func = 'TestLoyalist', Args = {} })
    local waited = 0
    while not done and waited < 120 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    if not done then LOG('TEST FAIL the sim\'s checks did not finish in 120 s') end
    LOG('TEST done: see the sim\'s TEST lines')
end)
