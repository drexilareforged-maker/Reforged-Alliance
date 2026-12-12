-- Orders before the commander's warp-in (builder bugs2, 2026-12-11; clean-room sim.md group F, F-sim-561). As soon
-- as the game runs, the callback TestEarlyBuild (ui/tests/fixes_early_sim.lua, appended by work/bugs2/run_test.ps1
-- -SimTest) gives the player's commander a build order; the commander must not begin it before its warp-in is over
-- (the original took an order given in the 3 s before the warp-in began at once, the commander still unseen).
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG('TEST ok   ' .. what)
    else
        failed = failed + 1
        LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want))
    end
end
ForkThread(function()
    local result
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestEarly then result = Sync.TestEarly end
    end
    while GameTick() < 2 do WaitSeconds(0.05) end
    SimCallback({ Func = 'TestEarlyBuild', Args = {} })
    local waited = 0
    while not result and waited < 120 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check('561: the sim answers', result ~= nil, true)
    if result then
        LOG(string.format('TEST note 561: ordered at beat %d, begun at beat %d, queue free from beat %d', result.order,
            result.begun, result.free))
        check('561: the order is given before the warp-in (beat 30)', result.order < 30, true)
        check('561: the structure is begun only once the commander is free', result.begun >= result.free, true)
        check('561: and not before the warp-in is over (beat 51)', result.begun >= 51, true)
    end
    LOG('TEST done: ' .. failed .. ' failed')
end)
