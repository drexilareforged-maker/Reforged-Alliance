-- [aa112] (2026-12-31) what the four tier 3 mobile anti-air units really do to aircraft: starts the sim side, ui/tests/aa_t3_sim.lua
-- (-SimTest, with -Callbacks; -ThreeArmies). The sim side logs the last line, "TEST done: <n> failed"
ForkThread(function()
    WaitSeconds(3)
    SimCallback({ Func = 'TestAA', Args = {} })
    SetGameSpeed(10)  -- (a quarter of an hour of battle; without a window it runs as fast as it can anyway)
end)
