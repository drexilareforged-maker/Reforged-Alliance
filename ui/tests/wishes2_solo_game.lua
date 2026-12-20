-- [wishes2, PR-61] What the simulation does with ONE army and a Victory Condition other than Sandbox (the reason the lobby
-- sets Sandbox): the game is over 15 seconds after its start (the lone army "wins"). Run with a one-army session
-- (run_test60.ps1 -Solo -Options Victory=demoralization or Victory=sandbox); WISH2_EXPECT in the option Victory.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitFrames(5)
    local victory = SessionGetScenarioInfo().Options.Victory
    LOG("TEST note: Victory " .. tostring(victory))
    local waited = 0
    while GetGameTimeSeconds() < 25 and waited < 120 and not SessionIsGameOver() do
        WaitSeconds(1)
        waited = waited + 1
    end
    LOG("TEST note: game time " .. tostring(GetGameTimeSeconds()) .. ", over " .. tostring(SessionIsGameOver()))
    check("a lone army's game is over by itself (not Sandbox) / goes on (Sandbox)", SessionIsGameOver(), victory ~= 'sandbox')
    LOG("TEST done: " .. failed .. " failed")
end)
