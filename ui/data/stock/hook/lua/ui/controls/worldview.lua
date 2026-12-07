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
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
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

-- [supcom-fork] Map painting's press (ours, 2026-12-01): a right press with Ctrl and Alt held goes to
-- /moho64ui/reforged/paint.lua first, which starts a stroke and takes the press (the engine then gives no order for
-- it). Every other press goes on as before.
do
    local HandleEventBeforePaint = WorldView.HandleEvent
    WorldView.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers.Right and event.Modifiers.Ctrl and event.Modifiers.Alt then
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
