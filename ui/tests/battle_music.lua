-- The battle music (a player's report on ui-56, 2026-12-11: "When player units receive damage ... music doesn't change",
-- in a skirmish and when observing one player). The original's engine calls /lua/ui/game/gamemain.lua
-- OnFocusArmyUnitDamaged(unit) for each unit of the focus army whose health the beat's sync lowers; the original's
-- UserMusic.NotifyBattle counts those calls and, past 20 within 3 s gaps, starts the battle music, and the peace music
-- 20 s after the last. Ours never made the call (engine: ui/user/user_units.cpp [battle-music]). Here, with test fights
-- spawned (the test callback TestSpawn): the calls come for the player's own hurt units only, the battle music starts and
-- later the peace music; with the view on another army (as an observer watching one player: SetFocusArmy, cheats on)
-- the calls come for that army's units only and the battle music starts again; with no focus army, none come.
-- Run with work/bugs2/run_test.ps1 -Callbacks -ThreeArmies (the player 1, an allied Reforged AI 2, an enemy Rush AI 3
-- on Seton's Clutch). Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

ForkThread(function()
    WaitSeconds(5)
    local gamemain = import('/lua/ui/game/gamemain.lua')
    local music = import('/lua/UserMusic.lua')
    local cdr = GetArmyAvatars() and GetArmyAvatars()[1]
    check("the original's OnFocusArmyUnitDamaged is there", type(gamemain.OnFocusArmyUnitDamaged), 'function')
    check("the original's music script is there", type(music.NotifyBattle), 'function')
    if not cdr or type(gamemain.OnFocusArmyUnitDamaged) ~= 'function' then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    -- what comes: the calls (by the unit's army against the focus army), and the music's switches
    local seen = { calls = 0, wrong = 0, whole = 0, battle = 0, peace = 0, armies = {} }
    local Damaged = gamemain.OnFocusArmyUnitDamaged
    gamemain.OnFocusArmyUnitDamaged = function(unit)
        seen.calls = seen.calls + 1
        local army = unit:GetArmy()
        seen.armies[army] = (seen.armies[army] or 0) + 1
        if army ~= GetFocusArmy() then seen.wrong = seen.wrong + 1 end
        if unit:GetHealth() >= unit:GetMaxHealth() then seen.whole = seen.whole + 1 end
        return Damaged(unit)
    end
    local Battle, Peace = music.StartBattleMusic, music.StartPeaceMusic
    music.StartBattleMusic = function() seen.battle = seen.battle + 1; LOG("TEST note: the battle music at tick " .. GameTick()); return Battle() end
    music.StartPeaceMusic = function() seen.peace = seen.peace + 1; LOG("TEST note: the peace music at tick " .. GameTick()); return Peace() end
    local function reset() seen.calls, seen.wrong, seen.whole, seen.battle, seen.peace, seen.armies = 0, 0, 0, 0, 0, {} end
    local function armies()
        local out = {}
        for a, n in seen.armies do table.insert(out, a .. ':' .. n) end
        table.sort(out)
        return table.concat(out, ' ')
    end
    -- a fight: six tanks of each army, `gap` apart (14 unless given), both told to attack-move onto the other. (Spawned
    -- while the view is the player's own: the simulation takes the test's orders from the player's army only, so the
    -- view goes to another army after.)
    local home = cdr:GetPosition()
    local function fight(dx, dz, armyA, armyB, gap)
        gap = gap or 14
        local x, z = home[1] + dx, home[3] + dz
        SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0201', army = armyA, x = x, z = z, count = 6, dx = 3, tox = x, toz = z + gap } }, false)
        SimCallback({ Func = 'TestSpawn', Args = { bp = 'url0107', army = armyB, x = x, z = z + gap, count = 6, dx = 3, tox = x, toz = z } }, false)
    end
    local function waitFor(test, seconds)
        local t = 0
        while t < seconds and not test() do
            WaitSeconds(0.5)
            t = t + 0.5
        end
        return t
    end

    -- 1. the player's own game: the player's tanks against the enemy's
    reset()
    fight(-40, -10, 1, 3)
    local took = waitFor(function() return seen.battle > 0 end, 40)
    LOG(string.format("TEST note: own game: %d calls in %.1f s (%s), battle music %d", seen.calls, took, armies(), seen.battle))
    check("the player's hurt units are told to the music", seen.calls >= 21, true)
    check("only the focus army's units", seen.wrong, 0)
    check("each of them hurt", seen.whole, 0)
    check("the battle music starts", seen.battle >= 1, true)
    -- 2. 20 s after the last hurt the peace music comes back
    took = waitFor(function() return seen.peace > 0 end, 90)
    LOG(string.format("TEST note: the peace music after %.1f s more", took))
    check("the peace music comes back after the fight", seen.peace >= 1, true)

    -- 3. watching another army (as an observer who picks one player): the enemy's view. Its tanks take the bots' quick
    -- shots this time (as the player's did in 1). Beside the calls, the watched army's land units' health is read
    -- every tenth of a second here: each drop seen so must have come as a call (a drop within one beat is one call;
    -- the reads can only see fewer).
    fight(40, -10, 3, 1, 40)
    WaitSeconds(0.3)
    SetFocusArmy(3)
    WaitSeconds(0.5)
    check("the view is on army 3", GetFocusArmy(), 3)
    reset()
    local polled = { drops = 0, on = true }
    ForkThread(function()
        local last = {}
        while polled.on do
            local before = GetSelectedUnits()
            UISelectionByCategory('MOBILE LAND', false, false, false, false)
            local list = GetSelectedUnits() or {}
            SelectUnits(before)
            for _, u in list do
                local id, h = u:GetEntityId(), u:GetHealth()
                if last[id] and h < last[id] then polled.drops = polled.drops + 1 end
                last[id] = h
            end
            WaitSeconds(0.1)
        end
    end)
    took = waitFor(function() return seen.battle > 0 end, 40)
    LOG(string.format("TEST note: army 3 watched: %d calls in %.1f s (%s), battle music %d", seen.calls, took, armies(), seen.battle))
    WaitSeconds(10)
    polled.on = false
    LOG(string.format("TEST note: army 3 watched, %.1f s on: %d calls, %d drops read", took + 10, seen.calls, polled.drops))
    check("the watched army's hurt units are told", seen.calls >= 21, true)
    check("every drop of health read came as a call", seen.calls >= polled.drops, true)
    check("only the watched army's units", seen.wrong, 0)
    check("none of the player's own", seen.armies[1] or 0, 0)
    check("the battle music starts for the watched army", seen.battle >= 1, true)

    -- 4. no focus army (an observer watching every army): no calls, while the player's tanks fight
    SetFocusArmy(1)
    WaitSeconds(1)
    fight(0, 40, 1, 3, 40)
    WaitSeconds(0.3)
    SetFocusArmy(-1)
    WaitSeconds(0.5)
    check("no focus army", GetFocusArmy(), -1)
    reset()
    WaitSeconds(15)
    LOG(string.format("TEST note: no focus army: %d calls (%s)", seen.calls, armies()))
    check("with no focus army no unit is told", seen.calls, 0)
    SetFocusArmy(1)
    WaitSeconds(1)
    -- (that fight did happen: the player's tanks there are fewer than six or hurt)
    local before = GetSelectedUnits()
    UISelectionByCategory('MOBILE LAND TECH1 UEF', false, false, false, false)
    local hurt, near = 0, 0
    for _, u in GetSelectedUnits() or {} do
        local p = u:GetPosition()
        if math.abs(p[1] - home[1]) < 30 and p[3] > home[3] + 25 then
            near = near + 1
            if u:GetHealth() < u:GetMaxHealth() then hurt = hurt + 1 end
        end
    end
    SelectUnits(before)
    LOG(string.format("TEST note: the unwatched fight: %d of the player's tanks left there, %d hurt", near, hurt))
    check("the unwatched fight did happen", near < 6 or hurt > 0, true)
    gamemain.OnFocusArmyUnitDamaged = Damaged
    music.StartBattleMusic, music.StartPeaceMusic = Battle, Peace
    LOG("TEST done: " .. failed .. " failed")
end)
