-- (TEST ONLY: work/bugs1/checks/run_test_u5.ps1 -SimTest chat_paint_u7_sim.lua joins this to a scratch copy of the fixes'
-- SimCallbacks.lua; no build has it.) The simulation's part of chat_paint_u7.lua: TestU7Defeat { army } defeats that army the
-- way the game's victory script does (its brain's OnDefeat), the others play on.
do
    local DoCallbackBeforeU7Test = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestU7Defeat' then return DoCallbackBeforeU7Test(name, data, units) end
        ArmyBrains[data.army]:OnDefeat()
    end
end
