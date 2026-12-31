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
-- [notify2] (2026-12-12, PR-47, a player's report on ui-67: the window took no click and could not be closed; its two rows
-- of switches lay under the tabs) Every control of the window is a child of its background, so each sits above it: the
-- program gives a click to the deepest control under the cursor and, of equal depths, to the oldest, which was the
-- background, a sibling made first. The layout is worked out from the sizes: the tabs below the switches, in as many
-- lines as they need; the rows' names cut to their column; as many rows a page as the screen holds (12 at most). Escape
-- closes the window (Cancel), from the window or from a row's text box; Enter in a text box keeps its text. OK, Cancel
-- and Escape are made first: a part that fails to build is left out with a line saying so, and the window still closes;
-- Close never fails. Opened again after its window went some other way, it opens anew.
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

local RowsPerPage = 12      -- at most; fewer when the screen is short (the dialog's rowsPerPage)
local RowStep = 28
local Width = 740
local EscapeKey = 27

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

-- takes the window down, whatever state it is in
function Close()
    local d = dialog
    dialog = false
    if d and d.group then
        local ok, why = pcall(function()
            if not IsDestroyed(d.group) then d.group:Destroy() end
        end)
        if not ok then WARN("Reforged notify screen, close: " .. tostring(why)) end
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
    local t = UIUtil.CreateText(parent, tostring(label or ''), size or 14, UIUtil.bodyFont)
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
        if event.Type == 'ButtonPress' or event.Type == 'ButtonDClick' then
            local ok, why = pcall(f)
            if not ok then WARN("Reforged notify screen, " .. tostring(label) .. ": " .. tostring(why)) end
            return true
        end
        return false
    end
    return b
end

-- a part of the window built; when it fails, it is left out and the window says so (and still closes)
local function Part(d, name, f)
    local ok, why = pcall(f)
    if not ok then
        WARN("Reforged notify screen, " .. name .. ": " .. tostring(why))
        d.broken = (d.broken or 0) + 1
        if d.brokenText then
            d.brokenText:SetText("A part of this window could not be shown (" .. name .. "). OK and Cancel still close it.")
        end
    end
    return ok
end

local function Rows(d)
    for _, r in d.rows do
        pcall(function()
            r.label:Destroy()
            r.edit:Destroy()
            r.reset:Destroy()
        end)
    end
    d.rows = {}
    local per = d.rowsPerPage or RowsPerPage
    local src = d.sources[d.tab] or { title = '', items = {} }
    local list = src.items or {}
    local pages = math.max(1, math.ceil(table.getn(list) / per))
    if d.page > pages - 1 then d.page = pages - 1 end
    if d.page < 0 then d.page = 0 end
    local first = d.page * per
    if d.pageText then d.pageText:SetText(string.format("%s: page %d of %d", tostring(src.title), d.page + 1, pages)) end
    local body = d.body
    for i = 1, per do
        local item = list[first + i]
        if not item then break end
        local y = d.listTop + (i - 1) * RowStep
        local edit = Edit(body)
        UIUtil.SetupEditStd(edit, 'ffffffff', 'ff1a232d', 'ff000000', 'ffffe08a', UIUtil.bodyFont, 14, 60)
        edit.Width:Set(300)
        edit.Height:Set(22)
        LayoutHelpers.AtLeftTopIn(edit, body, 340, y)
        edit:SetText(d.pending.texts[item.key] or '')
        edit.OnTextChanged = function(self, new, old) d.pending.texts[item.key] = new end
        edit.OnEnterPressed = function(self, text)
            d.pending.texts[item.key] = text
            return true   -- (the text stays in the box)
        end
        edit.OnEscPressed = function(self, text)
            ForkThread(Close)   -- (not while the box is still in its own key handler)
            return true
        end
        -- the source's name, cut to its column
        local label = Text(body, item.default, 14)
        LayoutHelpers.AtLeftTopIn(label, body, 20, y + 3)
        label:SetClipToWidth(true)
        label.Right:Set(function() return edit.Left() - 10 end)
        local reset = Button(body, "Reset", 60, function()
            d.pending.texts[item.key] = nil
            edit:SetText('')
        end)
        LayoutHelpers.AtLeftTopIn(reset, body, 650, y - 1)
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
    if dialog then
        if dialog.group and not IsDestroyed(dialog.group) then return Close() end
        dialog = false   -- (its window went some other way: open anew)
    end
    local root = GetFrame(0)
    local g = Group(root)
    local d = { group = g, rows = {}, tab = 1, page = 0, switchBoxes = {}, tabBoxes = {}, sources = {},
                pending = { switches = {}, texts = {} } }
    dialog = d
    local ok, why = pcall(function()
        g.Depth:Set(GetFrame(root:GetTargetHead()):GetTopmostDepth() + 1)
        g.Width:Set(Width)
        g.Height:Set(560)
        LayoutHelpers.AtCenterIn(g, root)
        -- the background; every control is its child, so above it
        local body = Panel(g, 'f0101820')
        LayoutHelpers.FillParent(body, g)
        d.body = body
        body.ReforgedKeysPass = true  -- (the keys go on working while it is open, except in a row's text box: keymap.cpp)
        -- a click anywhere in the window gives it the keyboard back (Escape); nothing goes through to the world
        body.HandleEvent = function(self, event)
            if event.Type == 'ButtonPress' or event.Type == 'ButtonDClick' then
                -- (a click on a row's text box comes here too, after the box took the keyboard: it keeps it)
                for _, r in d.rows or {} do
                    if r.edit and r.edit:HitTest(event.MouseX, event.MouseY) then return true end
                end
                pcall(function() self:AcquireKeyboardFocus(false) end)
                return true
            end
            if event.Type == 'KeyDown' and event.KeyCode == EscapeKey then
                Close()
                return true
            end
            return false
        end
        local title = Text(body, "Notify Management", 20, 'ffffe08a')
        LayoutHelpers.AtLeftTopIn(title, body, 20, 12)
        -- OK and Cancel first: they close the window whatever else fails
        d.cancel = Button(body, "Cancel", 100, Close)
        d.ok = Button(body, "OK", 100, function()
            local saved, err = pcall(Save, d)
            if not saved then WARN("Reforged notify screen, OK: " .. tostring(err)) end
            Close()
        end)
        d.brokenText = Text(body, "", 13, 'fff08060')
        LayoutHelpers.AtLeftTopIn(d.brokenText, body, 200, 16)
        body:AcquireKeyboardFocus(false)
    end)
    if not ok then
        WARN("Reforged notify screen: " .. tostring(why))
        Close()
        return
    end
    local body = d.body
    Part(d, "the settings", function()
        for _, s in Switches do d.pending.switches[s.key] = Stored(s.key, s.default) end
        for k, v in Notify().CustomTexts() do d.pending.texts[k] = v end
    end)
    Part(d, "the lists", function() d.sources = Notify().Sources() or {} end)

    -- the switches, two lines of four
    local y = 44
    Part(d, "the switches", function()
        local x = 20
        for i, s in Switches do
            local box = Panel(body, 'ff4a2e2e')
            box.Width:Set(165)
            box.Height:Set(24)
            LayoutHelpers.AtLeftTopIn(box, body, x, y)
            local label = Text(box, s.text, 13)
            LayoutHelpers.AtLeftTopIn(label, box, 6, 4)
            local state = Text(box, "", 13, 'ffffffff')
            LayoutHelpers.AtRightTopIn(state, box, 6, 4)
            local key = s.key
            box.HandleEvent = function(self, event)
                if event.Type == 'ButtonPress' or event.Type == 'ButtonDClick' then
                    d.pending.switches[key] = not d.pending.switches[key]
                    Look(d)
                    return true
                end
                return false
            end
            table.insert(d.switchBoxes, { key = key, box = box, state = state })
            x = x + 175
            if math.mod(i, 4) == 0 and i < table.getn(Switches) then
                x = 20
                y = y + 30
            end
        end
    end)
    y = y + 24 + 12   -- (below the switches' last line)
    -- the tabs, in as many lines as they need
    Part(d, "the tabs", function()
        local x = 20
        for index, src in d.sources do
            local i = index   -- (the game's Lua gives a loop's closures one variable)
            local tab = Panel(body, 'ff2c3a48')
            local label = Text(tab, src.title, 13)
            tab.Width:Set(math.min(Width - 40, label.Width() + 16))
            tab.Height:Set(24)
            if x > 20 and x + tab.Width() > Width - 20 then
                x = 20
                y = y + 30
            end
            LayoutHelpers.AtLeftTopIn(tab, body, x, y)
            LayoutHelpers.AtCenterIn(label, tab)
            tab.HandleEvent = function(self, event)
                if event.Type == 'ButtonPress' or event.Type == 'ButtonDClick' then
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
    end)
    y = y + 24 + 10
    d.listTop = y
    -- as many rows as the screen holds below the tabs, with the page line and the buttons under them
    local below = 6 + 24 + 20 + 24 + 16
    local room = math.floor((root.Height() - 20 - y - below) / RowStep)
    d.rowsPerPage = math.max(3, math.min(RowsPerPage, room))
    local pagerY = y + d.rowsPerPage * RowStep + 6
    local buttonsY = pagerY + 24 + 20
    g.Height:Set(buttonsY + 24 + 16)
    LayoutHelpers.AtLeftTopIn(d.cancel, body, 500, buttonsY)
    LayoutHelpers.AtLeftTopIn(d.ok, body, 620, buttonsY)
    Part(d, "the pages", function()
        d.pageText = Text(body, "", 13, 'ffb8c4d0')
        LayoutHelpers.AtLeftTopIn(d.pageText, body, 20, pagerY + 2)
        d.prevb = Button(body, "Previous", 80, function()
            if d.page > 0 then d.page = d.page - 1 Rows(d) end
        end)
        LayoutHelpers.AtLeftTopIn(d.prevb, body, 470, pagerY)
        d.nextb = Button(body, "Next", 80, function()
            local n = table.getn((d.sources[d.tab] or {}).items or {})
            if (d.page + 1) * d.rowsPerPage < n then d.page = d.page + 1 Rows(d) end
        end)
        LayoutHelpers.AtLeftTopIn(d.nextb, body, 560, pagerY)
    end)
    Part(d, "Default Preset", function()
        d.default = Button(body, "Default Preset", 130, function()
            UIUtil.QuickDialog(root, "Clear every text you wrote and use the game's own names?",
                "<LOC _Yes>Yes", function()
                    d.pending.texts = {}
                    Rows(d)
                end, "<LOC _No>No", nil, nil, nil, true, { worldCover = false, enterButton = 1, escapeButton = 2 })
        end)
        LayoutHelpers.AtLeftTopIn(d.default, body, 20, buttonsY)
    end)
    Part(d, "the look", function() Look(d) end)
    if d.pageText then Part(d, "the rows", function() Rows(d) end) end
end

function IsOpen() return (dialog and dialog.group and not IsDestroyed(dialog.group)) and true or false end

-- the key action
Actions = {
    { name = 'reforged_notify_settings', category = 'ui', text = "Notify Management: the upgrade and build notices, their texts and labels" },
}

function Run(name)
    if Vanilla() then return end
    if name == 'reforged_notify_settings' then
        local ok, why = pcall(Open)
        if not ok then
            WARN("Reforged notify screen: " .. tostring(why))
            pcall(Close)
        end
    end
end
