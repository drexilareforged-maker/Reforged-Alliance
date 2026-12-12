-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-073) The factory queue over the unit panel (/moho64ui/reforged/factoryqueue.lua and our hook of
-- /lua/ui/game/unitview.lua). Run by work/ui3/checks/run_ui3_test.sh with the sim helper factory_queue_sim.lua (Seton's Clutch,
-- three armies: the player, an ally, an enemy; cheats on): three land factories beside the player's commander, each with a
-- queue: the player's (3 tanks, 2 engineers, a bot), the enemy's (3 tanks, 2 engineers) and the ally's (eight different
-- entries). Checked: the default option (only when observing) shows a player nothing; Always shows the player's and the
-- ally's queues (seven entries at most, the counts as queued) and never the enemy's; the one unit selected shows none; the
-- option off shows none; as an observer every factory's queue shows. With ReforgedMode = 'vanilla': nothing, whatever the option.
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
local function Text(entries)
    local t = {}
    for _, e in entries or {} do table.insert(t, e.id .. 'x' .. e.count) end
    return table.concat(t, ',')
end

ForkThread(function()
    WaitSeconds(5)
    local Prefs = import('/lua/user/prefs.lua')
    local unitview = import('/lua/ui/game/unitview.lua')
    local fq = import('/moho64ui/reforged/factoryqueue.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        done()
        return
    end
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local home = cdr:GetPosition()
    local army = GetFocusArmy()
    -- the factories: the player's, the enemy's, the ally's
    local own = { home[1] + 14, home[3] }
    local foe = { home[1] + 14, home[3] + 14 }
    local friend = { home[1] + 14, home[3] - 14 }
    local function Queue(a, at, orders)
        SimCallback({ Func = 'UI3Queue', Args = { army = a, bp = 'ueb0101', x = at[1], z = at[2], orders = orders } }, false)
    end
    Queue(army, own, { { 'uel0201', 3 }, { 'uel0105', 2 }, { 'uel0106', 1 } })
    Queue(3, foe, { { 'uel0201', 3 }, { 'uel0105', 2 } })
    Queue(2, friend, { { 'uel0106', 1 }, { 'uel0201', 2 }, { 'uel0105', 1 }, { 'uel0101', 1 }, { 'uel0104', 1 },
                       { 'uel0103', 1 }, { 'uel0201', 1 }, { 'uel0105', 4 } })
    GetCamera('WorldCamera'):SnapTo(home, nil, 70)
    WaitSeconds(4)
    local function MouseTo(at)
        local pos = { at[1], home[2], at[2] }
        local p = view:Project(pos)
        moho64ui_MouseMove(view.Left() + p.x - 30, view.Top() + p.y - 30)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        WaitSeconds(1.5)
    end
    local function Hovered(at)
        MouseTo(at)
        local info = unitview.GetRolloverInfo()
        return info and info.blueprintId
    end
    check("the player's factory is under the mouse", Hovered(own), 'ueb0101')
    if vanilla then
        Prefs.SetOption('reforged_factory_queue', 2)
        MouseTo(own)
        check("Vanilla: nothing shown even with Always", fq.State.shown, false)
        check("Vanilla: the strip was never made", fq.State.key, '')
        done()
        return
    end
    -- the default: only when observing
    check("the option's default is Only When Observing", Prefs.GetOption('reforged_factory_queue') == nil or Prefs.GetOption('reforged_factory_queue') == 1, true)
    MouseTo(own)
    check("only when observing: a player sees nothing over his own factory", fq.State.shown, false)
    -- always
    Prefs.SetOption('reforged_factory_queue', 2)
    MouseTo(own)
    check("always: the player's own factory shows its queue", fq.State.shown, true)
    check("  3 tanks, 2 engineers, a bot", Text(fq.State.entries), 'uel0201x3,uel0105x2,uel0106x1')
    MouseTo(friend)
    check("always: an ally's factory shows its queue", fq.State.shown, true)
    check("  at most seven entries", table.getn(fq.State.entries), 7)
    check("  the first is the bot", fq.State.entries[1] and fq.State.entries[1].id, 'uel0106')
    MouseTo(foe)
    check("the enemy's factory is under the mouse", unitview.GetRolloverInfo() and unitview.GetRolloverInfo().blueprintId, 'ueb0101')
    check("always: an enemy's queue is never shown to a player", fq.State.shown, false)
    -- the one unit selected
    MouseTo(own)
    local info = unitview.GetRolloverInfo()
    SelectUnits({ info.userUnit })
    WaitSeconds(0.5)
    MouseTo(own)
    check("the one unit selected shows none (its queue is in the build menu)", fq.State.shown, false)
    SelectUnits({})
    WaitSeconds(0.3)
    MouseTo(own)
    check("nothing selected: shown again", fq.State.shown, true)
    -- the option off
    Prefs.SetOption('reforged_factory_queue', 0)
    MouseTo(own)
    check("option off: none", fq.State.shown, false)
    -- an observer
    Prefs.SetOption('reforged_factory_queue', 1)
    ConExecute('SetFocusArmy -1')
    WaitSeconds(1)
    MouseTo(foe)
    check("as an observer: the enemy's factory shows its queue", fq.State.shown, true)
    check("  3 tanks, 2 engineers", Text(fq.State.entries), 'uel0201x3,uel0105x2')
    check("  drawn above the unit panel", fq.State.shown and unitview.controls.bg:GetAlpha() > 0, true)
    MouseTo(friend)
    check("as an observer: the ally's too", fq.State.shown, true)
    Prefs.SetOption('reforged_factory_queue', 0)
    MouseTo(foe)
    check("observer, option off: none", fq.State.shown, false)
    ConExecute('SetFocusArmy ' .. army)
    done()
end)
