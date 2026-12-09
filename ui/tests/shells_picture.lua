-- A picture of tank shells in flight (ours, 2026-12-08: a player's report, "the UEF rounds for Tier 1 tanks look
-- bugged"), for a person to look at: run by tools/reforged_tests.ps1 -Test shells_picture.lua with a window and a
-- capture (-More '--window,--size,1600x900,--window-capture,<prefix>', MOHO64UI_CAPTURE_FRAME). Six of the player's
-- tanks (the game option ShellsUnit, by default the Striker uel0201) are made beside the commander and four enemy
-- tanks (url0107; ShellsEnemy, ShellsEnemyCount) ShellsEnemyAt map units east of them (by default 30); the camera looks on from the side, between
-- them (ShellsView = "heading,pitch,zoom", radians, radians, map units; by default 1.57, 0.5, 34). The game is paused
-- at camera step ShellsPauseAt (tenths of a second; 60) so a capture frame finds the shells in the air.
ForkThread(function()
    WaitSeconds(4)
    local cdr = GetArmyAvatars()[1]
    if not cdr then LOG("TEST FAIL: no commander") return end
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local unit = o.ShellsUnit or 'uel0201'
    local enemyAt = tonumber(o.ShellsEnemyAt or '') or 30
    local view = { 1.57, 0.5, 34 }
    if o.ShellsView then
        local i = 1
        for v in string.gfind(o.ShellsView, "[^,]+") do view[i] = tonumber(v) i = i + 1 end
    end
    local pauseAt = tonumber(o.ShellsPauseAt or '') or 60
    local home = cdr:GetPosition()
    local at = { home[1] + 16, home[2], home[3] + 20 }
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = unit, x = at[1], z = at[3], count = 6 } })
    local enemy = o.ShellsEnemy or 'url0107'
    SimCallback({ Func = 'TestSpawn', Args = { army = 3, bp = enemy, x = at[1] + enemyAt, z = at[3], count = tonumber(o.ShellsEnemyCount or '') or 4 } })
    LOG(string.format("TEST note: %s at %.0f, %.0f; the enemy %d east; the view %.2f %.2f %.0f; paused at step %d",
        unit, at[1], at[3], enemyAt, view[1], view[2], view[3], pauseAt))
    local middle = { at[1] + (15 + enemyAt) / 2, home[2], at[3] }
    for i = 1, 4000 do
        GetCamera('WorldCamera'):SnapTo(middle, { view[1], view[2], 0 }, view[3])
        if i == pauseAt then
            SessionRequestPause()
            LOG("TEST note: paused for the picture at step " .. i)
        end
        WaitSeconds(0.1)
    end
end)
