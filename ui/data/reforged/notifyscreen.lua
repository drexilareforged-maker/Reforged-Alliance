-- [ui3] The Notify screen (ours, 2026-12-11; Q3-ui3, F-ui-070). Reforged's own window for what notify.lua tells: one key
-- action, `reforged_notify_settings` (Ctrl-Alt-F1 in the presets that name it; the chat command /notify screen), opens
-- it; the same key, the Close button or OK closes it. Interface only, from the clean-room notes and the original game's
-- scripts. Reforged games only.
--   - a row of switches: Notify (all of it, the settings kept), Commanders, Experimentals, Tech, Other, Labels (over a
--     commander while it upgrades), Show custom texts (the player's own texts, or the game's own names instead);
--   - a list of every source with its text: the commander upgrades of each faction, the experimentals, the factory
--     upgrades, the strategic structures. Each row has a box to type its text in and a Reset; a heading's tab switches
--     the list (a page of 12 rows, Previous and Next);
--   - Default Preset (after a yes/no question) clears every text; OK keeps the switches and the texts in the profile;
--     Cancel leaves everything as it was.
-- The switches and texts are the player's own options (reforged_notify_all, reforged_notify, reforged_notify_experimentals,
-- reforged_notify_tech, reforged_notify_other, reforged_notify_overlay, reforged_notify_custom; the profile's
-- ReforgedNotifyTexts), read by notify.lua; nothing of them is told to other players.
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Edit = import('/lua/maui/edit.lua').Edit
local Prefs = import('/lua/user/prefs.lua')

local function Notify() return import('/moho64ui/reforged/notify.lua') end
local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and v
end

local RowsPerPage = 12

-- the switches: option key, label, default
local Switches = {
    { key = 'reforged_notify_all', text = "Notify", default = true },
    { key = 'reforged_notify', text = "Commanders", default = true },
    { key = 'reforged_notify_experimentals', text = "Experimentals", default = false },
    { key = 'reforged_notify_tech', text = "Tech", default = false },
    { key = 'reforged_notify_other', text = "Other", default = false },
    { key = 'reforged_notify_overlay', text = "Labels", default = true },
    { key = 'reforged_notify_custom', text = "Show custom texts", default = true },
}

local function Stored(key, default)
    local v = Prefs.GetOption(key)
    if v == nil then return default end
    return v == 1 or v == true or v == 'on'
end

dialog = false   -- the open window, for the tests: { controls..., pending = { switches, texts }, tab, page }

local function Close()
    if dialog then
        local d = dialog
        dialog = false
        d.group:Destroy()
    end
end

-- what OK keeps
local function Save(d)
    for key, on in d.pending.switches do Prefs.SetOption(key, on and 1 or 0) end
    local texts = {}
    for key, text in d.pending.texts do
        if type(text) == 'string' and text ~= '' then texts[key] = text end
    end
    Notify().SetCustomTexts(texts)   -- (saves the preferences)
end

local function Text(parent, label, size, color)
    local t = UIUtil.CreateText(parent, label, size or 14, UIUtil.bodyFont)
    t:SetColor(color or 'ffe8eef2')
    t:DisableHitTest()
    return t
end

local function Panel(parent, color)
    local b = Bitmap(parent)
    b:SetSolidColor(color)
    return b
end

local function Button(parent, label, width, f)
    local b = Panel(parent, 'ff2c3a48')
    b.Width:Set(width)
    b.Height:Set(24)
    local t = Text(b, label, 14)
    LayoutHelpers.AtCenterIn(t, b)
    b.label = t
    b.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then self:SetSolidColor('ff3f5468') return true end
        if event.Type == 'MouseExit' then self:SetSolidColor('ff2c3a48') return true end
        if event.Type == 'ButtonPress' then f() return true end
        return false
    end
    return b
end

local function Rows(d)
    for _, r in d.rows do
        r.label:Destroy()
        r.edit:Destroy()
        r.reset:Destroy()
    end
    d.rows = {}
    local list = d.sources[d.tab].items
    local first = d.page * RowsPerPage
    local pages = math.max(1, math.ceil(table.getn(list) / RowsPerPage))
    d.pageText:SetText(string.format("%s: page %d of %d", d.sources[d.tab].title, d.page + 1, pages))
    for i = 1, RowsPerPage do
        local item = list[first + i]
        if not item then break end
        local y = 112 + (i - 1) * 28
        local label = Text(d.group, item.default, 14)
        LayoutHelpers.AtLeftTopIn(label, d.group, 20, y + 3)
        local edit = Edit(d.group)
        UIUtil.SetupEditStd(edit, 'ffffffff', 'ff1a232d', 'ff000000', 'ffffe08a', UIUtil.bodyFont, 14, 60)
        edit.Width:Set(330)
        edit.Height:Set(22)
        LayoutHelpers.AtLeftTopIn(edit, d.group, 300, y)
        edit:SetText(d.pending.texts[item.key] or '')
        edit.OnTextChanged = function(self, new, old) d.pending.texts[item.key] = new end
        edit.OnEnterPressed = function(self, text) d.pending.texts[item.key] = text end
        local reset = Button(d.group, "Reset", 60, function()
            d.pending.texts[item.key] = nil
            edit:SetText('')
        end)
        LayoutHelpers.AtLeftTopIn(reset, d.group, 640, y - 1)
        table.insert(d.rows, { key = item.key, label = label, edit = edit, reset = reset })
    end
end

local function Look(d)
    for _, s in d.switchBoxes do
        local on = d.pending.switches[s.key]
        s.box:SetSolidColor(on and 'ff3d6b3a' or 'ff4a2e2e')
        s.state:SetText(on and "on" or "off")
    end
    for i, t in d.tabBoxes do t:SetSolidColor(i == d.tab and 'ff4a6a8a' or 'ff2c3a48') end
end

function Open()
    if Vanilla() then return end
    if dialog then return Close() end
    local root = GetFrame(0)
    local g = Group(root)
    g.Depth:Set(GetFrame(root:GetTargetHead()):GetTopmostDepth() + 1)
    g.Width:Set(720)
    g.Height:Set(560)
    LayoutHelpers.AtCenterIn(g, root)
    local back = Panel(g, 'f0101820')
    LayoutHelpers.FillParent(back, g)
    local d = { group = g, rows = {}, tab = 1, page = 0, switchBoxes = {}, tabBoxes = {},
                pending = { switches = {}, texts = {} } }
    dialog = d
    for _, s in Switches do d.pending.switches[s.key] = Stored(s.key, s.default) end
    for k, v in Notify().CustomTexts() do d.pending.texts[k] = v end
    d.sources = Notify().Sources()

    local title = Text(g, "Notify Management", 20, 'ffffe08a')
    LayoutHelpers.AtLeftTopIn(title, g, 20, 12)
    -- the switches, two lines
    local x, y = 20, 44
    for i, s in Switches do
        local box = Panel(g, 'ff4a2e2e')
        box.Width:Set(160)
        box.Height:Set(24)
        LayoutHelpers.AtLeftTopIn(box, g, x, y)
        local label = Text(box, s.text, 13)
        LayoutHelpers.AtLeftTopIn(label, box, 6, 4)
        local state = Text(box, "", 13, 'ffffffff')
        LayoutHelpers.AtRightTopIn(state, box, 6, 4)
        local key = s.key
        box.HandleEvent = function(self, event)
            if event.Type == 'ButtonPress' then
                d.pending.switches[key] = not d.pending.switches[key]
                Look(d)
                return true
            end
            return false
        end
        table.insert(d.switchBoxes, { key = key, box = box, state = state })
        x = x + 170
        if i == 4 then x = 20 y = y + 30 end
    end
    -- the tabs
    x = 20
    for index, src in d.sources do
        local i = index   -- (the game's Lua gives a loop's closures one variable)
        local tab = Panel(g, 'ff2c3a48')
        local label = Text(tab, src.title, 13)
        tab.Width:Set(label.Width() + 16)
        tab.Height:Set(24)
        LayoutHelpers.AtLeftTopIn(tab, g, x, 82)
        LayoutHelpers.AtCenterIn(label, tab)
        tab.HandleEvent = function(self, event)
            if event.Type == 'ButtonPress' then
                d.tab, d.page = i, 0
                Look(d)
                Rows(d)
                return true
            end
            return false
        end
        d.tabBoxes[i] = tab
        x = x + tab.Width() + 6
    end
    d.pageText = Text(g, "", 13, 'ffb8c4d0')
    LayoutHelpers.AtLeftTopIn(d.pageText, g, 20, 454)
    local prev = Button(g, "Previous", 80, function()
        if d.page > 0 then d.page = d.page - 1 Rows(d) end
    end)
    LayoutHelpers.AtLeftTopIn(prev, g, 400, 452)
    local nextb = Button(g, "Next", 80, function()
        local n = table.getn(d.sources[d.tab].items)
        if (d.page + 1) * RowsPerPage < n then d.page = d.page + 1 Rows(d) end
    end)
    LayoutHelpers.AtLeftTopIn(nextb, g, 490, 452)
    local default = Button(g, "Default Preset", 130, function()
        UIUtil.QuickDialog(root, "Clear every text you wrote and use the game's own names?",
            "<LOC _Yes>Yes", function()
                d.pending.texts = {}
                Rows(d)
            end, "<LOC _No>No", nil, nil, nil, true, { worldCover = false, enterButton = 1, escapeButton = 2 })
    end)
    LayoutHelpers.AtLeftTopIn(default, g, 20, 508)
    local cancel = Button(g, "Cancel", 100, Close)
    LayoutHelpers.AtLeftTopIn(cancel, g, 490, 508)
    local ok = Button(g, "OK", 100, function()
        Save(d)
        Close()
    end)
    LayoutHelpers.AtLeftTopIn(ok, g, 600, 508)
    d.ok, d.cancel, d.default, d.prevb, d.nextb = ok, cancel, default, prev, nextb
    Look(d)
    Rows(d)
end

function IsOpen() return dialog and true or false end

-- the key action
Actions = {
    { name = 'reforged_notify_settings', category = 'ui', text = "Notify Management: the upgrade and build notices, their texts and labels" },
}

function Run(name)
    if Vanilla() then return end
    if name == 'reforged_notify_settings' then
        local ok, why = pcall(Open)
        if not ok then WARN("Reforged notify screen: " .. tostring(why)) end
    end
end
