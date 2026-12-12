-- [cmd2] (2026-12-12, PR-27) test only: a copy of work/cmd2/tools/build_radius_ui.lua (run with ui/tests/build_radius_pr27_sim.lua as the runner's -SimTests file: work/cmd2/tools/run_test_cmd2.ps1)
-- [cmd2] (2026-12-12, PR-27) TEST ONLY, the interface side: starts the part named by game option BRPart ('all' unless
-- given) through the sim callback TestBuildRadius; the simulation side is build_radius_pr27_sim.lua.
ForkThread(function()
    WaitSeconds(3)
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local part = o.BRPart or 'all'
    LOG('TEST note: the build radius tests, part ' .. part .. ', mode ' .. tostring(o.ReforgedMode or 'reforged'))
    SimCallback({ Func = 'TestBuildRadius', Args = { part = part } })
end)
