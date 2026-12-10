-- [supcom-fork] Key Bindings with Reforged's hotkey presets and the player's own keys (ours, 2026-12-09; a long-time
-- player: "it has convenient presets, and you can also assign any custom hotkeys you like"). This file is a hook: the
-- program reads it after the game's /lua/ui/dialogs/keybindings.lua, which stays as it is. The game's dialog only
-- lists the keys (its assigning was left out of the game); this one is our own, opened by the same key (F1) and by
-- the Options' Key Bindings button:
--   - the preset buttons (Original, Reforged (Alt), Reforged (single key); /moho64ui/reforged/hotkeys.lua), saved in
--     the profile with the Options' Hotkey Preset;
--   - every key action by category, the hotbuild families first (buildings, then the factories' units), each with
--     all its keys; a key marked * also has a family: it builds while the selection can build one, and gives this
--     order otherwise;
--   - Assign Key (or a double click): the next key pressed, with what it would change (the key's order, or the
--     family it builds now) before OK; Unbind; Reset to Preset (the player's changes to this preset gone).
-- The build icons' keys change at once (hotkeys.lua Changed). A Vanilla game shows the game's keys only, nothing to
-- assign (mode.lua).

local ReforgedKB = {
    panel = false, capture = false, lines = {}, top = 0, selected = nil, rows = {},
}

local function RKHotkeys() return import('/moho64ui/reforged/hotkeys.lua') end
local function RKVanilla() return import('/moho64ui/reforged/mode.lua').Vanilla() end

-- a small flat button that sizes to its text (the game's button textures are made for words of one size)
local function RKButton(parent, text, onClick)
    local b = Bitmap(parent)
    b:SetSolidColor('cc1c2a33')
    b.label = UIUtil.CreateText(b, text, 13, UIUtil.bodyFont)
    b.label:SetColor('ffd8e6ee')
    b.label:DisableHitTest()
    LayoutHelpers.AtCenterIn(b.label, b)
    b.Width:Set(function() return b.label.Width() + 18 end)
    b.Height:Set(22)
    b.lit = false
    b.Paint = function(self, over)
        if self.lit then self:SetSolidColor(over and 'ff3f6a80' or 'ff2f5568')
        else self:SetSolidColor(over and 'ee2e4757' or 'cc1c2a33') end
    end
    b.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            self:Paint(true)
        elseif event.Type == 'MouseExit' then
            self:Paint(false)
        elseif event.Type == 'ButtonPress' then
            PlaySound(Sound({ Cue = 'UI_Menu_MouseDown_Sml', Bank = 'Interface' }))
            if self.OnClick then self:OnClick() end
            return true
        end
        return false
    end
    b.OnClick = onClick
    return b
end

-- the keys of an action as the list shows them ("Alt + E, E*"; * = the key has a family too)
local function RKKeysText(action)
    local hk = RKHotkeys()
    local L = hk.Current()
    local parts = {}
    for _, key in hk.KeysOf(action) do
        local text = formatkeyname(key)
        if hk.LayerOf(action) == 'orders' and (L.build[key] or L.unit[key]) then text = text .. '*' end
        table.insert(parts, text)
    end
    return table.concat(parts, ', ')
end

-- The list's lines: headers and entries ({ type, text, keys, action })
function ReforgedKeyLines()
    local vanilla = RKVanilla()
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local cats = import('/lua/keymap/keycategories.lua')
    local names = cats.keyCategories or {}
    local order = {}
    if not vanilla then
        table.insert(order, 'reforged_hotbuild')
        table.insert(order, 'reforged_hotunit')
        -- ([hotbuild layout] the Hotbuild preset's families next)
        table.insert(order, 'reforged_hotbuild_layout')
        table.insert(order, 'reforged_hotunit_layout')
    end
    for _, c in cats.keyCategoryOrder or {} do
        if c ~= 'none' then table.insert(order, c) end
    end
    local byCat = {}
    local known = {}
    for _, c in order do byCat[c] = {}; known[c] = true end
    for action, a in actions do
        local c = a.category
        if type(c) == 'string' then
            if not known[c] then table.insert(order, c); byCat[c] = {}; known[c] = true end
            table.insert(byCat[c], { action = action, order = tonumber(a.order) or 1000, text = RKHotkeys().Describe(action) })
        end
    end
    local lines = {}
    for _, c in order do
        local list = byCat[c]
        if list and list[1] then
            table.sort(list, function(x, y)
                if x.order ~= y.order then return x.order < y.order end
                return x.text < y.text
            end)
            table.insert(lines, { type = 'header', text = LOC(names[c] or c) })
            for _, e in list do
                table.insert(lines, { type = 'entry', text = e.text, keys = RKKeysText(e.action), action = e.action })
            end
        end
    end
    return lines
end

local function RKRefresh()
    if not ReforgedKB.panel then return end
    ReforgedKB.lines = ReforgedKeyLines()
    local hk = RKHotkeys()
    for _, b in ReforgedKB.presetButtons or {} do
        b.lit = (b.preset == hk.Preset())
        b:Paint(false)
    end
    if ReforgedKB.tip then ReforgedKB.tip:SetText(hk.Presets[hk.Preset()].tip or '') end
    if ReforgedKB.list then ReforgedKB.list:CalcVisible() end
end

local function RKSelectedLine()
    for _, line in ReforgedKB.lines do
        if line.action and line.action == ReforgedKB.selected then return line end
    end
    return nil
end

-- the key the capture dialog makes of a key event: "Ctrl-Shift-Alt-K", or nil for a modifier alone
local RKModifierNames = { Ctrl = true, Shift = true, Alt = true, LeftShift = true, RightShift = true, LeftCtrl = true,
    RightCtrl = true, LeftAlt = true, RightAlt = true }
local function RKKeyOfEvent(event)
    local lookup = import('/lua/keymap/keymapper.lua').GetKeyCodeLookup()
    local name = lookup[event.RawKeyCode]
    if not name or RKModifierNames[name] then return nil end
    local m = event.Modifiers or {}
    return (m.Ctrl and 'Ctrl-' or '') .. (m.Shift and 'Shift-' or '') .. (m.Alt and 'Alt-' or '') .. name
end

-- The capture dialog: the next key pressed, what it would change, OK or Cancel
local function RKCloseCapture()
    if ReforgedKB.capture then
        ReforgedKB.capture:Destroy()
        ReforgedKB.capture = false
    end
    if ReforgedKB.panel then ReforgedKB.panel:AcquireKeyboardFocus(false) end
end

-- (also for the tests) the key the capture holds, as if pressed: its text and what it would change
function ReforgedKeyCaptureKey(key)
    local c = ReforgedKB.capture
    if not c or not key then return nil end
    local hk = RKHotkeys()
    c.key = hk.Normalize(key)
    c.keyText:SetText(formatkeyname(c.key))
    c.lines = hk.Conflicts(c.action, c.key)
    if c.lines[1] then
        c.note:SetText(c.lines[1])
        c.note2:SetText(c.lines[2] or '')
        c.note:SetColor('ffffd27a')
    else
        c.note:SetText(c.key .. " is free.")
        c.note2:SetText('')
        c.note:SetColor('ffa8e6a0')
    end
    return c.lines
end

-- (also for the tests) the capture's OK: the action put on the key
function ReforgedKeyCaptureOK()
    local c = ReforgedKB.capture
    if not c then return false end
    local done = false
    if c.key then done = RKHotkeys().Bind(c.action, c.key) end
    RKCloseCapture()
    RKRefresh()
    return done
end

function ReforgedKeyAssign()
    local line = RKSelectedLine()
    if not line or not ReforgedKB.panel or RKVanilla() then return false end
    RKCloseCapture()
    local panel = ReforgedKB.panel
    local c = Bitmap(panel)
    c:SetSolidColor('f0101a20')
    c.Width:Set(560)
    c.Height:Set(150)
    LayoutHelpers.AtCenterIn(c, panel)
    c.Depth:Set(function() return panel.Depth() + 50 end)
    c.action = line.action
    local ask = UIUtil.CreateText(c, "Press the key for: " .. line.text, 14, UIUtil.bodyFont)
    LayoutHelpers.AtTopIn(ask, c, 10)
    LayoutHelpers.AtHorizontalCenterIn(ask, c)
    ask:SetClipToWidth(true)
    ask.Width:Set(540)
    c.keyText = UIUtil.CreateText(c, "...", 22, UIUtil.bodyFont)
    LayoutHelpers.AtTopIn(c.keyText, c, 34)
    LayoutHelpers.AtHorizontalCenterIn(c.keyText, c)
    c.note = UIUtil.CreateText(c, "Esc: cancel", 12, UIUtil.bodyFont)
    LayoutHelpers.AtTopIn(c.note, c, 68)
    LayoutHelpers.AtLeftIn(c.note, c, 12)
    c.note:SetClipToWidth(true)
    c.note.Width:Set(536)
    c.note2 = UIUtil.CreateText(c, "", 12, UIUtil.bodyFont)
    c.note2:SetColor('ffffd27a')
    LayoutHelpers.Below(c.note2, c.note, 2)
    c.note2:SetClipToWidth(true)
    c.note2.Width:Set(536)
    local ok = RKButton(c, "OK", function() ReforgedKeyCaptureOK() end)
    LayoutHelpers.AtBottomIn(ok, c, 8)
    LayoutHelpers.AtLeftIn(ok, c, 180)
    local cancel = RKButton(c, "Cancel", function() RKCloseCapture() end)
    LayoutHelpers.AtBottomIn(cancel, c, 8)
    LayoutHelpers.AtRightIn(cancel, c, 180)
    c.HandleEvent = function(self, event)
        if event.Type == 'KeyDown' then
            if event.KeyCode == UIUtil.VK_ESCAPE then
                RKCloseCapture()
            elseif event.KeyCode == UIUtil.VK_ENTER and self.key then
                ReforgedKeyCaptureOK()
            else
                local key = RKKeyOfEvent(event)
                if key then ReforgedKeyCaptureKey(key) end
            end
            return true
        end
        return false
    end
    ReforgedKB.capture = c
    c:AcquireKeyboardFocus(false)
    return true
end

function ReforgedKeyUnbind()
    local line = RKSelectedLine()
    if not line or RKVanilla() then return false end
    local done = RKHotkeys().Unbind(line.action)
    RKRefresh()
    return done
end

function ReforgedKeyReset()
    if RKVanilla() then return false end
    RKHotkeys().Reset()
    RKRefresh()
    return true
end

function ReforgedKeyPreset(name)
    if RKVanilla() then return false end
    local done = RKHotkeys().SetPreset(name)
    RKRefresh()
    return done
end

-- (for the tests) the dialog's state
function ReforgedKeySelect(action)
    for _, line in ReforgedKB.lines do
        if line.action == action then
            ReforgedKB.selected = action
            if ReforgedKB.list then ReforgedKB.list:CalcVisible() end
            return true
        end
    end
    return false
end
function ReforgedKeyState()
    return ReforgedKB
end

function ReforgedKeyClose()
    RKCloseCapture()
    if ReforgedKB.panel then
        ReforgedKB.panel:AbandonKeyboardFocus()
        ReforgedKB.panel:Destroy()
    end
    ReforgedKB.panel, ReforgedKB.list, ReforgedKB.presetButtons, ReforgedKB.rows, ReforgedKB.tip = false, false, nil, {}, nil
end

local RKRowHeight = 20

function CreateUI()
    if WorldIsLoading() or (import('/lua/ui/game/gamemain.lua').supressExitDialog == true) then
        return
    end
    if ReforgedKB.panel then
        ReforgedKeyClose()
        return
    end
    local vanilla = RKVanilla()
    local hk = RKHotkeys()
    local panel = Bitmap(GetFrame(0))
    panel:SetSolidColor('f0141c22')
    panel.Depth:Set(GetFrame(0):GetTopmostDepth() + 1)
    panel.Width:Set(700)
    panel.Height:Set(560)
    LayoutHelpers.AtCenterIn(panel, GetFrame(0))
    ReforgedKB.panel = panel
    ReforgedKB.selected = nil
    ReforgedKB.top = 0
    pcall(function() UIUtil.CreateWorldCover(panel) end)

    local title = UIUtil.CreateText(panel, LOC("<LOC key_binding_0000>Key Bindings"), 22)
    LayoutHelpers.AtTopIn(title, panel, 10)
    LayoutHelpers.AtHorizontalCenterIn(title, panel)

    -- the presets
    local nextTop = 44
    if not vanilla then
        local label = UIUtil.CreateText(panel, "Preset:", 14, UIUtil.bodyFont)
        LayoutHelpers.AtLeftTopIn(label, panel, 16, nextTop + 3)
        ReforgedKB.presetButtons = {}
        local prev = label
        for _, name in hk.PresetOrder do
            local preset = name
            local b = RKButton(panel, hk.Presets[preset].name, function() ReforgedKeyPreset(preset) end)
            b.preset = preset
            LayoutHelpers.RightOf(b, prev, 10)
            LayoutHelpers.AtTopIn(b, panel, nextTop)
            table.insert(ReforgedKB.presetButtons, b)
            prev = b
        end
        nextTop = nextTop + 28
        ReforgedKB.tip = UIUtil.CreateText(panel, '', 11, UIUtil.bodyFont)
        ReforgedKB.tip:SetColor('ffd8e6ee')
        ReforgedKB.tip:SetClipToWidth(true)
        ReforgedKB.tip.Width:Set(panel.Width() - 32)
        LayoutHelpers.AtLeftTopIn(ReforgedKB.tip, panel, 16, nextTop)
        nextTop = nextTop + 16
        local help = UIUtil.CreateText(panel, "* the key also builds: while the selection can build its family it builds, otherwise it gives this order.", 11, UIUtil.bodyFont)
        help:SetColor('ffa9b8c0')
        LayoutHelpers.AtLeftTopIn(help, panel, 16, nextTop)
        nextTop = nextTop + 18
    else
        local help = UIUtil.CreateText(panel, "A Vanilla game: the game's own keys, as it shipped.", 12, UIUtil.bodyFont)
        help:SetColor('ffa9b8c0')
        LayoutHelpers.AtLeftTopIn(help, panel, 16, nextTop)
        nextTop = nextTop + 22
    end

    -- the list
    local list = Group(panel)
    LayoutHelpers.AtLeftTopIn(list, panel, 12, nextTop)
    list.Width:Set(panel.Width() - 40)
    list.Height:Set(panel.Height() - nextTop - 48)
    ReforgedKB.list = list
    ReforgedKB.rows = {}
    local rowCount = math.floor(list.Height() / RKRowHeight)
    for i = 1, rowCount do
        local row = Bitmap(list)
        row.Left:Set(list.Left)
        row.Right:Set(list.Right)
        row.Height:Set(RKRowHeight)
        if i == 1 then LayoutHelpers.AtTopIn(row, list) else LayoutHelpers.Below(row, ReforgedKB.rows[i - 1]) end
        row.key = UIUtil.CreateText(row, '', 13, 'Arial')
        row.key:DisableHitTest()
        LayoutHelpers.AtLeftIn(row.key, row, 6)
        LayoutHelpers.AtVerticalCenterIn(row.key, row)
        row.key:SetClipToWidth(true)
        row.key.Width:Set(200)
        row.desc = UIUtil.CreateText(row, '', 13, 'Arial')
        row.desc:DisableHitTest()
        LayoutHelpers.AtLeftIn(row.desc, row, 214)
        LayoutHelpers.AtVerticalCenterIn(row.desc, row)
        row.desc:SetClipToWidth(true)
        row.desc.Width:Set(list.Width() - 220)
        row.HandleEvent = function(self, event)
            if event.Type == 'ButtonPress' or event.Type == 'ButtonDClick' then
                local line = self.line
                if line and line.action then
                    ReforgedKB.selected = line.action
                    list:CalcVisible()
                    if event.Type == 'ButtonDClick' and not vanilla then ReforgedKeyAssign() end
                end
                return true
            end
            return false
        end
        table.insert(ReforgedKB.rows, row)
    end
    list.top = 0
    list.GetScrollValues = function(self, axis)
        local size = table.getn(ReforgedKB.lines)
        return 0, size, self.top, math.min(self.top + rowCount, size)
    end
    list.ScrollLines = function(self, axis, delta) self:ScrollSetTop(axis, self.top + math.floor(delta)) end
    list.ScrollPages = function(self, axis, delta) self:ScrollSetTop(axis, self.top + math.floor(delta) * rowCount) end
    list.ScrollSetTop = function(self, axis, top)
        top = math.floor(top)
        local size = table.getn(ReforgedKB.lines)
        top = math.max(math.min(size - rowCount, top), 0)
        if top == self.top then return end
        self.top = top
        self:CalcVisible()
    end
    list.IsScrollable = function(self, axis) return true end
    list.CalcVisible = function(self)
        for i, row in ReforgedKB.rows do
            local line = ReforgedKB.lines[i + self.top]
            row.line = line
            if not line then
                row:SetSolidColor('00000000')
                row.key:SetText('')
                row.desc:SetText('')
            elseif line.type == 'header' then
                row:SetSolidColor('ff3a4d55')
                row.key:SetText(line.text)
                row.key:SetColor('ffe9e45f')
                row.desc:SetText('')
            else
                local selected = line.action == ReforgedKB.selected
                row:SetSolidColor(selected and 'ff6a2a1a' or (math.mod(i + self.top, 2) == 1 and 'ff1e262b' or 'ff11171b'))
                row.key:SetText(line.keys or '')
                row.key:SetColor('ffffffff')
                row.desc:SetText(line.text or '')
            end
        end
    end
    list.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            self:ScrollLines(nil, event.WheelRotation > 0 and -3 or 3)
            return true
        end
        return false
    end
    pcall(function() UIUtil.CreateVertScrollbarFor(list) end)

    -- the buttons
    local close = RKButton(panel, LOC("<LOC _Close>Close"), function() ReforgedKeyClose() end)
    LayoutHelpers.AtBottomIn(close, panel, 12)
    LayoutHelpers.AtRightIn(close, panel, 16)
    if not vanilla then
        local assign = RKButton(panel, "Assign Key", function() ReforgedKeyAssign() end)
        LayoutHelpers.AtBottomIn(assign, panel, 12)
        LayoutHelpers.AtLeftIn(assign, panel, 16)
        local unbind = RKButton(panel, "Unbind", function() ReforgedKeyUnbind() end)
        LayoutHelpers.AtBottomIn(unbind, panel, 12)
        LayoutHelpers.RightOf(unbind, assign, 10)
        local reset = RKButton(panel, "Reset to Preset", function()
            UIUtil.QuickDialog(panel, "Put every key back as the preset " .. hk.Presets[hk.Preset()].name .. " gives it? Your own changes to this preset go.",
                "<LOC _Yes>", function() ReforgedKeyReset() end, "<LOC _No>", nil, nil, nil, true,
                { escapeButton = 2, enterButton = 1, worldCover = false })
        end)
        LayoutHelpers.AtBottomIn(reset, panel, 12)
        LayoutHelpers.RightOf(reset, unbind, 10)
    end

    -- the panel holds the keyboard while it is open (no order goes out by a key pressed here), Esc closes it
    panel.HandleEvent = function(self, event)
        if event.Type == 'KeyDown' then
            if event.KeyCode == UIUtil.VK_ESCAPE then ReforgedKeyClose() end
            return true
        end
        return false
    end
    panel.OnDestroy = function(self)
        if ReforgedKB.panel == self then ReforgedKB.panel = false end
    end
    panel:AcquireKeyboardFocus(false)
    RKRefresh()
end
