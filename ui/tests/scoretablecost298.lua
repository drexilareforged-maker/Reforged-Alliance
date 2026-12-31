-- (ours, 2026-12-30; TODO 298) What the score tables cost the interface in a busy game, the two and the one in turns: their
-- beat's work, their filling in, and the interface drawn once with each. Game option At: the game's seconds to measure at.
ForkThread(function()
    WaitSeconds(3)
    local hud, one, score = import('/moho64ui/reforged/hud.lua'), import('/moho64ui/reforged/scoretable.lua'), import('/lua/ui/game/score.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local wall = function() return moho64ui_WallSeconds() * 1000 end
    ConExecute('WLD_GameSpeed 10')
    local at = tonumber(SessionGetScenarioInfo().Options.At) or 600
    while GetGameTimeSeconds() < at do WaitSeconds(0.5) end
    ConExecute('WLD_GameSpeed 0')
    WaitSeconds(2)
    local units = 0
    for _, s in score.currentScores do units = units + (s.general.currentunits and s.general.currentunits.count or 0) end
    LOG('TEST note: game second ' .. math.floor(GetGameTimeSeconds()) .. ', ' .. units .. ' units, ' .. table.getn(one.State.rows) .. ' lines')
    SessionRequestPause()   -- (the simulation out of the measure; the same figures for both)
    moho64ui_MouseMove(400, 400)
    WaitSeconds(1)
    local sum = { two = { b = 0, r = 0, d = 0, f = 0 }, one = { b = 0, r = 0, d = 0, f = 0 } }
    local rounds = 6
    for round = 1, rounds do
        for _, m in { 'two', 'one' } do
            Prefs.SetOption('reforged_score_table', m) hud.RefreshBoard() WaitSeconds(0.5)
            local s = sum[m]
            local t = wall()
            for i = 1, 200 do score._OnBeat() end
            s.b = s.b + (wall() - t) / 200
            t = wall()
            for i = 1, 100 do hud.RefreshBoard() end
            s.r = s.r + (wall() - t) / 100
            t = wall()
            for i = 1, 20 do moho64ui_PixelAt(10, 10) end
            s.d = s.d + (wall() - t) / 20
            t = wall()
            WaitFrames(60)
            s.f = s.f + (wall() - t) / 60
        end
    end
    for _, m in { 'two', 'one' } do
        local s = sum[m]
        LOG(string.format('TEST note: %s: a beat %.4f ms, a filling in %.4f ms, a second of both (10 beats, %s) %.3f ms; the interface drawn %.3f ms; a frame of the paused game %.3f ms', m,
            s.b / rounds, s.r / rounds, m == 'one' and '2 fillings in at most' or '1 filling in', 10 * s.b / rounds + (m == 'one' and 2 or 1) * s.r / rounds, s.d / rounds, s.f / rounds))
    end
    LOG('TEST ' .. (sum.one.b * 10 + sum.one.r * 2 <= sum.two.b * 10 + sum.two.r and 'ok  ' or 'FAIL') .. ' the one costs no more than the two')
    LOG('TEST done')
end)
