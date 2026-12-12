-- The launch rule (Q3-ui2, 2026-12-11; ui.md F-ui-042 rule 2): "Launch commands ignore units". A tactical missile launcher
-- with a missile (the test callback TestKeySet gives it one), the launch mode on, a click on an enemy tank: with the
-- option Always the click is taken and the launch is given to the ground (Last in /moho64ui/reforged/launch.lua; the
-- launcher fires); with Never the game's own click is left alone (nothing taken). Unless holding Ctrl / Only when
-- holding Ctrl: the rule by the key. A Vanilla game: never taken. Run as the game of tools/reforged_tests.ps1 (cheats on;
-- TestSpawn) with D:\sc64-build\keybind\testkeys_sim.lua's TestKeyFacts and TestKeySet, once as it is and once with
-- ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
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
    local L = import('/moho64ui/reforged/launch.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cam = GetCamera('WorldCamera')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local captured, asked = {}, 0
    local onSync = OnSync
    OnSync = function()
        if Sync and Sync.ReforgedTestFacts then
            for k, v in Sync.ReforgedTestFacts do captured[k] = v end
        end
        return onSync()
    end
    local function facts(u)
        asked = asked + 1
        local tag = 'l' .. asked
        SimCallback({ Func = 'TestKeyFacts', Args = { tag = tag, ids = { u:GetEntityId() } } })
        local waited = 0
        while not captured[tag] and waited < 50 do WaitSeconds(0.1); waited = waited + 1 end
        return (captured[tag] or {})[u:GetEntityId()] or {}
    end
    local function find(bp, army)
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local out = {}
        for _, u in GetSelectedUnits() or {} do
            if u:GetBlueprint().BlueprintId == bp then table.insert(out, u) end
        end
        SelectUnits(nil)
        return out
    end
    check("the option's default is Always", L.Option(), 'always')

    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uab2108', army = 1, x = home[1] - 20, z = home[3] + 10, count = 1 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0201', army = 3, x = home[1] + 30, z = home[3] + 30, count = 1 } }, false)
    WaitSeconds(4)
    local tml = find('uab2108')[1]
    local foePos = { home[1] + 30, home[2], home[3] + 30 }
    check("a missile launcher", tml ~= nil, true)
    if not tml then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    SimCallback({ Func = 'TestKeySet', Args = { id = tml:GetEntityId(), ammo = 3 } })
    WaitSeconds(1)
    check("the launcher has missiles", (facts(tml).ammo or 0) >= 1, true)

    local function pressOnFoe(ctrl)
        local p = foePos
        cam:SnapTo(p, nil, 120)
        WaitSeconds(0.6)
        local s = view:Project(p)
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.3)
        L.Last = {}
        SelectUnits({ tml })
        WaitSeconds(0.3)
        CM.StartCommandMode('order', { name = 'RULEUCC_Tactical' })
        WaitSeconds(0.3)
        -- (the press, as the world view's handler hears it)
        local took = L.LeftPress(view, { Type = 'ButtonPress', Modifiers = { Left = true, Ctrl = ctrl } })
        WaitSeconds(0.5)
        return took
    end
    local function modeIs(name)
        Prefs.SetOption('reforged_launch_ignore_units', name)
    end
    if vanilla then
        check("Vanilla: the press is not taken", pressOnFoe(false), false)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local before = facts(tml).ammo
    check("Always: a click on a unit is taken", pressOnFoe(false), true)
    check("Always: it is a launch at the ground", L.Last.what, 'launch')
    local fired, fq = false, 0
    for i = 1, 30 do
        WaitSeconds(1)
        local fx = facts(tml)
        fq = fx.queue or 0
        if (fx.ammo or 99) < before then fired = true break end
    end
    LOG("TEST note: the launcher queue " .. tostring(fq) .. " fired " .. tostring(fired))
    check("Always: the launcher fired", fired, true)
    CM.EndCommandMode(true)

    modeIs(3)
    check("Never: the game's own click is left alone", pressOnFoe(false), false)
    CM.EndCommandMode(true)
    modeIs(1)
    check("Unless Ctrl: no Ctrl, the ground", pressOnFoe(false), true)
    CM.EndCommandMode(true)
    check("Unless Ctrl: with Ctrl, the unit (left alone)", pressOnFoe(true), false)
    CM.EndCommandMode(true)
    modeIs(2)
    check("Only Ctrl: no Ctrl, the unit (left alone)", pressOnFoe(false), false)
    CM.EndCommandMode(true)
    check("Only Ctrl: with Ctrl, the ground", pressOnFoe(true), true)
    CM.EndCommandMode(true)
    modeIs(0)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
