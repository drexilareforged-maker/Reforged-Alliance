-- The interface's side of the auto-deploy callback's safety check (builder fact, 2026-12-11; clean-room F-sim-377).
-- TEST ONLY, cheats off: see ui/tests/reforged_q3_mfsafe_sim.lua.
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
    local ids, finished = nil, false
    local onSync = OnSync
    OnSync = function()
        onSync()
        local s = Sync.TestQ3Safe
        if type(s) == 'table' then ids = s elseif s == 'done' then finished = true end
    end
    SimCallback({ Func = 'TestQ3Safe', Args = {} })
    local waited = 0
    while not ids and waited < 60 do
        WaitSeconds(0.2)
        waited = waited + 0.2
    end
    check('the CZARs are made', ids ~= nil, true)
    if ids then
        -- the enemy's carrier and its factory (and things that are no ids at all), the ally's, then its own
        SimCallback({ Func = 'ReforgedAutoDeploy', Args = { ids = { ids.enemy, ids.enemyf, {}, 'x' }, on = true } })
        SimCallback({ Func = 'ReforgedAutoDeploy', Args = { ids = { ids.ally }, on = true } })
        SimCallback({ Func = 'ReforgedAutoDeploy', Args = { ids = { ids.own }, on = true } })
        WaitSeconds(1)
        SimCallback({ Func = 'TestQ3SafeCheck', Args = {} })
        waited = 0
        while not finished and waited < 30 do
            WaitSeconds(0.2)
            waited = waited + 0.2
        end
        WaitSeconds(0.5)
        -- what this player's interface was told (the owner's and allies' alone while the game goes on)
        local MF = import('/moho64ui/reforged/mobilefactories.lua')
        check("told of its own CZAR's auto-deploy", MF.AutoDeployTold(ids.own), true)
        check("told of the ally's CZAR's auto-deploy", MF.AutoDeployTold(ids.ally), true)
        check("not told of the enemy's CZAR's auto-deploy", MF.AutoDeployTold(ids.enemy), nil)
    end
    check("the sim's checks reach the end", finished, true)
    LOG("TEST done: " .. failed .. " failed")
end)
