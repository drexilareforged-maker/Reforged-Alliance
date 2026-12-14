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
EdgeColor = 'ff9cf06a'
FillColor = '229cf06a'

-- For the tests: the drag's state, the last area sent, and whether the box is on the screen.
State = { dragging = false, sent = nil, shown = false }

local function Pixels(v) return math.floor(v + 0.5) end

AreaReclaimDragger = Class(Dragger) {
    __init = function(self, view, x, y, shift, ctrl)
        Dragger.__init(self)
        self.View = view
        self.X0, self.Y0 = x, y
        self.X1, self.Y1 = x, y
        self.Shift = shift
        self.Ctrl = ctrl
        self.Parts = false
        State.dragging = true
        PostDragger(view:GetRootFrame(), 'LBUTTON', self)
    end,

    Big = function(self)
        return math.abs(self.X1 - self.X0) >= MinimumPixels or math.abs(self.Y1 - self.Y0) >= MinimumPixels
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
            self.Parts = { fill = part(FillColor), top = part(EdgeColor), bottom = part(EdgeColor),
                left = part(EdgeColor), right = part(EdgeColor) }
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
        local view, shift, ctrl = self.View, self.Shift, self.Ctrl
        local x0, y0 = self.X0, self.Y0
        local l, r = math.min(self.X0, self.X1), math.max(self.X0, self.X1)
        local t, b = math.min(self.Y0, self.Y1), math.max(self.Y0, self.Y1)
        self:Cleanup()
        self:Destroy()
        if big then
            Send(view, { { l, t }, { r, t }, { r, b }, { l, b } }, shift)
            -- back to selecting, Shift or not (the mode may have ended already: no harm)
            import("/lua/ui/game/commandmode.lua").EndCommandMode(true)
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
function Send(view, corners, shift)
    local quad = {}
    for _, c in corners do
        local at = UnProject(view, { c[1], c[2] })
        if not at or not at[1] or not at[3] then
            print("Area reclaim: the box must lie on the ground")
            return
        end
        table.insert(quad, { at[1], at[3] })
    end
    local args = { Corners = quad, Clear = not shift }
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
    AreaReclaimDragger(view, x, y, event.Modifiers.Shift and true or false, event.Modifiers.Ctrl and true or false)
    return true
end
