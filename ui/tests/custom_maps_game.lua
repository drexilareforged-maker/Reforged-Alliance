-- [B1] (ours, 2026-12-11) The battle of ui/tests/custom_maps.lua (its --game-lua), or of a launcher's battle on the test
-- map (work/bugs1/checks): it runs on the community test map (work/bugs1/checks/make_test_map.py, folder
-- "reforged_test_gap.v0003", files "reforged_test_gap_*"), its two armies are there, the game clock goes on. The
-- front end's failures, when it came from custom_maps.lua, are carried over. Its last line: "TEST done: <n> failed".
ForkThread(function()
    local failed = GetFrontEndData('custom_maps_failed') or 0
    local function check(what, ok, why)
        if ok then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": " .. tostring(why)) end
    end
    WaitSeconds(5)
    local s = SessionGetScenarioInfo()
    local file = s and s.Options and s.Options.ScenarioFile or ''
    check("the battle is on the community map", string.lower(file) == '/maps/reforged_test_gap.v0003/reforged_test_gap_scenario.lua', file)
    check("by its name", s and s.name == 'Reforged Test Gap', s and s.name)
    local armies = GetArmiesTable().armiesTable
    check("its two armies", table.getn(armies) == 2, table.getn(armies))
    local tick = GameTick()
    WaitSeconds(5)
    check("the game clock goes on", GameTick() > tick, tostring(tick) .. " -> " .. tostring(GameTick()))
    LOG("TEST note: game tick " .. GameTick())
    SetFrontEndData('custom_maps_failed', nil)
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(0.5)
    ExitApplication()
end)
