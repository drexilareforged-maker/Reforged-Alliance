-- [supcom-fork] Area reclaim's press (this file is a hook: the program reads it after the game's
-- /lua/ui/controls/worldview.lua, which stays as it is). A left press in a world view hands itself to
-- /moho64ui/lua/areareclaim.lua first, which starts its drag only in the reclaim mode. Then the view's own handler
-- runs as before. When the drag started, the press is taken: the engine gives no order for it (before, it gave its one
-- reclaim at the press, on a unit under the cursor too), and the drag decides at the release: a box is the area's
-- hunt, a click without a drag the engine's one order there (moho.UIWorldView:LeftClickOrder, ui/maui/worldview.cpp).
-- Outside the reclaim mode the engine goes on with the press as always.
do
    local WorldViewHandleEvent = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        local took = false
        -- (PR-52: a double click's second press is a press here too: the engine would give the first click's order again,
        -- on the first target, and the click on the next one would be lost)
        if (event.Type == 'ButtonPress' or event.Type == 'ButtonDClick') and event.Modifiers.Left then
            local ok, err = pcall(function()
                if import('/moho64ui/reforged/mode.lua').Vanilla() then return end  -- (a Vanilla game: /moho64ui/reforged/mode.lua)
                took = import("/moho64ui/lua/areareclaim.lua").OnPress(self, event) and true or false
            end)
            if not ok then WARN("area reclaim: " .. tostring(err)) end
        end
        local handled = WorldViewHandleEvent(self, event)
        return took or handled
    end
end

-- [ui3] (ours, 2026-12-11; ui.md F-ui-083 and F-ui-084) The rings under the cursor and the overcharge cursor, in a Reforged
-- game (/moho64ui/reforged/cursorrings.lua; a Vanilla game keeps the game's own): the attack ring and the nuke ring of
-- the game's DecalFunctions take the sizes of the selected units' weapons, a second ring for the nuke's inner radius, a
-- ring for the tactical missile launch and the overcharge, an attack ring at all times when the option says so, and
-- the overcharge cursor tells whether the shot kills what is under it.
do
    local function Lazy(name)
        local original = DecalFunctions[name]
        DecalFunctions[name] = function()
            local ok, invalid, texture, scale = pcall(function()
                local rings = import('/moho64ui/reforged/cursorrings.lua')
                return rings[name == 'RULEUCC_Nuke' and 'NukeDecal' or 'AttackDecal'](original)
            end)
            if ok then return invalid, texture, scale end
            WARN("cursor rings: " .. tostring(invalid))
            return original()
        end
    end
    Lazy('RULEUCC_Attack')
    Lazy('RULEUCC_Nuke')

    local OnUpdateCursorBeforeRings = WorldView.OnUpdateCursor
    WorldView.OnUpdateCursor = function(self)
        if self.ReforgedShown then pcall(function() import('/moho64ui/reforged/cursorrings.lua').Restore(self) end) end
        OnUpdateCursorBeforeRings(self)
        local ok, err = pcall(function() import('/moho64ui/reforged/cursorrings.lua').Update(self) end)
        if not ok then WARN("cursor rings: " .. tostring(err)) end
    end

    local HandleEventBeforeRings = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'MouseExit' and self.ReforgedRings then
            pcall(function() import('/moho64ui/reforged/cursorrings.lua').DestroyRings(self) end)
        end
        return HandleEventBeforeRings(self, event)
    end

    local OnDestroyBeforeRings = WorldView.OnDestroy
    WorldView.OnDestroy = function(self)
        if self.ReforgedRings then
            pcall(function() import('/moho64ui/reforged/cursorrings.lua').DestroyRings(self) end)
        end
        return OnDestroyBeforeRings(self)
    end
end

-- [supcom-fork] Map painting's press (ours, 2026-12-01; widened [U7] 2026-12-11): a right press goes to
-- /moho64ui/reforged/paint.lua first, which starts a stroke (or wipes strokes) and takes the press (the engine then gives
-- no order for it) when it is the painting's: Ctrl and Alt held, or no unit selected and no order being given. Every
-- other press goes on as before.
do
    local HandleEventBeforePaint = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers.Right then
            local took = false
            local ok, err = pcall(function()
                if import('/moho64ui/reforged/mode.lua').Vanilla() then return end
                took = import("/moho64ui/reforged/paint.lua").OnPress(self, event) and true or false
            end)
            if not ok then WARN("map painting: " .. tostring(err)) end
            if took then return true end
        end
        return HandleEventBeforePaint(self, event)
    end
end

-- [Q3-ui2] (2026-12-11) A factory's hotbuild choosing (/moho64ui/reforged/hotbuild.lua Choose; ui.md F-ui-018): while it
-- is open, a left press on the map queues the pick at the selected factories (5 with Shift held) and is taken; a right
-- press ends the choosing and is taken. Every other press goes on as before.
do
    local HandleEventBeforeChoose = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' then
            local took = false
            local ok, err = pcall(function()
                local HB = import('/moho64ui/reforged/hotbuild.lua')
                if not HB.Choose.open then return end
                if event.Modifiers.Left then
                    took = HB.ChooseClick(event.Modifiers.Shift and true or false)
                elseif event.Modifiers.Right then
                    HB.CloseChoose()
                    took = true
                end
            end)
            if not ok then WARN("hotbuild choosing: " .. tostring(err)) end
            if took then return true end
        end
        return HandleEventBeforeChoose(self, event)
    end
end

-- [Q3-ui2] (2026-12-11) Hold Alt to force attack-move (an option, off at first; /moho64ui/reforged/orderkeys.lua, ui.md
-- F-ui-042): with Alt held and Ctrl not, units selected and no order chosen, the cursor is the attack-move's, and a
-- right press that the program would make some other order than a move (on a unit) is an attack-move there, taken.
-- (On the ground the program's own Alt and right click is an attack-move already, with its formation: left to it.)
-- And factories about to assist in a ring (F-ui-043): that right press is taken, their orders cleared.
do
    local HandleEventBeforeAltMove = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers.Right and event.Modifiers.Alt and not event.Modifiers.Ctrl then
            local took = false
            local ok, err = pcall(function()
                took = import('/moho64ui/reforged/orderkeys.lua').AltRightPress(self, event) and true or false
            end)
            if not ok then WARN("alt attack-move: " .. tostring(err)) end
            if took then return true end
        end
        -- (selected factories about to assist a factory that assists them already: their orders cleared instead, the
        -- press taken; orderkeys.lua GuardRightPress, ui.md F-ui-043)
        if event.Type == 'ButtonPress' and event.Modifiers.Right and not event.Modifiers.Ctrl then
            local took = false
            local ok, err = pcall(function()
                took = import('/moho64ui/reforged/orderkeys.lua').GuardRightPress(self, event) and true or false
            end)
            if not ok then WARN("assist loops: " .. tostring(err)) end
            if took then return true end
        end
        return HandleEventBeforeAltMove(self, event)
    end

    local OnUpdateCursorBeforeAltMove = WorldView.OnUpdateCursor
    WorldView.OnUpdateCursor = function(self)
        local on = false
        pcall(function() on = import('/moho64ui/reforged/orderkeys.lua').AltCursor() end)
        if not on then return OnUpdateCursorBeforeAltMove(self) end
        local old = self.Cursor
        self.Cursor = { UIUtil.GetCursor('RULEUCC_Script') }
        if self.TargetDecal then
            self.TargetDecal:Destroy()
            self.TargetDecal = false
            self.DecalTexture = false
            self.DecalScale = false
        end
        if (old == nil) or (self.Cursor[1] ~= old[1]) then self:ApplyCursor() end
    end
end

-- [supcom-fork] Reforged's area attack (ours, 2026-12-11; built from the clean-room notes
-- only): a left press in the Attack order mode on open ground goes to /moho64ui/reforged/areaattack.lua first, which
-- starts its ring and takes the press (the engine gives its attack on the ground at the release instead). Every other
-- press goes on as before. Not in a Vanilla game.
do
    local HandleEventBeforeAreaAttack = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            local took = false
            local ok, err = pcall(function()
                took = import("/moho64ui/reforged/areaattack.lua").OnPress(self, event) and true or false
            end)
            if not ok then WARN("area attack: " .. tostring(err)) end
            if took then return true end
        end
        return HandleEventBeforeAreaAttack(self, event)
    end
end
-- [wishes1] Reforged's area assist (ours, 2026-12-19; PR-133): a left press in the Assist order mode on open ground, with
-- engineers selected, goes to /moho64ui/reforged/areaassist.lua first, which starts its ring and takes the press (the
-- engineers get the game's own assist and repair orders for the work in the ring at the release). Every other press goes on as
-- before. Not in a Vanilla game.
do
    local HandleEventBeforeAreaAssist = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            local took = false
            local ok, err = pcall(function()
                took = import("/moho64ui/reforged/areaassist.lua").OnPress(self, event) and true or false
            end)
            if not ok then WARN("area assist: " .. tostring(err)) end
            if took then return true end
        end
        return HandleEventBeforeAreaAssist(self, event)
    end
end
-- [cmd] (2026-12-11, task Q3 "Orders", F-sim-104) A left press on a wreck in the repair order's mode goes to
-- /moho64ui/reforged/rebuild.lua first, which tells the simulation to rebuild the structure the wreck came from and
-- takes the press (the game's own repair order needs a unit under the cursor). Every other press goes on as before.
do
    local HandleEventBeforeRebuild = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            local took = false
            local ok, err = pcall(function()
                took = import("/moho64ui/reforged/rebuild.lua").OnPress(self, event) and true or false
            end)
            if not ok then WARN("rebuild from a wreck: " .. tostring(err)) end
            if took then return true end
        end
        return HandleEventBeforeRebuild(self, event)
    end
end

-- [Q3-ui2] (2026-12-11) The zoom lock (/moho64ui/reforged/viewkeys.lua, ui.md F-ui-039): while it is on, a turn of the
-- mouse wheel over a main view is taken before the engine zooms with it. The minimap's wheel, and every other event,
-- go on as before.
do
    local HandleEventBeforeZoomLock = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            local took = false
            local ok, err = pcall(function()
                took = import('/moho64ui/reforged/viewkeys.lua').TakesWheel(self) and true or false
            end)
            if not ok then WARN("zoom lock: " .. tostring(err)) end
            if took then return true end
        end
        return HandleEventBeforeZoomLock(self, event)
    end
end

-- [Q3-ui2] (2026-12-11) Hard move (/moho64ui/reforged/unitkeys.lua, ui.md F-ui-029): while it is on, the cursor is the
-- move cursor and a right press that the program would make some other order than a move (over a unit) is a plain move
-- there, taken. (On the ground the program's own move is left to it, with its formation.)
do
    local HandleEventBeforeHardMove = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers.Right then
            local took = false
            local ok, err = pcall(function()
                took = import('/moho64ui/reforged/unitkeys.lua').RightPress(self, event) and true or false
            end)
            if not ok then WARN("hard move: " .. tostring(err)) end
            if took then return true end
        end
        return HandleEventBeforeHardMove(self, event)
    end

    local OnUpdateCursorBeforeHardMove = WorldView.OnUpdateCursor
    WorldView.OnUpdateCursor = function(self)
        local on = false
        pcall(function() on = import('/moho64ui/reforged/unitkeys.lua').HardCursor() end)
        if not on then return OnUpdateCursorBeforeHardMove(self) end
        local old = self.Cursor
        self.Cursor = { UIUtil.GetCursor('RULEUCC_Move') }
        if self.TargetDecal then
            self.TargetDecal:Destroy()
            self.TargetDecal = false
            self.DecalTexture = false
            self.DecalScale = false
        end
        if (old == nil) or (self.Cursor[1] ~= old[1]) then self:ApplyCursor() end
    end
end

-- [Q3-ui2] (2026-12-11) The launch rule (/moho64ui/reforged/launch.lua, ui.md F-ui-042 rule 2): a left press in the
-- tactical or strategic missile launch mode goes to the ground point when the option "Launch commands ignore units" says
-- so (Always at first), whatever is under the cursor.
do
    local HandleEventBeforeLaunch = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            local took = false
            local ok, err = pcall(function()
                took = import('/moho64ui/reforged/launch.lua').LeftPress(self, event) and true or false
            end)
            if not ok then WARN("launch rule: " .. tostring(err)) end
            if took then return true end
        end
        return HandleEventBeforeLaunch(self, event)
    end
end

-- [Q3-ui2] (2026-12-11) Template rotation (/moho64ui/reforged/buildtemplates.lua, ui.md F-ui-078): with the option
-- "Template rotation" on, a middle click (a press and release with the mouse about still) while a structure template is on
-- the cursor turns it 90 degrees. A drag of the camera with the middle button is left alone.
do
    local HandleEventBeforeTurn = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if (event.Type == 'ButtonPress' and event.Modifiers and event.Modifiers.Middle) or event.Type == 'ButtonRelease' then
            local took = false
            local ok, err = pcall(function()
                took = import('/moho64ui/reforged/buildtemplates.lua').Event(event) and true or false
            end)
            if not ok then WARN("template rotation: " .. tostring(err)) end
            if took then return true end
        end
        return HandleEventBeforeTurn(self, event)
    end
end

-- [ui3] (ours, 2026-12-12; ui.md F-ui-086) The bomber's flying height under the cursor, in a Reforged game
-- (/moho64ui/reforged/planeheight.lua; the Options' Plane Height Indication): with one bomber selected, a ring on the
-- ground, a sphere at its flying height and small spheres between. Pictures only.
do
    local OnUpdateCursorBeforeHeight = WorldView.OnUpdateCursor
    WorldView.OnUpdateCursor = function(self)
        OnUpdateCursorBeforeHeight(self)
        if self._cameraName == 'MiniMap' then return end
        local ok, err = pcall(function() import('/moho64ui/reforged/planeheight.lua').Update(self) end)
        if not ok then WARN("plane height: " .. tostring(err)) end
    end

    local HandleEventBeforeHeight = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'MouseExit' then pcall(function() import('/moho64ui/reforged/planeheight.lua').Hide() end) end
        return HandleEventBeforeHeight(self, event)
    end

    local OnDestroyBeforeHeight = WorldView.OnDestroy
    WorldView.OnDestroy = function(self)
        pcall(function() import('/moho64ui/reforged/planeheight.lua').Hide() end)
        return OnDestroyBeforeHeight(self)
    end
end

-- [wireup] (ours, 2026-12-12; ui.md F-ui-085) The water depth under the cursor, in a Reforged game (/moho64ui/reforged/waterdepth.lua;
-- the Options' Water Depth Indication): a mark on the sea floor and small spheres between it and the surface. Pictures only.
do
    local OnUpdateCursorBeforeDepth = WorldView.OnUpdateCursor
    WorldView.OnUpdateCursor = function(self)
        OnUpdateCursorBeforeDepth(self)
        if self._cameraName == 'MiniMap' then return end
        local ok, err = pcall(function() import('/moho64ui/reforged/waterdepth.lua').Update(self) end)
        if not ok then WARN("water depth: " .. tostring(err)) end
    end

    local HandleEventBeforeDepth = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'MouseExit' then pcall(function() import('/moho64ui/reforged/waterdepth.lua').Hide() end) end
        return HandleEventBeforeDepth(self, event)
    end

    local OnDestroyBeforeDepth = WorldView.OnDestroy
    WorldView.OnDestroy = function(self)
        pcall(function() import('/moho64ui/reforged/waterdepth.lua').Hide() end)
        return OnDestroyBeforeDepth(self)
    end
end
