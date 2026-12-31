-- [Q3-ui2] (2026-12-11) Reforged's order keys and rules (/moho64ui/reforged/orderkeys.lua; ui.md F-ui-030, F-ui-032,
-- F-ui-042, F-ui-043), keys and clicks as a player gives them:
--   1. the key actions (soft stop, dock and dock damaged with their Shift twins; the game's Stop through ours) and the
--      Options' "Hold alt to force attack move" (off at first);
--   2. Stop (S in the Original preset): a tactical missile launcher with a missile part-built is paused, not stopped,
--      the missile's progress kept; tanks with it stop; the order panel's Stop button does the same;
--   3. soft stop (Shift-Esc in the Alternative preset): a factory with 5 tanks and 2 engineers queued keeps one tank;
--      a tank with it stops;
--   4. dock damaged: of 4 interceptors, the 2 below 90% health go to the air staging and leave the selection, the
--      other 2 stay selected with the order mode they had; dock: the 2 others go too;
--   5. Alt and a right click on an enemy tank: off, the tanks' own attack order; on, an attack-move there; the cursor
--      the attack-move's while Alt is held (not with Ctrl);
--   6. a factory told to assist a factory that assists it already: its orders are cleared.
-- Run by run_test58.ps1 -ThreeArmies -Callbacks (TestSpawn, TestDamage: tools/reforged_tests.ps1's test callbacks).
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
local function press(key, mods)
    moho64ui_Key(key, mods or '')
    WaitSeconds(0.3)
end
local function waitFor(seconds, f)
    local t = 0
    while t < seconds do
        if f() then return true end
        WaitSeconds(0.2)
        t = t + 0.2
    end
    return f()
end

ForkThread(function()
    WaitSeconds(5)
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local OK = import('/moho64ui/reforged/orderkeys.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local UIUtil = import('/lua/ui/uiutil.lua')
    local before = HK.Preset()
    local view = import('/lua/ui/game/worldview.lua').viewLeft

    -- 1. the key actions and the option
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    for _, name in { 'reforged_soft_stop', 'reforged_dock', 'shift_reforged_dock', 'reforged_dock_damaged', 'shift_reforged_dock_damaged' } do
        check("the key action " .. name, actions[name] and string.find(actions[name].action, 'orderkeys.lua', 1, true) ~= nil, true)
    end
    check("the game's Stop through ours", actions['stop'] and string.find(actions['stop'].action, 'orderkeys.lua', 1, true) ~= nil, true)
    local row = nil
    for _, item in import('/lua/options/options.lua').options.gameplay.items do
        if item.key == 'reforged_alt_attack_move' then row = item end
    end
    check("Options: Hold alt to force attack move, off at first", row and (row.title .. "/" .. row.default), "Hold alt to force attack move/0")

    local cdr = GetArmyAvatars()[1]
    local home = cdr and cdr:GetPosition() or { 100, 0, 100 }
    local function spawn(bp, dx, dz, count, army)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = army or 1, x = home[1] + dx, z = home[3] + dz, count = count or 1 } }, false)
    end
    spawn('ueb2108', 20, 0)               -- a tactical missile launcher
    spawn('uel0201', -40, 0, 3)           -- tanks
    spawn('ueb0101', -24, -10)            -- a land factory
    spawn('ueb0101', -24, -28)            -- another
    spawn('ueb0101', -42, -19)            -- and a third
    spawn('ueb5202', 30, 30)              -- an air staging
    spawn('uea0102', 10, 34, 4)           -- interceptors
    spawn('uel0201', 0, 24, 1, 3)         -- an enemy tank (army 3), in the commander's sight, out of its reach
    WaitSeconds(3)
    local function all(bp)
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local out = {}
        for _, u in GetSelectedUnits() or {} do
            if string.lower(u:GetBlueprint().BlueprintId) == bp then table.insert(out, u) end
        end
        SelectUnits(nil)
        return out
    end
    local function queue(u) return (u and not u:IsDead() and u:GetCommandQueue()) or {} end
    local function first(u) local q = queue(u) return q[1] and q[1].type or 'none' end
    local tml = all('ueb2108')[1]
    local tanks = all('uel0201')
    local facs = all('ueb0101')
    local fighters = all('uea0102')
    check("spawned: the launcher, 3 tanks, 3 factories, 4 interceptors", (tml and 1 or 0) .. "," .. table.getn(tanks) .. "," .. table.getn(facs) .. "," .. table.getn(fighters), "1,3,3,4")
    GetCamera("WorldCamera"):SnapTo(home, nil, 120)
    WaitSeconds(0.5)

    -- 2. Stop: the launcher's part-built missile kept
    HK.SetPreset('original')
    WaitSeconds(0.3)
    if tml then
        SelectUnits({ tml })
        IssueCommand('UNITCOMMAND_BuildSiloTactical')
        WaitSeconds(0.3)
        local building = waitFor(40, function() return OK.PartBuilt(tml) and tml:GetWorkProgress() > 0.05 end)
        check("the launcher builds a missile", building, true)
        local p0 = tml:GetWorkProgress()
        SelectUnits({ tml, tanks[1] })
        WaitSeconds(0.2)
        press('s')
        check("S: the launcher kept, the tank stopped", tostring(OK.Last.what) .. " " .. tostring(OK.Last.silos) .. "/" .. tostring(OK.Last.stopped), "stop 1/1")
        WaitSeconds(1.5)
        check("the launcher paused", GetIsPaused({ tml }), true)
        local p1 = tml:GetWorkProgress()
        check("its missile's progress kept", p1 >= p0 * 0.99 and p1 > 0, true)
        WaitSeconds(1)
        check("and not going on while paused", math.abs(tml:GetWorkProgress() - p1) < 0.01, true)
        LOG("TEST note: the missile at " .. string.format("%.3f", p0) .. " before the Stop, " .. string.format("%.3f", tml:GetWorkProgress()) .. " after")
        -- the Stop button does the same (a launcher already paused stays as it is)
        SelectUnits({ tml })
        WaitSeconds(0.5)
        local b = import('/lua/ui/game/orders.lua').ReforgedOrderButtons()['RULEUCC_Stop']
        check("the Stop button shows", b ~= nil, true)
        if b then
            local c = b.control
            local x, y = (c.Left() + c.Right()) / 2, (c.Top() + c.Bottom()) / 2
            OK.Last = {}
            moho64ui_MouseMove(x, y)
            WaitSeconds(0.1)
            moho64ui_MouseButton("Left", true, x, y)
            moho64ui_MouseButton("Left", false, x, y)
            WaitSeconds(0.8)
            check("the Stop button: the launcher kept", OK.Last.what and (tostring(OK.Last.what) .. " " .. tostring(OK.Last.silos)), "stop 1")
            check("still paused, its missile kept", GetIsPaused({ tml }) and tml:GetWorkProgress() > 0, true)
        end
        SetPaused({ tml }, false)
    end

    -- 3. soft stop (Shift-Esc in the Alternative preset)
    HK.SetPreset('alternative')
    WaitSeconds(0.3)
    local fa, fb = facs[1], facs[2]
    if fa then
        SelectUnits({ fa })
        IssueBlueprintCommand("UNITCOMMAND_BuildFactory", 'uel0201', 5)
        IssueBlueprintCommand("UNITCOMMAND_BuildFactory", 'uel0105', 2)
        waitFor(20, function() return fa:GetWorkProgress() > 0.05 end)
        local function total()
            local n = 0
            for _, o in GetQueueOrders(fa) or {} do n = n + (o.count or 0) end
            return n
        end
        check("the factory: 7 queued, the first under way", total() .. " " .. tostring(fa:GetWorkProgress() > 0), "7 true")
        SelectUnits({ fa, tanks[2] })
        WaitSeconds(0.2)
        press(27, 'Shift')  -- (Shift-Esc; 27: Escape's code)
        WaitSeconds(1)
        local q = GetQueueOrders(fa) or {}
        check("Shift-Esc: a soft stop", tostring(OK.Last.what) .. " " .. tostring(OK.Last.factories) .. "/" .. tostring(OK.Last.stopped), "soft 1/1")
        check("the factory keeps one tank", table.getn(q) .. " " .. tostring(q[1] and q[1].id) .. " x" .. tostring(q[1] and q[1].count), "1 uel0201 x1")
        SelectUnits(nil)
    end

    -- 4. dock damaged, then dock
    if fighters[4] then
        SelectUnits({ fighters[1], fighters[2] })
        SimCallback({ Func = 'TestDamage', Args = { fraction = 0.5 } }, true)
        WaitSeconds(1)
        check("two interceptors at half health", fighters[1]:GetHealth() < 0.6 * fighters[1]:GetMaxHealth() and fighters[3]:GetHealth() == fighters[3]:GetMaxHealth(), true)
        SelectUnits(fighters)
        WaitSeconds(0.3)
        CM.StartCommandMode('order', { name = 'RULEUCC_Attack' })
        WaitSeconds(0.2)
        ConExecute(actions['reforged_dock_damaged'].action)
        WaitSeconds(1)
        check("dock damaged: 2 sent", OK.Last.docked, 2)
        local sel = GetSelectedUnits() or {}
        check("the 2 others still selected", table.getn(sel) == 2 and ((sel[1] == fighters[3] and sel[2] == fighters[4]) or (sel[1] == fighters[4] and sel[2] == fighters[3])), true)
        local m = CM.GetCommandMode() or {}
        check("and their order mode kept", m[1] == 'order' and m[2] and m[2].name, 'RULEUCC_Attack')
        check("the damaged dock", first(fighters[1]) .. "," .. first(fighters[2]), "Dock,Dock")
        check("the others do not", first(fighters[3]) .. "," .. first(fighters[4]), "none,none")
        local notices = import('/moho64ui/reforged/hud.lua').State.notices or {}
        check("the line", notices[table.getn(notices)], "Docking 2 units <90% HP")
        CM.EndCommandMode(true)
        ConExecute(actions['reforged_dock_damaged'].action)
        WaitSeconds(0.3)
        check("none damaged left: nothing sent", OK.Last.docked, 0)
        ConExecute(actions['reforged_dock'].action)
        WaitSeconds(1)
        check("dock: the others go too", first(fighters[3]) .. "," .. first(fighters[4]), "Dock,Dock")
        SelectUnits(nil)
    end

    -- 5. Alt and a right click on an enemy tank
    -- (the mouse put on the enemy tank: about where it stands, then a few pixels round until the right button's order
    -- there is an attack)
    local function findEnemy()
        local c = view:Project({ home[1], home[2], home[3] + 24 })
        for _, d in { { 0, 0 }, { 0, -4 }, { 0, 4 }, { -4, 0 }, { 4, 0 }, { 0, -8 }, { 0, 8 }, { -8, -4 }, { 8, -4 }, { 0, -12 }, { 0, 12 } } do
            moho64ui_MouseMove(c.x + d[1], c.y + d[2])
            WaitSeconds(0.15)
            if view:GetRightMouseButtonOrder() == 'RULEUCC_Attack' then return { x = c.x + d[1], y = c.y + d[2] } end
        end
        return c
    end
    SelectUnits({ tanks[3] })
    WaitSeconds(0.3)
    local s = findEnemy()
    local order = view:GetRightMouseButtonOrder()
    check("the right button's order over the enemy tank", order, 'RULEUCC_Attack')
    OK.Last = {}
    moho64ui_MouseButton("Right", true, s.x, s.y, "Alt")
    moho64ui_MouseButton("Right", false, s.x, s.y, "Alt")
    WaitSeconds(1)
    check("option off: the program's own order (not ours)", OK.Last.what, nil)
    check("option off: the tank attacks", first(tanks[3]), 'Attack')
    Prefs.SetOption('reforged_alt_attack_move', 1)
    SelectUnits({ tanks[3] })
    IssueCommand('Stop')
    WaitSeconds(0.5)
    s = findEnemy()
    moho64ui_MouseButton("Right", true, s.x, s.y, "Alt")
    moho64ui_MouseButton("Right", false, s.x, s.y, "Alt")
    WaitSeconds(1)
    check("option on: an attack-move over the enemy", tostring(OK.Last.what) .. " / " .. tostring(OK.Last.over), "alt attack-move / RULEUCC_Attack")
    check("option on: the tank's order", first(tanks[3]), 'AggressiveMove')
    -- the cursor while Alt is held
    local attackCursor = UIUtil.GetCursor('RULEUCC_Script')
    moho64ui_Key(309, 'Alt', 'down')
    moho64ui_MouseMove(s.x + 2, s.y)
    WaitSeconds(0.3)
    check("Alt held: the attack-move cursor", view.Cursor and view.Cursor[1], attackCursor)
    moho64ui_Key(308, 'Ctrl Alt', 'down')
    WaitSeconds(0.3)
    check("Alt and Ctrl: not it", view.Cursor and view.Cursor[1] == attackCursor, false)
    moho64ui_Key(308, 'Alt', 'up')
    moho64ui_Key(309, '', 'up')
    WaitSeconds(0.3)
    check("Alt let go: not it", view.Cursor and view.Cursor[1] == attackCursor, false)
    Prefs.SetOption('reforged_alt_attack_move', 0)
    SelectUnits(nil)

    -- 6. an assist loop between two factories
    if fa and fb then
        SelectUnits({ fa })
        IssueCommand('Stop')
        WaitSeconds(0.3)
        local function rightOn(u)
            local q = view:Project(u:GetPosition())
            moho64ui_MouseMove(q.x, q.y)
            WaitSeconds(0.3)
            local o = view:GetRightMouseButtonOrder()
            moho64ui_MouseButton("Right", true, q.x, q.y)
            moho64ui_MouseButton("Right", false, q.x, q.y)
            WaitSeconds(1)
            return o
        end
        -- ([keys112] 2026-12-31: a factory's assist of a factory is the unit's own guard; its rally queue, which
        -- GetCommandQueue gives for a factory, keeps the rally point alone)
        local function guards(u, target)
            local g = u:GetGuardedEntity()
            if not g then return false end
            return target == nil or g:GetEntityId() == target:GetEntityId()
        end
        SelectUnits({ fb })
        WaitSeconds(0.3)
        check("B on A: the order", rightOn(fa), 'RULEUCC_Guard')
        check("B assists A", guards(fb, fa), true)
        SelectUnits({ fa })
        IssueBlueprintCommand("UNITCOMMAND_BuildFactory", 'uel0105', 3)
        WaitSeconds(0.5)
        -- (B, which assists A, takes one of the three out of A's queue and starts it a moment later)
        local shares = waitFor(6, function() return fb:GetFocus() ~= nil end)
        local qa = GetQueueOrders(fa) or {}
        local fbp = shares and fb:GetFocus() and fb:GetFocus():GetBlueprint().BlueprintId
        check("three engineers for A: two in its queue, the third built by B", tostring(qa[1] and qa[1].id) .. ' x' .. tostring(qa[1] and qa[1].count)
            .. ', ' .. table.getn(qa) .. ' row, B: ' .. tostring(fbp), 'uel0105 x2, 1 row, B: uel0105')
        OK.Last = {}
        rightOn(fb)
        WaitSeconds(0.5)
        check("A on B: a loop, A's orders cleared", tostring(OK.Last.what) .. " " .. tostring(OK.Last.cleared), "assist loop 1")
        check("A assists nobody", guards(fa), false)
        check("A's queue empty", table.getn(GetQueueOrders(fa) or {}), 0)
        check("B still assists A", guards(fb, fa), true)
        -- a third factory: C on B is no loop
        local fc = facs[3]
        if fc then
            SelectUnits({ fc })
            WaitSeconds(0.3)
            OK.Last = {}
            rightOn(fb)
            check("C on B: no loop, C assists B", tostring(OK.Last.what) .. " " .. tostring(guards(fc, fb)), "nil true")
            -- and A on C now closes the ring A -> C -> B -> A
            SelectUnits({ fa })
            WaitSeconds(0.3)
            rightOn(fc)
            check("A on C: a ring through B, A's orders cleared", tostring(OK.Last.what) .. " " .. tostring(guards(fa)), "assist loop false")
        end
        SelectUnits(nil)
    end

    HK.SetPreset(before)
    LOG("TEST done: " .. failed .. " failed")
end)
