-- Reforged's map painting (ours, 2026-12-01; the QoL list's "Map painting": draw on the map, seen by allies and kept in
-- the replay). The interface's half; the simulation's is our hook of /lua/SimCallbacks.lua (ReforgedPaint), which only
-- passes each stroke on, with its painter's army, in Sync.ReforgedPaint; our hook of /lua/UserSync.lua hands those to
-- Received here. The engine draws the strokes as lines on the ground (moho64ui_SetPaint, ui/maui/worldview.cpp).
--
-- Hold Ctrl and Alt and drag with the right mouse button over the map: a stroke, in the army's colour. Let go: it goes
-- to the game's orders, so every player's game shows it at the same moment, to the painter's allies (and observers),
-- and a replay shows it when it was drawn. Ctrl, Alt and a right click without a drag wipes the painter's own strokes.
-- A stroke fades out after a minute. The Options' "Map Painting" turns it off: nothing is drawn or shown.
-- (Ctrl, Alt and the right button together give no order of the engine's: Alt alone with the right button is an
-- attack-move, Ctrl alone a move without formation.)
local Dragger = import('/lua/maui/dragger.lua').Dragger

Lifetime = 60          -- seconds a stroke stays
FadeSeconds = 10       -- its last seconds, fading out
StepPixels = 6         -- a point of the stroke each time the mouse has moved this far
MaxPoints = 400        -- (the simulation's limit too)
Width = 3              -- pixels

-- for the tests: the strokes shown, the last one sent, whether a stroke is being drawn
State = { strokes = {}, sent = nil, drawing = false }

local strokes = State.strokes   -- { army, color, points, born }
local local_ = nil              -- the stroke being drawn: { points, color }
local ticking = false

local function On()
    local v = import('/lua/user/prefs.lua').GetOption('reforged_map_paint')
    return v == nil or v == 1 or v == true
end

local function ArmyColor(army)
    local armies = GetArmiesTable().armiesTable
    local c = armies and armies[army] and armies[army].color
    if type(c) ~= 'string' then return 'ffffffff' end
    if string.len(c) == 6 then c = 'ff' .. c end
    return c
end

local function Visible(army)
    local focus = GetFocusArmy()
    if focus == -1 or army == focus then return true end
    return IsAlly(focus, army) and true or false
end

-- the colour with its alpha scaled (0..1)
local function Faded(color, share)
    local a = tonumber(string.sub(color, 1, 2), 16) or 255
    return string.format('%02x', math.floor(a * share)) .. string.sub(color, 3)
end

local function Show()
    local list = {}
    local now = CurrentTime()
    for _, s in strokes do
        local left = Lifetime - (now - s.born)
        local share = left < FadeSeconds and math.max(0, left / FadeSeconds) or 1
        table.insert(list, { color = Faded(s.color, share), width = Width, points = s.points })
    end
    if local_ and table.getn(local_.points) >= 6 then
        table.insert(list, { color = local_.color, width = Width, points = local_.points })
    end
    if moho64ui_SetPaint then moho64ui_SetPaint(list) end
end

-- (while there are strokes: the old ones go, the last seconds fade)
local function Tick()
    if ticking then return end
    ticking = true
    ForkThread(function()
        while strokes[1] or local_ do
            local now = CurrentTime()
            for i = table.getn(strokes), 1, -1 do
                if now - strokes[i].born > Lifetime then table.remove(strokes, i) end
            end
            Show()
            WaitSeconds(0.25)
        end
        Show()
        ticking = false
    end)
end

-- Sync.ReforgedPaint of a beat: { army, points, color, tick } or { army, clear = true }
function Received(list)
    if type(list) ~= 'table' then return end
    local changed = false
    for _, p in list do
        if p.clear then
            for i = table.getn(strokes), 1, -1 do
                if strokes[i].army == p.army then table.remove(strokes, i) end
            end
            changed = true
        elseif type(p.points) == 'table' and On() and Visible(p.army) then
            table.insert(strokes, { army = p.army, color = ArmyColor(p.army), points = p.points, born = CurrentTime() })
            changed = true
        end
    end
    if changed then
        Show()
        Tick()
    end
end

local function Send(data)
    State.sent = data
    SimCallback({ Func = 'ReforgedPaint', Args = data }, false)
end

local function Round(v) return math.floor(v * 10 + 0.5) / 10 end

local function AddPoint(view)
    local at = GetMouseWorldPos()
    if not at or not at[1] then return end
    local p = local_.points
    local n = table.getn(p)
    if n >= MaxPoints * 3 then return end
    -- (a little above the ground, so the line is not hidden in it)
    table.insert(p, Round(at[1])); table.insert(p, Round(at[2] + 0.3)); table.insert(p, Round(at[3]))
end

PaintDragger = Class(Dragger) {
    __init = function(self, view, x, y)
        Dragger.__init(self)
        self.View = view
        self.X, self.Y = x, y
        self.Moved = false
        local_ = { points = {}, color = ArmyColor(GetFocusArmy()) }
        State.drawing = true
        AddPoint(view)
        PostDragger(view:GetRootFrame(), 'RBUTTON', self)
    end,

    OnMove = function(self, x, y)
        if math.abs(x - self.X) + math.abs(y - self.Y) < StepPixels then return end
        self.X, self.Y = x, y
        self.Moved = true
        AddPoint(self.View)
        Show()
        Tick()
    end,

    OnRelease = function(self, x, y)
        local stroke = local_
        local_ = nil
        State.drawing = false
        if self.Moved and stroke and table.getn(stroke.points) >= 6 then
            Send({ Points = stroke.points, Color = 1 })
        elseif not self.Moved then
            Send({ Clear = true })
        end
        Show()
        self:Destroy()
    end,

    OnCancel = function(self)
        local_ = nil
        State.drawing = false
        Show()
        self:Destroy()
    end,
}

-- A right press in a world view (our hook of /lua/ui/controls/worldview.lua): with Ctrl and Alt held, a stroke begins
-- and the press is taken.
function OnPress(view, event)
    local m = event.Modifiers or {}
    if not (m.Right and m.Ctrl and m.Alt) then return false end
    if not On() or SessionIsReplay() or GetFocusArmy() == -1 or view:IsInputLocked() then return false end
    if view._cameraName == 'MiniMap' then return false end
    PaintDragger(view, event.MouseX or 0, event.MouseY or 0)
    return true
end

-- (a new game: nothing painted)
function Reset()
    for i = table.getn(strokes), 1, -1 do table.remove(strokes, i) end
    local_ = nil
    Show()
end
