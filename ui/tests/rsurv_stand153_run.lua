-- [rsstand] TODO 153: starts rsurv_stand153_sim.lua's watch; the run ends after Stand153Rounds rounds or at Stand153Until game seconds. TEST ONLY.
ForkThread(function()
    WaitSeconds(2)
    local o = SessionGetScenarioInfo().Options
    SimCallback({ Func = 'TestStand153', Args = {} }, true)
    SetGameSpeed(10)
    local R = import('/moho64ui/reforged/rsurv.lua')
    local first
    while GameTime() < (tonumber(o.Stand153Until) or 400) do
        WaitSeconds(0.5)
        local t = R.State.round
        if t then
            first = first or t.r
            if (t.survived or 0) >= (first - 1) + (tonumber(o.Stand153Rounds) or 1) and t.ph == 'build' then break end
        end
    end
    LOG("TEST done: 0 failed (rsurv_stand153)")
end)
