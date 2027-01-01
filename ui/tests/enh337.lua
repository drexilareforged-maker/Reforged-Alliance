-- enh337.lua: TEST ONLY (TODO 337), the interface half: starts enh337_sim.lua (-SimTest, with -Callbacks; -ThreeArmies), which checks and logs the
-- last line, "TEST done: <n> failed"
ForkThread(function()
    WaitSeconds(3)
    SimCallback({ Func = 'TestEnh337', Args = {} })
    SetGameSpeed(10)
end)
