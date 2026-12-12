-- (TEST ONLY: work/bugs1/checks/run_test_u5.ps1 -SimTest watch_defeat_err_sim.lua joins this to a scratch copy of the
-- fixes' SimCallbacks.lua; no build has it.) The simulation's part of watch_defeat_err.lua: TestWdDefeat { army } defeats
-- that army the way the game's victory script does (its brain's OnDefeat), the others play on.
do
    local DoCallbackBeforeWdTest = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestWdDefeat' then return DoCallbackBeforeWdTest(name, data, units) end
        ArmyBrains[data.army]:OnDefeat()
    end
end
