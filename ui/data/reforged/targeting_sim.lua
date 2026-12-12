-- Reforged's target priorities, the simulation's half (ours, 2026-12-11; built only from the
-- clean-room notes sim-p1.md F-sim-011 to F-sim-014 and our own reading of the original game's
-- scripts). The interface's half is /moho64ui/reforged/targeting.lua; the order comes through our hook of
-- /lua/SimCallbacks.lua:
--   ReforgedTargetPriority { Preset = 'default' | 'snipe' | 'unit' | 'custom', Id = blueprint id ('unit'),
--                            Name = shown name ('unit', 'custom'), List = { expression, ... } ('custom'),
--                            Exclusive = bool ('custom'), Silent = bool }      with the selected units
--
-- A weapon picks its own targets from an ordered list of target classes (the engine's SetTargetingPriorities; the
-- original game fills it from the weapon blueprint's TargetPriorities when the weapon is made, /lua/sim/weapon.lua).
-- A player's list goes in FRONT of each weapon's own: the weapon then prefers the player's classes, in the player's
-- order, and falls back to what it always preferred. 'default' puts each weapon's own list back. Each weapon drops its
-- target at once (ResetTarget) so that it picks again by the new list. A unit already on the same list is left alone.
--
-- The lists:
--   snipe    commanders; strategic units; tech 3 anti-missile structures; tech 3 and then tech 2 mass extractors;
--            tech 3 and then tech 2 power generators; mass fabricators; shields.
--   unit     a unit type (the one under the player's cursor): that type; then its tech, faction, role and layer;
--            its tech, role and layer; its role and layer; its layer.
--   custom   the interface's own list of expressions (see Parse), up to 16.
-- Commanders only for units made to hunt them (MaySnipe): any other unit's list loses every class that names a
-- commander, and commanders are taken out of the rest, so that a swarm of fast tanks is never sent at a commander.
--
-- Our own choices where the notes leave room:
--   - a weapon whose own list is empty is left alone: it never picks a target by itself on this engine (the engine
--     takes only targets in its list), and a list from the player would make it start shooting;
--   - the list travels as a preset name, a blueprint id or our own small expressions, never as text the engine parses;
--   - a set is known by a key ('default', 'snipe', 'unit:<id>', 'custom:<name>'), so that two unit types with the same
--     shown name are two sets.
-- Everything here depends only on the order's data and the simulation's state, so every player's game and every
-- replay does the same. The interface learns each unit's set through Sync.ReforgedTargetPriority (our hook of
-- /lua/UserSync.lua): { { id, key, name }, ... } for the units changed this beat.

local MaxList = 16
local MaxText = 64

-- The units made to hunt commanders (the clean-room notes' list of the original game's unit ids: bombers, gunships,
-- transports, artillery, point defenses, torpedo launchers, ships, submarines, light assault bots, mobile missile
-- launchers, commanders, support commanders, some experimentals). A unit of another id may too when it is a
-- commander or a support commander (variants and presets of those).
local SniperIds = {}
for id in string.gfind([[
dal0310 dea0202 dra0202 uaa0103 uaa0104 uaa0203 uaa0204 uaa0304 uaa0310 uab2101 uab2109 uab2205 uab2301 uab2302 uab2303
ual0001 ual0103 ual0106 ual0111 ual0301 ual0304 ual0401 uas0103 uas0201 uas0203 uas0302 uas0304 uas0401 uea0103 uea0104
uea0203 uea0204 uea0304 uea0305 ueb2101 ueb2109 ueb2205 ueb2301 ueb2302 ueb2303 ueb2401 uel0001 uel0103 uel0106 uel0111
uel0301 uel0304 uel0401 ues0103 ues0201 ues0202 ues0203 ues0302 ues0304 ues0401 ura0103 ura0104 ura0203 ura0204 ura0304
ura0401 urb2101 urb2109 urb2205 urb2301 urb2302 urb2303 url0001 url0103 url0106 url0111 url0301 url0304 url0401 url0402
urs0103 urs0201 urs0202 urs0203 urs0302 urs0304 xaa0305 xaa0306 xab2307 xas0204 xas0306 xea0002 xea0306 xeb2306 xel0306
xes0102 xes0307 xra0105 xra0305 xrb2308 xrl0403 xrs0204 xsa0103 xsa0104 xsa0202 xsa0203 xsa0204 xsa0304 xsa0402 xsb2101
xsb2109 xsb2205 xsb2301 xsb2302 xsb2303 xsl0001 xsl0103 xsl0111 xsl0301 xsl0304 xsl0401 xss0103 xss0201 xss0202 xss0203
xss0302 xss0304]], '%w+') do
    SniperIds[id] = true
end

function MaySnipe(unit)
    local bp = unit:GetBlueprint()
    local id = bp and bp.BlueprintId and string.lower(bp.BlueprintId)
    if id and SniperIds[id] then return true end
    local cat = rawget(categories, 'SUBCOMMANDER')
    if EntityCategoryContains(categories.COMMAND, unit) or (cat and EntityCategoryContains(cat, unit)) then return true end
    return false
end

-- The snipe list, in our expression form (see Parse)
SnipeList = {
    'COMMAND',
    'STRATEGIC',
    'ANTIMISSILE TECH3 STRUCTURE',
    'MASSEXTRACTION TECH3',
    'MASSEXTRACTION TECH2',
    'ENERGYPRODUCTION STRUCTURE TECH3',
    'ENERGYPRODUCTION STRUCTURE TECH2',
    'MASSFABRICATION STRUCTURE',
    'SHIELD',
}

-- whether a name is a blueprint id the game has (ids name their own blueprint)
local function KnownId(name)
    if type(name) ~= 'string' or string.len(name) > 32 or string.find(name, '[^%w_]') then return false end
    return __blueprints and __blueprints[string.lower(name)] ~= nil
end

-- One expression: names separated by spaces, each a category of the game's (TECH2, MASSEXTRACTION...) or a unit id;
-- the names are intersected, and a name written with a leading '-' is taken out. Returns the category and whether it
-- names a commander, or nil when a name is unknown (the whole expression is then dropped: a skipped name would make
-- it wider than meant).
function Parse(text)
    if type(text) ~= 'string' or text == '' or string.len(text) > MaxText then return nil end
    local cat, minus, commander = nil, {}, false
    for token in string.gfind(text, '[^%s]+') do
        local out = string.sub(token, 1, 1) == '-'
        local name = out and string.sub(token, 2) or token
        local c = nil
        if string.find(name, '^[%u%d_]+$') then
            c = rawget(categories, name)
        elseif KnownId(name) then
            c = ParseEntityCategory(string.lower(name))
        end
        if not c then return nil end
        if string.find(string.upper(name), 'COMMAND') and not out then commander = true end
        if out then
            table.insert(minus, c)
        elseif cat then
            cat = cat * c
        else
            cat = c
        end
    end
    if not cat then return nil end
    for _, c in ipairs(minus) do cat = cat - c end
    return cat, commander
end

-- A list of expressions as two lists of categories: the full one, and the one for units that may not snipe
-- (without the expressions that name a commander, and commanders taken out of the others)
local function Lists(texts)
    local full, limited = {}, {}
    for i = 1, math.min(table.getn(texts), MaxList) do
        local cat, commander = Parse(texts[i])
        if cat then
            table.insert(full, cat)
            if not commander then table.insert(limited, cat - categories.COMMAND) end
        end
    end
    return full, limited
end

-- The classes of a unit type, each the last one of its row the type has (rows as the clean-room notes give them)
local Rows = {
    tech = { 'TECH1', 'TECH2', 'TECH3', 'EXPERIMENTAL', 'COMMAND' },
    faction = { 'CYBRAN', 'UEF', 'AEON', 'SERAPHIM' },
    role = { 'FACTORY', 'SCOUT', 'DIRECTFIRE', 'INDIRECTFIRE', 'DEFENSE', 'ANTIAIR', 'TRANSPORTATION', 'ENGINEER' },
    layer = { 'NAVAL', 'AIR', 'LAND', 'STRUCTURE' },
}
function UnitTypeList(id)
    if not KnownId(id) then return nil end
    id = string.lower(id)
    local bp = __blueprints[id]
    local has = {}
    for _, c in (bp.Categories or {}) do
        if type(c) == 'string' then has[c] = true end
    end
    local pick = {}
    for row, names in Rows do
        for _, n in ipairs(names) do
            if has[n] then pick[row] = n end
        end
    end
    local list = { id }
    if pick.tech and pick.faction and pick.role and pick.layer then
        table.insert(list, pick.tech .. ' ' .. pick.faction .. ' ' .. pick.role .. ' ' .. pick.layer)
        table.insert(list, pick.tech .. ' ' .. pick.role .. ' ' .. pick.layer)
        table.insert(list, pick.role .. ' ' .. pick.layer)
        table.insert(list, pick.layer)
    end
    return list
end

-- What an order asks for: { key, name, full, limited, exclusive } (full = nil: each weapon's own list), or nil
local function Text(v, max)
    if type(v) ~= 'string' then return nil end
    v = string.gsub(v, '[%c]', '')
    if v == '' then return nil end
    return string.sub(v, 1, max or MaxText)
end
function Spec(data)
    if type(data) ~= 'table' then return nil end
    local preset = data.Preset
    if preset == 'default' then
        return { key = 'default', name = 'Default' }
    elseif preset == 'snipe' then
        local full, limited = Lists(SnipeList)
        return { key = 'snipe', name = 'Snipe', full = full, limited = limited }
    elseif preset == 'unit' then
        local list = UnitTypeList(data.Id)
        if not list then return nil end
        local id = string.lower(data.Id)
        local full, limited = Lists(list)
        local bp = __blueprints[id]
        local name = Text(data.Name) or (type(bp.Description) == 'string' and string.gsub(bp.Description, '^<[^>]*>', '')) or id
        return { key = 'unit:' .. id, name = name, full = full, limited = limited }
    elseif preset == 'custom' then
        if type(data.List) ~= 'table' then return nil end
        local texts = {}
        for i = 1, math.min(table.getn(data.List), MaxList) do
            if type(data.List[i]) == 'string' then table.insert(texts, data.List[i]) end
        end
        local full, limited = Lists(texts)
        if not full[1] then return { key = 'default', name = 'Default' } end
        local name = Text(data.Name) or '?????'
        return { key = 'custom:' .. name, name = name, full = full, limited = limited, exclusive = data.Exclusive and true or false }
    end
    return nil
end

-- Each weapon's own list (its blueprint's TargetPriorities, as the original game's weapon reads it), per unit type and
-- weapon, read once
local Own = {}
function OwnList(unitId, index, weapon)
    local k = unitId .. '#' .. index
    local list = Own[k]
    if list then return list end
    list = {}
    local wbp = weapon:GetBlueprint()
    for _, text in (wbp and wbp.TargetPriorities or {}) do
        if type(text) == 'string' then table.insert(list, ParseEntityCategory(text)) end
    end
    Own[k] = list
    return list
end

local function Joined(a, b)
    local out = {}
    for _, c in ipairs(a) do table.insert(out, c) end
    for _, c in ipairs(b) do table.insert(out, c) end
    return out
end

-- The set each unit is on ('default' when it was never given one)
function KeyOf(unit)
    return unit.ReforgedTargetKey or 'default'
end

-- Give the units (the order sender's, checked by the caller) the set the order asks for. Returns how many changed.
function Apply(units, data)
    local spec = Spec(data)
    if not spec then return 0 end
    local joined = {}   -- (per unit type, weapon and list kind: made once in a call)
    local changed = {}
    local army = nil
    for _, u in ipairs(units) do
        if KeyOf(u) ~= spec.key then
            local count = u:GetWeaponCount() or 0
            if count > 0 then
                local bp = u:GetBlueprint()
                local id = string.lower(bp.BlueprintId or '')
                local custom, kind = nil, nil
                if spec.full then
                    if MaySnipe(u) then custom, kind = spec.full, 'f' else custom, kind = spec.limited, 'l' end
                end
                for i = 1, count do
                    local w = u:GetWeapon(i)
                    if w then
                        local own = OwnList(id, i, w)
                        if own[1] then
                            local list = own
                            if custom and spec.exclusive then
                                list = custom
                            elseif custom then
                                local k = id .. '#' .. i .. kind
                                list = joined[k]
                                if not list then
                                    list = Joined(custom, own)
                                    joined[k] = list
                                end
                            end
                            w:SetTargetingPriorities(list)
                            w:ResetTarget()
                        end
                    end
                end
                u.ReforgedTargetKey = spec.key
                u.ReforgedTargetName = spec.name
                table.insert(changed, { u:GetEntityId(), spec.key, spec.name })
                army = army or u:GetArmy()
            end
        end
    end
    if changed[1] then
        Sync.ReforgedTargetPriority = Sync.ReforgedTargetPriority or {}
        for _, c in ipairs(changed) do table.insert(Sync.ReforgedTargetPriority, c) end
        -- (only the sender's own screen shows it; nothing of the simulation's state depends on it)
        if not data.Silent and army and GetFocusArmy() == army then print('Target Priority: ' .. spec.name) end
    end
    return table.getn(changed)
end
