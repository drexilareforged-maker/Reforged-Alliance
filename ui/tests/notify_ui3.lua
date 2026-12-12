-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-068 and F-ui-069) Reforged's Notify, finished: what the simulation tells each
-- game (Sync.ReforgedNotify, our fixes' hook of /lua/sim/Unit.lua) and what /moho64ui/reforged/notify.lua shows of it.
-- Run by work/ui3/checks/run_test_ui3.ps1 -Test notify_ui3.lua -ThreeArmies -SimTest notify_sim.lua,score_sync_sim.lua:
-- Seton's Clutch, 1 the player and 2 an allied AI on one team, 3 an enemy AI; cheats on. The test looks on as army 2
-- (the focus moved there, as cheats allow), so army 1, which only the test commands, is an ally and army 3 an enemy:
-- - the Options' four new rows under Notify, with their defaults;
-- - the ally's commander upgrade: its start, the label over the commander (the upgrade, how far, the ETA), /notify
--   labels off and on, then its end with the time it took, and the label gone;
-- - the ally's constructions: a Fatboy started twice tells once, both given up, then a third tells again; a factory's
--   upgrade to tech 2 and a tech 3 artillery tell once each;
-- - the enemy doing the same meanwhile: not one of its notes reaches this game;
-- - as a watcher (focus on nobody) the enemy's notes come; as army 2 again they do not, until the game is over
--   (score_sync_sim.lua's UI3GameOver: victory.lua's gameOver).
-- With -Options 'ReforgedMode=vanilla': no rows, no note, no notice, no label (the game's own, which has no Notify).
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

-- every note the simulation told this game (before the interface's own filter), and where the test's builds stand
local notes, placed = {}, {}
local G = getfenv(0)
local OnSyncBeforeTest = G.OnSync
G.OnSync = function()
    OnSyncBeforeTest()
    if Sync.ReforgedNotify then
        for _, n in Sync.ReforgedNotify do table.insert(notes, n) end
    end
    if Sync.UI3Notify then
        for k, v in Sync.UI3Notify do placed[k] = v end
    end
end

local function Count(army, unit, what)
    local n = 0
    for _, x in notes do
        if (not army or x.army == army) and (not unit or x.unit == unit or x.work == unit) and (not what or x.what == what) then
            n = n + 1
        end
    end
    return n
end
-- waits until Count(...) reaches `want` or `seconds` pass; returns the count
local function WaitCount(want, seconds, army, unit, what)
    local waited = 0
    while Count(army, unit, what) < want and waited < seconds do
        WaitSeconds(0.25)
        waited = waited + 0.25
    end
    return Count(army, unit, what)
end
local function Sim(func, args)
    SimCallback({ Func = func, Args = args })
end

ForkThread(function()
    WaitSeconds(3)
    local hud = import('/moho64ui/reforged/hud.lua')
    local notify = import('/moho64ui/reforged/notify.lua')
    local chat = import('/moho64ui/reforged/chat.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local heard = {}
    local NoticeBefore = hud.Notice
    hud.Notice = function(text, color, seconds)
        table.insert(heard, tostring(text))
        return NoticeBefore(text, color, seconds)
    end
    local function Heard(text)
        local n = 0
        for _, t in heard do
            if string.find(t, text, 1, true) then n = n + 1 end
        end
        return n
    end

    -- 1. the Options' rows: right under Notify, in this order, with these defaults
    local items = import('/lua/options/options.lua').options.ui.items
    local at = {}
    for i, item in items do
        if item.key then at[item.key] = i end
    end
    local rows = { { 'reforged_notify_experimentals', 0 }, { 'reforged_notify_tech', 0 }, { 'reforged_notify_other', 0 },
                   { 'reforged_notify_overlay', 1 } }
    if vanilla then
        local any = 0
        for _, r in rows do if at[r[1]] then any = any + 1 end end
        check("Vanilla: none of Notify's new rows offered", any, 0)
    else
        for i, r in rows do
            check("the row " .. r[1] .. " under Notify", at[r[1]] and at[r[1]] - (at.reforged_notify or -100), i)
            check("its default", at[r[1]] and items[at[r[1]]].default, r[2])
        end
        local tips = import('/lua/ui/help/tooltips.lua').Tooltips
        check("their tips are the game's tooltips", tips['options_reforged_notify_overlay'] ~= nil, true)
    end
    for _, key in { 'reforged_notify_experimentals', 'reforged_notify_tech', 'reforged_notify_other' } do
        Prefs.SetOption(key, 1)
    end

    -- the test looks on as army 2: army 1 is then an ally, army 3 an enemy
    ConExecute('SetFocusArmy 1')
    WaitSeconds(0.5)
    check("the focus on army 2", GetFocusArmy(), 2)

    -- 2. the commanders' upgrades (about 40 s each), the ally's and the enemy's
    Sim('UI3Enhance', { army = 1, enh = 'AdvancedEngineering', seconds = 40 })
    Sim('UI3Enhance', { army = 3, enh = 'AdvancedEngineering', seconds = 40 })
    local began = GameTime()
    -- the constructions: a Fatboy for each
    Sim('UI3Build', { army = 1, bp = 'uel0401', key = 'f1' })
    Sim('UI3Build', { army = 3, bp = 'uel0401', key = 'e1' })

    if vanilla then
        Sim('UI3Build', { army = 1, bp = 'ueb0201', upgrade = true, key = 't2' })
        Sim('UI3Build', { army = 1, bp = 'ueb2302', key = 'art' })
        WaitSeconds(15)
        check("Vanilla: the builds were placed", placed.f1 and placed.t2 and placed.art and not placed.f1.none, true)
        check("Vanilla: no note told", table.getn(notes), 0)
        check("Vanilla: no notice", table.getn(heard), 0)
        check("Vanilla: no label", next(notify.State.labels) == nil, true)
        return done()
    end

    check("the ally's upgrade start told", WaitCount(1, 5, 1, 'AdvancedEngineering', 'start'), 1)
    local start
    for _, n in notes do
        if n.army == 1 and n.work == 'AdvancedEngineering' and n.what == 'start' then start = n end
    end
    check("its note has the commander's id", start and start.id ~= nil, true)
    check("a notice of it", Heard("Commander's commander: ") >= 1 and Heard("upgrade started") >= 1, true)
    LOG("TEST note: " .. tostring(heard[table.getn(heard)]))

    -- 3. the label over the ally's commander while it upgrades
    local u = start and GetUnitById(tostring(start.id))
    if u then GetCamera('WorldCamera'):SnapTo(u:GetPosition(), nil, 60) end
    WaitSeconds(1.5)
    local label = start and notify.State.labels[start.id]
    check("a label over the ally's commander", label ~= nil, true)
    if label then
        LOG("TEST note: label '" .. tostring(label.text) .. "', '" .. tostring(label.eta) .. "' after " .. string.format('%.1f', GameTime() - began) .. " s")
        check("it names the upgrade and how far it is", string.find(label.text or '', '^Tech 2 Engineering Suite %d+%%$') ~= nil, true)
        local _, _, mm, ss = string.find(label.eta or '', '^ETA (%d%d):(%d%d)$')
        local left = mm and (tonumber(mm) * 60 + tonumber(ss))
        local should = 40 - (GameTime() - began)
        check("its ETA near the time left (" .. string.format('%.0f', should) .. " s)", left ~= nil and math.abs(left - should) <= 5, true)
        check("it is shown", label.shown, true)
        chat.Typed('/notify labels off')
        WaitSeconds(0.5)
        check("/notify labels off", Prefs.GetOption('reforged_notify_overlay'), 0)
        check("the label hidden", notify.State.labels[start.id] and notify.State.labels[start.id].shown, false)
        chat.Typed('/notify labels on')
        WaitSeconds(0.5)
        check("/notify labels on", Prefs.GetOption('reforged_notify_overlay'), 1)
        check("the label shown again", notify.State.labels[start.id] and notify.State.labels[start.id].shown, true)
    end

    -- 4. the ally's Fatboy: told once, the second not, both given up, the third told again
    check("the ally's Fatboy started", WaitCount(1, 20, 1, 'uel0401', 'start'), 1)
    check("a notice of it", Heard("Commander: Fatboy started"), 1)
    Sim('UI3Build', { army = 1, bp = 'uel0401', key = 'f2' })
    check("the ally's second Fatboy started", WaitCount(2, 20, 1, 'uel0401', 'start'), 2)
    check("no second notice", Heard("Commander: Fatboy started"), 1)
    Sim('UI3Cancel', { army = 1, bp = 'uel0401' })
    Sim('UI3Cancel', { army = 3, bp = 'uel0401' })
    check("both given up: two cancelled notes", WaitCount(2, 5, 1, 'uel0401', 'cancelled'), 2)
    Sim('UI3Build', { army = 1, bp = 'uel0401', key = 'f3' })
    check("the ally's third Fatboy started", WaitCount(3, 20, 1, 'uel0401', 'start'), 3)
    check("told again", Heard("Commander: Fatboy started"), 2)

    -- 5. the ally's factory upgrade to tech 2 and its tech 3 artillery; the enemy's the same
    Sim('UI3Build', { army = 1, bp = 'ueb0201', upgrade = true, key = 't2' })
    Sim('UI3Build', { army = 1, bp = 'ueb2302', key = 'art' })
    Sim('UI3Build', { army = 3, bp = 'ueb0201', upgrade = true, key = 'et2' })
    Sim('UI3Build', { army = 3, bp = 'ueb2302', key = 'eart' })
    check("the factory's upgrade told", WaitCount(1, 10, 1, 'ueb0201', 'start'), 1)
    check("a notice of it", Heard("Commander: Tech 2 Land Factory upgrade started"), 1)
    check("the artillery told", WaitCount(1, 20, 1, 'ueb2302', 'start'), 1)
    check("a notice of it", Heard("Commander: Duke construction started"), 1)
    LOG(string.format("TEST note: placed f1 %s, e1 %s, et2 %s, eart %s", tostring(placed.f1 and not placed.f1.none),
        tostring(placed.e1 and not placed.e1.none), tostring(placed.et2 and not placed.et2.none), tostring(placed.eart and not placed.eart.none)))

    -- 6. the upgrade done: told with the time it took; the label gone
    check("the ally's upgrade done told", WaitCount(1, 60, 1, 'AdvancedEngineering', 'done'), 1)
    local took
    for _, n in notes do
        if n.army == 1 and n.work == 'AdvancedEngineering' and n.what == 'done' then took = n.took end
    end
    LOG("TEST note: it took " .. tostring(took) .. " s")
    check("the time it took told (about 40 s)", type(took) == 'number' and took > 30 and took < 55, true)
    check("a notice of it, with the time", Heard("upgrade finished (") >= 1, true)
    WaitSeconds(0.5)
    check("the label gone", start and notify.State.labels[start.id] == nil, true)

    -- 7. nothing of the enemy's reached this game
    check("the enemy's notes kept from a player's game", Count(3), 0)
    check("no notice of the enemy's", Heard("Enemy"), 0)
    check("the enemy's own commander's upgrade and builds were made (the check means something)",
        placed.e1 and not placed.e1.none and placed.et2 and not placed.et2.none and true or false, true)

    -- 8. a watcher hears every army's
    ConExecute('SetFocusArmy -1')
    WaitSeconds(0.5)
    check("a watcher now", GetFocusArmy(), -1)
    Sim('UI3Build', { army = 3, bp = 'ueb0201', upgrade = true, key = 'et2b' })
    check("a watcher's game is told the enemy's", WaitCount(1, 10, 3) >= 1, true)
    check("and shows it", Heard("Enemy: Tech 2 Land Factory upgrade started"), 1)

    -- 9. army 2 again: the enemy's kept again, until the game is over
    ConExecute('SetFocusArmy 1')
    WaitSeconds(0.5)
    check("army 2 again", GetFocusArmy(), 2)
    local before = Count(3)
    Sim('UI3Build', { army = 3, bp = 'ueb0201', upgrade = true, key = 'et2c' })
    WaitSeconds(5)
    check("army 2 again: the enemy's new factory upgrade kept from it", Count(3), before)
    Sim('UI3GameOver', {})
    WaitSeconds(0.5)
    Sim('UI3Build', { army = 3, bp = 'ueb0201', upgrade = true, key = 'et2d' })
    check("the game over: the enemy's told", WaitCount(before + 1, 10, 3) > before, true)
    done()
end)
