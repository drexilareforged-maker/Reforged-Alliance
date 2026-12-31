-- [ui3] The Scenario window (ours, 2026-12-11; Q3-ui3, ui.md F-ui-088). One window for the game being played: the map (name, size,
-- description), the objective (the victory condition the lobby set, in the lobby's own words), the players with their teams
-- and factions, and every game option the lobby set. It opens from the game menu's Scenario row (a skirmish, a network game
-- and a replay) and by the key action `reforged_objectives` (F12 in the presets that name it); the same key, Close
-- closes it. Read from the game's own scenario table and the lobby's option lists; interface only, nothing is told to other
-- players. Reforged games only.
-- The menu also gains Key Bindings and Notify Management rows (our hook of /lua/ui/game/tabs.lua).
-- (Restart Replay's question is the game's own.)
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return not ok or v
end

local LinesPerPage = 22
local WrapAt = 92

dialog = false   -- the open window, for the tests: { group, lines, page }

local Factions = { 'UEF', 'Aeon', 'Cybran', 'Seraphim' }

local function Plain(text)
    text = tostring(text or '')
    local ok, loc = pcall(LOC, text)
    if ok and type(loc) == 'string' then text = loc end
    return text
end

-- a text broken into lines of at most `width` letters, at spaces
function Wrap(text, width)
    local out = {}
    for paragraph in string.gfind(Plain(text) .. '\n', "([^\n]*)\n") do
        local line = ''
        for word in string.gfind(paragraph, "%S+") do
            if line == '' then
                line = word
            elseif string.len(line) + 1 + string.len(word) <= width then
                line = line .. ' ' .. word
            else
                table.insert(out, line)
                line = word
            end
        end
        table.insert(out, line)
    end
    while table.getn(out) > 1 and out[table.getn(out)] == '' do table.remove(out) end
    return out
end

-- the lobby's option lists: key -> { label, values = { key -> text, help } }
local function Known()
    local known = {}
    local ok, lists = pcall(function()
        local o = import('/lua/ui/lobby/lobbyOptions.lua')
        return { o.teamOptions, o.globalOpts }
    end)
    if not ok then
        WARN("Reforged scenario window: the lobby's option lists: " .. tostring(lists))
        return known
    end
    for _, list in lists do
        for _, opt in list or {} do
            if opt.key and opt.label then
                local values = {}
                for _, v in opt.values or {} do
                    if type(v) == 'table' and v.key ~= nil then values[tostring(v.key)] = { text = v.text, help = v.help } end
                end
                known[opt.key] = { label = opt.label, values = values, help = opt.help }
            end
        end
    end
    return known
end

local function Shown(v)
    if v == true then return "On" end
    if v == false then return "Off" end
    return tostring(v)
end

-- the window's lines: { text, color }
function Lines()
    local info = SessionGetScenarioInfo() or {}
    local options = type(info.Options) == 'table' and info.Options or {}
    local known = Known()
    local lines = {}
    local function Add(text, color) table.insert(lines, { text = text, color = color }) end
    local head, body = 'ffffe08a', 'ffe8eef2'
    Add("Map", head)
    Add("    " .. Plain(info.name or "(unnamed)"), body)
    if type(info.size) == 'table' and info.size[1] and info.size[2] then
        Add(string.format("    Size: %d x %d km", math.floor(info.size[1] / 51.2 + 0.5), math.floor(info.size[2] / 51.2 + 0.5)), body)
    end
    if info.description and Plain(info.description) ~= '' then
        for _, l in Wrap(info.description, WrapAt) do Add("    " .. l, 'ffb8c8d4') end
    end
    Add("", body)
    Add("Objective", head)
    local victory = options.Victory
    local k = victory ~= nil and known.Victory
    local v = k and k.values[tostring(victory)]
    if v then
        Add("    " .. Plain(v.text), body)
        if v.help then for _, l in Wrap(v.help, WrapAt) do Add("    " .. l, 'ffb8c8d4') end end
    elseif victory ~= nil then
        Add("    " .. tostring(victory), body)
    else
        Add("    No victory condition is set.", body)
    end
    Add("", body)
    Add("Players", head)
    local armies = GetArmiesTable()
    local rows = {}
    for index, a in armies.armiesTable or {} do
        if not a.civilian then table.insert(rows, { index = index, a = a }) end
    end
    table.sort(rows, function(x, y) return x.index < y.index end)
    for _, r in rows do
        local a = r.a
        local kind = a.human == false and " (computer)" or ""
        Add(string.format("    %d. %s%s   %s", r.index, Plain(a.nickname or a.name or '?'), kind, Factions[(a.faction or -1) + 1] or "?"), body)
    end
    Add("", body)
    Add("Game options", head)
    local keys = {}
    for key, _ in options do
        if known[key] then table.insert(keys, key) end
    end
    table.sort(keys, function(x, y) return Plain(known[x].label) < Plain(known[y].label) end)
    for _, key in keys do
        local k2 = known[key]
        local value = options[key]
        local text = k2.values[tostring(value)]
        Add(string.format("    %s: %s", Plain(k2.label), text and Plain(text.text) or Shown(value)), body)
    end
    if table.getn(keys) == 0 then Add("    (none)", body) end
    return lines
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

function Close()
    if dialog then
        local d = dialog
        dialog = false
        d.group:Destroy()
    end
end

local function Page(d)
    for _, t in d.texts do t:Destroy() end
    d.texts = {}
    local pages = math.max(1, math.ceil(table.getn(d.lines) / LinesPerPage))
    if d.page >= pages then d.page = pages - 1 end
    if d.page < 0 then d.page = 0 end
    d.pageText:SetText(string.format("Page %d of %d", d.page + 1, pages))
    for i = 1, LinesPerPage do
        local l = d.lines[d.page * LinesPerPage + i]
        if not l then break end
        local t = Text(d.body, l.text, 14, l.color)
        LayoutHelpers.AtLeftTopIn(t, d.group, 20, 50 + (i - 1) * 20)
        table.insert(d.texts, t)
    end
end

function Open()
    if Vanilla() then return end
    if dialog then return Close() end
    local root = GetFrame(0)
    local g = Group(root)
    g.Depth:Set(GetFrame(root:GetTargetHead()):GetTopmostDepth() + 1)
    g.Width:Set(760)
    g.Height:Set(560)
    LayoutHelpers.AtCenterIn(g, root)
    local back = Panel(g, 'f0101820')
    LayoutHelpers.FillParent(back, g)
    back.ReforgedKeysPass = true  -- (the keys go on working while it is open, its own closes it again: keymap.cpp)
    -- [notify2] (PR-48) the controls are children of the background, so above it; Escape closes the window
    back.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' or event.Type == 'ButtonDClick' then
            pcall(function() self:AcquireKeyboardFocus(false) end)
            return true
        end
        if event.Type == 'KeyDown' and event.KeyCode == 27 then
            Close()
            return true
        end
        return false
    end
    local d = { group = g, body = back, texts = {}, page = 0, lines = Lines() }
    dialog = d
    local title = Text(back, "Scenario", 20, 'ffffe08a')
    LayoutHelpers.AtLeftTopIn(title, g, 20, 12)
    d.pageText = Text(back, '', 14, 'ffb8c8d4')
    LayoutHelpers.AtLeftTopIn(d.pageText, g, 330, 518)
    d.prev = Button(back, "Previous", 90, function() d.page = d.page - 1 Page(d) end)
    LayoutHelpers.AtLeftTopIn(d.prev, g, 20, 514)
    d.next = Button(back, "Next", 90, function() d.page = d.page + 1 Page(d) end)
    LayoutHelpers.AtLeftTopIn(d.next, g, 120, 514)
    d.close = Button(back, "Close", 100, Close)
    LayoutHelpers.AtLeftTopIn(d.close, g, 640, 514)
    Page(d)
    pcall(function() back:AcquireKeyboardFocus(false) end)
end

function IsOpen() return dialog and true or false end

-- the key action
Actions = {
    { name = 'reforged_objectives', category = 'ui', text = "Scenario: the map, the objective, the players and the game options of this game" },
}

function Run(name)
    if Vanilla() then return end
    if name == 'reforged_objectives' then
        local ok, why = pcall(Open)
        if not ok then WARN("Reforged scenario window: " .. tostring(why)) end
    end
end
