-- [units] (2026-12-12, PR-20) test only: a copy of work/units/tools/units_test_ui.lua (run with ui/tests/units_pr20_sim.lua as the runner's -SimTests file: work/units/tools/run_test_units.ps1, jobs_pr20c.ps1)
-- (TEST ONLY, builder units, 2026-12-12: PR-20 the Scathis) the interface side: starts the part named by game option
-- UTPart ('scathis' unless given) through the sim callback TestUnits; the simulation side is
-- work/units/tools/test_sim_units.lua (added to a scratch copy of the fixes by run_test_units.ps1 -SimTests).
ForkThread(function()
    WaitSeconds(3)
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local part = o.UTPart or 'scathis'
    LOG('TEST note: the units tests, part ' .. part .. ', mode ' .. tostring(o.ReforgedMode or 'reforged'))
    SimCallback({ Func = 'TestUnits', Args = { part = part } })
end)
