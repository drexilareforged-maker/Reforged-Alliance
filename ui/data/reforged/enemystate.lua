-- [enemystate] What an enemy's unit is doing stays out of the unit panel (ours, 2026-12-27, TODO 169; a player: "i can see % of
-- upgrade enemy com"). The panel's table for a unit that is seen now (GetRolloverInfo) carries, for ANY army's unit, its income and
-- use, its missiles, how far its work is and what it works on, and its order; so the mouse over an enemy commander told how many per
-- cent of its upgrade were done. In a Reforged game an enemy's (or a neutral's) unit shows its name, whose it is, health, shield,
-- fuel, kills and rank, as far as the player's army sees it; the rest is left out. The player's own units, their allies', and
-- everything for an observer or in a replay, stay. A Vanilla game keeps the game's panel as it is.
-- Called from our hook of /lua/ui/game/unitview.lua: Shown() on the table before the panel reads it, Update() after it is drawn.
local Left = { 'massProduced', 'massRequested', 'massConsumed', 'energyProduced', 'energyRequested', 'energyConsumed', 'workProgress',
    'tacticalSiloBuildCount', 'tacticalSiloStorageCount', 'tacticalSiloMaxStorageCount',
    'nukeSiloBuildCount', 'nukeSiloStorageCount', 'nukeSiloMaxStorageCount' }

-- whether the panel describes a unit of an army that is not on the player's side
function Theirs(info)
    if type(info) ~= 'table' or type(info.armyIndex) ~= 'number' or not info.userUnit then return false end
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    if not ok or vanilla then return false end
    local focus = GetFocusArmy()
    if focus == nil or focus < 1 then return false end   -- (an observer, a watched replay)
    local army = info.armyIndex + 1
    return army ~= focus and not (IsAlly and IsAlly(focus, army))
end

-- the table as the panel gets it: a copy (the program gives the same one again) without what the unit is doing
function Shown(info)
    if not Theirs(info) then return info end
    local out = {}
    for k, v in info do out[k] = v end
    for _, k in Left do if out[k] ~= nil then out[k] = 0 end end
    out.focus, out.focusUpgrade = nil, nil
    out.ReforgedTheirs = true
    return out
end

-- the order's picture and word ("Attack", "Idle") under the unit's picture
function Update(controls, info)
    if not controls or not info or not info.ReforgedTheirs then return end
    if controls.actionIcon then controls.actionIcon:Hide() end
    if controls.actionText then controls.actionText:Hide() end
end
