-- Survival test, the interface's side: sends TestSurvival (survival_test_sim.lua, the mode from the game option SurvivalTest), then
-- waits for the mode's end (Sync.ReforgedSurvival 'end') or `limit` game seconds, logging what the interface showed
-- (reforged/survival.lua State), then "TEST done" with the checks: the interface got the status, and (when SurvivalExpect is
-- 'win' or 'lose') the end was that.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(3)
    local opts = SessionGetScenarioInfo().Options
    local limit = tonumber(opts.SurvivalLimit) or 6000
    local S = import('/moho64ui/reforged/survival.lua')
    if opts.SurvivalLang then S.Config.language = opts.SurvivalLang end
    SimCallback({ Func = 'TestSurvival', Args = {} }, true)
    local waited = 0
    local endEvent = nil
    while waited < limit do
        WaitSeconds(1)
        waited = waited + 1
        local t = S.State.last
        if math.mod(waited, 60) == 0 and t then
            LOG(string.format("SURV t=%d state=%s wave=%s/%s next=%s in %ss alive=%s nests=%s/%s", waited, tostring(t.s), tostring(t.w), tostring(t.n),
                tostring(t.next), tostring(t.t), tostring(t.alive), tostring(t.nests), tostring(t.nestsTotal)))
        end
        if S.State.ended then break end
    end
    for i, line in S.State.lines do LOG("SURV notice " .. i .. ": " .. line) end
    LOG("SURV panel: " .. tostring(S.State.panel[1]) .. " | " .. tostring(S.State.panel[2]) .. " | " .. tostring(S.State.panel[3]))
    check("the interface got the mode's status", S.State.last ~= nil, true)
    if not opts.SurvivalOpen then check("the mode ended", S.State.ended, true) end
    local want = opts.SurvivalExpect
    if want then
        local lines = S.State.endLines or {}
        local first = lines[1] or ''
        local got = string.find(first, 'Victory', 1, true) and 'win' or (string.find(first, 'Defeat', 1, true) and 'lose' or first)
        check("the end was " .. want, got, want)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
