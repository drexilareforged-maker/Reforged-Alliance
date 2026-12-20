-- [ui8cmd] (2026-12-19; players' 15.12 point 6 "You can see the number of units killed by enemy units") The kills of any unit in the unit
-- panel: /moho64ui/reforged/enemykills.lua (the Options' "Show Enemy Kills"), singleinfo.lua (the selected unit's true kills) and our
-- hook of /lua/ui/game/unitview.lua. Run by run_test60.ps1 -ThreeArmies -Callbacks -SimTest ui8cmd_kills_sim.lua: army 1 the player, 2 an
-- allied AI, 3 an enemy AI; cheats on. A tank of the player's with 7 kills, an ally's with 5, an enemy radar (it cannot be hurt, so that
-- the commander does not shoot it) with 12:
--   1. the panel under the mouse shows the skull and the number for each of the three (the program tells the interface every seen unit's
--      kills: no sync of ours);
--   2. "Show Enemy Kills" off: the enemy's row is gone, the player's and the ally's stay; on again: back;
--   3. the one selected unit's panel (Single Unit Selected Info on): the player's tank shows 7 (it showed 0), a selected enemy radar 12;
--   4. the row: title, On at first, a tip, the Russian text; a Vanilla game has no row and the switch does nothing there.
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
    if Sync.CmdKills then for k, v in Sync.CmdKills do fired[k] = v end end
end
local function Wait(key, seconds)
    local waited = 0
    while not fired[key] and waited < seconds do WaitSeconds(0.25) waited = waited + 0.25 end
    return fired[key]
end

ForkThread(function()
    WaitSeconds(5)
    local Prefs = import('/lua/user/prefs.lua')
    local unitview = import('/lua/ui/game/unitview.lua')
    local EK = import('/moho64ui/reforged/enemykills.lua')
    local R = import('/moho64ui/reforged/locru.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then check("a commander and a world view", false, true) done() return end
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, nil, 70)
    WaitSeconds(3)
    local function Spawn(army, key, dx, dz, kills, bp)
        SimCallback({ Func = 'CmdKills', Args = { army = army, safe = (army == 3), bp = bp or 'uel0201', x = home[1] + dx, z = home[3] + dz, key = key, kills = kills } })
        return Wait(key, 30)
    end
    local own = Spawn(1, 'own', 6, 8, 7)
    local ally = Spawn(2, 'ally', 10, 8, 5)
    local enemy = Spawn(3, 'enemy', 14, -6, 12, 'ueb3101')
    check("the three units were made", own ~= nil and ally ~= nil and enemy ~= nil, true)
    if not (own and ally and enemy) then done() return end
    WaitSeconds(6)

    local at = { own = { 6, 8 }, ally = { 10, 8 }, enemy = { 14, -6 } }
    local function Hover(key)
        local pos = { home[1] + at[key][1], home[2], home[3] + at[key][2] }
        GetCamera('WorldCamera'):SnapTo(pos, nil, 70)
        WaitSeconds(1)
        local p = view:Project(pos)
        moho64ui_MouseMove(view.Left() + p.x - 30, view.Top() + p.y - 30)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        WaitSeconds(1.6)
    end
    local function Row()
        local g = unitview.controls.statGroups[3]
        return not g.icon:IsHidden() and not g.value:IsHidden(), g.value:GetText()
    end
    local function Seen(key, shown, text)
        Hover(key)
        local info = unitview.GetRolloverInfo()
        check(key .. ": the mouse is on the unit", info ~= nil and info.userUnit ~= nil, true)
        check(key .. ": the program tells its kills (" .. text .. ")", info and info.kills, tonumber(text))
        local on, t = Row()
        check(key .. ": the kills row is " .. (shown and "shown" or "hidden"), on, shown)
        if shown then check(key .. ": it says " .. text, t, text) end
    end

    -- 1. as the game draws it
    Seen('own', true, '7')
    Seen('ally', true, '5')
    Seen('enemy', true, '12')

    -- 2. the switch
    local rows = {}
    for _, it in import('/lua/options/options.lua').options.ui.items do if it.key then rows[it.key] = it end end
    if vanilla then
        check("Vanilla: no row", rows.reforged_enemy_kills, nil)
        Prefs.SetOption('reforged_enemy_kills', 0)
        Seen('enemy', true, '12')
        check("Vanilla: the module does not hide", EK.State.hidden, false)
    else
        local row = rows.reforged_enemy_kills
        check("the row exists", row ~= nil, true)
        check("  title", row and row.title, 'Show Enemy Kills')
        check("  On at first", row and row.default, 1)
        check("  a tip", row and string.len(row.tip) > 30, true)
        R.Config.language = 'ru'
        check("  Russian title", string.find(R.Text('Show Enemy Kills') or '', '[\208\209]') ~= nil, true)
        check("  Russian tip", string.find(R.Text(row.tip) or '', '[\208\209]') ~= nil, true)
        R.Config.language = 'en'
        check("no option set: the switch is on", EK.Enabled(), true)
        Prefs.SetOption('reforged_enemy_kills', 0)
        check("set to Off: the switch is off", EK.Enabled(), false)
        Seen('enemy', false, '12')
        check("  the module says it hid", EK.State.hidden, true)
        Seen('own', true, '7')
        Seen('ally', true, '5')
        Prefs.SetOption('reforged_enemy_kills', 1)
        Seen('enemy', true, '12')
    end

    -- 3. the one selected unit
    Prefs.SetOption('reforged_single_unit_info', 1)
    local function Selected(key, id, want)
        local u = GetUnitById(id)
        check(key .. ": the unit is known to the interface", u ~= nil, true)
        if not u then return end
        SelectUnits({ u })
        local pos = { home[1] + 2, home[2], home[3] - 20 }
        GetCamera('WorldCamera'):SnapTo(pos, nil, 70)
        WaitSeconds(1)
        local p = view:Project(pos)
        moho64ui_MouseMove(view.Left() + p.x - 30, view.Top() + p.y - 30)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        WaitSeconds(1.6)
        local info = unitview.GetRolloverInfo()
        if vanilla then
            check(key .. ": Vanilla: the game's panel (nothing for the selected unit with the mouse on the ground)", info, nil)
        else
            check(key .. ": the selected unit's panel is up", info ~= nil and info.single, true)
            check(key .. ": its kills are " .. want, info and info.kills, want)
            local on, t = Row()
            check(key .. ": the row shows " .. want, on and t, tostring(want))
        end
    end
    Selected('selected own tank', own.id, 7)
    Selected('selected enemy radar', enemy.id, 12)
    SelectUnits({})
    done()
end)
