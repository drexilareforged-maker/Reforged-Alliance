-- The weapons half of the Reforged simulation rules (ours, 2026-12-11; clean room, sim.md group D): the interface side
-- of the weapons tests. It starts one part of the scenarios through the sim callback TestWeapons; the scenarios run in
-- the simulation and log their own "TEST ok" / "TEST FAIL" lines and the last line, "TEST done: <n> failed". They are
-- test-only code that the test runner adds to a scratch copy of the fixes (work/tgt/tools/run_test_tgt.ps1 -SimTests
-- work/tgt/tools/test_sim_weapons.lua, cheats on): a game without them answers nothing, and this test then fails.
-- Game option WTPart: the part ('firing' unless given). Reforged or Vanilla is the game's own (ReforgedMode).
ForkThread(function()
    WaitSeconds(3)
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local part = o.WTPart or 'firing'
    LOG('TEST note: the weapons tests, part ' .. part .. ', mode ' .. tostring(o.ReforgedMode or 'reforged'))
    SimCallback({ Func = 'TestWeapons', Args = { part = part } })
    -- (the simulation logs the TEST done line; if none comes within ten minutes of game time, the run times out)
end)
