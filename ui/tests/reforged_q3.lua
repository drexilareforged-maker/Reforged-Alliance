-- The interface's side of the Reforged engineering checks (builder fact, 2026-12-11; clean-room sim.md group D). It
-- sends the test callback TestQ3 (ui/tests/reforged_q3_kit_sim.lua and the area files appended to the scratch
-- SimCallbacks.lua by work/fact/tools/fact_tests.ps1 -SimTest) and waits for the sim's 'done' phase. The checks are
-- the sim's; this file only starts them and waits.
-- Run: work/fact/tools/fact_tests.ps1 -Test reforged_q3.lua -SimTest reforged_q3_kit_sim.lua,<area>_sim.lua
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

ForkThread(function()
    WaitSeconds(5)
    local phase = nil
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestQ3 then phase = Sync.TestQ3 end
    end
    SimCallback({ Func = 'TestQ3', Args = {} })
    local waited = 0
    while phase ~= 'done' and waited < 600 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the sim's checks reach the end", phase, 'done')
    LOG("TEST done: " .. failed .. " failed")
end)
