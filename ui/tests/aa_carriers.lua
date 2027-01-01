-- [aa113] (2026-12-31) what the three tier 3 aircraft carriers' guns really do to aircraft: starts the sim side, ui/tests/aa_carriers_sim.lua
-- (-SimTest, with -Callbacks; -ThreeArmies; the map needs deep water). The sim side logs the last line, "TEST done: <n> failed"
ForkThread(function()
    WaitSeconds(3)
    SimCallback({ Func = 'TestAA', Args = {} })
    SetGameSpeed(10)
end)
