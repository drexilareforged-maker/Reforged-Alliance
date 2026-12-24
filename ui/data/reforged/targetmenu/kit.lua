-- kit.lua: small helpers shared by our interface mods. Every mod carries its own copy, so no mod needs another.
-- Copyright (c) 2026 Reforged Alliance. MIT licence (see LICENSE).
-- Only the game's own functions are used; nothing here reaches the simulation.

local Prefs = import('/lua/user/prefs.lua')
local UIUtil = import('/lua/ui/uiutil.lua')
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Group = import('/lua/maui/group.lua').Group
local Dragger = import('/lua/maui/dragger.lua').Dragger

local function GameMain() return import('/lua/ui/game/gamemain.lua') end

-- True in Reforged mode, false in Vanilla mode (or where the game has no modes).
function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

-- True where the player commands an army: not in a replay, not as an observer.
function Playing()
    return not SessionIsReplay() and GetFocusArmy() >= 1
end

function Hidden()
    return GameMain().gameUIHidden and true or false
end

function ActiveMod(uid)
    for _, m in rawget(_G, '__active_mods') or {} do
        if m.uid == uid then return true end
    end
    return false
end

function Dead(control)
    return not control or IsDestroyed(control)
end

function Report(name, why)
    WARN(name .. ': ' .. tostring(why))
end

-- ---- units ----------------------------------------------------------------------------------------------------------

-- Runs f with the selection's listener put aside, and the selection put back after: panels, sounds and other mods
-- hear nothing of it.
function Quietly(f)
    local gm = GameMain()
    local before = GetSelectedUnits()
    local listener = gm.OnSelectionChanged
    gm.OnSelectionChanged = function() end
    local ok, result = pcall(f)
    pcall(SelectUnits, before)
    gm.OnSelectionChanged = listener
    if not ok then Report('selection kit', result) return nil end
    return result
end

-- The player's own units of a category expression (a comma is "or", a space "and"), without touching the selection.
function UnitsOf(expr, onScreen)
    if GetFocusArmy() < 1 then return {} end
    return Quietly(function()
        UISelectionByCategory(expr, false, onScreen and true or false, false, false)
        return GetSelectedUnits() or {}
    end) or {}
end

-- ---- time -----------------------------------------------------------------------------------------------------------

-- Calls f about every `seconds` while the game runs. An error is told once and does not end it.
function Every(name, seconds, f)
    ForkThread(function()
        local told = false
        while true do
            WaitSeconds(type(seconds) == 'function' and seconds() or seconds)
            local ok, why = pcall(f)
            if not ok and not told then told = true Report(name, why) end
        end
    end)
end

-- ---- marks over units -----------------------------------------------------------------------------------------------

-- A layer over the world view. `layer:Mark(id)` gives (or makes) the mark of a unit; marks not touched since `Begin`
-- are taken away by `End`. Every frame each mark follows its unit.
MarkLayer = Class(Group) {
    __init = function(self, view, name)
        Group.__init(self, view, name)
        self.view = view
        self.marks = {}
        self.round = 0
        self.Left:Set(view.Left)
        self.Top:Set(view.Top)
        self.Right:Set(view.Right)
        self.Bottom:Set(view.Bottom)
        self:DisableHitTest()
        self:SetNeedsFrameUpdate(true)
    end,

    Begin = function(self) self.round = self.round + 1 end,

    Mark = function(self, unit, make)
        local id = unit:GetEntityId()
        local m = self.marks[id]
        if not m or IsDestroyed(m) then
            m = make(self, unit)
            m:DisableHitTest(true)
            m.Left:Set(-100)
            m.Top:Set(-100)
            m.unit = unit
            self.marks[id] = m
        end
        m.round = self.round
        return m
    end,

    End = function(self)
        for id, m in self.marks do
            if m.round ~= self.round then
                if not IsDestroyed(m) then m:Destroy() end
                self.marks[id] = nil
            end
        end
    end,

    Clear = function(self) self:Begin() self:End() end,

    Count = function(self)
        local n = 0
        for _ in self.marks do n = n + 1 end
        return n
    end,

    OnFrame = function(self, delta)
        local view = self.view
        local l, t, r, b = view.Left(), view.Top(), view.Right(), view.Bottom()
        local hidden = GameMain().gameUIHidden
        for id, m in self.marks do
            local u = m.unit
            if u:IsDead() then
                m:Destroy()
                self.marks[id] = nil
            else
                local at = view:Project(u:GetPosition())
                local x, y = l + at.x, t + at.y
                if hidden or x < l or x > r or y < t or y > b then
                    if not m.away then m.away = true m:Hide() end
                else
                    if m.away then m.away = false m:Show() end
                    m.Left:Set(math.floor(x + (m.dx or 0) + 0.5))
                    m.Top:Set(math.floor(y + (m.dy or 0) + 0.5))
                end
            end
        end
    end,
}

local layers = {}
-- The layer of this name on the main world view (made again when the view was).
function Layer(name)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    if not view or IsDestroyed(view) then return nil end
    local have = layers[name]
    if have and not IsDestroyed(have) and have.view == view then return have end
    if have and not IsDestroyed(have) then have:Destroy() end
    layers[name] = MarkLayer(view, name)
    return layers[name]
end

function DropLayer(name)
    if layers[name] and not IsDestroyed(layers[name]) then layers[name]:Destroy() end
    layers[name] = nil
end

-- ---- a small panel the player can move -----------------------------------------------------------------------------

function Text(parent, size, color, font)
    local t = UIUtil.CreateText(parent, '', size, font or UIUtil.bodyFont)
    t:SetColor(color or 'ffffffff')
    t:SetDropShadow(true)
    t:DisableHitTest()
    return t
end

-- x, y: numbers, or functions that give them. `button`: the mouse button that moves the panel ('Left' or 'Middle'). The place is kept in the profile under `key`
-- and never leaves the window, also when the window is made smaller.
MovablePanel = Class(Bitmap) {
    __init = function(self, key, x, y, w, h, button)
        Bitmap.__init(self, GetFrame(0))
        self.key, self.button = key, button or 'Middle'
        self:SetSolidColor('b0000000')
        self.Width:Set(w)
        self.Height:Set(h)
        self.Depth:Set(function() return GetFrame(0).Depth() + 60 end)
        local kept = Prefs.GetFromCurrentProfile(key)
        if type(kept) == 'table' and type(kept.x) == 'number' and type(kept.y) == 'number' then x, y = kept.x, kept.y end
        self:Place(x, y)
    end,

    Place = function(self, x, y)
        self.px, self.py = x, y
        local frame = GetFrame(0)
        local function X() return type(x) == 'function' and x() or x end
        local function Y() return type(y) == 'function' and y() or y end
        self.Left:Set(function() return math.max(0, math.min(X(), frame.Width() - self.Width())) end)
        self.Top:Set(function() return math.max(0, math.min(Y(), frame.Height() - self.Height())) end)
    end,

    HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers[self.button] then
            local dx, dy = event.MouseX - self.Left(), event.MouseY - self.Top()
            local drag = Dragger()
            drag.OnMove = function(d, x, y) self:Place(x - dx, y - dy) end
            drag.OnRelease = function(d)
                Prefs.SetToCurrentProfile(self.key, { x = self.Left(), y = self.Top() })
                d:Destroy()
            end
            drag.OnCancel = function(d) d:Destroy() end
            PostDragger(self:GetRootFrame(), event.KeyCode, drag)
            return true
        end
        return false
    end,
}

-- An invisible group over a control, to hold others.
function Holder(control)
    local g = Group(control)
    g.Left:Set(control.Left)
    g.Top:Set(control.Top)
    g.Right:Set(control.Right)
    g.Bottom:Set(control.Bottom)
    g:DisableHitTest()
    return g
end
