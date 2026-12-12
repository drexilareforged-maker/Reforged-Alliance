-- Reforged commanders at work (task Q3-sim area "Commanders", 2026-12-11; F-sim-200, 201, 203, 204, 206): the Reforged
-- hooks of /lua/sim/Unit.lua and of the commanders' and drones' scripts (package "commanders").
--   1. the warp-in takes orders: the commander's script lifts the block on its command queue (Vanilla: the game's own block);
--   2. installing an enhancement the commander stands still, and walks again when it is called off;
--   3. building holds the missile launcher an enhancement switched on, and lets it go after;
--   4. drones: a drone told to assist something else goes back to its owner when the owner starts building, and an
--      engineer guarding the drone follows the drone's job (repair what it helps build, then guard it again);
--   5. commander deaths: an enemy's commander killed by ours, an ally's by our tank (a teamkill) and an ally's by a
--      commander's blast (not one) are told to the interface.
-- Run as tools/reforged_tests.ps1's game (cheats on) with builder cmd's own test callbacks (work/cmd/tools/
-- test_callbacks_cmd.lua, run_test_cmd.ps1 -MoreCallbacks), once as it is and once with ReforgedMode = 'vanilla'.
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

local captured, spawned, deaths = {}, {}, {}
local onSync = OnSync
OnSync = function()
    if Sync and Sync.ReforgedTestFacts then
        for k, v in Sync.ReforgedTestFacts do captured[k] = v end
    end
    if Sync and Sync.ReforgedTestSpawned then
        for k, v in Sync.ReforgedTestSpawned do spawned[k] = v end
    end
    if Sync and Sync.ReforgedCommanderKilled then
        for _, v in Sync.ReforgedCommanderKilled do table.insert(deaths, v) end
    end
    return onSync()
end

ForkThread(function()
    local asked = 0
    local function facts(id, fields, units)
        asked = asked + 1
        local tag = 'f' .. asked
        SimCallback({ Func = 'TestUnitFacts', Args = { id = id, tag = tag, fields = fields or {}, units = units or {} } })
        local waited = 0
        while not captured[tag] and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return captured[tag] or {}
    end
    local function make(army, bp, x, z)
        asked = asked + 1
        local tag = 's' .. asked
        SimCallback({ Func = 'TestSpawnIds', Args = { army = army, bp = bp, x = x, z = z, tag = tag, hold = true } })
        local waited = 0
        while spawned[tag] == nil and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return spawned[tag] or nil
    end
    local function same(a, b) return a ~= nil and b ~= nil and a ~= false and b ~= false and tostring(a) == tostring(b) end

    -- 1. the warp-in takes orders: the commander's script lifts the block on its command queue at once (a hidden
    -- commander cannot be selected, so the flag its script keeps is what shows it; a script's own move runs at once in
    -- both games)
    WaitSeconds(0.3)
    local acu = GetArmyAvatars()[1]
    local cdr = acu and acu:GetEntityId()
    local p = acu and acu:GetPosition()
    if cdr then SimCallback({ Func = 'TestMove', Args = { id = cdr, x = p[1] + 6, z = p[3] } }) end
    WaitSeconds(4.5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local f = facts(cdr, { 'ReforgedWarpUnblocked' })
    check("the warp-in's command queue is let free" .. (vanilla and " (Vanilla: the game's own block)" or ""),
        f.ReforgedWarpUnblocked, (not vanilla) and true or nil)
    SimCallback({ Func = 'TestHoldFire', Args = { id = cdr } })
    SimCallback({ Func = 'TestRich', Args = { army = 1 } })
    WaitSeconds(1)

    -- 2. standing still while installing an enhancement
    SelectUnits({ acu })
    WaitSeconds(0.2)
    IssueCommand("UNITCOMMAND_Script", { TaskName = "EnhanceTask", Enhancement = "AdvancedEngineering" }, true)
    WaitSeconds(3)
    f = facts(cdr)
    LOG(string.format("TEST note: enhancing: work %.3f, immobile %s", f.work or -1, tostring(f.immobile)))
    check("the enhancement is under way", (f.work or 0) > 0, true)
    check("the commander stands still while enhancing" .. (vanilla and " (Vanilla: not)" or ""), f.immobile, not vanilla)
    SimCallback({ Func = 'TestMove', Args = { id = cdr, x = p[1] + 2, z = p[3] + 6 } })
    WaitSeconds(1)
    f = facts(cdr)
    check("called off by a move: it may walk again", f.immobile, false)
    SelectUnits(nil)
    WaitSeconds(4)

    -- 3. the missile launcher is held off while building
    SimCallback({ Func = 'TestEnhance', Args = { id = cdr, enh = 'TacticalMissile' } })
    WaitSeconds(0.5)
    if not vanilla then
        f = facts(cdr, { 'ReforgedWeaponsHeld' })
        check("the launcher is on through its enhancement", f.upw and f.upw.TacMissile, true)
        p = acu:GetPosition()
        SimCallback({ Func = 'TestBuild', Args = { id = cdr, bp = 'ueb1101', x = p[1] + 6, z = p[3] + 6 } })
        local held, t = nil, 0
        while t < 20 and not held do
            WaitSeconds(0.5)
            t = t + 0.5
            held = facts(cdr, { 'ReforgedWeaponsHeld' }).ReforgedWeaponsHeld
        end
        check("while building, the launcher is held", held, true)
        local free, t2 = nil, 0
        while t2 < 60 and not free do
            WaitSeconds(0.5)
            t2 = t2 + 0.5
            free = not facts(cdr, { 'ReforgedWeaponsHeld' }).ReforgedWeaponsHeld
        end
        LOG(string.format("TEST note: held from %.1f s, let go %.1f s after", t, t2))
        check("after the build, the launcher is let go", free, true)
        check("and still on through its enhancement", facts(cdr).upw.TacMissile, true)
    end

    -- 4. drones
    if not vanilla then
        SimCallback({ Func = 'TestEnhance', Args = { id = cdr, enh = 'LeftPod' } })
        WaitSeconds(2)
        local drone = facts(cdr, {}, { 'LeftPod' }).LeftPod
        check("a drone", drone and true or false, true)
        p = acu:GetPosition()
        local factory = make(1, 'ueb0101', p[1] - 16, p[3] + 10)
        local eng = make(1, 'uel0105', p[1] - 4, p[3] - 4)
        if drone and factory and eng then
            SimCallback({ Func = 'TestGuard', Args = { id = drone, target = factory } })
            WaitSeconds(2)
            check("the drone assists the factory", same(facts(drone).guarded, factory), true)
            SimCallback({ Func = 'TestGuard', Args = { id = eng, target = drone } })
            WaitSeconds(1)
            SimCallback({ Func = 'TestBuild', Args = { id = cdr, bp = 'ueb1101', x = p[1] + 8, z = p[3] - 8 } })
            local back, t = false, 0
            while t < 20 and not back do
                WaitSeconds(0.5)
                t = t + 0.5
                back = same(facts(drone).guarded, cdr)
            end
            check("the owner builds: the drone assists its owner again", back, true)
            local followed, t2 = false, 0
            while t2 < 20 and not followed do
                WaitSeconds(0.5)
                t2 = t2 + 0.5
                followed = (facts(eng).queue or 0) >= 2
            end
            check("the engineer guarding the drone helps with its job (repair, then guard again)", followed, true)
            -- an ally's engineer guarding the drone is not the owner's to command: its orders stay as they are
            local ally = make(2, 'uel0105', p[1] - 6, p[3] - 6)
            if ally then
                SimCallback({ Func = 'TestGuard', Args = { id = ally, target = drone } })
                WaitSeconds(1)
                local before = facts(ally).queue
                SimCallback({ Func = 'TestBuild', Args = { id = cdr, bp = 'ueb1101', x = p[1] + 12, z = p[3] - 8 } })
                WaitSeconds(8)
                local after = facts(ally)
                check("an ally's engineer guarding the drone: orders left alone", after.queue == before and same(after.guarded, drone), true)
            else
                check("an ally's engineer made", false, true)
            end
        end
    end

    -- 5. commander deaths (far from everything: a commander's death is a blast)
    -- (a commander's blast reaches 40: everything else stays 50 or more away)
    local enemy = make(3, 'xsl0001', p[1] + 55, p[3] - 50)
    local ally1 = make(2, 'ual0001', p[1] - 55, p[3] - 50)
    local ally2 = make(2, 'url0001', p[1] - 55, p[3] + 50)
    local tank = make(1, 'uel0201', p[1], p[3] - 62)
    WaitSeconds(1)
    deaths = {}
    if enemy then SimCallback({ Func = 'TestKillBy', Args = { id = enemy, by = cdr, kind = 'Normal' } }) end
    WaitSeconds(1.5)
    if ally1 and tank then SimCallback({ Func = 'TestKillBy', Args = { id = ally1, by = tank, kind = 'Normal' } }) end
    WaitSeconds(1.5)
    if ally2 and tank then SimCallback({ Func = 'TestKillBy', Args = { id = ally2, by = tank, kind = 'Deathnuke' } }) end
    WaitSeconds(2)
    LOG("TEST note: " .. table.getn(deaths) .. " commander deaths told")
    if vanilla then
        check("Vanilla: none told", table.getn(deaths), 0)
    else
        local function told(victim, teamkill)
            for _, d in deaths do
                if d.victim == victim and d.killer == 1 and d.teamkill == teamkill then return true end
            end
            return false
        end
        check("three deaths told", table.getn(deaths), 3)
        check("the enemy's commander, killed by ours: not a teamkill", told(3, false), true)
        check("an ally's commander killed by our tank: a teamkill", told(2, true), true)
        local blast = 0
        for _, d in deaths do if d.victim == 2 and not d.teamkill then blast = blast + 1 end end
        check("an ally's commander killed by a blast: not a teamkill", blast, 1)
    end

    LOG("TEST done: " .. failed .. " failed")
end)
