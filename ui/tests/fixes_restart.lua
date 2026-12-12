-- A restart with a Cybran destroyer that has walked ashore (builder bugs2, 2026-12-11; clean-room sim.md group F,
-- F-sim-637: the original crashed when a session holding a Salem was started over). The first game sends TestSalem
-- (ui/tests/fixes_restart_sim.lua, appended by work/bugs2/run_test.ps1 -SimTest), waits for the destroyer to reach
-- the Land layer, then calls RestartSession(); the second game must begin anew and run. The scratch preferences keep
-- "this is the second game" and the first game's failures. Map: one with water near the player (SCMP_009).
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
    WaitSeconds(5)
    if not GetPreference('fixes_test_restarted', false) then
        local layer
        local onSync = OnSync
        OnSync = function()
            onSync()
            if Sync.TestSalem then layer = Sync.TestSalem end
        end
        SimCallback({ Func = 'TestSalem', Args = {} })
        local waited, wasWater = 0, false
        while layer ~= 'Land' and layer ~= 'none' and waited < 260 do
            if layer == 'Water' then wasWater = true end
            WaitSeconds(0.5)
            waited = waited + 0.5
        end
        check('637: the Salem starts on the water', wasWater, true)
        check('637: the Salem walks ashore in the first game', layer, 'Land')
        WaitSeconds(2)
        SetPreference('fixes_test_restarted', true)
        SetPreference('fixes_test_failed', failed)
        SavePreferences()
        LOG('TEST note 637: RestartSession at game second ' .. string.format('%.1f', GetGameTimeSeconds()))
        RestartSession()
        return
    end
    failed = GetPreference('fixes_test_failed', 0)
    SetPreference('fixes_test_restarted', false)
    SavePreferences()
    local t0 = GetGameTimeSeconds()
    check('637: the second game has begun anew', t0 < 15, true)
    WaitSeconds(10)
    check('637: and runs', GetGameTimeSeconds() > t0 + 5, true)
    local cdr = GetArmyAvatars()[1]
    check('637: with the commander again', cdr ~= nil and cdr:IsInCategory('COMMAND'), true)
    LOG('TEST done: ' .. failed .. ' failed')
end)
