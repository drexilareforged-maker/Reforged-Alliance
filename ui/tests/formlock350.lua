-- (ours, 2027-01-01; TODO 350) units locked together (/moho64ui/reforged/formlock.lua): a plain right click gives the group a formation's
-- move; also as an attack-move, by the Move button's left click and on the minimap's way; a part of the group too; with a unit beside
-- them that is not locked, or freed again, the order is the plain one. The label stands while such a group is selected and a click on it
-- frees the group. In a Vanilla game nothing locks. Helper: formation252_sim.lua.
ForkThread(function()
    WaitSeconds(3)
    local bad, scene = 0, nil
    local function check(what, got, want) local ok = got == want if not ok then bad = bad + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want)) end
    local before = _G.OnSync
    _G.OnSync = function() if Sync.Form252 then scene = Sync.Form252 end return before() end
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local F = import('/moho64ui/reforged/formlock.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    SimCallback({ Func = 'Form252', Args = { what = 'group', army = GetFocusArmy() } }, false)
    while not scene do WaitSeconds(0.1) end
    WaitSeconds(1)
    local function units(n) local u = {} for i, id in scene.ids do if i <= n then table.insert(u, GetUnitById(id)) end end return u end
    local all = table.getn(scene.ids)
    GetCamera('WorldCamera'):SnapTo(scene.to, nil, 90) WaitSeconds(1.5)
    local p = view:Project(scene.to)
    local function click(mod, which)
        moho64ui_MouseMove(p.x - 6, p.y) WaitSeconds(0.1) moho64ui_MouseMove(p.x, p.y) WaitSeconds(0.2)
        moho64ui_MouseButton(which or 'Right', true, p.x, p.y, mod) WaitSeconds(0.1) moho64ui_MouseButton(which or 'Right', false, p.x, p.y, mod) WaitSeconds(0.5)
        local q = units(1)[1]:GetCommandQueue() or {}
        return q[1] and q[1].type
    end
    local function shown() local l = F.Label() return l and not IsDestroyed(l) and not l:IsHidden() or false end
    SelectUnits(units(all)) WaitSeconds(0.3)
    check('a plain click before the lock', click(), 'Move')
    check('no label before the lock', shown(), false)
    F.Run('reforged_formation_lock') WaitSeconds(0.3)
    if vanilla then
        check('Vanilla: nothing locks', click(), 'Move')
        check('Vanilla: no label', shown(), false)
    else
        check('locked: the label', shown(), true)
        local l = F.Label()
        check('the label lies in the window', l.Left() >= 0 and l.Right() <= GetFrame(0).Right() and l.Bottom() <= GetFrame(0).Bottom(), true)
        if rawget(_G, 'moho64ui_CaptureForTests') then moho64ui_CaptureForTests('D:/sc64-build/r112/out/formlock350.png') WaitSeconds(0.5) end
        check('locked: a plain click', click(), 'FormMove')
        check('locked: Alt and a click', click('Alt'), 'FormAggressiveMove')
        import('/lua/ui/game/commandmode.lua').StartCommandMode('order', { name = 'RULEUCC_Move' }) WaitSeconds(0.2)
        check('locked: the Move button and a left click', click(nil, 'Left'), 'FormMove')
        SelectUnits(units(4)) WaitSeconds(0.3)
        check('a part of the group: the label', shown(), true)
        check('a part of the group: a plain click', click(), 'FormMove')
        SelectUnits(units(1)) WaitSeconds(0.3)
        check('one of them alone: a plain click', click(), 'Move')
        SelectUnits(units(all)) WaitSeconds(0.3)
        check('the group again: the label', shown(), true)
        -- one of them freed: the group is no longer locked as a whole, the rest is
        SelectUnits({ units(all)[all], units(all)[all - 1] }) WaitSeconds(0.2)
        F.Run('reforged_formation_lock') WaitSeconds(0.3)
        check('two freed: no label', shown(), false)
        SelectUnits(units(all)) WaitSeconds(0.3)
        check('with freed ones among them: no label', shown(), false)
        check('with freed ones among them: a plain click', click(), 'Move')
        SelectUnits(units(all - 2)) WaitSeconds(0.3)
        check('the rest: a plain click', click(), 'FormMove')
        SelectUnits(units(all)) WaitSeconds(0.2)
        F.Run('reforged_formation_lock') WaitSeconds(0.3)
        check('the key with a part locked locks them all', shown(), true)
        l = F.Label()
        local x, y = (l.Left() + l.Right()) / 2, (l.Top() + l.Bottom()) / 2
        moho64ui_MouseMove(x, y) WaitSeconds(0.1) moho64ui_MouseButton('Left', true, x, y) WaitSeconds(0.1) moho64ui_MouseButton('Left', false, x, y) WaitSeconds(0.4)
        check('a click on the label: no label', shown(), false)
        check('a click on the label: the selection stays', table.getn(GetSelectedUnits() or {}), all)
        check('freed: a plain click', click(), 'Move')
        local A = import('/lua/keymap/keyactions.lua').keyActions.reforged_formation_lock
        check('the key action is there', A and A.category, 'selection')
        check('its words', type(import('/lua/keymap/keydescriptions.lua').keyDescriptions.reforged_formation_lock), 'string')
    end
    LOG('TEST done: ' .. bad .. ' failed')
end)
