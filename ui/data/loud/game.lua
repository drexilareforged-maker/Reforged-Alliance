-- LOUD AI for Reforged: the unit restriction checks the AI makes (LOUD AI by Sprouto and the LOUD team; see CREDITS).
-- The lobby's chosen restrictions are in ScenarioInfo.Options.RestrictedCategories (names that
-- /lua/ui/lobby/restrictedunitsdata.lua knows); here they are turned into categories once and asked about.
-- Written for this project from what the AI asks (the original game's /lua/game.lua stays as it is).

local cats = false          -- list of categories of the restricted units
local weapons = false       -- set of restricted special weapons, by name
local cache = {}            -- blueprint id -> true when restricted

local function Load()
    if cats then return end
    cats, weapons = {}, {}
    local chosen = (ScenarioInfo.Options or {}).RestrictedCategories
    if type(chosen) ~= 'table' or not chosen[1] then return end
    local ok, data = pcall(function() return import('/lua/ui/lobby/restrictedunitsdata.lua').restrictedUnits end)
    if not ok or type(data) ~= 'table' then return end
    for _, name in chosen do
        local entry = data[name]
        if entry then
            for _, c in entry.categories or {} do
                if type(c) == 'string' then c = ParseEntityCategory(c) end
                table.insert(cats, c)
            end
            for _, w in entry.specialweapons or {} do
                local k = string.lower(w)
                if k == 'strategicmissile' or k == 'sm' then weapons['StrategicMissile'] = true
                elseif k == 'tacticalmissile' or k == 'tm' then weapons['TacticalMissile'] = true
                else weapons[w] = true end
            end
        end
    end
end

-- true when this category name is on the lobby's restricted list
function CategoryRestricted(category)
    local chosen = (ScenarioInfo.Options or {}).RestrictedCategories
    if type(chosen) == 'table' then
        for _, v in chosen do
            if v == category then return true end
        end
    end
    return false
end

-- true when the unit (or the blueprint id) falls in a restricted category
function UnitRestricted(unit, unitId)
    local chosen = (ScenarioInfo.Options or {}).RestrictedCategories
    if type(chosen) ~= 'table' or not chosen[1] then return false end
    if unit then unitId = unit.BlueprintID end
    if cache[unitId] ~= nil then return cache[unitId] end
    Load()
    local r = false
    for _, c in cats do
        if EntityCategoryContains(c, unitId) then r = true break end
    end
    cache[unitId] = r
    return r
end

-- true when a special weapon ('StrategicMissile', 'TacticalMissile', or a mod's own name) is restricted
function WeaponRestricted(label)
    local chosen = (ScenarioInfo.Options or {}).RestrictedCategories
    if type(chosen) ~= 'table' or not chosen[1] then return false end
    Load()
    return weapons[label] and true or false
end
