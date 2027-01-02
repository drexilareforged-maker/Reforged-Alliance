-- [targetmenu] Target Priority Menu, part of the game since 2026-12-24 (before: a mod of the vault). The presets are after "Advanced Target Priorities" by Strogo and its "Tweaked" version by Strogo
-- and Nomander (WTFPL, see LICENSE and CREDITS.md); the menu is new, and the order it gives is the game's own
-- (/moho64ui/reforged/targeting.lua, Reforged games only).
local Kit = import('/moho64ui/reforged/targetmenu/kit.lua')
local Opts = import('/moho64ui/reforged/targetmenu/opts.lua')
local Settings = import('/moho64ui/reforged/targetmenu/settings.lua')
local Prefs = import('/lua/user/prefs.lua')
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')

local MOST = 16        -- entries the game takes in one list
local OWN = 6          -- own presets
local byId = {}
for _, p in Settings.Presets do byId[p.id] = p end

local function Targeting()
    if not Kit.Reforged() then return nil end
    local ok, t = pcall(import, '/moho64ui/reforged/targeting.lua')
    return ok and t and rawget(t, 'Custom') and t or nil
end

local function Some() local u = GetSelectedUnits() return u and u[1] and Kit.Playing() end

-- ---- giving the order -----------------------------------------------------------------------------------------------

-- the lists of several presets behind each other, each entry once
function Joined(ids)
    local list, seen, names = {}, {}, {}
    for _, id in ids do
        local p = byId[id]
        if p then
            table.insert(names, p.name)
            for _, text in p.list do
                if not seen[text] and table.getn(list) < MOST then
                    seen[text] = true
                    table.insert(list, text)
                end
            end
        end
    end
    return list, table.concat(names, ' + ')
end

local combo = {}       -- the presets picked with Shift, in order

local function Send(ids)
    local t = Targeting()
    if not t or not Some() then return false end
    local list, name = Joined(ids)
    if not list[1] then return false end
    return t.Custom(string.sub(name, 1, 60), list, false)
end

function Use(id, add)
    if not byId[id] then return false end
    if add then
        local at = nil
        for i, have in combo do if have == id then at = i end end
        if at then table.remove(combo, at) else table.insert(combo, id) end
        if not combo[1] then return Default() end
    else
        combo = { id }
    end
    return Send(combo)
end

function Default()
    combo = {}
    local t = Targeting()
    return t and Some() and t.Default()
end

function Snipe()
    combo = {}
    local t = Targeting()
    if t and Some() and t.SnipeState(GetSelectedUnits()) ~= 'all' then return t.ToggleSnipe() end
end

-- ---- own presets ----------------------------------------------------------------------------------------------------

function Own()
    local kept = Prefs.GetFromCurrentProfile('tpm_own')
    local out = {}
    for _, o in type(kept) == 'table' and kept or {} do
        local ids = {}
        if type(o) == 'string' then
            for id in string.gfind(o, '[%w]+') do if byId[id] then table.insert(ids, id) end end
        end
        if ids[1] and table.getn(out) < OWN then table.insert(out, ids) end
    end
    return out
end

local function Keep(own)
    local list = {}
    for i, ids in own do list[i] = table.concat(ids, ' ') end
    Prefs.SetToCurrentProfile('tpm_own', list)
end

function SaveCombo()
    local own = Own()
    if not combo[2] or table.getn(own) >= OWN then return false end
    local text = table.concat(combo, ' ')
    for _, ids in own do if table.concat(ids, ' ') == text then return false end end
    local copy = {}
    for i, id in combo do copy[i] = id end
    table.insert(own, copy)
    Keep(own)
    Rebuild()
    return true
end

function RemoveOwn(i)
    local own = Own()
    if not own[i] then return end
    table.remove(own, i)
    Keep(own)
    Rebuild()
end

function UseOwn(i)
    local ids = Own()[i]
    if not ids then return false end
    combo = {}
    for n, id in ids do combo[n] = id end
    return Send(combo)
end

-- the name of the selection's present priority
function Now()
    local t, name, key = Targeting(), nil, nil
    if not t then return 'Default' end
    for _, u in GetSelectedUnits() or {} do
        local k = t.KeyOf(u)
        if key and k ~= key then return 'Mixed' end
        key = k
        local s = t.State[tostring(u:GetEntityId())]
        name = s and s.name or nil
    end
    if not key or key == 'default' then return 'Default' end
    return name or key
end

-- ---- the menu -------------------------------------------------------------------------------------------------------

local BACK, OVER, ON = 'c0101a20', 'e0304450', 'e02a6a3a'
local head, menu, buttons, open = nil, nil, {}, false

local function Button(parent, x, y, w, text, press)
    local b = Bitmap(parent)
    b.Width:Set(w)
    b.Height:Set(18)
    LayoutHelpers.AtLeftTopIn(b, parent, x, y)
    b:SetSolidColor(BACK)
    b.label = Kit.Text(b, 12, 'ffd8e4ea')
    b.label:SetText(text)
    LayoutHelpers.AtCenterIn(b.label, b)
    b.Paint = function(self) self:SetSolidColor(self.over and OVER or (self.on and ON or BACK)) end
    b.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then self.over = true self:Paint()
        elseif event.Type == 'MouseExit' then self.over = false self:Paint()
        elseif event.Type == 'ButtonPress' or event.Type == 'ButtonDClick' then
            if event.Modifiers.Middle and head.HandleEvent then return head:HandleEvent(event) end
            press(event.Modifiers)
            Refresh()
            return true
        end
        return false
    end
    return b
end

local CW, COLS = 92, 3

local function Fill()
    if not Kit.Dead(menu) then menu:Destroy() end
    buttons = {}
    local own = Own()
    local rows = math.ceil(table.getn(Settings.Presets) / COLS)
    local h = (rows + 2 + table.getn(own)) * 20 + 4
    menu = Bitmap(head)
    menu:SetSolidColor('a0000000')
    menu.Width:Set(COLS * (CW + 2) + 2)
    menu.Height:Set(h)
    menu.Left:Set(function() return math.min(head.Left(), GetFrame(0).Width() - menu.Width()) end)
    menu.Top:Set(function()
        if head.Top() - menu.Height() - 2 >= 0 then return head.Top() - menu.Height() - 2 end
        return head.Bottom() + 2
    end)
    local y = 2
    local function Add(x, w, text, press, id)
        local b = Button(menu, x, y, w, text, press)
        b.id = id
        b.text = text
        table.insert(buttons, b)
        return b
    end
    for i, p in Settings.Presets do
        local col = math.mod(i - 1, COLS)
        local id = p.id
        Add(2 + col * (CW + 2), CW, p.name, function(m) Use(id, m.Shift) end, id)
        if col == COLS - 1 then y = y + 20 end
    end
    if math.mod(table.getn(Settings.Presets), COLS) ~= 0 then y = y + 20 end
    for i, ids in own do
        local n = i
        local _, name = Joined(ids)
        if string.len(name) > 40 then name = string.sub(name, 1, 38) .. '..' end
        Add(2, COLS * (CW + 2) - 24, i .. ': ' .. name, function(m) if m.Right then RemoveOwn(n) else UseOwn(n) end end).own = name
        Add(COLS * (CW + 2) - 20, 20, 'x', function() RemoveOwn(n) end)
        y = y + 20
    end
    Add(2, CW, 'Default', function() Default() end, 'default')
    Add(2 + CW + 2, CW, 'Snipe', function() Snipe() end, 'snipe')
    Add(2 + 2 * (CW + 2), CW, 'Save as own', function() SaveCombo() end, 'save')
    y = y + 20
    local note = Kit.Text(menu, 10, 'ffa8b4ba')
    note:SetText('Shift and click: several, in that order')
    LayoutHelpers.AtLeftTopIn(note, menu, 6, y + 2)
end

function Rebuild() if not Kit.Dead(menu) then Fill() Refresh() end end

local function Create()
    head = Kit.MovablePanel('tpm_place', 660, function()
        return GetFrame(0).Height() - 137 - import('/moho64ui/reforged/buildrows.lua').Higher()
    end, 150, 18, 'Middle')
    head:SetSolidColor(BACK)
    head.label = Kit.Text(head, 12, 'ffd8e4ea')
    LayoutHelpers.AtLeftTopIn(head.label, head, 6, 1)
    head.Width:Set(function() return math.max(110, head.label.Width() + 12) end)
    local Move = head.HandleEvent
    head.HandleEvent = function(self, event)
        if (event.Type == 'ButtonPress' or event.Type == 'ButtonDClick') and event.Modifiers.Left then
            ToggleMenu()
            return true
        end
        return Move(self, event)
    end
end

-- (TODO 214) the menu is open for one selection: it closes when another is made, also when the same units are selected again
-- after nothing was. A unit that only died does not close it (else a fight would shut it under the mouse).
local openFor = {}     -- the units it was opened for, by their id

local function Remember(units)
    openFor = {}
    for _, u in units do openFor[u:GetEntityId()] = u end
end

local function Changed(units)
    local now = {}
    for _, u in units do
        local id = u:GetEntityId()
        if not openFor[id] then return true end
        now[id] = true
    end
    if not units[1] then return true end
    for id, u in openFor do
        if not now[id] and not u:IsDead() then return true end
    end
    return false
end

function ToggleMenu()
    if not Targeting() then return end
    open = not open
    if open then Remember(GetSelectedUnits() or {}) end
    if open and not Kit.Dead(head) then Fill() elseif not Kit.Dead(menu) then menu:Destroy() end
    Refresh()
end

-- (units with a weapon that can be told to attack)
local function CanShoot(units)
    local orders = GetUnitCommandData(units)
    for _, o in orders or {} do if o == 'RULEUCC_Attack' then return true end end
    return false
end

function Refresh()
    local units = GetSelectedUnits() or {}
    if open and Changed(units) then
        open = false
        if not Kit.Dead(menu) then menu:Destroy() end
    end
    if not Opts.On('tpm_panel') or not Kit.Playing() or Kit.Hidden() or not units[1] or not Targeting() or not CanShoot(units) then
        if not Kit.Dead(head) and not head:IsHidden() then head:Hide() end
        return
    end
    if Kit.Dead(head) then Create() end
    if head:IsHidden() then head:Show() end
    if open and Kit.Dead(menu) then Fill() end
    local name = Now()
    local shown = 'Targets: ' .. (string.len(name) > 34 and string.sub(name, 1, 32) .. '..' or name)
    if head.shown ~= shown then head.shown = shown head.label:SetText(shown) end
    if Kit.Dead(menu) then return end
    -- the combination on the buttons is the one the selection has
    local _, mine = Joined(combo)
    if string.sub(mine, 1, 60) ~= name then
        combo = {}
        for part in string.gfind(name .. ' + ', '(.-) %+ ') do
            for _, p in Settings.Presets do if p.name == part then table.insert(combo, p.id) end end
        end
    end
    for _, b in buttons do
        local on, place = false, nil
        for i, id in combo do if id == b.id then on, place = true, i end end
        if b.id == 'default' then on = name == 'Default' elseif b.id == 'snipe' then on = name == 'Snipe'
        elseif b.id == 'save' then b.label:SetColor(combo[2] and 'ffd8e4ea' or 'ff66727a') elseif b.own then on = b.own == name end
        if place and combo[2] then b.label:SetText(place .. ' ' .. b.text) elseif b.label:GetText() ~= b.text then b.label:SetText(b.text) end
        if b.on ~= on then b.on = on b:Paint() end
    end
end

function Head() return head end
function MenuButton(id) for _, b in buttons do if b.id == id then return b end end end

-- (the vault's mod of this menu brings its own: this one stands aside for it)
function Start()
    if not Targeting() or Kit.ActiveMod('target-priority-menu-reforged-1') then return end
    Kit.Every('Target Priority Menu', 0.25, Refresh)
end
