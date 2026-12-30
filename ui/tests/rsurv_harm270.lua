-- (ours, 2026-12-29; TODO 270) Reforged Survival: the last enemy that has a target in range. rsurv_harm270_sim.lua keeps one unit of the wave and judges;
-- this side starts it, runs fast and ends the program. Options: see there.
ForkThread(function()
    WaitSeconds(2)
    SimCallback({ Func = 'Harm270', Args = {} }, true)
    SetGameSpeed(10)
    local ended, before = false, _G.OnSync
    _G.OnSync = function() if Sync.Harm270 then ended = true end return before() end
    while not ended and GameTime() < 700 do WaitSeconds(0.2) end
    LOG('TEST done: ' .. (ended and 'judged' or 'FAIL no judgement'))
    ExitApplication()
end)
