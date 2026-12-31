-- (ours, 2026-12-26; TODO 85) the lobby's Scores of Enemies: run with -Options 'ReforgedScores=team' (hidden) and without (shown); SimTest score_sync_sim.lua
import('/lua/user/prefs.lua').SetOption('reforged_score_table', 'two')  -- (this test reads the two tables' lines; the one: scoretable298.lua)
ForkThread(function()
    local bad = 0
    local function check(what, ok, more) if not ok then bad = bad + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. (more and (': ' .. more) or '')) end
    WaitSeconds(12)
    local score = import('/lua/ui/game/score.lua')
    local hidden = SessionGetScenarioInfo().Options.ReforgedScores == 'team'
    local function Text(army) for _, line in score.controls.armyLines do if line.armyID == army then return line.score:GetText() end end end
    local function Told(army) local s = score.currentScores[army] return s and s.general.score, s and s.general.built and s.general.built.count, s and s.ReforgedHidden end
    for army, who in { 'own', 'ally', 'enemy' } do
        local n, built = Told(army)
        local secret = hidden and army == 3
        LOG('TEST note: ' .. who .. ' score ' .. tostring(n) .. ' built ' .. tostring(built) .. ' panel ' .. tostring(Text(army)))
        if secret then
            check(who .. ': nothing told', n == 0 and built == 0)
            check(who .. ': a dash in the panel', Text(army) == '-', tostring(Text(army)))
        else
            check(who .. ': told', built and built > 0, tostring(built))
            check(who .. ': a number in the panel', tonumber(Text(army)) ~= nil, tostring(Text(army)))
        end
    end
    SimCallback({ Func = 'UI3GameOver', Args = {} }, false)
    WaitSeconds(3)
    local n, built, mark = Told(3)
    check('the game over: the enemy is told', built and built > 0 and not mark, tostring(n) .. ' ' .. tostring(built))
    check('the game over: a number in the panel', tonumber(Text(3)) ~= nil, tostring(Text(3)))
    LOG('TEST done: ' .. bad .. ' failed') ExitApplication()
end)
