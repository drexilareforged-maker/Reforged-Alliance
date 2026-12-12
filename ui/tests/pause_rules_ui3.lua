-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-089) Pause and resume rules (/moho64ui/reforged/pauserules.lua, our hook of
-- /lua/ui/game/gamemain.lua, which puts the rule on the global SessionResume). Run by work/ui3/checks/run_test_ui3.ps1
-- -Test pause_rules_ui3.lua -ThreeArmies; cheats on. The test game has the one human, so the other players' command
-- sources (and a second one for the player) are stood in for (SessionGetCommandSourceNames, SessionGetLocalCommandSource,
-- SessionSendChatMessage), the program's own pause being real:
-- - one command source (single player): a resume is immediate;
-- - the player who paused resumes at once; another, 3 seconds into the pause, is refused: the game stays paused and the
--   chat is told "wants to resume the game but has to wait 7 seconds" (once a second at most); after 11 seconds the resume
--   goes through; in a replay and once the game is over it is immediate whoever paused.
-- With -Options 'ReforgedMode=vanilla': the game's own, any player resumes at once.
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
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end

ForkThread(function()
    WaitSeconds(5)
    local rules = import('/moho64ui/reforged/pauserules.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local G = getfenv(0)
    local real = { names = G.SessionGetCommandSourceNames, source = G.SessionGetLocalCommandSource, send = G.SessionSendChatMessage,
        replay = G.SessionIsReplay, over = G.SessionIsGameOver }
    local sent = {}
    G.SessionSendChatMessage = function(msg) table.insert(sent, msg) end
    local function others(on)
        G.SessionGetCommandSourceNames = on and function() return { 'Commander', 'Other' } end or real.names
        G.SessionGetLocalCommandSource = on and function() return 1 end or real.source
    end
    local function pause()
        SessionRequestPause()
        local waited = 0
        while not SessionIsPaused() and waited < 10 do WaitSeconds(0.25) waited = waited + 0.25 end
        WaitSeconds(0.5)
    end
    local function resume()
        G.SessionResume()
        WaitSeconds(1.5)
    end
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))

    -- 1. one command source: immediate
    pause()
    check("paused", SessionIsPaused(), true)
    check("the program told the rules who paused", rules.State.by ~= nil, true)
    check("one player: the rule is off", rules.Applies(), false)
    resume()
    check("one player: resumed at once", SessionIsPaused(), false)

    -- 2. several players: the player who paused resumes at once
    others(true)
    check("other players there: the rule is " .. (vanilla and "off (Vanilla)" or "on"), rules.Applies(), not vanilla)
    pause()
    check("paused again", SessionIsPaused(), true)
    check("by this player (source 1)", rules.State.by, 1)
    resume()
    check("the one who paused resumes at once", SessionIsPaused(), false)

    -- 3. another player 3 seconds into the pause
    pause()
    rules.State.by = 2
    rules.State.since = GetSystemTimeSeconds() - 3
    G.SessionResume()   -- (no wait after it: the next refusal must come within a second)
    if vanilla then
        WaitSeconds(1.5)
        check("Vanilla: any player resumes at once", SessionIsPaused(), false)
        check("Vanilla: nothing posted", table.getn(sent), 0)
        check("Vanilla: no refusal", rules.State.denied, 0)
        G.SessionGetCommandSourceNames, G.SessionGetLocalCommandSource, G.SessionSendChatMessage = real.names, real.source, real.send
        done()
        return
    end
    WaitSeconds(0.1)
    check("another player, 3 seconds in: the game stays paused", SessionIsPaused(), true)
    check("  one refusal", rules.State.denied, 1)
    check("  the chat is told", table.getn(sent), 1)
    check("  to everyone", sent[1] and sent[1].to, 'all')
    check("  what the player waits for", sent[1] and sent[1].text, "wants to resume the game but has to wait 7 seconds")
    G.SessionResume()
    check("again at once: refused again", rules.State.denied, 2)
    check("  but not posted twice in a second", table.getn(sent), 1)
    WaitSeconds(1.2)
    G.SessionResume()
    check("a second later: posted again", table.getn(sent), 2)
    check("  with the time left", sent[2] and sent[2].text, "wants to resume the game but has to wait 6 seconds")
    check("  still paused", SessionIsPaused(), true)

    -- 4. after 11 seconds
    rules.State.since = GetSystemTimeSeconds() - 11
    resume()
    check("11 seconds in: any player resumes", SessionIsPaused(), false)

    -- 5. a game that is over, and a replay: at once
    pause()
    rules.State.by = 2
    rules.State.since = GetSystemTimeSeconds()
    G.SessionIsGameOver = function() return true end
    check("a game that is over: the rule is off", rules.Applies(), false)
    resume()
    check("  resumed at once", SessionIsPaused(), false)
    G.SessionIsGameOver = real.over
    pause()
    rules.State.by = 2
    rules.State.since = GetSystemTimeSeconds()
    G.SessionIsReplay = function() return true end
    check("a replay: the rule is off", rules.Applies(), false)
    resume()
    check("  resumed at once", SessionIsPaused(), false)
    G.SessionIsReplay = real.replay
    G.SessionGetCommandSourceNames, G.SessionGetLocalCommandSource, G.SessionSendChatMessage = real.names, real.source, real.send
    done()
end)
