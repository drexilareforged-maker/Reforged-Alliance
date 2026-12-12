-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-150) The replay of ai_chat_ui3.lua's game: the AIs' lines come with the replay's own
-- simulation. A replay's viewer is a watcher, so the defeat lines of both AIs are for it (the allied one's too), and the
-- line of the AI that took the player's army over. Run by run_test_ui3.ps1 with -Replay <that game's LastGame.SCFAReplay> and
-- -SimTest ai_chat_sim.lua (the test callbacks the game recorded); with ReforgedMode=vanilla: none.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
-- a replay run (the program's own scripts, /replay <file>): the front end starts the replay, the replay is the test
if not rawget(_G, "SessionIsActive") or not SessionIsActive() then
    local arg = GetCommandLineArg("/replay", 1)
    local file = arg and arg[1]
    if file then
        if LaunchReplaySession(file) == true then
            SetFrontEndData('replay_filename', file)  -- (as the game's Replay dialog does)
        else
            LOG("TEST FAIL the replay did not start: " .. tostring(file))
            LOG("TEST done: 1 failed")
        end
        return
    end
end
ForkThread(function()
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local taunts = import('/moho64ui/reforged/taunts.lua')
    local waited = 0
    while table.getn(taunts.Shown) < 3 and waited < 240 and not vanilla do WaitSeconds(1) waited = waited + 1 end
    if vanilla then WaitSeconds(60) end
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged") .. " replay, " .. table.getn(taunts.Shown) .. " AI lines after " .. waited .. " s")
    if vanilla then
        check("Vanilla: no AI lines", table.getn(taunts.Shown), 0)
    else
        local lost, took, armies = 0, 0, {}
        for _, s in taunts.Shown do
            if s.kind == 'lost' then lost = lost + 1 else took = took + 1 end
            armies[s.army] = true
        end
        check("a watcher gets both defeat lines", lost, 2)
        check("and the line of the AI that took over", took, 1)
        check("from armies 1, 2 and 3", armies[1] and armies[2] and armies[3] and true, true)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
