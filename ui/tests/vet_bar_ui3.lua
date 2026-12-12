-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-071) The unit panel's veterancy bar: what the simulation tells each game of a unit's
-- veterancy (Sync.ReforgedVet, our fixes' vetsync package) and what /moho64ui/reforged/vetbar.lua and our hook of
-- /lua/ui/game/unitview.lua make of it. Run by work/ui3/checks/run_test_ui3.ps1 -Test vet_bar_ui3.lua -ThreeArmies
-- -SimTest vet_sim.lua,score_sync_sim.lua -Callbacks: Seton's Clutch, 1 the player and 2 an allied AI on one team, 3 an
-- enemy AI; cheats on (the test callback TestSpawn). The player's own tank:
-- - with half the mass for its first level: the figures told, the bar half full ("Veterancy", figures as "x/y");
-- - with the mouse on it, the real panel (the game's own update of it, our hook after) shows the bar;
-- - past the level: one star, the bar's range the next level's; at the last level the title "Mass killed" and the total;
-- - an ally's unit is told too; an enemy's is not (the player's game), until the game is watched (focus on nobody).
-- With -Options 'ReforgedMode=vanilla': nothing told, no bar (the game's panel as it is).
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
local G = getfenv(0)
local fired = {}
local OnSyncBeforeTest = G.OnSync
G.OnSync = function()
    OnSyncBeforeTest()
    if Sync.UI3Vet then for k, v in Sync.UI3Vet do fired[k] = v end end
end
local function Wait(key, seconds)
    local waited = 0
    while not fired[key] and waited < seconds do
        WaitSeconds(0.25)
        waited = waited + 0.25
    end
    return fired[key]
end

ForkThread(function()
    WaitSeconds(5)
    local vetbar = import('/moho64ui/reforged/vetbar.lua')
    local unitview = import('/lua/ui/game/unitview.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        done()
        return
    end
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, nil, 70)
    WaitSeconds(3)
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local function Spawn(army, key, dx, fractions)
        SimCallback({ Func = 'UI3Vet', Args = { army = army, bp = 'uel0201', x = home[1] + dx, z = home[3] + 8, key = key, fractions = fractions } })
        return Wait(key, 30)
    end
    local function Told(id) return vetbar.State.units[id] end

    local own = Spawn(1, 'own', 6, { 0.5 })
    check("the helper made the player's tank", own ~= nil, true)
    if not own then done() return end
    WaitSeconds(2)
    if vanilla then
        check("Vanilla: the balance rules are not on", own.none, true)
        check("Vanilla: nothing told", vetbar.State.count, 0)
        done()
        return
    end
    local t = own.t
    check("the tank gains veterancy (its thresholds)", t ~= nil, true)
    local v = Told(own.id)
    check("its figures are told", v ~= nil, true)
    check("  level 0", v and v.l, 0)
    check("  half of the first level's mass", v and math.abs(v.m - 0.5 * t[1]) < 0.01 * t[1], true)
    check("  the range of the level: from 0", v and v.lo, 0)
    check("  to the first threshold", v and v.hi, t[1])
    local title, figures, fraction = vetbar.Describe(v)
    check("the bar's title", title, 'Veterancy')
    check("  half full", math.abs(fraction - 0.5) < 0.01, true)
    check("  the figures: the mass so far over the level's width", figures, vetbar.Short(v.m) .. '/' .. vetbar.Short(t[1]))

    -- the real panel, the mouse on the tank
    local p = view:Project({ home[1] + 6, home[2], home[3] + 8 })
    local x, y = view.Left() + p.x, view.Top() + p.y
    moho64ui_MouseMove(x - 30, y - 30)
    WaitSeconds(0.2)
    moho64ui_MouseMove(x, y)
    WaitSeconds(2)
    local info = GetRolloverInfo()
    check("the mouse is on the tank", info and tostring(info.entityId), own.id)
    check("the panel's bar shows the figures", vetbar.State.shown and vetbar.State.shown.figures, figures)
    check("  and the title", vetbar.State.shown and vetbar.State.shown.title, 'Veterancy')

    -- past the first level
    local second = Spawn(1, 'second', 10, { 0.5, 0.6, 0.5 })   -- (half, then 0.6 of the same level: past it, one level)
    check("past the first level: level 1", second and second.level, 1)
    WaitSeconds(1.5)
    local v2 = second and Told(second.id)
    check("  told level 1", v2 and v2.l, 1)
    check("  the range begins at the first threshold", v2 and v2.lo, t[1])
    check("  and ends at the second", v2 and v2.hi, t[2])
    check("  the stars of the panel: the module shows one", (function()
        local controls = unitview.controls
        vetbar.Update(controls, { entityId = second.id, blueprintId = 'uel0201' }, __blueprints['uel0201'])
        local n = 0
        for i = 1, 5 do if controls.vetIcons[i] and not controls.vetIcons[i]:IsHidden() then n = n + 1 end end
        return n
    end)(), 1)

    -- the last level
    local top = Spawn(1, 'top', 14, { 1, 1, 1, 1, 1, 2 })
    check("a tank at the last level: level 5", top and top.level, 5)
    WaitSeconds(1.5)
    local v5 = top and Told(top.id)
    check("  told with no next threshold", v5 and v5.hi, nil)
    local title5, figures5 = vetbar.Describe(v5)
    check("  the title is 'Mass killed'", title5, 'Mass killed')
    check("  and the figure the whole mass", figures5, vetbar.Short(v5.m))

    -- an ally's and an enemy's
    local ally = Spawn(2, 'ally', 18, { 0.5 })
    WaitSeconds(1.5)
    check("an ally's unit is told", ally and Told(ally.id) ~= nil, true)
    local enemy = Spawn(3, 'enemy', 22, { 0.5 })
    WaitSeconds(1.5)
    check("an enemy's unit is not told", enemy and Told(enemy.id), nil)
    ConExecute('SetFocusArmy -1')
    WaitSeconds(2)
    local watched = Spawn(3, 'watched', 26, { 0.5 })
    WaitSeconds(1.5)
    check("a watcher is told of an enemy's", watched and Told(watched.id) ~= nil, true)
    ConExecute('SetFocusArmy 1')
    done()
end)
