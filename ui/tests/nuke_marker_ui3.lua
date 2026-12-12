-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-090) The nuke marker: what the simulation tells each game of a launch
-- (Sync.ReforgedNuke, our fixes' hook of /lua/sim/Unit.lua) and what /moho64ui/reforged/nukemarker.lua makes of it.
-- Run by work/ui3/checks/run_test_ui3.ps1 -Test nuke_marker_ui3.lua -ThreeArmies -SimTest nuke_sim.lua,score_sync_sim.lua:
-- Seton's Clutch, 1 the player and 2 an allied AI on one team, 3 an enemy AI; cheats on. The test looks on as army 2
-- (the focus moved there, as cheats allow), so army 1, which only the test commands, is an ally and army 3 an enemy:
-- - an ally's launch is told, with where it is aimed; a marker of the blast's size stands for 10 seconds, then is gone;
-- - the markers' rule: a second launch of one army within 10 units and 8 seconds makes none, farther off makes one,
--   another army's at the same place makes one; nothing in a replay or a cut-scene;
-- - the enemy launches meanwhile: not one note of it reaches this game; as a watcher (focus on nobody) the next
--   enemy launch is told.
-- With -Options 'ReforgedMode=vanilla': no note, no marker.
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

-- every launch the simulation told this game (before the interface's own handling)
local notes = {}
local G = getfenv(0)
local OnSyncBeforeTest = G.OnSync
G.OnSync = function()
    OnSyncBeforeTest()
    if Sync.ReforgedNuke then
        for _, n in Sync.ReforgedNuke do table.insert(notes, n) end
    end
end
local function Count(army)
    local n = 0
    for _, x in notes do if not army or x.army == army then n = n + 1 end end
    return n
end
local function WaitCount(want, seconds, army)
    local waited = 0
    while Count(army) < want and waited < seconds do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    return Count(army)
end
local function Sim(func, args) SimCallback({ Func = func, Args = args }) end
local fired = {}
local OnSyncBeforeFired = G.OnSync
G.OnSync = function()
    OnSyncBeforeFired()
    if Sync.UI3Nuke then for k in Sync.UI3Nuke do fired[k] = true end end
end
local function WaitFired(key, seconds)
    local waited = 0
    while not fired[key] and waited < seconds do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    return fired[key] == true
end

ForkThread(function()
    WaitSeconds(5)
    local marker = import('/moho64ui/reforged/nukemarker.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local size = (SessionGetScenarioInfo() or {}).size or { 1024, 1024 }
    local tx, tz = size[1] / 2, size[2] / 2
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged") .. ", target " .. tx .. "," .. tz)
    ConExecute('SetFocusArmy 1')     -- (army 2: army 1 an ally, army 3 an enemy)
    WaitSeconds(2)
    check("the focus on army 2", GetFocusArmy(), 2)

    -- 1. an ally's launch
    Sim('UI3Nuke', { army = 1, tx = tx, tz = tz, key = 'ally' })
    check("the ally's missile left its silo", WaitFired('ally', 120), true)
    local got = WaitCount(1, 120, 1)
    if vanilla then
        check("Vanilla: no launch told", Count(), 0)
        check("Vanilla: no marker", table.getn(marker.State.made), 0)
        done()
        return
    end
    check("an ally's launch is told", got, 1)
    local note = notes[1]
    check("  it is the ally's", note and note.army, 1)
    check("  aimed at the target (x)", note and math.abs(note.x - tx) < 2, true)
    check("  aimed at the target (z)", note and math.abs(note.z - tz) < 2, true)
    check("  the launcher is told", note and note.unit, 'ueb2305')
    WaitSeconds(1)
    check("one marker made", table.getn(marker.State.made), 1)
    local m = marker.State.made[1]
    check("  of army 1", m and m.army, 1)
    local outer = 0
    for _, w in __blueprints['ueb2305'].Weapon do outer = math.max(outer, w.NukeOuterRingRadius or 0) end
    check("  the ring the blast's outer radius wide", m and m.size, outer * 2)
    check("  alive", marker.State.alive, 1)

    -- 2. the markers' rule (the module's own list, at once after one another)
    local before = table.getn(marker.State.made)
    marker.Launched({ { army = 1, x = tx + 5, y = 0, z = tz, unit = 'ueb2305' } })
    check("the same army 5 units off, at once: none", table.getn(marker.State.made), before)
    marker.Launched({ { army = 1, x = tx + 15, y = 0, z = tz, unit = 'ueb2305' } })
    check("the same army 15 units off: one", table.getn(marker.State.made), before + 1)
    marker.Launched({ { army = 3, x = tx + 15, y = 0, z = tz, unit = 'ueb2305' } })
    check("another army at that place: one", table.getn(marker.State.made), before + 2)
    -- (the time: the last of army 1 put back 9 seconds)
    marker.State.last[1].time = marker.State.last[1].time - 9
    marker.Launched({ { army = 1, x = tx + 15, y = 0, z = tz, unit = 'ueb2305' } })
    check("the same place 9 seconds later: one", table.getn(marker.State.made), before + 3)

    -- 3. the markers go after 10 seconds
    WaitSeconds(12)
    check("all markers gone after their 10 seconds", marker.State.alive, 0)

    -- 3b. a cut-scene (the game's NIS mode): no marker; after it, one again
    local gamemain = import('/lua/ui/game/gamemain.lua')
    local IsNISBefore = gamemain.IsNISMode
    gamemain.IsNISMode = function() return true end
    local beforeCut = table.getn(marker.State.made)
    marker.Launched({ { army = 1, x = tx + 60, y = 0, z = tz, unit = 'ueb2305' } })
    check("in a cut-scene a launch makes no marker", table.getn(marker.State.made), beforeCut)
    gamemain.IsNISMode = IsNISBefore
    marker.Launched({ { army = 1, x = tx + 60, y = 0, z = tz, unit = 'ueb2305' } })
    check("after the cut-scene the same launch makes one", table.getn(marker.State.made), beforeCut + 1)
    WaitSeconds(12)

    -- 4. the enemy launches: not told to this game
    Sim('UI3Nuke', { army = 3, tx = tx, tz = tz, key = 'enemy' })
    check("the enemy's missile left its silo", WaitFired('enemy', 120), true)
    WaitSeconds(2)
    check("the enemy's launch is not told", Count(3), 0)
    local made = table.getn(marker.State.made)
    ConExecute('SetFocusArmy -1')
    WaitSeconds(2)
    Sim('UI3Nuke', { army = 3, tx = tx, tz = tz, key = 'watched' })
    check("a watcher is told of the enemy's launch", WaitCount(1, 120, 3), 1)
    WaitSeconds(1)
    check("  and a marker is made", table.getn(marker.State.made), made + 1)
    ConExecute('SetFocusArmy 1')
    done()
end)
