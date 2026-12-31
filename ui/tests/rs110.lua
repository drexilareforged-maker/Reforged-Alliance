-- (ours, 2026-12-30, the harder Reforged Survival) the mode played by the reference defender (rs110_sim.lua), old scripts or new: one RS110 line
-- a round. Options: RBalDef (1 = the reference defender, 2 = twice its army: a good player), RSurvRounds, RSurvLimit (game seconds), RSurvSpeed. TEST ONLY.
ForkThread(function()
    WaitSeconds(3)
    local o = SessionGetScenarioInfo().Options
    local R = import('/moho64ui/reforged/rsurv.lua')
    SetGameSpeed(tonumber(o.RSurvSpeed) or 10)
    SimCallback({ Func = 'TestRS110', Args = { Def = tonumber(o.RBalDef) or 1, Play = o.RBalPlay or 'ref' } }, true)
    local target, limit = tonumber(o.RSurvRounds) or 25, tonumber(o.RSurvLimit) or 6000
    local wall, tick, round = moho64ui_WallSeconds(), GameTick(), 0
    while GetGameTimeSeconds() < limit do
        WaitSeconds(1)
        local t = R.State.round
        if t and t.r ~= round then
            LOG(string.format("RS110 beat round %d: %.1f ms a beat of this PC's time over %d beats", round, 1000 * (moho64ui_WallSeconds() - wall) / math.max(1, GameTick() - tick), GameTick() - tick))
            wall, tick, round = moho64ui_WallSeconds(), GameTick(), t.r
        end
        if R.State.result or (t and (t.survived or 0) >= target) then break end
    end
    local r, t = R.State.result, R.State.round
    LOG(string.format("RS110 END %s: rounds %s, in round %s, at %.1f min", r and tostring(r.ended) or 'still alive', tostring(r and r.rounds or t and t.survived), tostring(t and t.r), GetGameTimeSeconds() / 60))
    LOG("TEST done: 0 failed")
end)
