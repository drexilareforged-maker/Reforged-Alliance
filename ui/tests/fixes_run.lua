-- The interface's side of the checks of the fixes of the original game's bugs (builder bugs2, 2026-12-11; clean-room
-- sim.md group F). It sends the test callback TestFixes (ui/tests/fixes_kit_sim.lua and the area files appended to the
-- scratch SimCallbacks.lua by work/bugs2/run_test.ps1 -SimTest) and waits for the sim's 'done' phase; the checks are
-- the sim's. Then it lets the game run on for -- the replay -- 30 more seconds of game time.
-- Run: work/bugs2/run_test.ps1 -Test <...>\fixes_run.lua -SimTest fixes_kit_sim.lua,<area>_sim.lua -Callbacks -Fp
local failed = 0
ForkThread(function()
    WaitSeconds(5)
    local phase = nil
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestFixes then phase = Sync.TestFixes end
    end
    SimCallback({ Func = 'TestFixes', Args = {} })
    local waited = 0
    while phase ~= 'done' and waited < 900 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    if phase == 'done' then
        LOG("TEST ok   the sim's checks reach the end")
    else
        failed = failed + 1
        LOG("TEST FAIL the sim's checks reach the end: got " .. tostring(phase))
    end
    local at = GameTick()
    while GameTick() < at + 300 do WaitSeconds(0.5) end
    LOG("TEST done: " .. failed .. " failed")
end)
