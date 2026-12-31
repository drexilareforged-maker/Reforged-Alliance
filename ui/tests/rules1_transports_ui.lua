-- ui rules1 transports (2026-12-19; Discord 16.12 "you cannot drop only some of the units"): the cargo buttons of the construction
-- panel's selection tab choose units for the next Unload order. Reforged: a click chooses (and shows pressed), Ctrl-click chooses
-- every unit of that kind, a right click takes every choice back, and an Unload given with a choice lets go of exactly the chosen
-- units, the rest stay aboard; the next Unload with no choice lets the rest go. Vanilla: the panel's buttons mark only (the original's
-- own) and the Unload lets go of everything. Run with ui/tests/rules1_transports_ui_sim.lua as the sim test file (R1Rig, R1Report).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function aboard(tr) return table.getn(GetAttachedUnitsList({ tr }) or {}) end
local function buttons(C)
    local out = {}
    for _, b in C.controls.secondaryChoices.Items or {} do
        if b.Data and b.Data.type == 'attachedunit' then table.insert(out, b) end
    end
    return out
end
local function press(b, mods)
    local x, y = b.Left() + b.Width() / 2, b.Top() + b.Height() / 2
    moho64ui_MouseMove(x, y)
    WaitSeconds(0.3)
    moho64ui_MouseButton(mods.Right and "Right" or "Left", true, x, y, mods.Ctrl and "Ctrl" or "")
    WaitSeconds(0.1)
    moho64ui_MouseButton(mods.Right and "Right" or "Left", false, x, y, mods.Ctrl and "Ctrl" or "")
    WaitSeconds(0.5)
end
local function pressedCount(C)
    local n = 0
    for _, b in buttons(C) do if b.mAltToggledFlag then n = n + 1 end end
    return n
end
local function mode(CM) local m = CM.GetCommandMode() return m[1] and (tostring(m[1]) .. ' ' .. tostring(m[2] and m[2].name)) or 'none' end
local function unloadAt(CM, view, x, y, z, begun)
    GetCamera('WorldCamera'):SnapTo({ x, y, z }, { 0, 1.2, 0 }, 90)
    WaitSeconds(1)
    local c = view:Project({ x, y, z })
    local sx, sy = view.Left() + c.x, view.Top() + c.y
    if not begun then CM.StartCommandMode('order', { name = 'RULEUCC_Transport' }) end
    WaitSeconds(0.3)
    moho64ui_MouseMove(sx, sy)
    WaitSeconds(0.3)
    moho64ui_MouseButton("Left", true, sx, sy)
    WaitSeconds(0.1)
    moho64ui_MouseButton("Left", false, sx, sy)
    WaitSeconds(0.5)
end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local C = import('/lua/ui/game/construction.lua')
    local G = import('/moho64ui/reforged/cargo.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    SimCallback({ Func = 'R1Rig', Args = { dx = -30, dz = 30 } })
    local tr
    for i = 1, 120 do
        WaitSeconds(1)
        UISelectionByCategory('TRANSPORTATION', false, false, false, false)
        local sel = GetSelectedUnits() or {}
        if sel[1] and aboard(sel[1]) >= 5 then tr = sel[1] break end
    end
    check("the transport carries 5 units", tr and aboard(tr) or 0, 5)
    if not tr then LOG("TEST done: " .. failed .. " failed") ExitApplication() return end
    WaitSeconds(1)
    check("the selection tab is shown", C.controls.selectionTab:IsChecked(), true)
    local bs = buttons(C)
    check("five cargo buttons", table.getn(bs), 5)
    -- which button is which
    local function find(bp, n)
        local k = 0
        for _, b in buttons(C) do
            if b.Data.id == bp then k = k + 1 if k == n then return b end end
        end
    end
    local tank, medium, big = find('uel0201', 1), find('uel0202', 1), find('uel0303', 1)
    check("buttons found for the tank, the medium tank, the siege bot", tank ~= nil and medium ~= nil and big ~= nil, true)
    -- clicking
    press(tank, { Left = true })
    if vanilla then
        check("Vanilla: the click presses the button (the game's own)", tank.mAltToggledFlag and true or false, true)
        check("Vanilla: our choice list stays empty", G.ChosenCount(), 0)
        check("Vanilla: no order begins (TODO 296)", mode(CM), 'none')
    else
        check("a click chooses the tank", G.ChosenCount(), 1)
        check("... and the button shows pressed", tank.mAltToggledFlag and true or false, true)
        check("... with a green bar under it", tank.ReforgedChosen ~= nil and not tank.ReforgedChosen:IsHidden(), true)
        check("... and the Unload order has begun by itself (TODO 296)", mode(CM), 'order RULEUCC_Transport')
        press(tank, { Left = true })
        check("a second click takes it back", G.ChosenCount(), 0)
        check("... and the order with it", mode(CM), 'none')
        check("... the button is released", tank.mAltToggledFlag and true or false, false)
        check("... and its bar is gone", tank.ReforgedChosen == nil or tank.ReforgedChosen:IsHidden(), true)
        press(medium, { Left = true, Ctrl = true })
        check("Ctrl-click on a medium tank chooses both", G.ChosenCount(), 2)
        check("... two buttons pressed", pressedCount(C), 2)
        check("... the order is on", mode(CM), 'order RULEUCC_Transport')
        press(medium, { Right = true })
        check("a right click takes every choice back", G.ChosenCount(), 0)
        check("... the order too", mode(CM), 'none')
        CM.StartCommandMode('order', { name = 'RULEUCC_Transport' })
        press(tank, { Left = true })
        press(tank, { Left = true })
        check("an order begun at the Unload button stays when the last choice goes", mode(CM), 'order RULEUCC_Transport')
        CM.EndCommandMode(true)
        check("... no button pressed", pressedCount(C), 0)
        -- the old way: choose, then the Unload button (it begins the order anew: it stays on)
        press(tank, { Left = true })
        local unload = import('/lua/ui/game/orders.lua').ReforgedUnloadButtonForTests()
        press(unload, { Left = true })
        check("the Unload button after a choice: the order stays on", mode(CM), 'order RULEUCC_Transport')
        check("... and the choice", G.ChosenCount(), 1)
        press(tank, { Left = true })
        check("the choice taken back", G.ChosenCount(), 0)
        -- the choice for the drop: one tank, both medium tanks
        press(tank, { Left = true })
        press(find('uel0202', 1), { Left = true, Ctrl = true })
        check("three units chosen: one tank and both medium tanks", G.ChosenCount(), 3)
        check("the order is on all the while", mode(CM), 'order RULEUCC_Transport')
    end
    -- the drop at a spot on open ground
    local sx, sz = home[1] + 30, home[3] + 60
    unloadAt(CM, view, sx, home[2], sz, not vanilla)   -- (Reforged: the order the choice began, nothing pressed for it)
    if not vanilla then check("the click on the map ends the order", mode(CM), 'none') end
    local want = vanilla and 0 or 2
    local ok = false
    for i = 1, 90 do
        WaitSeconds(1)
        if aboard(tr) == want then ok = true break end
    end
    WaitSeconds(3)
    SimCallback({ Func = 'R1Report', Args = {} })
    WaitSeconds(0.5)
    check(vanilla and "Vanilla: the plain unload lets go of everything" or "only the three chosen units were let go (2 aboard)", aboard(tr), want)
    if not vanilla then
        check("the choices went with the units", G.ChosenCount(), 0)
        WaitSeconds(1)
        check("the strip shows the two units still aboard", table.getn(buttons(C)), 2)
        check("... none pressed", pressedCount(C), 0)
        -- no choice: the plain unload takes the rest
        unloadAt(CM, view, sx + 12, home[2], sz)
        for i = 1, 90 do
            WaitSeconds(1)
            if aboard(tr) == 0 then break end
        end
        WaitSeconds(2)
        SimCallback({ Func = 'R1Report', Args = {} })
        WaitSeconds(0.5)
        check("with no choice the unload lets the rest go", aboard(tr), 0)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
