-- [ui8cmd] Kills of any unit in the unit panel, with a switch (ours, 2026-12-19; the players' 15.12 list, point 6: "You can see the number of
-- units killed by enemy units", with a picture; read as: pointing at or selecting any unit the player can see, an enemy's too, shows how
-- many it has killed). What the program does: the panel's table for a unit that is seen now (GetRolloverInfo) carries `kills`, the unit's
-- KILLS statistic as the simulation's scripts last set it, for ANY army's unit the player's army sees (the interface is told every seen
-- unit's statistics; checked 2026-12-19: an enemy radar with 12 kills hovered shows the skull and 12, as the player's own and an ally's
-- do), and the game's own panel draws it (the skull in the third stat place, under the health bar). So nothing is added to the simulation
-- and no sync is wanted. This module is the Options' "Show Enemy Kills" (on at first = what the panel shows; off = the kills of an
-- enemy's unit are left out of the panel: the player's own and their allies', and everything for an observer or in a replay, stay), and
-- singleinfo.lua gives the selected unit's panel the true kills (it said 0). Called from our hook of /lua/ui/game/unitview.lua after the
-- panel's own update. A Vanilla game keeps the game's panel as it is.
local Prefs = import('/lua/user/prefs.lua')

-- for the tests: what the last update did
State = { hidden = false, army = nil }

function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

function Enabled()
    local ok, v = pcall(function() return Prefs.GetOption('reforged_enemy_kills') end)
    if not ok or v == nil then return true end
    return v ~= 0 and v ~= false
end

-- whether the kills of the unit the panel describes may be shown
function MayShow(info)
    if not Reforged() or Enabled() then return true end
    local focus = GetFocusArmy()
    if focus == nil or focus < 1 then return true end    -- (an observer, a watched replay: every army's)
    local army = info and info.armyIndex
    if type(army) ~= 'number' then return true end
    army = army + 1
    return army == focus or (IsAlly and IsAlly(focus, army)) and true or false
end

function Update(controls, info)
    if not controls or not info then return end
    local g = controls.statGroups and controls.statGroups[3]
    if not g then return end
    if MayShow(info) then
        State = { hidden = false, army = info.armyIndex }
        return
    end
    State = { hidden = true, army = info.armyIndex }
    if g.icon and not g.icon:IsHidden() then g.icon:Hide() end
    if g.value and not g.value:IsHidden() then g.value:Hide() end
end
