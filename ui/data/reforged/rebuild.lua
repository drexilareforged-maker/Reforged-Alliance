-- Rebuild a structure by ordering a repair on its wreck (ours, 2026-12-11; task Q3-sim area "Orders", from the
-- plain-words description in the clean-room notes sim.md F-sim-104). In the repair order's mode (its button or key), a
-- left press on a wreck (no unit under the cursor, a tree, rock or wreck at the cursor) is this file's: the
-- simulation is told the place and whether Shift is held (ReforgedRebuildWreck in the Reforged hook of
-- /lua/SimCallbacks.lua, package "orders": the selected units able to build the structure the wreck came from build it
-- on the wreck's spot, the others assist there; a place whose wreck names no structure does nothing), and the mode
-- ends as after an order (Shift: it stays). The game's own repair order needs a unit under the cursor: on a wreck it
-- gave none. The press comes from our hook of the world view's HandleEvent (/lua/ui/controls/worldview.lua). Never in
-- a Vanilla game, a replay or the minimap.

-- (for the tests) what the last press sent: { at = {x, y, z}, clear = bool }
Last = nil

function OnPress(view, event)
    if view._cameraName == 'MiniMap' or SessionIsReplay() then return false end
    if view.IsInputLocked and view:IsInputLocked() then return false end
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return false end
    local commandmode = import('/lua/ui/game/commandmode.lua')
    local mode = commandmode.GetCommandMode()
    if not (mode and mode[1] == 'order' and mode[2] and mode[2].name == 'RULEUCC_Repair') then return false end
    local selection = GetSelectedUnits()
    if not selection or not selection[1] then return false end
    if GetRolloverInfo() then return false end   -- (a unit under the cursor: the game's own repair)
    local at = GetMouseWorldPos()
    if not at or not at[1] then return false end
    -- (only on a tree, rock or wreck: bare ground stays the engine's)
    if moho64ui_ReclaimableAt and not moho64ui_ReclaimableAt(at[1], at[3], 3) then return false end
    local shift = event.Modifiers and event.Modifiers.Shift and true or false
    SimCallback({ Func = 'ReforgedRebuildWreck', Args = { Location = { at[1], at[2], at[3] }, Clear = not shift } }, true)
    Last = { at = { at[1], at[2], at[3] }, clear = not shift }
    if not shift then commandmode.EndCommandMode(true) end
    return true
end
