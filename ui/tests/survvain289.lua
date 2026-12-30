-- (ours, 2026-12-30; TODO 289) do the waves' units stand and shoot at what they cannot hurt? The sim's side: survvain289_sim.lua. TEST ONLY.
ForkThread(function()
    WaitSeconds(2)
    ConExecute('WLD_GameSpeed 10')
    SimCallback({ Func = 'Vain289', Args = {} })
end)
