-- [supcom-fork] Area reclaim (by request). This program's own, not a hook.
--
--   Reclaim mode (the order button or its key), then press the left button and drag a box, as when selecting
--   units. Let go: the selected engineers hunt in the ground the box covers. Each goes to the reclaimable prop
--   nearest to it (wreck, rock or tree alike), takes it, then goes to the one nearest to where it now stands, and
--   so on until nothing reclaimable is left there, wrecks made there meanwhile too. Only props: never a unit, not
--   an extractor nor any other of anybody's. No limit on the box's size: one order at a time, so half the map is
--   fine. Several engineers share the box and spread over it. Shift: the hunt waits behind the orders queued.
--   Any other order to an engineer, or Stop, ends its hunt. A click without a drag stays the one reclaim order
--   on what is under the cursor, as always.
--   After a box the reclaim mode ends, with Shift too: the mouse is back to selecting (requested: after an area
--   reclaim drag, the mouse goes back to selecting). A click keeps the game's rule: the mode ends, unless
--   Shift is held for more clicks.
--
--   [onekind] (2026-12-27) Alt held as the box begins: only the kind of thing it begins on is taken, trees, rocks, wrecks, or
--   the player's own buildings of that type; the simulation finds out which (SimCallbacks.lua). The box is blue then.
--
--   The press that begins the box is this file's alone: the engine gives no order for it. Before (ui-3), the engine
--   gave its one reclaim at the press, before anyone knew a box would follow: on a unit under the cursor too (an
--   ally's commander, the player's own extractor), and with Shift that order stayed queued before the hunt. On bare
--   ground it gave none, so nothing ended the mode when the box was Shift's. Now a press let go without a drag is a
--   click, and the engine gives that click's order then, as the press would have (moho.UIWorldView:LeftClickOrder).
--
-- FAF 3841 wrote an area reclaim (a line from a first reclaim order) and switched it off; this is our own. The box
-- is this file's (a drag of its own over the world view); the hunt is the simulation's
-- (data/fixes/hook/lua/SimCallbacks.lua, the callback RemasterReclaimArea), so every player's and every replay's
-- simulation does the same. The press comes from our hook of the world view's HandleEvent
-- (ui/data/hook/lua/ui/controls/worldview.lua); Stop's notice from our hook of commandmode.lua.
--
-- The area is the ground under the box: its four corners on the terrain (a box on the screen covers a four-sided
-- patch of ground, wider at the far edge), so what the box shows is what is hunted.

local Bitmap = import("/lua/maui/bitmap.lua").Bitmap
local Dragger = import("/lua/maui/dragger.lua").Dragger

-- (PR-52) a box narrower and lower than this is a click. A hand clicking small things quickly (own generators piled up) moves the mouse
-- a few pixels between press and release: with 6 that was a box, the click gave no order and the mode ended (with Shift too).
MinimumPixels = 12
-- (fix-ui3, TODO 30 "click click bug", sheet No. 122: every click turned into a box that found nothing to hunt ("Area reclaim: nothing
-- to reclaim there") and ended the mode: the mouse then showed Assist over the player's own buildings. A hand moves more than 12 pixels
-- between press and release on a large screen, and a press on a unit is meant for that unit.) The least a box is, in pixels: the screen's
-- height over 60 (18 at 1080, 24 at 1440, 36 at 2160) but never below MinimumPixels; three times as much when the press began on a unit
-- (a click on a building or a wreck is a click; a box starting over a unit needs a deliberate drag).
ScreenDivisor = 60
OnUnitFactor = 3
-- (TODO 214, a player's video: the reclaim button, Shift held, wrecks clicked one after the other) A wreck, a rock or a tree is no unit, so
-- a press on one had only the small limit: 18 pixels of movement on it at 1080 made a box, and so did a click that missed by a little.
-- The box ended the mode, and the clicks after it selected instead of reclaiming. Now a press on (or as near as the engine's click takes it,
-- ClickReach pixels) something to reclaim has the units' limit; and with Shift held a box under that limit with nothing in it is a click.
-- With Alt held (one kind only, begun on the thing itself) all stays as it was, and so with the camera far out, where a few pixels are
-- much ground and hold many wrecks: the larger limit counts while it is at most ClickGround map units.
ClickReach = 14
ClickGround = 8
-- (TODO 239, a player's video: Shift held, wrecks clicked quickly one after the other) A press that misses the wreck while the hand is on its
-- way already is a small box WITH the wreck in it: the hunt was given, and the mode ended in the middle of the clicks. With Shift held a box
-- narrower and lower than this many times the units' limit (108 pixels at 1080) keeps the mode, as a click does; it ends when Shift is let go.
-- A larger box ends it, Shift or not, as the user asked.
SlipFactor = 2
EdgeColor = 'ff9cf06a'
FillColor = '229cf06a'
OneKindEdge, OneKindFill = 'ff6ac8f0', '226ac8f0'

-- For the tests: the drag's state, the last area sent, and whether the box is on the screen.
State = { dragging = false, sent = nil, shown = false, minimum = MinimumPixels }

--- The least movement that makes a box, for a press that began on a unit or not.
function Minimum(view, onUnit)
    local height = 0
    pcall(function() height = view.Height() end)
    if not height or height < 100 then pcall(function() height = GetFrame(0).Height() end) end
    local least = math.max(MinimumPixels, math.floor((height or 0) / ScreenDivisor + 0.5))
    if onUnit then least = least * OnUnitFactor end
    return least
end

local function GroundAt(view, x, y)
    local at = UnProject(view, { x, y })
    if at and at[1] and at[3] then return at[1], at[3] end
end

--- Whether so many pixels at a place on the screen are at most ClickGround map units.
local function CloseBy(view, x, y, pixels)
    local close = false
    pcall(function()
        local ax, az = GroundAt(view, x, y)
        local bx, bz = GroundAt(view, x + pixels, y)
        if ax and bx then close = (bx - ax) * (bx - ax) + (bz - az) * (bz - az) <= ClickGround * ClickGround end
    end)
    return close
end

--- Whether the selection could reclaim a wreck, a rock or a tree within so many pixels of a place on the screen.
local function ReclaimableNear(view, x, y, pixels)
    local found = false
    pcall(function()
        local ax, az = GroundAt(view, x, y)
        local bx, bz = GroundAt(view, x + pixels, y)
        if ax and bx then
            local reach = math.sqrt((bx - ax) * (bx - ax) + (bz - az) * (bz - az))
            found = moho64ui_CanReclaimAt(ax, az, math.max(1, reach)) and true or false   -- (at least 1, as the engine's click)
        end
    end)
    return found
end

local function Pixels(v) return math.floor(v + 0.5) end

AreaReclaimDragger = Class(Dragger) {
    __init = function(self, view, x, y, shift, ctrl, onUnit, only)
        Dragger.__init(self)
        self.View = view
        self.Min = Minimum(view, onUnit)
        self.Sure = Minimum(view, true)   -- (TODO 214) from here on it is a box, whatever is in it
        State.minimum = self.Min
        self.X0, self.Y0 = x, y
        self.X1, self.Y1 = x, y
        self.Shift = shift
        self.Ctrl = ctrl
        self.Only = only   -- [onekind] the ground under the press ({ x, z }), with Alt held
        self.Parts = false
        State.dragging = true
        PostDragger(view:GetRootFrame(), 'LBUTTON', self)
    end,

    Big = function(self)
        return math.abs(self.X1 - self.X0) >= self.Min or math.abs(self.Y1 - self.Y0) >= self.Min
    end,

    -- the box: a light fill and four edges, over the world view, letting the mouse through
    Draw = function(self)
        if not self:Big() then
            self:Hide()
            return
        end
        if not self.Parts then
            local function part(color)
                local b = Bitmap(self.View)
                b:SetSolidColor(color)
                b:DisableHitTest()
                return b
            end
            local fill, edge = self.Only and OneKindFill or FillColor, self.Only and OneKindEdge or EdgeColor
            self.Parts = { fill = part(fill), top = part(edge), bottom = part(edge), left = part(edge), right = part(edge) }
        end
        local l, r = math.min(self.X0, self.X1), math.max(self.X0, self.X1)
        local t, b = math.min(self.Y0, self.Y1), math.max(self.Y0, self.Y1)
        local function place(c, x0, y0, x1, y1)
            c.Left:Set(Pixels(x0)); c.Top:Set(Pixels(y0)); c.Right:Set(Pixels(x1)); c.Bottom:Set(Pixels(y1))
            c:Show()
        end
        local P = self.Parts
        State.box = { l, t, r, b }
        State.shown = true
        place(P.fill, l, t, r, b)
        place(P.top, l, t, r, t + 1)
        place(P.bottom, l, b - 1, r, b)
        place(P.left, l, t, l + 1, b)
        place(P.right, r - 1, t, r, b)
    end,

    Hide = function(self)
        if self.Parts then
            for _, c in self.Parts do c:Hide() end
        end
    end,

    OnMove = function(self, x, y)
        self.X1, self.Y1 = x, y
        self:Draw()
    end,

    -- the box's bitmaps away. Called before Destroy: the engine's dragger Destroy frees the object and runs no
    -- OnDestroy, and the original game's Dragger class adds none (FAF's did), so on the original's scripts the box
    -- stayed on the screen for good (reported: a large highlighted square stayed on the screen)
    Cleanup = function(self)
        if self.Parts then
            for _, c in self.Parts do
                if not IsDestroyed(c) then c:Destroy() end
            end
            self.Parts = false
        end
        State.dragging = false
        State.shown = false
    end,

    OnRelease = function(self, x, y)
        self.X1, self.Y1 = x, y
        local big = self:Big()
        if big and self.Shift and not self.Only then  -- (TODO 214) a click that missed, the hand moving: no box, and the mode stays
            local w, h = math.abs(self.X1 - self.X0), math.abs(self.Y1 - self.Y0)
            if w < self.Sure and h < self.Sure
                and not ReclaimableNear(self.View, (self.X0 + self.X1) / 2, (self.Y0 + self.Y1) / 2, math.sqrt(w * w + h * h) / 2) then
                big = false
            end
        end
        local slip = self.Shift and not self.Only  -- (TODO 239)
            and math.abs(self.X1 - self.X0) < self.Sure * SlipFactor and math.abs(self.Y1 - self.Y0) < self.Sure * SlipFactor
        local view, shift, ctrl = self.View, self.Shift, self.Ctrl
        local x0, y0, only = self.X0, self.Y0, self.Only
        local l, r = math.min(self.X0, self.X1), math.max(self.X0, self.X1)
        local t, b = math.min(self.Y0, self.Y1), math.max(self.Y0, self.Y1)
        self:Cleanup()
        self:Destroy()
        if big then
            Send(view, { { l, t }, { r, t }, { r, b }, { l, b } }, shift, only)
            -- back to selecting, Shift or not, unless it was a slip of the hand with Shift (the mode may have ended already: no harm)
            local cm = import("/lua/ui/game/commandmode.lua")
            if slip then cm.ReforgedKeepWithShift() else cm.EndCommandMode(true) end
        elseif not IsDestroyed(view) then
            -- a click: the engine's one order there, as at a press (it ends the mode, or keeps it with Shift)
            view:LeftClickOrder(x0, y0, shift, ctrl)
        end
    end,

    OnCancel = function(self)
        self:Cleanup()
        self:Destroy()
    end,

    -- (FAF's Dragger runs OnDestroy at Destroy; ours is the same cleanup, and it calls the class's own only where one
    -- exists: the original's has none, and calling it was an error)
    OnDestroy = function(self)
        self:Cleanup()
        if Dragger.OnDestroy then Dragger.OnDestroy(self) end
    end,
}

--- The box's corners on the ground, then the hunt for the selected units (the simulation's).
function Send(view, corners, shift, only)
    local quad = {}
    for _, c in corners do
        local at = UnProject(view, { c[1], c[2] })
        if not at or not at[1] or not at[3] then
            print("Area reclaim: the box must lie on the ground")
            return
        end
        table.insert(quad, { at[1], at[3] })
    end
    local args = { Corners = quad, Clear = not shift, Only = only }
    State.sent = args
    SimCallback({ Func = 'RemasterReclaimArea', Args = args }, true)
end

--- Called by our world view hook at a left press. Starts the box when the reclaim mode is on, the view is a main one
--- (not the minimap), and units are selected; true then: the press is the box's, and the engine gives no order for it.
--- (An engine without LeftClickOrder, before ui-4: no box, the press stays the engine's.)
function OnPress(view, event)
    if view._cameraName == 'MiniMap' or SessionIsReplay() or view:IsInputLocked() then return false end
    if not view.LeftClickOrder then return false end
    local mode = import("/lua/ui/game/commandmode.lua").GetCommandMode()
    if not (mode and mode[1] == 'order' and mode[2] and mode[2].name == 'RULEUCC_Reclaim') then return false end
    local selection = GetSelectedUnits()
    if not selection or table.getn(selection) == 0 then return false end
    local x, y = event.MouseX, event.MouseY
    if not x or not y then
        local at = GetMouseScreenPos()
        x, y = at[1], at[2]
    end
    local onUnit = false
    pcall(function() onUnit = GetRolloverInfo() and true or false end)  -- (a unit under the cursor, or its blip)
    local only = nil
    if event.Modifiers.Alt then  -- [onekind] (taken now: the camera may move while the box is drawn)
        local at = UnProject(view, { x, y })
        if at and at[1] and at[3] then only = { at[1], at[3] } end
    end
    if not onUnit and not only and CloseBy(view, x, y, Minimum(view, true)) then onUnit = ReclaimableNear(view, x, y, ClickReach) end  -- (TODO 214)
    AreaReclaimDragger(view, x, y, event.Modifiers.Shift and true or false, event.Modifiers.Ctrl and true or false, onUnit, only)
    return true
end
