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

-- ([ui-58] 2026-12-11) A search field above the list: typing keeps the actions whose name, keys, action name or
-- category hold the text (any case; "+" as a space, so "ctrl+k", "Ctrl + K" and "ctrl k" alike), under their
-- headers. Made from the list's own lines, so an action added to the game's key actions is found with no more work.
-- The field holds the keyboard while the dialog is open; Esc empties it, or closes the dialog when it is empty; Up
-- and Down move the selection; the key that opens the dialog (F1) closes it.

local ReforgedKB = {
    panel = false, capture = false, lines = {}, all = {}, filter = '', search = false, top = 0, selected = nil, rows = {},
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
        -- ([Q3-ui2] the Alternative hotbuild preset's own families)
        table.insert(order, 'reforged_hotbuild_altlayout')
        table.insert(order, 'reforged_hotunit_altlayout')
        -- ([Q3-ui2] one building or one unit role each)
        table.insert(order, 'reforged_hotbuild_single')
        table.insert(order, 'reforged_hotunit_single')
    end
    for _, c in cats.keyCategoryOrder or {} do
        if c ~= 'none' then table.insert(order, c) end
    end
    local byCat = {}
    local known = {}
    for _, c in order do byCat[c] = {}; known[c] = true end
    for action, a in actions do
        local c = a.category
        -- (TODO 256: a Shift twin that does the same has no line of its own, its keys stand beside its action's)
        if type(c) == 'string' and not RKHotkeys().IsSameTwin(action) then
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
            local header = LOC(names[c] or c)
            table.insert(lines, { type = 'header', text = header })
            for _, e in list do
                table.insert(lines, { type = 'entry', text = e.text, keys = RKKeysText(e.action), action = e.action, category = header })
            end
        end
    end
    return lines
end

-- ([ui-58]) text made comparable for the search: lower case, "+" a space, runs of spaces one space
local function RKFold(text)
    text = string.lower(tostring(text or ''))
    -- (TODO 256) Russian capitals too (UTF-8; string.lower leaves them), and an action's name word by word
    text = string.gsub(text, '\208([\144-\159])', function(c) return '\208' .. string.char(string.byte(c) + 32) end)
    text = string.gsub(text, '\208([\160-\175])', function(c) return '\209' .. string.char(string.byte(c) - 32) end)
    text = string.gsub(text, '\208\129', '\209\145')
    text = string.gsub(text, '[%+_]', ' ')
    text = string.gsub(text, '%s+', ' ')
    return text
end

-- ([ui-58]) the lines the search keeps: each entry whose name, keys, action name or category holds the text, under
-- its header (a header with nothing kept goes); all of them for an empty search
function ReforgedKeyFilterLines(lines, text)
    local want = RKFold(text)
    if string.find(want, '^%s*$') then return lines end
    local function Has(s) return s and string.find(RKFold(s), want, 1, true) ~= nil end
    -- (an action's name as it is typed, or word by word without its "shift_": "Shift+G" asks for a key, not for shift_guard)
    local typed = string.lower(tostring(text or ''))
    local function Named(action)
        action = string.lower(action or '')
        local words = string.gsub(action, '^shift_', '')
        return string.find(action, typed, 1, true) ~= nil or Has(words)
    end
    local out = {}
    local header = nil
    for _, line in lines do
        if line.type == 'header' then
            header = line
        elseif Has(line.text) or Has(line.keys) or Named(line.action) or Has(line.category) then
            if header then
                table.insert(out, header)
                header = nil
            end
            table.insert(out, line)
        end
    end
    return out
end

local function RKCountText()
    local n = 0
    for _, line in ReforgedKB.lines do if line.type == 'entry' then n = n + 1 end end
    if ReforgedKB.filter == '' or string.find(RKFold(ReforgedKB.filter), '^%s*$') then return '' end
    if n == 0 then return LOC("No action has that name or key.") end
    return n == 1 and LOC("1 action") or string.format(LOC("%d actions"), n)
end

local function RKRefresh()
    if not ReforgedKB.panel then return end
    ReforgedKB.all = ReforgedKeyLines()
    ReforgedKB.lines = ReforgedKeyFilterLines(ReforgedKB.all, ReforgedKB.filter)
    if ReforgedKB.count then ReforgedKB.count:SetText(RKCountText()) end
    if ReforgedKB.placeholder then
        if ReforgedKB.filter == '' then ReforgedKB.placeholder:Show() else ReforgedKB.placeholder:Hide() end
    end
    local hk = RKHotkeys()
    for _, b in ReforgedKB.presetButtons or {} do
        b.lit = (b.preset == hk.Preset())
        b:Paint(false)
    end
    if ReforgedKB.tip then ReforgedKB.tip:SetText(LOC(hk.Presets[hk.Preset()].tip or '')) end
    local list = ReforgedKB.list
    if list then
        -- (a shorter list after a search: its top kept inside it)
        list.top = math.max(math.min(list.top or 0, table.getn(ReforgedKB.lines) - (list.rowCount or 0)), 0)
        list:CalcVisible()
    end
end

-- ([ui-58], also for the tests) the search's text set: the list keeps what matches, from its top
function ReforgedKeySearch(text)
    text = tostring(text or '')
    ReforgedKB.filter = text
    local edit = ReforgedKB.search
    if edit and edit:GetText() ~= text then edit:SetText(text) end
    if ReforgedKB.list then ReforgedKB.list.top = 0 end
    RKRefresh()
    return ReforgedKB.lines
end

-- ([ui-58]) the selection moved to the next (1) or the previous (-1) action in the list, and shown
local function RKMoveSelection(step)
    local lines = ReforgedKB.lines
    local at = 0
    for i, line in lines do
        if line.action and line.action == ReforgedKB.selected then at = i end
    end
    local i = at + step
    if at == 0 and step < 0 then i = table.getn(lines) end
    while lines[i] and not lines[i].action do i = i + step end
    if not (lines[i] and lines[i].action) then return end
    ReforgedKB.selected = lines[i].action
    local list = ReforgedKB.list
    if not list then return end
    local rows = list.rowCount or 1
    if i <= list.top then list.top = math.max(i - 2, 0)
    elseif i > list.top + rows then list.top = i - rows end
    list:CalcVisible()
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
    if ReforgedKB.panel then
        -- (the keyboard back to the search field, or to the panel)
        if ReforgedKB.search then ReforgedKB.search:AcquireFocus() else ReforgedKB.panel:AcquireKeyboardFocus(false) end
    end
end

-- (also for the tests) the key the capture holds, as if pressed: its text and what it would change
function ReforgedKeyCaptureKey(key)
    local c = ReforgedKB.capture
    if not c or not key then return nil end
    local hk = RKHotkeys()
    c.key = hk.Normalize(key)
    c.keyText:SetText(formatkeyname(c.key))
    c.lines = hk.Conflicts(c.action, c.key)
    c.note3:SetText('')
    if c.lines[1] then
        -- (TODO 256: long names wrapped, not cut off)
        local all = {}
        for _, line in c.lines do
            for _, part in import('/lua/maui/text.lua').WrapText(line, c.note.Width(), function(text) return c.note:GetStringAdvance(text) end) do
                table.insert(all, part)
            end
        end
        c.note:SetText(all[1])
        c.note2:SetText(all[2] or '')
        c.note3:SetText(all[3] or '')
        c.note:SetColor('ffffd27a')
    else
        c.note:SetText(string.format(LOC("%s is free."), c.key))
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
    local ask = UIUtil.CreateText(c, string.format(LOC("Press the key for: %s"), line.text), 14, UIUtil.bodyFont)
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
    c.note3 = UIUtil.CreateText(c, "", 12, UIUtil.bodyFont)
    c.note3:SetColor('ffffd27a')
    LayoutHelpers.Below(c.note3, c.note2, 0)
    c.note3:SetClipToWidth(true)
    c.note3.Width:Set(536)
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
    local panel, search = ReforgedKB.panel, ReforgedKB.search
    ReforgedKB.panel, ReforgedKB.search = false, false
    if search then search:AbandonKeyboardFocus() end
    if panel then
        panel:AbandonKeyboardFocus()
        panel:Destroy()
    end
    ReforgedKB.panel, ReforgedKB.list, ReforgedKB.presetButtons, ReforgedKB.rows, ReforgedKB.tip = false, false, nil, {}, nil
    ReforgedKB.count, ReforgedKB.placeholder, ReforgedKB.filter = nil, nil, ''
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
    -- (seven presets: the row of their buttons is 770 wide, 700 holds six)
    panel.Width:Set(vanilla and 700 or 820)
    panel.Height:Set(590)
    LayoutHelpers.AtCenterIn(panel, GetFrame(0))
    ReforgedKB.panel = panel
    ReforgedKB.selected = nil
    ReforgedKB.top = 0
    ReforgedKB.filter = ''
    ReforgedKB.search = false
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
            -- (six presets: 6 px between the buttons keeps the row inside the panel)
            LayoutHelpers.RightOf(b, prev, (prev == label) and 10 or 6)
            LayoutHelpers.AtTopIn(b, panel, nextTop)
            if b.Right() > panel.Right() - 12 then
                -- (TODO 256: the Russian names are longer: the rest on a second row)
                nextTop = nextTop + 26
                LayoutHelpers.AtLeftTopIn(b, panel, 16, nextTop)
            end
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

    -- ([ui-58]) the search
    local searchLabel = UIUtil.CreateText(panel, "Search:", 14, UIUtil.bodyFont)
    LayoutHelpers.AtLeftTopIn(searchLabel, panel, 16, nextTop + 4)
    local field = Bitmap(panel)
    field:SetSolidColor('ff0a1014')
    LayoutHelpers.AtLeftTopIn(field, panel, 80, nextTop)
    field.Width:Set(330)
    field.Height:Set(24)
    local edit = import('/lua/maui/edit.lua').Edit(panel)
    LayoutHelpers.AtLeftIn(edit, field, 6)
    LayoutHelpers.AtRightIn(edit, field, 6)
    LayoutHelpers.AtVerticalCenterIn(edit, field)
    edit.Height:Set(18)
    UIUtil.SetupEditStd(edit, 'ffffffff', nil, 'ff000000', UIUtil.highlightColor, UIUtil.bodyFont, 14, 20)
    edit:ShowBackground(false)
    edit.Depth:Set(function() return field.Depth() + 2 end)
    ReforgedKB.placeholder = UIUtil.CreateText(panel, "a name or a key: reclaim, alt e, ctrl+k", 13, UIUtil.bodyFont)
    ReforgedKB.placeholder:SetColor('ff74848c')
    ReforgedKB.placeholder:DisableHitTest()
    LayoutHelpers.AtLeftIn(ReforgedKB.placeholder, field, 8)
    LayoutHelpers.AtVerticalCenterIn(ReforgedKB.placeholder, field)
    ReforgedKB.placeholder.Depth:Set(function() return field.Depth() + 1 end)
    local clear = RKButton(panel, "Clear Search", function() ReforgedKeySearch('') end)
    LayoutHelpers.AtLeftTopIn(clear, panel, 420, nextTop + 1)
    ReforgedKB.count = UIUtil.CreateText(panel, '', 12, UIUtil.bodyFont)
    ReforgedKB.count:SetColor('ffa9b8c0')
    LayoutHelpers.AtTopIn(ReforgedKB.count, panel, nextTop + 5)
    ReforgedKB.count.Left:Set(function() return clear.Right() + 10 end)
    edit.OnTextChanged = function(self, newText, oldText)
        if newText ~= ReforgedKB.filter then ReforgedKeySearch(newText) end
    end
    edit.OnEnterPressed = function(self, text) return true end
    edit.OnEscPressed = function(self, text)
        if text and text ~= '' then ReforgedKeySearch('') else ReforgedKeyClose() end
        return true
    end
    edit.OnNonTextKeyPressed = function(self, keycode, event)
        if keycode == UIUtil.VK_UP then RKMoveSelection(-1)
        elseif keycode == UIUtil.VK_DOWN then RKMoveSelection(1)
        else
            -- (the key that opens the dialog closes it: F1 as the game ships it)
            local key = event and RKKeyOfEvent(event)
            local L = key and RKHotkeys().Current()
            if L and L.orders[RKHotkeys().Normalize(key)] == 'toggle_key_bindings' then ReforgedKeyClose() end
        end
    end
    -- (a click elsewhere in the dialog takes the keyboard from the field: it takes it back, so no key pressed here
    -- reaches the game; the key question holds it while it is up)
    edit.OnLoseKeyboardFocus = function(self)
        if ReforgedKB.search == self and ReforgedKB.panel and not ReforgedKB.capture then self:AcquireFocus() end
    end
    ReforgedKB.search = edit
    nextTop = nextTop + 30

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
    list.rowCount = rowCount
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
                row.key.Width:Set(list.Width() - 12)
                row.key:SetText(line.text)
                row.key:SetColor('ffe9e45f')
                row.desc:SetText('')
            else
                local selected = line.action == ReforgedKB.selected
                row:SetSolidColor(selected and 'ff6a2a1a' or (math.mod(i + self.top, 2) == 1 and 'ff1e262b' or 'ff11171b'))
                row.key.Width:Set(200)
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
            UIUtil.QuickDialog(panel, string.format(LOC("Put every key back as the preset %s gives it? Your own changes to this preset go."), LOC(hk.Presets[hk.Preset()].name)),
                "<LOC _Yes>", function() ReforgedKeyReset() end, "<LOC _No>", nil, nil, nil, true,
                { escapeButton = 2, enterButton = 1, worldCover = false })
        end)
        LayoutHelpers.AtBottomIn(reset, panel, 12)
        LayoutHelpers.RightOf(reset, unbind, 10)
    end

    -- the panel holds the keyboard while it is open (no order goes out by a key pressed here), Esc closes it
    -- ([ui-58] the search field holds it now; the panel when that field is not there)
    panel.HandleEvent = function(self, event)
        if event.Type == 'KeyDown' then
            if event.KeyCode == UIUtil.VK_ESCAPE then ReforgedKeyClose() end
            return true
        end
        return false
    end
    panel.OnDestroy = function(self)
        RemoveInputCapture(self)
        if ReforgedKB.panel == self then ReforgedKB.panel, ReforgedKB.search = false, false end
    end
    panel:AcquireKeyboardFocus(false)
    RKRefresh()
    if ReforgedKB.search then ReforgedKB.search:AcquireFocus() end
    -- ([ui-58] 2026-12-11, a player's report: opened by the Options' Open button it took no click) the panel holds the
    -- mouse while it is open, as the game's own Key Bindings dialog does (AddInputCapture): the Options dialog under it
    -- holds the input (uiutil MakeInputModal), so without a capture of its own every click and wheel turn went past
    -- this panel to the Options. Given back when the panel goes (OnDestroy); the key question and the Reset question
    -- are its children or take their own capture on top. Taken last, once the panel is built.
    AddInputCapture(panel)
end
