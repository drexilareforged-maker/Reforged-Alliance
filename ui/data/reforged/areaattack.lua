-- Reforged's area attack, the interface's half (ours, 2026-12-11; built only from the
-- clean-room notes sim-p1.md F-sim-018). The simulation's half is
-- /moho64ui/reforged/areaattack_sim.lua.
--
--   In the Attack order mode, press the left button on open ground (no unit under the cursor) and drag outward: a red
--   ring grows from the press. Let go: the click itself is the ordinary attack on the ground there (the engine's,
--   moho.UIWorldView:LeftClickOrder, with Shift as always), and when the ring's radius is at least MinRadius world
--   units the selected units also get attack orders spread evenly over the disc, every unit at every point (the
--   simulation's ReforgedAreaAttack, which takes the disc's middle from the first unit's last order). A smaller ring
--   is the click alone. A press on a unit (or its blip) stays the engine's attack on it.
-- The press comes from our hook of the world view's HandleEvent (ui/data/stock/hook/lua/ui/controls/worldview.lua).
-- Not in a Vanilla game.

local Bitmap = import("/lua/maui/bitmap.lua").Bitmap
local Dragger = import("/lua/maui/dragger.lua").Dragger

MinRadius = 4       -- world units: a smaller ring is a click
MaxRadius = 200
Dots = 48           -- the ring: dots on the ground's circle
DotColor = 'ffe8262a'
DotSize = 3

-- For the tests: the drag's state, the last area sent, whether the ring is on the screen
State = { dragging = false, sent = nil, shown = false, radius = 0 }

local function Ground(view, x, y)
    local at = UnProject(view, { x, y })
    if not at or not at[1] or not at[3] then return nil end
    return at
end

AreaAttackDragger = Class(Dragger) {
    __init = function(self, view, x, y, centre, shift, ctrl)
        Dragger.__init(self)
        self.View = view
        self.X0, self.Y0 = x, y
        self.Centre = centre
        self.Radius = 0
        self.Shift, self.Ctrl = shift, ctrl
        self.Parts = false
        State.dragging, State.radius = true, 0
        PostDragger(view:GetRootFrame(), 'LBUTTON', self)
    end,

    -- the ring: dots on the circle of the ground around the middle (at the middle's height), over the world view,
    -- letting the mouse through
    Draw = function(self)
        if self.Radius < MinRadius then
            self:Hide()
            return
        end
        if not self.Parts then
            self.Parts = {}
            for i = 1, (self.Dots or Dots) do
                local b = Bitmap(self.View)
                b:SetSolidColor(self.Color or DotColor)
                b:DisableHitTest()
                self.Parts[i] = b
            end
        end
        local c, r = self.Centre, self.Radius
        for i, b in self.Parts do
            local a = 2 * math.pi * i / (self.Dots or Dots)
            local s = self.View:Project({ c[1] + r * math.cos(a), c[2], c[3] + r * math.sin(a) })
            local x, y = math.floor(s.x + 0.5), math.floor(s.y + 0.5)
            b.Left:Set(self.View.Left() + x - math.floor((self.DotSize or DotSize) / 2))
            b.Top:Set(self.View.Top() + y - math.floor((self.DotSize or DotSize) / 2))
            b.Width:Set(self.DotSize or DotSize)
            b.Height:Set(self.DotSize or DotSize)
            b:Show()
        end
        State.shown = true
    end,

    Hide = function(self)
        if self.Parts then
            for _, b in self.Parts do b:Hide() end
        end
        State.shown = false
    end,

    OnMove = function(self, x, y)
        local at = Ground(self.View, x, y)
        if at then
            local dx, dz = at[1] - self.Centre[1], at[3] - self.Centre[3]
            self.Radius = math.min(math.sqrt(dx * dx + dz * dz), MaxRadius)
            State.radius = self.Radius
        end
        self:Draw()
    end,

    -- (before Destroy: the engine's dragger Destroy runs no OnDestroy, nor does the original game's Dragger class)
    Cleanup = function(self)
        if self.Parts then
            for _, b in self.Parts do
                if not IsDestroyed(b) then b:Destroy() end
            end
            self.Parts = false
        end
        State.dragging = false
        State.shown = false
    end,

    OnRelease = function(self, x, y)
        self:OnMove(x, y)
        local view, shift, ctrl, x0, y0, radius = self.View, self.Shift, self.Ctrl, self.X0, self.Y0, self.Radius
        self:Cleanup()
        self:Destroy()
        if IsDestroyed(view) then return end
        -- the click itself: the engine's attack on the ground there (it ends the mode, or keeps it with Shift)
        view:LeftClickOrder(x0, y0, shift, ctrl)
        if radius >= MinRadius then
            local args = { Radius = radius }
            State.sent = args
            SimCallback({ Func = 'ReforgedAreaAttack', Args = args }, true)
        end
    end,

    OnCancel = function(self)
        self:Cleanup()
        self:Destroy()
    end,

    OnDestroy = function(self)
        self:Cleanup()
        if Dragger.OnDestroy then Dragger.OnDestroy(self) end
    end,
}

--- Called by our world view hook at a left press. Starts the ring in the Attack order mode on open ground in a main
--- view with units selected; true then: the press is the ring's, and the engine gives no order for it until the release.
function OnPress(view, event)
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return false end
    if view._cameraName == 'MiniMap' or SessionIsReplay() or view:IsInputLocked() then return false end
    if not view.LeftClickOrder then return false end
    local mode = import("/lua/ui/game/commandmode.lua").GetCommandMode()
    if not (mode and mode[1] == 'order' and mode[2] and mode[2].name == 'RULEUCC_Attack') then return false end
    local selection = GetSelectedUnits()
    if not selection or not selection[1] then return false end
    -- (a unit under the cursor, or its blip: the engine's attack on it. A blip's rollover has no entity id.)
    if GetRolloverInfo() then return false end
    local x, y = event.MouseX, event.MouseY
    if not x or not y then
        local at = GetMouseScreenPos()
        x, y = at[1], at[2]
    end
    local centre = Ground(view, x, y)
    if not centre then return false end
    AreaAttackDragger(view, x, y, centre, event.Modifiers.Shift and true or false, event.Modifiers.Ctrl and true or false)
    return true
end
