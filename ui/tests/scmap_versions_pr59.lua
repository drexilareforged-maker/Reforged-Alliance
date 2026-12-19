-- [launch2] (ours, 2026-12-14, PR-59 item 3) A skirmish on a map of a given scmap version (53, 56, 59 or 60) loads and
-- plays: run as a game's --game-lua with "-- /scmapmap <folder>" (the map /maps/<folder>/<folder>_scenario.lua; test
-- maps made by D:\sc64-build\launch2\mkmaps.py: one generated map written as 53, 56 and 59, and a 60 community map).
-- Before the fix the simulation refused 53 and 59 ("unsupported scmap version at byte ...") and the game went back to
-- the front end, so this file never ran: its missing "TEST done" line is the failure. Last line "TEST done: <n> failed".
ForkThread(function()
    local failed = 0
    local function check(what, ok, why)
        if ok then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": " .. tostring(why)) end
    end
    local arg = GetCommandLineArg('/scmapmap', 1)
    local want = arg and arg[1] or ''
    WaitSeconds(3)
    local s = SessionGetScenarioInfo()
    local file = s and s.Options and s.Options.ScenarioFile or ''
    check("the battle is on " .. want, string.lower(file) == '/maps/' .. string.lower(want) .. '/' .. string.lower(want) .. '_scenario.lua', file)
    local armies = GetArmiesTable().armiesTable
    check("its armies", table.getn(armies) >= 2, table.getn(armies))
    local tick = GameTick()
    WaitSeconds(4)
    check("the game clock goes on", GameTick() > tick, tostring(tick) .. " -> " .. tostring(GameTick()))
    LOG("TEST note: " .. want .. " game tick " .. GameTick())
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(0.5)
    ExitApplication()
end)
