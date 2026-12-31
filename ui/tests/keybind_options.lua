-- [ui-58] (2026-12-11) Key Bindings opened from the Options (a player's report on ui-56: after Open "I can't do anything
-- here"; the same dialog by F1 in a game worked). The whole path by the mouse, as a player goes, from the main menu's
-- Options (front end) and from the in-game menu's Options (a game), and F1 in the game:
--   1. Options opened (the main menu's button, or the game menu's), the Interface tab, the Key Bindings row scrolled
--      into view, its Open button clicked;
--   2. the dialog built whole (title, presets, list, buttons) and on top: the control under each button's middle is
--      that button; the input goes to it (the capture is the dialog's while it is open);
--   3. by the mouse: a row chosen, the list turned by the wheel, a preset chosen and the first one back, Reset to Preset
--      asked and answered No, Assign Key opened and left by Escape; then Close: the dialog gone, the Options' own
--      capture back, a click on another tab of the Options changes the tab;
--   4. Open again and Escape: the dialog gone, the Options still open and holding the input (no exit question); then
--      the Options closed by Escape, no exit question ([ui-58 follow-up]: the front end too), no capture left (the
--      front end: the main menu back);
--   5. (in a game) F1: the dialog holding the input, a row chosen by the mouse, Close by the mouse, no capture left.
-- Front end: run_test58.ps1 -Front -Test <this file>; a game: run_test58.ps1 -ThreeArmies -Test <this file>.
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
local function alive(c) return c ~= nil and c ~= false and not IsDestroyed(c) end
local function middle(c) return (c.Left() + c.Right()) / 2, (c.Top() + c.Bottom()) / 2 end
-- the control under a control's middle is that control, its parent (a label's button) or one of its own children
local function under(c)
    if not alive(c) then return false end
    local x, y = middle(c)
    local at = moho64ui_ControlAt(x, y)
    local parent = c:GetParent()
    while at do
        if at == c or at == parent then return true end
        at = at:GetParent()
    end
    return false
end
local function click(c, how)
    if not alive(c) then return false end
    -- (a menu's button takes the mouse once its fade-in is done: up to 5 s for it)
    local n = 0
    while not under(c) and n < 20 do WaitSeconds(0.25) n = n + 1 end
    local x, y = middle(c)
    moho64ui_MouseMove(x, y)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, x, y, how)
    moho64ui_MouseButton("Left", false, x, y, how)
    WaitSeconds(0.5)
    return true
end
local function waitFor(seconds, done)
    local waited = 0
    while waited < seconds do
        if done() then return true end
        WaitSeconds(0.25)
        waited = waited + 0.25
    end
    return done() and true or false
end
-- (Escape as a keyboard gives it: the key down, then its character when nothing took the key down; a text field
-- hears Escape by its character)
local function escape()
    moho64ui_Key(27)
    WaitSeconds(0.5)
end
-- the newest shown text control with that text (a button's label, a dialog's line)
local function shownText(text)
    local found = nil
    GetFrame(0):ApplyFunction(function(control)
        if control.GetText and not IsDestroyed(control) and not control:IsHidden() and control:GetText() == text then found = control end
    end)
    return found
end
-- the newest shown text control whose text has that part in it
local function shownPart(part)
    local found = nil
    GetFrame(0):ApplyFunction(function(control)
        if control.GetText and not IsDestroyed(control) and not control:IsHidden() and string.find(control:GetText() or '', part, 1, true) then found = control end
    end)
    return found
end
-- the button with that label below a control (our dialog's flat buttons: a label and an OnClick)
local function buttonIn(root, text)
    local found = nil
    if not alive(root) then return nil end
    root:ApplyFunction(function(control)
        if control.label and control.OnClick and control.label.GetText and control.label:GetText() == text then found = control end
    end)
    return found
end
-- the control under a control's middle is that control (or one of its own children): it is on top there
local function onTop(c)
    if not alive(c) then return false end
    local x, y = middle(c)
    local at = moho64ui_ControlAt(x, y)
    while at do
        if at == c then return true end
        at = at:GetParent()
    end
    return false
end

local ingame = false
do
    local ok, info = pcall(function() return SessionGetScenarioInfo() end)
    ingame = ok and type(info) == 'table' and info.Options ~= nil
end
local where = ingame and "game: " or "front end: "

ForkThread(function()
    local O = import('/lua/options/options.lua')
    local Dialog = import('/lua/ui/dialogs/options.lua')
    local KB = import('/lua/ui/dialogs/keybindings.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local kOptions = LOC("<LOC _Options>")
    local kClose = LOC("<LOC _Close>")
    local kNo = LOC("<LOC _No>")

    local function optionsDialog()
        local d = Dialog.RemasterHookLocal('dialog')
        if alive(d) then return d end
        return nil
    end
    -- Options opened as a player opens them: the main menu's button, or the game menu's
    local function openOptions()
        if ingame then
            import('/lua/ui/game/tabs.lua').ToggleTab('main')
            if not waitFor(5, function() return shownText(kOptions) ~= nil end) then return false end
            WaitSeconds(1)
        else
            if not waitFor(30, function() return shownText(kOptions) ~= nil end) then return false end
            WaitSeconds(1.5)  -- (the menu's opening slide: its buttons take the mouse once it is done)
        end
        click(shownText(kOptions))
        return waitFor(6, function()
            local d = optionsDialog()
            return d ~= nil and GetInputCapture() == d
        end)
    end
    local function tabButton(key)
        local d = optionsDialog()
        if not d then return nil end
        for _, b in Dialog.RemasterOptionsTabButtons(d) do
            if b.tabData == O.options[key] then return b end
        end
        return nil
    end
    local function currentTab()
        local b = Dialog.RemasterHookLocal('currentTabButton')
        return b and b.tabData
    end
    -- the Interface tab, its Key Bindings row scrolled into view; its Open button. The row is the dialog's box whose
    -- title carries the option's key (the game's CreateOption: bg._label._tipText), its control the button row's
    -- picture with the button (_button), the box's parent the dialog's grid.
    local function openButton()
        if currentTab() ~= O.options.ui then
            click(tabButton('ui'))
            WaitSeconds(0.5)
        end
        local box = nil
        GetFrame(0):ApplyFunction(function(control)
            if not box and control._label and control._label._tipText == 'reforged_key_bindings' and not IsDestroyed(control) then box = control end
        end)
        local open = box and box._control and box._control._button
        local grid = box and box:GetParent()
        if not (alive(open) and grid and grid.ScrollSetTop) then
            LOG("TEST note: the Key Bindings row " .. tostring(box ~= nil) .. ", its button " .. tostring(alive(open))
                .. ", its grid " .. tostring(grid and grid.ScrollSetTop ~= nil) .. ", the tab shown is Interface: " .. tostring(currentTab() == O.options.ui))
            return nil
        end
        local row = nil
        for r, cols in grid._items or {} do
            for _, ctl in cols do if ctl == box then row = r end end
        end
        if row then grid:ScrollSetTop('Vert', row) end
        WaitSeconds(0.3)
        local shown = not box:IsHidden() and not open:IsHidden()
        if not shown then
            local _, lines, vmin, vmax = grid:GetScrollValues('Vert')
            LOG(string.format("TEST note: the Open button not shown: its row %s of %s, the grid shows %s..%s; the row hidden %s, the button %s",
                tostring(row), tostring(lines), tostring(vmin), tostring(vmax), tostring(box:IsHidden()), tostring(open:IsHidden())))
            return nil
        end
        return open
    end
    local function panel()
        local p = KB.ReforgedKeyState().panel
        if alive(p) then return p end
        return nil
    end
    local function firstEntryRow()
        for _, row in KB.ReforgedKeyState().rows or {} do
            if row.line and row.line.type == 'entry' and row.line.action then return row end
        end
        return nil
    end
    local function anotherEntryRow(action)
        for _, row in KB.ReforgedKeyState().rows or {} do
            if row.line and row.line.type == 'entry' and row.line.action and row.line.action ~= action then return row end
        end
        return nil
    end

    -- 1. Options, the Interface tab, Open
    check(where .. "the Options open", openOptions(), true)
    local dialog = optionsDialog()
    check(where .. "the Options hold the input (their own capture)", dialog ~= nil and GetInputCapture() == dialog, true)
    -- ([keys112]: a Vanilla game's Options have neither the Key Bindings row nor the Hotkey Preset; F1 opens the dialog)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    if vanilla then
        local offered = {}
        for _, item in O.options.ui.items do
            if item.key == 'reforged_key_bindings' or item.key == 'reforged_hotkeys' then table.insert(offered, item.key) end
        end
        check(where .. "Vanilla: the Options offer no Key Bindings row and no preset", table.concat(offered, ','), '')
        check(where .. "Vanilla: no such row on the Interface tab", openButton(), nil)
        escape()
        check(where .. "Vanilla: Escape closes the Options", waitFor(3, function() return optionsDialog() == nil end), true)
    end
    if not vanilla then
    local open = openButton()
    check(where .. "the Key Bindings row's Open button in view", open ~= nil, true)
    check(where .. "the Open button is on top under the mouse", open ~= nil and onTop(open), true)
    click(open)
    check(where .. "Open: the Key Bindings dialog is up", waitFor(3, function() return panel() ~= nil end), true)
    local p = panel()
    if not p then
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- 2. built whole and on top, the input its own
    local st = KB.ReforgedKeyState()
    check(where .. "its list has the key lines", table.getn(st.lines or {}) > 20, true)
    check(where .. "its list shows rows", table.getn(st.rows or {}) > 10, true)
    check(where .. "its presets", table.getn(st.presetButtons or {}), table.getn(HK.PresetOrder))
    local close = buttonIn(p, kClose)
    local assign = buttonIn(p, "Assign Key")
    local reset = buttonIn(p, "Reset to Preset")
    check(where .. "its Close, Assign Key and Reset to Preset buttons", close ~= nil and assign ~= nil and reset ~= nil, true)
    check(where .. "drawn above the Options", p.Depth() > dialog.Depth(), true)
    check(where .. "Close is on top under the mouse", onTop(close), true)
    check(where .. "the first preset button is on top under the mouse", onTop(st.presetButtons and st.presetButtons[1]), true)
    check(where .. "the input goes to the dialog while it is open", GetInputCapture() == p, true)

    -- 3. by the mouse
    local row = firstEntryRow()
    check(where .. "a row with a key action", row ~= nil, true)
    click(row)
    check(where .. "a click on the row chooses it", row ~= nil and KB.ReforgedKeyState().selected == row.line.action, true)
    local top = st.list and st.list.top
    if st.list then
        local x, y = middle(st.list)
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.2)
        moho64ui_MouseWheel(x, y, -1)
        WaitSeconds(0.3)
    end
    check(where .. "the wheel turns the list", st.list ~= nil and st.list.top ~= top and st.list.top > 0, true)
    local before = HK.Preset()
    local other = nil
    for _, b in st.presetButtons or {} do if b.preset ~= before then other = b break end end
    click(other)
    check(where .. "a click on another preset chooses it", other ~= nil and HK.Preset() == other.preset, true)
    for _, b in KB.ReforgedKeyState().presetButtons or {} do
        if b.preset == before then click(b) end
    end
    check(where .. "and the first preset back by a click", HK.Preset(), before)
    click(reset)
    check(where .. "Reset to Preset asks first (its own question)", waitFor(2, function() return shownPart("Put every key back") ~= nil end), true)
    click(shownText(kNo))
    check(where .. "No: the question gone, the dialog still up", waitFor(2, function() return shownText(kNo) == nil end) and panel() ~= nil, true)
    check(where .. "the input back with the dialog after the question", GetInputCapture() == panel(), true)
    local row2 = anotherEntryRow(KB.ReforgedKeyState().selected)
    click(row2)
    check(where .. "after the question a row is still chosen by a click", row2 ~= nil and KB.ReforgedKeyState().selected == row2.line.action, true)
    click(assign)
    check(where .. "Assign Key opens its key question", alive(KB.ReforgedKeyState().capture), true)
    escape()
    check(where .. "Escape leaves the key question, the dialog stays", not alive(KB.ReforgedKeyState().capture) and panel() ~= nil, true)
    click(buttonIn(panel(), kClose))
    check(where .. "Close (a click): the dialog gone", waitFor(2, function() return panel() == nil end), true)
    check(where .. "the Options are still open", optionsDialog() ~= nil, true)
    check(where .. "and hold the input again", optionsDialog() ~= nil and GetInputCapture() == optionsDialog(), true)
    click(tabButton('gameplay'))
    check(where .. "the Options take clicks again: another tab chosen", currentTab(), O.options.gameplay)

    -- 4. Open again, Escape: only the dialog goes. Then the Options closed by Escape ([ui-58 follow-up] 2026-12-11: in
    -- the front end too; the main menu's own Escape, the exit question, waits while they are up: our uimain.lua hook)
    open = openButton()
    click(open)
    check(where .. "Open again: the dialog is up", waitFor(3, function() return panel() ~= nil end), true)
    escape()
    check(where .. "Escape closes it", waitFor(2, function() return panel() == nil end), true)
    WaitSeconds(0.5)
    check(where .. "the Options stay open after that Escape", optionsDialog() ~= nil, true)
    check(where .. "no exit question came up", shownText(LOC("<LOC _Yes>")) == nil, true)
    check(where .. "the Options hold the input after that Escape", optionsDialog() ~= nil and GetInputCapture() == optionsDialog(), true)
    if ingame then
        escape()
        check(where .. "Escape again closes the Options", waitFor(3, function() return optionsDialog() == nil end), true)
        check(where .. "no capture left in the game", GetInputCapture() == nil, true)
    else
        escape()
        WaitSeconds(0.5)
        local asked = shownText(LOC("<LOC _Yes>")) ~= nil and shownText(kNo) ~= nil
        check(where .. "Escape again closes the Options", waitFor(3, function() return optionsDialog() == nil end), true)
        check(where .. "no exit question came up with it", asked, false)
        if asked then
            click(shownText(kNo))
            waitFor(2, function() return shownText(kNo) == nil end)
        end
        if optionsDialog() then click(shownText(LOC("<LOC _Cancel>"))) end
        check(where .. "the Options closed", waitFor(3, function() return optionsDialog() == nil end), true)
        check(where .. "the main menu is back", waitFor(10, function() return shownText(LOC("<LOC _Exit>")) ~= nil end), true)
        check(where .. "no capture left on the main menu", GetInputCapture() == nil, true)
    end

    end  -- (not Vanilla)

    -- 5. F1 in a game: the dialog, a row chosen by a click, Close by a click, no capture left (a second F1 is noted
    -- only: the dialog holds the keyboard, which keeps the key map away)
    if ingame then
        WaitSeconds(0.5)
        moho64ui_Key(342)
        check(where .. "F1 opens Key Bindings", waitFor(2, function() return panel() ~= nil end), true)
        check(where .. "F1: the input goes to the dialog", panel() ~= nil and GetInputCapture() == panel(), true)
        local r = firstEntryRow()
        click(r)
        check(where .. "F1: a row chosen by a click", r ~= nil and KB.ReforgedKeyState().selected == r.line.action, true)
        moho64ui_Key(342)
        WaitSeconds(0.5)
        LOG("TEST note: game: a second F1 " .. (panel() and "leaves the dialog open" or "closes the dialog"))
        if panel() then click(buttonIn(panel(), kClose)) end
        check(where .. "F1: Close (a click) closes it", waitFor(2, function() return panel() == nil end), true)
        check(where .. "F1: no capture left after it", GetInputCapture() == nil, true)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
