-- Reforged's area assist, the interface's half (ours, 2026-12-19; PR-133 "an assist order cannot be placed on the ground so
-- engineers help everything within its radius"). The simulation's half is /moho64ui/reforged/areaassist_sim.lua.
--
--   In the Assist order mode (the Guard order's button) with engineers selected, press the left button on open ground (no unit
--   under the cursor) and drag outward: a green ring grows from the press. Let go: when the ring's radius is at least
--   MinRadius world units the engineers are told to help everything in the ring (a structure going up, a factory or an engineer
--   at work, a hurt unit to repair: the game's own assist and repair orders, spread over the pieces of work; the simulation's
--   ReforgedAreaAssist), the mode ends as after any order (Shift keeps it and adds the orders behind the engineers' own). A
--   smaller ring is the click alone, the engine's as ever. A press on a unit (or its blip) stays the engine's assist of it.
-- The press comes from our hook of the world view's HandleEvent (ui/data/stock/hook/lua/ui/controls/worldview.lua), as the area
-- attack's does. The ring is the area attack's, in another colour. Not in a Vanilla game.

local AreaAttack = import("/moho64ui/reforged/areaattack.lua")

MinRadius = 4       -- world units: a smaller ring is a click
MaxRadius = 200
RingColor = 'ff4cd964'

-- For the tests: the last area sent
State = { sent = nil }

AreaAssistDragger = Class(AreaAttack.AreaAttackDragger) {
    Color = RingColor,
    Dots = 140,
    DotSize = 5,

    OnRelease = function(self, x, y)
        self:OnMove(x, y)
        local view, shift, ctrl, x0, y0, radius, centre = self.View, self.Shift, self.Ctrl, self.X0, self.Y0, self.Radius, self.Centre
        self:Cleanup()
        self:Destroy()
        if IsDestroyed(view) then return end
        if radius >= MinRadius then
            local args = { X = centre[1], Z = centre[3], Radius = math.min(radius, MaxRadius), Clear = not shift }
            State.sent = args
            SimCallback({ Func = 'ReforgedAreaAssist', Args = args }, true)
            if not shift then import("/lua/ui/game/commandmode.lua").EndCommandMode(true) end
        else
            -- the click itself: the engine's assist on the ground there
            view:LeftClickOrder(x0, y0, shift, ctrl)
        end
    end,
}

local function Ground(view, x, y)
    local at = UnProject(view, { x, y })
    if not at or not at[1] or not at[3] then return nil end
    return at
end

-- an engineer (or the commander) among the units
function HasEngineer(units)
    for _, u in units or {} do
        local ok, is = pcall(function() return u:IsInCategory('ENGINEER') end)
        if ok and is then return true end
    end
    return false
end

--- Called by our world view hook at a left press. Starts the ring in the Assist order mode on open ground in a main view with
--- engineers selected; true then: the press is the ring's, and the engine gives no order for it until the release.
function OnPress(view, event)
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return false end
    if view._cameraName == 'MiniMap' or SessionIsReplay() or view:IsInputLocked() then return false end
    if not view.LeftClickOrder then return false end
    local mode = import("/lua/ui/game/commandmode.lua").GetCommandMode()
    if not (mode and mode[1] == 'order' and mode[2] and mode[2].name == 'RULEUCC_Guard') then return false end
    if not HasEngineer(GetSelectedUnits()) then return false end
    -- (a unit under the cursor, or its blip: the engine's assist of it)
    if GetRolloverInfo() then return false end
    local x, y = event.MouseX, event.MouseY
    if not x or not y then
        local at = GetMouseScreenPos()
        x, y = at[1], at[2]
    end
    local centre = Ground(view, x, y)
    if not centre then return false end
    AreaAssistDragger(view, x, y, centre, event.Modifiers.Shift and true or false, event.Modifiers.Ctrl and true or false)
    return true
end
