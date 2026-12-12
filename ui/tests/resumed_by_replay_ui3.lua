-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-089) The replay of resumed_by_ui3.lua's game: the Game Resumed banner names the player who
-- resumed in a replay too (Sync.ResumedBy comes from the replay's own simulation; a replay's viewer has no command source, so
-- the banner is for another player's resume). Run by run_test_ui3.ps1 with -Replay <that game's LastGame.SCFAReplay>; with
-- -Options 'ReforgedMode=vanilla' (the Vanilla game's replay): the banner has no second line.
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
local shown = {}
local ann = import('/lua/ui/game/announcement.lua')
local realAnnounce = ann.CreateAnnouncement
ann.CreateAnnouncement = function(text, control, secondary)
    table.insert(shown, { text = text, secondary = secondary })
    return realAnnounce(text, control, secondary)
end
ForkThread(function()
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local waited = 0
    local function resumed()
        local n = 0
        for _, b in shown do
            if string.find(tostring(b.text), 'Resumed', 1, true) then n = n + 1 end
        end
        return n
    end
    while resumed() < 2 and waited < 240 do WaitSeconds(1) waited = waited + 1 end
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged") .. " replay, " .. resumed() .. " resume banners after " .. waited .. " s")
    check("the replay shows its resume banners", resumed() >= 2, true)
    local named = 0
    for _, b in shown do
        if string.find(tostring(b.text), 'Resumed', 1, true) and type(b.secondary) == 'string' and string.sub(b.secondary, 1, 3) == 'By ' then
            named = named + 1
        end
    end
    if vanilla then
        check("Vanilla: no banner names anyone", named, 0)
    else
        check("a resume banner names who resumed", named >= 1, true)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
