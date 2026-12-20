-- [ui3] The unit panel for the one unit selected (ours, 2026-12-11; Q3-ui3, ui.md F-ui-072). The game's panel shows the unit under
-- the mouse and nothing when the mouse is on the ground. With the Options' "Single Unit Selected Info" on, when exactly
-- one unit is selected and the mouse is over no unit, the panel shows the selected unit (its health, shield, fuel, the
-- economy figures, its missiles; our extras of vetbar.lua as for any unit), and a unit with work under way (building,
-- upgrading, reclaiming) shows how far it is along in the place of the fuel bar, on any unit the panel shows. The
-- panel's table is made here from what the interface knows of the unit (the engine's own answer for the unit under the
-- mouse is used when there is one). Not in a Vanilla game: the game's own panel. Called from our hook of
-- /lua/ui/game/unitview.lua.
local Prefs = import('/lua/user/prefs.lua')

function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

local function On(key)
    local v = Prefs.GetOption(key)
    return v == 1 or v == true or v == 'on'
end

function Enabled() return Reforged() and On('reforged_single_unit_info') end

-- ([ui8cmd] 2026-12-19) the unit's KILLS statistic as the simulation last set it: the table said 0 for every selected unit, the game's own
-- (the unit under the mouse) its true number; the same for an enemy's unit that is selected and seen
function KillsOf(u)
    local ok, stat = pcall(function() return u:GetStat('KILLS', 0) end)
    local n = ok and type(stat) == 'table' and tonumber(stat.Value) or 0
    return n > 0 and math.floor(n + 0.5) or 0
end

-- the table the panel is given for a unit, as the game's own for the unit under the mouse
function InfoOf(u)
    local bp = u:GetBlueprint()
    local info = {
        blueprintId = bp.BlueprintId, health = u:GetHealth(), maxHealth = u:GetMaxHealth(), kills = KillsOf(u),
        fuelRatio = u:GetFuelRatio() or 0, shieldRatio = u:GetShieldRatio() or 0, workProgress = u:GetWorkProgress() or 0,
        userUnit = u, entityId = tostring(u:GetEntityId()), armyIndex = u:GetArmy() - 1, single = true,
    }
    local name = u:GetCustomName()
    if type(name) == 'string' and name ~= '' then info.customName = name end
    local army = GetArmiesTable().armiesTable[u:GetArmy()]
    if army then info.teamColor = army.color end
    for _, source in { u:GetEconData() or {}, u:GetMissileInfo() or {} } do
        for k, v in source do info[k] = v end
    end
    for _, k in { 'energyConsumed', 'energyProduced', 'energyRequested', 'massConsumed', 'massProduced', 'massRequested',
                  'tacticalSiloBuildCount', 'tacticalSiloStorageCount', 'tacticalSiloMaxStorageCount',
                  'nukeSiloBuildCount', 'nukeSiloStorageCount', 'nukeSiloMaxStorageCount' } do
        if type(info[k]) ~= 'number' then info[k] = 0 end
    end
    return info
end

-- the selected unit's table when the option is on and exactly one unit is selected, else nil
function Info()
    if not Enabled() then return nil end
    local selected = GetSelectedUnits()
    if not selected or table.getn(selected) ~= 1 then return nil end
    local u = selected[1]
    if not u or u:IsDead() then return nil end
    return InfoOf(u)
end

-- after the panel's own update: work under way takes the fuel bar's place
function Update(controls, info)
    if not controls or not info or not Enabled() then return end
    local progress = info.workProgress or 0
    if progress > 0 and progress < 1 and controls.fuelBar then
        controls.fuelBar:Show()
        controls.fuelBar:SetValue(progress)
    end
end
