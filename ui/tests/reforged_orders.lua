-- Reforged orders (task Q3-sim area "Orders", 2026-12-11; F-sim-102, 103, 105, 106, 107, 109): the interface's halves
-- (our hook of /lua/ui/game/commandmode.lua, /moho64ui/reforged/engineers.lua) and the simulation's (the Reforged hook
-- of /lua/SimCallbacks.lua, package "orders").
--   1. clear the orders of listed units, and of the selection; the empty note changes nothing;
--   2. best engineer leads: the tech 3 engineer leads, tech 1 engineers and a tank assist it, the commander keeps its
--      orders, the selection becomes the tech 3 engineer; of tech 2 engineers the most numerous faction leads;
--   3. stop engineer pathing: the walking commander stops;
--   4. three factories assisting each other in a loop: the command that closes the loop clears the target's orders;
--   5. Cybran engineering stations: the upgrade to tech 2 starts at once on a busy station.
-- In a Vanilla game none of it (a busy station's upgrade waits; the loop stays; the keys do nothing). Run as
-- tools/reforged_tests.ps1's game (cheats on) with builder cmd's own test callbacks (work/cmd/tools/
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

local issued = {}
local commandmode = import("/lua/ui/game/commandmode.lua")
local onIssued = commandmode.OnCommandIssued
commandmode.OnCommandIssued = function(command)
    local t = command and command.Target
    table.insert(issued, tostring(command and command.CommandType) .. "/" .. tostring(t and t.Type))
    return onIssued(command)
end

ForkThread(function()
    WaitSeconds(16)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local captured, spawned = {}, {}
    local onSync = OnSync
    OnSync = function()
        if Sync and Sync.ReforgedTestFacts then
            for k, v in Sync.ReforgedTestFacts do captured[k] = v end
        end
        if Sync and Sync.ReforgedTestSpawned then
            for k, v in Sync.ReforgedTestSpawned do spawned[k] = v end
        end
        return onSync()
    end
    local asked = 0
    local function facts(id)
        asked = asked + 1
        local tag = 'f' .. asked
        SimCallback({ Func = 'TestUnitFacts', Args = { id = id, tag = tag } })
        local waited = 0
        while not captured[tag] and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return captured[tag] or {}
    end
    local function make(bp, x, z)
        asked = asked + 1
        local tag = 's' .. asked
        SimCallback({ Func = 'TestSpawnIds', Args = { army = 1, bp = bp, x = x, z = z, tag = tag, hold = true } })
        local waited = 0
        while spawned[tag] == nil and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        local id = spawned[tag]
        return id, id and GetUnitById(tostring(id)) or nil
    end
    local function same(a, b) return a ~= nil and b ~= nil and tostring(a) == tostring(b) end
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local engineers = import('/moho64ui/reforged/engineers.lua')

    local acu = GetArmyAvatars()[1]
    if not acu then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local cdr = acu:GetEntityId()
    SimCallback({ Func = 'TestHoldFire', Args = { id = cdr } })
    local p = acu:GetPosition()
    local function walkAway(dx, dz)
        SimCallback({ Func = 'TestMove', Args = { id = cdr, x = p[1] + dx, z = p[3] + dz } })
        WaitSeconds(0.5)
    end

    -- 1. clear orders, the note
    if not vanilla then
        walkAway(40, 0)
        check("the commander walks", facts(cdr).queue, 1)
        SimCallback({ Func = 'ReforgedClearOrders', Args = { Ids = { cdr } } })
        WaitSeconds(0.5)
        check("its orders cleared by id", facts(cdr).queue, 0)
        walkAway(40, 0)
        SelectUnits({ acu })
        WaitSeconds(0.3)
        SimCallback({ Func = 'ReforgedClearOrders', Args = {} }, true)
        WaitSeconds(0.5)
        check("its orders cleared as the selection", facts(cdr).queue, 0)
        walkAway(-6, -6)
        SimCallback({ Func = 'ReforgedNote', Args = { text = 'a message', n = 3 } }, true)
        WaitSeconds(0.5)
        check("the note changes nothing", facts(cdr).queue, 1)
        SelectUnits(nil)
    end

    -- 2. best engineer leads
    local t3, t3u = make('uel0309', p[1] + 8, p[3] + 8)
    local e1, e1u = make('uel0105', p[1] + 10, p[3] + 8)
    local e2, e2u = make('uel0105', p[1] + 12, p[3] + 8)
    local tank, tanku = make('uel0201', p[1] + 8, p[3] + 12)
    check("engineers and a tank made", (t3u and e1u and e2u and tanku) and true or false, true)
    if t3u and e1u and e2u and tanku then
        walkAway(-20, 0)
        SelectUnits({ acu, e1u, t3u, e2u, tanku })
        WaitSeconds(0.3)
        engineers.Lead(false)
        WaitSeconds(1.5)
        if vanilla then
            check("Vanilla: the key does nothing", engineers.Last, 'vanilla')
        else
            local last = type(engineers.Last) == 'table' and engineers.Last or {}
            check("the tech 3 engineer leads", same(last.leader, t3), true)
            local sel = GetSelectedUnits() or {}
            check("the selection is the leading group", table.getn(sel) == 1 and same(sel[1]:GetEntityId(), t3), true)
            check("a tech 1 engineer assists the leader", same(facts(e1).guarded, t3), true)
            check("the other one too", same(facts(e2).guarded, t3), true)
            check("the tank too", same(facts(tank).guarded, t3), true)
            check("the commander keeps its walk", facts(cdr).queue, 1)
            check("the leader has no orders", facts(t3).queue, 0)
        end
        SelectUnits(nil)
    end
    if not vanilla then
        local a1, a1u = make('ual0208', p[1] - 8, p[3] + 8)
        local a2, a2u = make('ual0208', p[1] - 10, p[3] + 8)
        local u2, u2u = make('uel0208', p[1] - 12, p[3] + 8)
        if a1u and a2u and u2u then
            SelectUnits({ u2u, a1u, a2u })
            WaitSeconds(0.3)
            engineers.Lead(true)
            WaitSeconds(1.5)
            local last = type(engineers.Last) == 'table' and engineers.Last or {}
            check("tech 2: the more numerous faction leads (Aeon, 2 of 3)", same(last.leader, a1) and last.group, 2)
            check("the UEF one assists the Aeon leader", same(facts(u2).guarded, a1), true)
            SelectUnits(nil)
        else
            check("tech 2 engineers made", false, true)
        end
    end

    -- 3. stop engineer pathing
    if not vanilla then
        walkAway(60, 0)
        WaitSeconds(1.5)
        SelectUnits({ acu })
        WaitSeconds(0.2)
        engineers.StopPathing()
        WaitSeconds(1.5)
        local a = facts(cdr)
        WaitSeconds(2)
        local b = facts(cdr)
        local moved = (a.x and b.x) and math.sqrt((a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z)) or -1
        LOG(string.format("TEST note: after the stop the commander moved %.2f in 2 s (queue %s)", moved, tostring(b.queue)))
        check("the commander stopped walking", moved >= 0 and moved < 0.5, true)
        SelectUnits(nil)
    end

    -- 4. factories assisting each other in a loop (three of them: the game itself never lets two assist each other)
    local fa, fau = make('ueb0101', p[1] + 20, p[3] - 14)
    local fb, fbu = make('ueb0101', p[1] + 32, p[3] - 14)
    local fc, fcu = make('ueb0101', p[1] + 44, p[3] - 14)
    check("three factories made", (fau and fbu and fcu) and true or false, true)
    if fau and fbu and fcu then
        SimCallback({ Func = 'TestGuard', Args = { id = fa, target = fb } })
        SimCallback({ Func = 'TestGuard', Args = { id = fb, target = fc } })
        WaitSeconds(1.5)
        check("factory A assists B", same(facts(fa).guarded, fb), true)
        check("factory B assists C", same(facts(fb).guarded, fc), true)
        -- C is told to assist A: the interface's hook of the command (what a right-click makes) sends the check
        SelectUnits({ fcu })
        WaitSeconds(0.3)
        pcall(commandmode.OnCommandIssued, { CommandType = 'Guard', Units = { fcu }, Target = { Type = 'Entity', EntityId = fa } })
        WaitSeconds(1.5)
        local fA, fB = facts(fa), facts(fb)
        if vanilla then
            check("Vanilla: A still assists B (the loop stays)", same(fA.guarded, fb), true)
        else
            check("the loop is broken: A's orders cleared", fA.queue, 0)
            check("A no longer assists B", same(fA.guarded, fb), false)
            check("B still assists C", same(fB.guarded, fc), true)
        end
        SelectUnits(nil)
    end

    -- 5. Cybran engineering stations
    local s1, s1u = make('xrb0104', p[1] - 20, p[3] - 14)
    local s2, s2u = make('xrb0104', p[1] - 28, p[3] - 14)
    check("two engineering stations made", (s1u and s2u) and true or false, true)
    if s1u and s2u then
        -- the commander builds something long, so a station assisting it is busy
        SimCallback({ Func = 'TestRich', Args = { army = 1 } })
        SimCallback({ Func = 'TestBuild', Args = { id = cdr, bp = 'ueb1201', x = p[1] - 14, z = p[3] + 12 } })
        WaitSeconds(1)
        SimCallback({ Func = 'TestGuard', Args = { id = s1, target = cdr } })
        WaitSeconds(1.5)
        LOG("TEST note: the busy station's queue " .. tostring(facts(s1).queue))
        SelectUnits({ s1u, s2u })
        WaitSeconds(0.3)
        IssueBlueprintCommand("UNITCOMMAND_Upgrade", "xrb0204", 1, false)
        WaitSeconds(2)
        check("the idle station upgrades", facts(s2).upgrading, true)
        if vanilla then
            LOG("TEST note: Vanilla, the busy station upgrading: " .. tostring(facts(s1).upgrading))
        else
            check("the busy station upgrades at once", facts(s1).upgrading, true)
        end
        SelectUnits(nil)
    end

    -- 6. the swamp boulder gives mass only (F-sim-134)
    local boulder
    for id, bp in __blueprints do
        if type(id) == 'string' and string.find(string.lower(id), 'env/swamp/props/rocks/boulder01_prop', 1, true) then boulder = bp end
    end
    check("the swamp boulder's blueprint", boulder ~= nil, true)
    if boulder then
        local e = boulder.Economy or {}
        check("the swamp boulder's mass and energy" .. (vanilla and " (Vanilla: the game's own)" or ""),
            tostring(e.ReclaimMassMax) .. '/' .. tostring(e.ReclaimEnergyMax), vanilla and '1/10' or '15/0')
    end

    -- 7. the Fatboy crushes enemies it drives over, not its own side's (F-sim-137)
    local bx, bz = p[1] - 30, p[3] + 20
    local fatboy = make('uel0401', bx, bz)
    local enemies = {}
    for i = -2, 2 do
        asked = asked + 1
        local tag = 's' .. asked
        SimCallback({ Func = 'TestSpawnIds', Args = { army = 3, bp = 'uel0201', x = bx + i * 1.5, z = bz + 14, tag = tag, hold = true } })
        WaitSeconds(0.3)
        if spawned[tag] then table.insert(enemies, spawned[tag]) end
    end
    asked = asked + 1
    local atag = 's' .. asked
    SimCallback({ Func = 'TestSpawnIds', Args = { army = 2, bp = 'uel0201', x = bx, z = bz + 22, tag = atag, hold = true } })
    WaitSeconds(1)
    local ally = spawned[atag]
    check("a Fatboy, enemy tanks and an allied tank made", (fatboy and ally and table.getn(enemies) == 5) and true or false, true)
    if fatboy and ally then
        SimCallback({ Func = 'TestMove', Args = { id = fatboy, x = bx, z = bz + 40 } })
        WaitSeconds(25)
        local hurt = 0
        for _, id in enemies do
            local e = facts(id)
            if not e.exists or e.dead or (e.health or 0) < (e.maxHealth or 0) then hurt = hurt + 1 end
        end
        local a = facts(ally)
        LOG(string.format("TEST note: %d of 5 enemy tanks hurt or dead; the ally's health %s of %s", hurt,
            tostring(a.health), tostring(a.maxHealth)))
        check("the Fatboy crushed enemy tanks in its way" .. (vanilla and " (Vanilla: not)" or ""), hurt > 0, not vanilla)
        check("the allied tank is unhurt", a.exists and a.health == a.maxHealth, true)
    end

    -- 8. another army's unit sent to the callbacks changes nothing (the sender may command only its own units)
    asked = asked + 1
    local ftag = 's' .. asked
    SimCallback({ Func = 'TestSpawnIds', Args = { army = 3, bp = 'uel0201', x = p[1] + 30, z = p[3] + 30, tag = ftag, hold = true } })
    WaitSeconds(1)
    local foe = spawned[ftag]
    local mine = make('uel0105', p[1] + 5, p[3] + 5)
    check("a foreign tank and an own engineer made", (foe and mine) and true or false, true)
    if foe and mine then
        -- (cheats are on in this game, which lets every army's units through; strict: as a game without cheats)
        SimCallback({ Func = 'TestStrictOwner', Args = { on = true } })
        WaitSeconds(0.3)
        local foeUnit = GetUnitById(tostring(foe))
        local myUnit = GetUnitById(tostring(mine))
        SimCallback({ Func = 'TestMove', Args = { id = foe, x = p[1] + 60, z = p[3] + 30 } })
        WaitSeconds(0.5)
        check("the foreign tank walks", facts(foe).queue, 1)
        SimCallback({ Func = 'ReforgedClearOrders', Args = { Ids = { foe } } })
        WaitSeconds(0.5)
        check("foreign unit: not cleared by id", facts(foe).queue, 1)
        if foeUnit then
            SelectUnits({ foeUnit })
            WaitSeconds(0.3)
            SimCallback({ Func = 'ReforgedClearOrders', Args = {} }, true)
            WaitSeconds(0.5)
            check("foreign unit: not cleared as the selection", facts(foe).queue, 1)
            SimCallback({ Func = 'ReforgedLeadAssist', Args = { Leader = mine, Clear = true } }, true)
            WaitSeconds(0.5)
            local f = facts(foe)
            check("foreign unit: does not assist, its orders kept", f.queue == 1 and not f.guarded, true)
        end
        if myUnit then
            SelectUnits({ myUnit })
            WaitSeconds(0.3)
            SimCallback({ Func = 'ReforgedLeadAssist', Args = { Leader = foe, Clear = true } }, true)
            WaitSeconds(0.5)
            check("a foreign leader: nobody assists it", not facts(mine).guarded, true)
        end
        SelectUnits(nil)
        SimCallback({ Func = 'TestStrictOwner', Args = { on = false } })
    end

    LOG("TEST done: " .. failed .. " failed")
end)
