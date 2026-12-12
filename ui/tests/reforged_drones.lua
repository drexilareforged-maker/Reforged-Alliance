-- Reforged drones (task Q3-sim area "Commanders", 2026-12-11; F-sim-205): the UEF commander's and support commander's
-- drones each have a switch (the weapon toggle), on when made; a drone that dies with it on is rebuilt by its
-- commander (the drone's cost over its build time at the commander's build rate; the support commander's at a fixed
-- 10 s), one that dies with it off takes its enhancement, as in the game; taking a drone enhancement off calls the
-- rebuild off. In a Vanilla game the game's own drones (no switch, a dead drone takes its enhancement). Run as
-- tools/reforged_tests.ps1's game (cheats on, the test callbacks TestSpawn) with builder cmd's own test callbacks
-- (work/cmd/tools/test_callbacks_cmd.lua, run_test_cmd.ps1 -MoreCallbacks) and the balance package (the drone's own
-- cost), once as it is and once with ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ...";
-- the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local captured = {}
    local onSync = OnSync
    OnSync = function()
        if Sync and Sync.ReforgedTestFacts then
            for k, v in Sync.ReforgedTestFacts do captured[k] = v end
        end
        return onSync()
    end
    local asked = 0
    local function facts(id, fields, units, bits)
        asked = asked + 1
        local tag = 'f' .. asked
        SimCallback({ Func = 'TestUnitFacts', Args = { id = id, tag = tag, fields = fields or {}, units = units or {}, bits = bits or {} } })
        local waited = 0
        while not captured[tag] and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return captured[tag] or {}
    end
    local SW = 'RULEUTC_WeaponToggle'
    local CF = { 'HasLeftPod', 'HasRightPod', 'ReforgedPodThread' }
    local CU = { 'LeftPod', 'RightPod' }
    local function cdrFacts(id) return facts(id, CF, CU) end
    local function switchOf(id)
        local f = facts(id, {}, {}, { SW })
        return f.bits and f.bits[SW]
    end
    local function setSwitch(id, on)
        SimCallback({ Func = 'TestScriptBit', Args = { id = id, bit = SW, on = on } })
        WaitSeconds(0.5)
        return switchOf(id)
    end
    local function kill(id)
        SimCallback({ Func = 'TestKillUnit', Args = { id = id } })
        WaitSeconds(1)
    end
    local function enhance(id, enh)
        SimCallback({ Func = 'TestEnhance', Args = { id = id, enh = enh } })
        WaitSeconds(1)
    end
    -- waits up to `limit` seconds for the unit's field to hold a live unit (the old one is dead: a live one is new,
    -- whatever its id, as the engine may give a dead unit's id again): the seconds since `since` (a game time) it
    -- took, or nil
    local function waitNew(id, field, old, limit, since, fields, units)
        local t0 = GameTime()
        while GameTime() < t0 + limit do
            WaitSeconds(0.5)
            local f = facts(id, fields or CF, units or CU)
            LOG("TEST note: at " .. string.format('%.1f', GameTime() - since) .. " s work " .. tostring(f.work) .. ", rebuild " .. tostring(f.ReforgedPodThread))
            if f[field] then return GameTime() - since, f end
        end
        return nil
    end
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local cid = cdr:GetEntityId()
    local home = cdr:GetPosition()
    SimCallback({ Func = 'TestRich', Args = { army = 1 } })

    -- 1. both drones
    enhance(cid, 'LeftPod')
    enhance(cid, 'RightPod')
    local f = cdrFacts(cid)
    check("both drones made", (f.LeftPod and f.RightPod) and true or false, true)
    check("the slot holds the right drone's enhancement", f.enh and f.enh.Back, 'RightPod')
    local left, right = f.LeftPod, f.RightPod
    if not (left and right) then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local on = switchOf(left)
    if vanilla then
        check("Vanilla: the drone's switch off", on, false)
        check("Vanilla: the drone has no switch (it cannot be set)", setSwitch(left, true), false)
        kill(left)
        f = cdrFacts(cid)
        check("Vanilla: a dead drone takes its enhancement", f.enh and f.enh.Back, nil)
        check("Vanilla: no rebuild", f.ReforgedPodThread, nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the switch on when made", on, true)
    check("the drone's switch (it can be set off)", setSwitch(left, false), false)
    check("the drone's switch (and on again)", setSwitch(left, true), true)

    -- 2. the left drone dies with its switch on: rebuilt, the right one untouched
    local since = GameTime()
    kill(left)
    f = cdrFacts(cid)
    check("switch on, dead: a rebuild", f.ReforgedPodThread, 'object')
    check("switch on, dead: the enhancement kept", f.enh and f.enh.Back, 'RightPod')
    check("switch on, dead: the right drone untouched", f.RightPod, right)
    WaitSeconds(4)
    f = cdrFacts(cid)
    check("rebuilding: the work shows", (f.work or 0) > 0, true)
    local took, g = waitNew(cid, 'LeftPod', left, 60, since)
    LOG("TEST note: the left drone rebuilt after " .. tostring(took) .. " s (wanted about 20: build time 200 at rate 10)")
    check("rebuilt within 18 to 30 s", took ~= nil and took >= 18 and took <= 30, true)
    if not g then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    left = g.LeftPod
    check("rebuilt: the rebuild over", g.ReforgedPodThread, nil)
    check("rebuilt: has the left drone", g.HasLeftPod, true)
    check("rebuilt: its switch on", switchOf(left), true)

    -- 3. the right drone dies with its switch off: its enhancement goes, as in the game (the left drone remade)
    check("switched off", setSwitch(right, false), false)
    kill(right)
    f = cdrFacts(cid)
    check("switch off, dead: the right drone's enhancement gone", f.enh and f.enh.Back, 'LeftPod')
    check("switch off, dead: no right drone", f.RightPod, false)
    check("switch off, dead: no rebuild", f.ReforgedPodThread, nil)
    check("switch off, dead: a left drone", f.LeftPod and true or false, true)
    left = f.LeftPod

    -- 4. the right drone again; the left dies (switch on), then the right (switch off) during the left's rebuild:
    --    the slot back to the left drone's enhancement, its rebuild goes on
    enhance(cid, 'RightPod')
    f = cdrFacts(cid)
    right = f.RightPod
    check("the right drone again", right and true or false, true)
    kill(left)
    SimCallback({ Func = 'TestScriptBit', Args = { id = right, bit = SW, on = false } })
    WaitSeconds(0.5)
    kill(right)
    f = cdrFacts(cid)
    check("right off dead during the left's rebuild: the slot holds the left's", f.enh and f.enh.Back, 'LeftPod')
    check("right off dead during the left's rebuild: the rebuild goes on", f.ReforgedPodThread, 'object')
    took, g = waitNew(cid, 'LeftPod', left, 60, GameTime())
    check("the left drone rebuilt", took ~= nil, true)
    check("no right drone came back", g and g.RightPod, false)
    left = g and g.LeftPod

    -- 5. the left drone taken off during its rebuild: the rebuild called off
    if left then
        kill(left)
        f = cdrFacts(cid)
        check("before the removal: rebuilding", f.ReforgedPodThread, 'object')
        enhance(cid, 'LeftPodRemove')
        f = cdrFacts(cid)
        check("removed: no rebuild", f.ReforgedPodThread, nil)
        check("removed: no work", f.work, 0)
        check("removed: the slot empty", f.enh and f.enh.Back, nil)
        WaitSeconds(25)
        f = cdrFacts(cid)
        check("removed: no drone later", f.LeftPod, false)
    end

    -- 6. the support commander's drone
    local before = {}
    for _, u in ours('ALLUNITS') do before[u:GetEntityId()] = true end
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0301', x = home[1] + 10, z = home[3] + 10, count = 1 } })
    WaitSeconds(1.5)
    local sacu
    for _, u in ours('ALLUNITS') do
        if not before[u:GetEntityId()] and u:GetBlueprint().BlueprintId == 'uel0301' then sacu = u:GetEntityId() end
    end
    check("a support commander made", sacu ~= nil, true)
    if sacu then
        local SF, SU = { 'ReforgedPodThread' }, { 'Pod' }
        enhance(sacu, 'Pod')
        f = facts(sacu, SF, SU)
        local pod = f.Pod
        check("its drone made", pod and true or false, true)
        if pod then
            check("its drone's switch on", switchOf(pod), true)
            since = GameTime()
            kill(pod)
            f = facts(sacu, SF, SU)
            check("its drone dead: a rebuild", f.ReforgedPodThread, 'object')
            check("its drone dead: the enhancement kept", f.enh and f.enh.Back, 'Pod')
            took, g = waitNew(sacu, 'Pod', pod, 30, since, SF, SU)
            LOG("TEST note: the support commander's drone rebuilt after " .. tostring(took) .. " s (wanted 10)")
            check("its drone rebuilt within 9 to 14 s", took ~= nil and took >= 9 and took <= 14, true)
            pod = g and g.Pod
            if pod then
                kill(pod)
                enhance(sacu, 'PodRemove')
                f = facts(sacu, SF, SU)
                check("its drone taken off: no rebuild", f.ReforgedPodThread, nil)
                check("its drone taken off: the slot empty", f.enh and f.enh.Back, nil)
                WaitSeconds(14)
                f = facts(sacu, SF, SU)
                check("its drone taken off: no drone later", f.Pod, false)
            end
        end
    end
    LOG("TEST done: " .. failed .. " failed")
end)
