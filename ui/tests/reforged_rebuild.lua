-- Rebuild a structure by ordering a repair on its wreck (task Q3-sim area "Orders", 2026-12-11; F-sim-104): the
-- interface's /moho64ui/reforged/rebuild.lua (a world view press) and ReforgedRebuildWreck in the Reforged hook of /lua/SimCallbacks.lua.
--   1. a real click on a power generator's wreck in the repair order's mode, the commander selected: the click is
--      taken (/moho64ui/reforged/rebuild.lua), the mode ends, and the commander builds the same generator on the spot;
--   2. Shift-queued, with a tank (it cannot build the generator) selected too: the commander keeps its move and builds
--      after it, the tank guards the spot;
--   3. a place with no wreck, a tank alone on a wreck, a tank's own wreck: nothing happens.
-- In a Vanilla game the click is not taken and builds nothing (the wreck stays). Run as tools/reforged_tests.ps1's game (cheats on) with
-- builder cmd's own test callbacks (work/cmd/tools/test_callbacks_cmd.lua, run_test_cmd.ps1 -MoreCallbacks), once as
-- it is and once with ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is
-- "TEST done: <n> failed".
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
    -- (16 s: on the original's scripts the commander's first order of the game, given early, was dropped at once)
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
    local function ask(func, args)
        asked = asked + 1
        local tag = 'f' .. asked
        args.tag = tag
        SimCallback({ Func = func, Args = args })
        local waited = 0
        while not captured[tag] and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return captured[tag] or {}
    end
    local function facts(id) return ask('TestUnitFacts', { id = id }) end
    local function nearby(at, r) return ask('TestNearby', { x = at[1], z = at[3], r = r or 2 }) end
    local function make(bp, at)
        asked = asked + 1
        local tag = 's' .. asked
        SimCallback({ Func = 'TestSpawnIds', Args = { army = 1, bp = bp, x = at[1], z = at[3], tag = tag, hold = true } })
        local waited = 0
        while spawned[tag] == nil and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return spawned[tag] or nil
    end
    -- the wreck of a unit made at `at` and killed there: its place, or nil
    local function wreckOf(bp, at)
        local id = make(bp, at)
        if not id then return nil end
        WaitSeconds(0.5)
        SimCallback({ Func = 'TestKillUnit', Args = { id = id } })
        WaitSeconds(3)
        for _, w in nearby(at, 3).wrecks or {} do
            if w.bp == bp then return { w.x, at[2], w.z } end
        end
        return nil
    end
    -- the units of type `bp` of army 1 near `at`
    local function built(bp, at)
        local out = {}
        for _, u in nearby(at, 1.5).units or {} do
            if u.bp == bp and u.army == 1 then table.insert(out, u) end
        end
        return out
    end
    local function waitBuilt(bp, at, limit)
        local t = 0
        while t < limit do
            local b = built(bp, at)
            if b[1] and b[1].done >= 1 then return b[1], t end
            WaitSeconds(1)
            t = t + 1
        end
        return built(bp, at)[1], t
    end

    local acu = GetArmyAvatars()[1]
    if not acu then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    SimCallback({ Func = 'TestHoldFire', Args = { id = acu:GetEntityId() } })
    local faction = string.sub(string.lower(acu:GetBlueprint().BlueprintId), 1, 2)
    local pgen = ({ ue = 'ueb1101', ua = 'uab1101', ur = 'urb1101', xs = 'xsb1101' })[faction] or 'ueb1101'
    local p = acu:GetPosition()
    LOG("TEST note: the commander " .. acu:GetBlueprint().BlueprintId .. ", its generator " .. pgen)

    -- 1. a real repair click on the wreck
    local spot1 = { p[1] + 10, p[2], p[3] + 2 }
    local w1 = wreckOf(pgen, spot1)
    check("a generator's wreck to click", w1 ~= nil, true)
    if not w1 then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    GetCamera("WorldCamera"):SnapTo(w1, nil, 60)
    WaitSeconds(0.6)
    SelectUnits({ acu })
    WaitSeconds(0.3)
    issued = {}
    commandmode.StartCommandMode("order", { name = "RULEUCC_Repair" })
    WaitSeconds(0.3)
    local s = view:Project(w1)
    moho64ui_MouseMove(s.x, s.y)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, s.x, s.y)
    moho64ui_MouseButton("Left", false, s.x, s.y)
    WaitSeconds(1)
    LOG("TEST note: orders given: " .. table.concat(issued, " "))
    local sent = rawget(import('/moho64ui/reforged/rebuild.lua'), 'Last')
    check("the click on the wreck was taken" .. (vanilla and " (Vanilla: not)" or ""), sent ~= nil, not vanilla)
    if not vanilla then
        check("the repair mode ended after it", not (commandmode.GetCommandMode() or {})[1], true)
        check("the click's place is at the wreck", sent and math.abs(sent.at[1] - w1[1]) < 3 and math.abs(sent.at[3] - w1[3]) < 3, true)
    end
    commandmode.EndCommandMode(true)
    if vanilla then
        WaitSeconds(15)
        check("Vanilla: no generator built on the wreck", table.getn(built(pgen, w1)), 0)
        local still = false
        for _, w in nearby(w1, 2).wrecks or {} do if w.bp == pgen then still = true end end
        check("Vanilla: the wreck stays", still, true)
        SelectUnits(nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local g1, t1 = waitBuilt(pgen, w1, 40)
    check("the commander built the generator on the wreck", g1 and g1.done >= 1, true)
    if g1 then
        LOG(string.format("TEST note: built in %d s at %.2f, %.2f (the wreck at %.2f, %.2f)", t1, g1.x, g1.z, w1[1], w1[3]))
        check("on the wreck's spot", math.abs(g1.x - w1[1]) < 0.6 and math.abs(g1.z - w1[3]) < 0.6, true)
    end
    check("one generator there", table.getn(built(pgen, w1)), 1)

    -- 2. Shift-queued with a tank in the selection
    local spot2 = { p[1] - 10, p[2], p[3] + 2 }
    local w2 = wreckOf(pgen, spot2)
    check("a second wreck", w2 ~= nil, true)
    local tank = make('uel0201', { p[1], p[2], p[3] + 8 })
    WaitSeconds(0.5)
    local tankUnit = tank and GetUnitById(tostring(tank))
    check("a tank of ours", tankUnit ~= nil, true)
    if w2 and tankUnit then
        SimCallback({ Func = 'TestMove', Args = { id = acu:GetEntityId(), x = p[1] - 4, z = p[3] - 4 } })
        WaitSeconds(0.5)
        SelectUnits({ acu, tankUnit })
        WaitSeconds(0.3)
        SimCallback({ Func = 'ReforgedRebuildWreck', Args = { Location = { w2[1], w2[2], w2[3] }, Clear = false } }, true)
        WaitSeconds(0.6)
        check("Shift: the commander keeps its move and gets the build after it", facts(acu:GetEntityId()).queue, 2)
        check("the tank guards the spot", facts(tank).queue, 1)
        local g2 = waitBuilt(pgen, w2, 45)
        check("the generator rebuilt after the move", g2 and g2.done >= 1, true)
        SelectUnits(nil)
    end

    -- 3. nothing happens: no wreck there, a tank alone on a wreck, a tank's wreck
    SimCallback({ Func = 'TestMove', Args = { id = acu:GetEntityId(), x = p[1] + 2, z = p[3] - 6 } })
    WaitSeconds(0.5)
    SelectUnits({ acu })
    WaitSeconds(0.3)
    SimCallback({ Func = 'ReforgedRebuildWreck', Args = { Location = { p[1] + 25, p[2], p[3] + 25 }, Clear = true } }, true)
    WaitSeconds(0.6)
    check("no wreck at the place: the commander's move stays", facts(acu:GetEntityId()).queue, 1)
    local spot3 = { p[1] + 4, p[2], p[3] + 14 }
    local w3 = wreckOf(pgen, spot3)
    if w3 and tankUnit then
        SimCallback({ Func = 'TestMove', Args = { id = tank, x = p[1] + 30, z = p[3] + 30 } })
        WaitSeconds(0.5)
        SelectUnits({ tankUnit })
        WaitSeconds(0.3)
        SimCallback({ Func = 'ReforgedRebuildWreck', Args = { Location = { w3[1], w3[2], w3[3] }, Clear = true } }, true)
        WaitSeconds(0.6)
        check("a tank alone on a wreck: no orders", facts(tank).queue, 1)
    end
    local spot4 = { p[1] - 4, p[2], p[3] + 14 }
    local w4 = wreckOf('uel0201', spot4)
    LOG("TEST note: a tank's wreck " .. (w4 and "made" or "not made"))
    if w4 then
        SimCallback({ Func = 'TestMove', Args = { id = acu:GetEntityId(), x = p[1] + 30, z = p[3] - 20 } })
        WaitSeconds(0.5)
        SelectUnits({ acu })
        WaitSeconds(0.3)
        SimCallback({ Func = 'ReforgedRebuildWreck', Args = { Location = { w4[1], w4[2], w4[3] }, Clear = true } }, true)
        WaitSeconds(0.6)
        check("a tank's wreck: the commander's move stays", facts(acu:GetEntityId()).queue, 1)
        check("no tank built", table.getn(built('uel0201', w4)), 0)
    end
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
