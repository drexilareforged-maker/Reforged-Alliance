-- (ours, 2026-12-30) the waves of table 2 as they are drawn, without playing them: rs110plan_sim.lua. TEST ONLY.
ForkThread(function() WaitSeconds(3); SimCallback({ Func = 'TestRS110Plan', Args = {} }, true) end)
