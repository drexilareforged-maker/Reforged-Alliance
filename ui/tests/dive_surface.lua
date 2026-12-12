-- Dive all and surface all on a map with water (Q3-ui2, 2026-12-11; ui.md F-ui-031): the key actions `reforged_dive_all`,
-- `reforged_surface_all` and their Shift twins act on the submarines of the selection only (a tank in the selection is
-- left out of the count), a submarine already in the state asked for is not given the order again, and a Vanilla game
-- has none of it. Looks for deep water on the map, makes two submarines there, a tank on land by the commander, and
-- selects them all. Run as the game of tools/reforged_tests.ps1 (three armies, cheats on; TestSpawn) on a map with water
-- (-Map SCMP_005), once as it is and once with ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ...";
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

ForkThread(function()
    WaitSeconds(6)
    local UK = import('/moho64ui/reforged/unitkeys.lua')
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local size = SessionGetScenarioInfo().size or { 512, 512 }
    LOG(string.format("TEST note: the map is %d x %d, the commander at %.0f, %.0f", size[1], size[2], home[1], home[3]))

    -- the deep water nearest the commander, asked of the simulation (a test callback: the interface has no surface height)
    local captured = {}
    local onSync = OnSync
    OnSync = function()
        if Sync and Sync.ReforgedTestFacts then
            for k, v in Sync.ReforgedTestFacts do captured[k] = v end
        end
        return onSync()
    end
    SimCallback({ Func = 'TestWater', Args = { tag = 'water', x = home[1], z = home[3] } })
    local waited = 0
    while not captured.water and waited < 100 do
        WaitSeconds(0.1)
        waited = waited + 1
    end
    local found = captured.water or {}
    local best = found.x and { found.x, found.z } or nil
    local bestd = best and ((best[1] - home[1]) * (best[1] - home[1]) + (best[2] - home[3]) * (best[2] - home[3])) or 0
    check("deep water found on the map", best ~= nil, true)
    if not best then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    LOG(string.format("TEST note: deep water at %.0f, %.0f (%.0f from the commander)", best[1], best[2], math.sqrt(bestd)))

    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uas0203', army = 1, x = best[1], z = best[2], count = 1 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uas0203', army = 1, x = best[1] + 5, z = best[2], count = 1 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ual0201', army = 1, x = home[1] + 10, z = home[3] + 10, count = 1 } }, false)
    WaitSeconds(4)
    UISelectionByCategory('ALLUNITS', false, false, false, false)
    local subs, tank = {}, nil
    for _, u in GetSelectedUnits() or {} do
        local id = u:GetBlueprint().BlueprintId
        if id == 'uas0203' then table.insert(subs, u) end
        if id == 'ual0201' then tank = u end
    end
    SelectUnits(nil)
    check("two submarines and a tank made", table.getn(subs) .. ' ' .. tostring(tank ~= nil), '2 true')
    if table.getn(subs) < 2 or not tank then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local all = { subs[1], subs[2], tank }
    local function submerged() return GetIsSubmerged({ subs[1] }) == -1, GetIsSubmerged({ subs[2] }) == -1 end

    if vanilla then
        check("Vanilla: no dive key action", actions['reforged_dive_all'], nil)
        local before1, before2 = submerged()
        SelectUnits(all)
        WaitSeconds(0.3)
        UK.Run(before1 and 'reforged_surface_all' or 'reforged_dive_all')
        WaitSeconds(6)
        local a1, a2 = submerged()
        check("Vanilla: the key does nothing", (a1 == before1) and (a2 == before2), true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    check("dive all and surface all and their Shift twins are key actions, Reforged only",
        actions['reforged_dive_all'] ~= nil and actions['reforged_surface_all'] ~= nil and actions['shift_reforged_dive_all'] ~= nil
        and actions['shift_reforged_surface_all'] ~= nil and actions['reforged_dive_all'].reforgedOnly == true, true)
    SelectUnits(all)
    WaitSeconds(0.4)
    local s1, s2 = submerged()
    LOG("TEST note: the submarines start submerged: " .. tostring(s1) .. " " .. tostring(s2))
    -- first make sure both are on the surface
    UK.Run('reforged_surface_all')
    check("surface all counts the submarines and not the tank", UK.Last.units, (s1 and 1 or 0) + (s2 and 1 or 0))
    WaitSeconds(8)
    s1, s2 = submerged()
    check("both on the surface", (not s1) and (not s2), true)
    UK.Run('reforged_dive_all')
    check("dive all gave the order to two submarines (not the tank)", UK.Last.units, 2)
    WaitSeconds(10)
    s1, s2 = submerged()
    check("both are submerged", s1 and s2, true)
    UK.Run('reforged_dive_all')
    check("dive all again: both are down already, none is given the order", UK.Last.units, 0)
    UK.Run('shift_reforged_surface_all')
    check("the Shift twin of surface all gave it to two", UK.Last.units, 2)
    WaitSeconds(10)
    s1, s2 = submerged()
    check("both on the surface again", (not s1) and (not s2), true)
    -- a selection without submarines: nothing
    SelectUnits({ tank })
    WaitSeconds(0.3)
    UK.Run('reforged_dive_all')
    check("a tank alone: no order", UK.Last.units, 0)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
