-- [ui3] (ours, 2026-12-11; Q3-ui3) The game's own score sync (Sync.Score, every second) in a Reforged game: a player's
-- game is told no enemy's income, spending or mass and energy made (zeros, the tables' shape kept) while the game goes
-- on, and their own and their allies' in full; a watcher's game, and every game once the game is over, every army's
-- (the score screen's figures whole). Our fixes' aibrain.lua hook (6.).
-- Run by work/ui3/checks/run_test_ui3.ps1 -Test score_sync_ui3.lua -ThreeArmies -SimTest score_sync_sim.lua: Seton's
-- Clutch, 1 the player and 2 an allied AI on one team, 3 an enemy AI; cheats on. With -Options 'ReforgedMode=vanilla'
-- it checks that a Vanilla game tells every army's, as the original.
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
-- the sum of every number in a table (and the tables in it)
local function Sum(t)
    local n = 0
    for _, v in (type(t) == 'table' and t or {}) do
        if type(v) == 'number' then n = n + v elseif type(v) == 'table' then n = n + Sum(v) end
    end
    return n
end
local function Told(i)
    local scores = import('/lua/ui/game/score.lua').currentScores
    return type(scores) == 'table' and scores[i] or nil
end
local function Made(s)
    return s and s.resources and s.resources.massin and s.resources.massin.total or 0
end

ForkThread(function()
    WaitSeconds(20)  -- (every army has made some mass)
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    local vanilla = options.ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged") .. ", focus " .. tostring(GetFocusArmy()))
    local s1, s2, s3 = Told(1), Told(2), Told(3)
    check("the score sync tells of three armies", s1 ~= nil and s2 ~= nil and s3 ~= nil, true)
    if not (s1 and s2 and s3) then return done() end
    check("the player's mass made told", Made(s1) > 0, true)
    check("the ally's mass made told", Made(s2) > 0, true)
    LOG(string.format("TEST note: mass made told: %.0f, %.0f, %.0f; the enemy's resources sum %.1f, general mass %s",
        Made(s1), Made(s2), Made(s3), Sum(s3.resources), tostring(s3.general and s3.general.mass)))
    if vanilla then
        check("Vanilla: the enemy's mass made told, as the original", Made(s3) > 0, true)
        return done()
    end
    check("the enemy's income, spending and mass made not told (all zero)", Sum(s3.resources), 0)
    check("the enemy's mass and energy made not told", s3.general and (s3.general.mass + s3.general.energy), 0)
    check("the enemy's tables keep their shape (the score screen reads them)", s3.resources and s3.resources.massin
        and type(s3.resources.massin.rate) == 'number' and type(s3.resources.energyover) == 'number', true)
    check("the enemy's score still told", type(s3.general and s3.general.score), 'number')
    local acc = import('/lua/ui/game/scoreaccum.lua').scoreData.current
    check("the score screen's data: the enemy's zero too", Made(acc[3]), 0)

    -- a watcher (the player made one: the focus on nobody, as cheats allow) is told every army's
    ConExecute('SetFocusArmy -1')
    WaitSeconds(2.5)
    check("a watcher: the enemy's mass made told", Made(Told(3)) > 0, true)
    -- back to the player (the console's army numbers count from 0)
    ConExecute('SetFocusArmy 0')
    WaitSeconds(0.5)
    check("the player again", GetFocusArmy(), 1)
    WaitSeconds(2.5)
    check("the player again: the enemy's not told", Made(Told(3)), 0)

    -- once the game is over (victory.lua's gameOver: the score screen's last figures) every army's
    SimCallback({ Func = 'UI3GameOver', Args = {} })
    WaitSeconds(2.5)
    check("the game over: the enemy's mass made told", Made(Told(3)) > 0, true)
    check("the game over: the score screen's data whole", Made(import('/lua/ui/game/scoreaccum.lua').scoreData.current[3]) > 0, true)
    done()
end)
