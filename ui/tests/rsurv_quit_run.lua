-- Reforged Survival: a player who LEAVES the run. The interface only watches (as rsurv_plain_run.lua); after RSurvRounds rounds are cleared and
-- the next build phase has run RSurvAfter seconds it leaves the game the way RSurvQuit says: 'end' = SessionEndGame() (the order the game's
-- Exit and Quit take first; then the result with ended=quit must come), 'endexit' = SessionEndGame() and ExitApplication() in the same breath, 'exit' = ExitApplication() at once (nothing the mode can hear; the log's
-- last result line is then the checkpoint of the last round cleared). TEST ONLY.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(4)
    local opts = SessionGetScenarioInfo().Options
    local target = tonumber(opts.RSurvRounds) or 2
    local after = tonumber(opts.RSurvAfter) or 4
    local how = opts.RSurvQuit or 'end'
    local R = import('/moho64ui/reforged/rsurv.lua')
    if tonumber(opts.RSurvSpeed) then SetGameSpeed(tonumber(opts.RSurvSpeed)) end
    local waited, limit = 0, tonumber(opts.RSurvLimit) or 20000
    local atBuild = nil
    while waited < limit do
        WaitSeconds(1)
        waited = waited + 1
        local t = R.State.round
        if R.State.result then LOG("PLAIN the run ended by itself"); break end
        if t and (t.survived or 0) >= target and t.ph == 'build' then
            atBuild = atBuild or waited
            if waited - atBuild >= after then
                local want = t.survived
                LOG(string.format("PLAIN leaving (%s) with %d rounds cleared, in round %d, %d seconds so far", how, want, t.r or 0, t.sec or 0))
                if how == 'exit' then
                    WaitSeconds(0.5)
                    ExitApplication()
                    return
                end
                check("the game is not over", SessionIsGameOver(), false)
                SessionEndGame()
                if how == 'endexit' then ExitApplication(); return end   -- (the order and the end of the program in the same breath)
                local until_ = waited + 10
                while not R.State.result and waited < until_ do WaitSeconds(0.2); waited = waited + 0.2 end
                local r = R.State.result
                check("a result came when the player left", r ~= nil, true)
                if r then
                    check("it says ended=quit", r.ended, 'quit')
                    check("it holds the rounds cleared", r.rounds, want)
                    check("it holds the round the player was in", r.round, t.r)
                    check("it holds the time", (r.seconds or 0) > 0 and (r.seconds or 0) >= (t.sec or 0), true)
                    check("it holds the mode", r.mode, 'ranked')
                end
                break
            end
        end
    end
    LOG("PLAIN done after " .. waited .. " s")
    LOG("TEST done: " .. failed .. " failed")
end)
