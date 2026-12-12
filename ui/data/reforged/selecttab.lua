-- [ui3] The selection tab's order, idle builders and quick deselection (ours, 2026-12-11; Q3-ui3, ui.md F-ui-067). In a Reforged
-- game, with several units selected, the build menu's selection tab (one button for each kind of unit) is laid out in
-- groups with a gap between them: units that are none of the next groups, land, air, naval, structures, builders
-- (engineers, commanders and support commanders); a unit that is in several goes in the last of them. In each group
-- tech 1, tech 2, tech 3, experimental, then those without a tech level. Then the aircraft low on fuel (the game's
-- own flashing buttons), then, with the option "Separate Idle Builders" on, the builders with nothing to do, each button
-- marked "idle". And, with the option "Improved Unit Deselection" on, a right click on a kind's button takes out of
-- the selection one unit of it with Shift, five with Ctrl, ten with Ctrl and Shift, all of them with neither (the game's
-- own). Called from our hook of /lua/ui/game/construction.lua (FormatData, OnClickHandler, the buttons).
local Prefs = import('/lua/user/prefs.lua')

function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

-- an option of ours: `default` while the player has not set it
local function On(key, default)
    local v = Prefs.GetOption(key)
    if v == nil then return default end
    return v == 1 or v == true
end
function IdleSeparate() return On('reforged_selection_idle', false) end
function QuickDeselect() return On('reforged_selection_deselect', true) end

local Groups = { 'other', 'land', 'air', 'naval', 'structures', 'builders' }

-- (the interface's blueprints have no category table: the engine's own test by blueprint id)
local function Is(id, category)
    return id and EntityCategoryContains(category, id) and true or false
end

-- the group (1 to 6) of a blueprint (its id): the last that fits
function GroupOf(id)
    local group = 1
    if Is(id, categories.LAND) then group = 2 end
    if Is(id, categories.AIR) then group = 3 end
    if Is(id, categories.NAVAL) then group = 4 end
    if Is(id, categories.STRUCTURE) then group = 5 end
    if Is(id, categories.ENGINEER + categories.COMMAND + categories.SUBCOMMANDER) then group = 6 end
    return group
end

-- 1 to 4 for tech 1, 2, 3, experimental; 5 for the rest
function TechOf(id)
    if Is(id, categories.TECH1) then return 1 end
    if Is(id, categories.TECH2) then return 2 end
    if Is(id, categories.TECH3) then return 3 end
    if Is(id, categories.EXPERIMENTAL) then return 4 end
    return 5
end

local function Before(a, b)
    if a.tech ~= b.tech then return a.tech < b.tech end
    return tostring(a.entry.id) < tostring(b.entry.id)
end

-- the items of the game's selection tab ({ type = 'unitstack', id, units, lowFuel }) in our order, with gaps
function Arrange(items)
    local groups, lowFuel, idle = { {}, {}, {}, {}, {}, {} }, {}, {}
    local separate = IdleSeparate()
    for _, entry in items do
        if entry.type == 'unitstack' then
            local keyed = { entry = entry, tech = TechOf(entry.id) }
            if entry.lowFuel then
                table.insert(lowFuel, keyed)
            else
                local g = GroupOf(entry.id)
                if separate and g == 6 then
                    local busy, resting = {}, {}
                    for _, unit in entry.units do
                        if unit:IsIdle() then table.insert(resting, unit) else table.insert(busy, unit) end
                    end
                    if table.getn(resting) > 0 then
                        table.insert(idle, { tech = keyed.tech, entry = { type = 'unitstack', id = entry.id, units = resting, idle = true } })
                    end
                    if table.getn(busy) > 0 then
                        table.insert(groups[6], { tech = keyed.tech, entry = { type = 'unitstack', id = entry.id, units = busy } })
                    end
                else
                    table.insert(groups[g], keyed)
                end
            end
        end
    end
    local out = {}
    local function Add(list)
        if table.getn(list) == 0 then return end
        table.sort(list, Before)
        if table.getn(out) > 0 then table.insert(out, { type = 'spacer' }) end
        for _, k in list do table.insert(out, k.entry) end
    end
    for g = 1, 6 do Add(groups[g]) end
    Add(lowFuel)
    Add(idle)
    return out
end

-- how many units a right click on a kind's button takes out with these modifiers: nil for all of them (the game's own)
function DeselectCount(modifiers)
    if modifiers.Ctrl and modifiers.Shift then return 10 end
    if modifiers.Ctrl then return 5 end
    if modifiers.Shift then return 1 end
    return nil
end

-- the selection without the first `count` units of `stack` (the units of one button)
function Without(selection, stack, count)
    local gone, taken = {}, 0
    for _, unit in stack do
        if taken >= count then break end
        gone[unit] = true
        taken = taken + 1
    end
    local rest = {}
    for _, unit in selection do
        if not gone[unit] then table.insert(rest, unit) end
    end
    return rest
end

-- a right click on a button of the selection tab: true when handled here
function RightClick(item, modifiers, selection)
    if not Reforged() or not QuickDeselect() or item.type ~= 'unitstack' or not modifiers.Right then return false end
    local count = DeselectCount(modifiers)
    if not count then return false end
    SelectUnits(Without(selection, item.units, count))
    return true
end
