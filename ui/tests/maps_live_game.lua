-- [maps-live] (ours, 2026-12-11) The battle of ui/tests/maps_live.lua (its --game-lua, the Skirmish run): it runs on
-- the map put in the maps folder while the program ran (folder "reforged_test_late.v0002", files
-- "reforged_test_late_*", work/bugs1/checks/make_test_map.py), its two armies are there, the game clock goes on. The
-- front end's failures are carried over. Its last line: "TEST done: <n> failed".
ForkThread(function()
    local failed = GetFrontEndData('maps_live_failed') or 0
    local function check(what, ok, why)
        if ok then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": " .. tostring(why)) end
    end
    WaitSeconds(5)
    local s = SessionGetScenarioInfo()
    local file = s and s.Options and s.Options.ScenarioFile or ''
    check("the battle is on the late map", string.lower(file) == '/maps/reforged_test_late.v0002/reforged_test_late_scenario.lua', file)
    check("by its name", s and s.name == 'Reforged Test Late', s and s.name)
    local armies = GetArmiesTable().armiesTable
    check("its two armies", table.getn(armies) == 2, table.getn(armies))
    local tick = GameTick()
    WaitSeconds(5)
    check("the game clock goes on", GameTick() > tick, tostring(tick) .. " -> " .. tostring(GameTick()))
    LOG("TEST note: game tick " .. GameTick())
    SetFrontEndData('maps_live_failed', nil)
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(0.5)
    ExitApplication()
end)
