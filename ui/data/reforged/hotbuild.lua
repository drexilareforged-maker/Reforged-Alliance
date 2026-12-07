-- Reforged's hotbuild keys (ours, 2026-12-02; the QoL list's "Hotbuild keys" and "keys on the build icons"; the user:
-- "and mass marker key thing"). One key per family of buildings: with builders selected, the key starts placing the
-- family's lowest tier they can build; pressed again within two seconds, the next tier, and so on round. With
-- factories selected, the engineer key queues their engineer, and pressed again the next tier. Every build icon shows
-- its family's key in its corner (our hook of /lua/ui/game/construction.lua), as the order buttons show theirs.
--
-- The keys are key actions of the game's own key map (our hooks of /lua/keymap/keyactions.lua, keydescriptions.lua and
-- keymapper.lua): Alt and a letter at first, each only where that key is free in the player's map, so Key Bindings can
-- move any of them. The game's own Build Mode (B, then a letter) stays as it is.
--
-- Our own; nothing of FAF's hotbuild was read.

-- The families: their key action, the key at first, their name, and what is in them (categories, worked out when
-- first asked: the interface's categories exist only once the game is up).
Families = {
    { action = 'reforged_hotbuild_land', key = 'Alt-F', name = 'Land factory', cat = 'STRUCTURE FACTORY LAND' },
    { action = 'reforged_hotbuild_air', key = 'Alt-G', name = 'Air factory', cat = 'STRUCTURE FACTORY AIR' },
    { action = 'reforged_hotbuild_naval', key = 'Alt-H', name = 'Naval factory', cat = 'STRUCTURE FACTORY NAVAL' },
    { action = 'reforged_hotbuild_extractor', key = 'Alt-E', name = 'Mass extractor', cat = 'STRUCTURE MASSEXTRACTION' },
    { action = 'reforged_hotbuild_power', key = 'Alt-R', name = 'Power generator (and hydrocarbon)', cat = 'STRUCTURE ENERGYPRODUCTION' },
    { action = 'reforged_hotbuild_storage', key = 'Alt-C', name = 'Mass and energy storage', cat = 'STRUCTURE MASSSTORAGE,STRUCTURE ENERGYSTORAGE' },
    { action = 'reforged_hotbuild_fabricator', key = 'Alt-V', name = 'Mass fabricator', cat = 'STRUCTURE MASSFABRICATION' },
    { action = 'reforged_hotbuild_defense', key = 'Alt-D', name = 'Point defense', cat = 'STRUCTURE DEFENSE DIRECTFIRE' },
    { action = 'reforged_hotbuild_antiair', key = 'Alt-S', name = 'Anti-air defense', cat = 'STRUCTURE DEFENSE ANTIAIR' },
    { action = 'reforged_hotbuild_torpedo', key = 'Alt-N', name = 'Torpedo defense', cat = 'STRUCTURE DEFENSE ANTINAVY' },
    { action = 'reforged_hotbuild_shield', key = 'Alt-X', name = 'Shield generator', cat = 'STRUCTURE SHIELD' },
    { action = 'reforged_hotbuild_intel', key = 'Alt-Z', name = 'Radar, sonar and omni', cat = 'STRUCTURE RADAR,STRUCTURE SONAR,STRUCTURE OMNI' },
    { action = 'reforged_hotbuild_artillery', key = 'Alt-B', name = 'Artillery', cat = 'STRUCTURE ARTILLERY' },
    { action = 'reforged_hotbuild_missile', key = 'Alt-M', name = 'Missiles and missile defense', cat = 'STRUCTURE TACTICALMISSILEPLATFORM,STRUCTURE NUKE,STRUCTURE ANTIMISSILE' },
    { action = 'reforged_hotbuild_experimental', key = 'Alt-I', name = 'Experimental', cat = 'EXPERIMENTAL' },
    { action = 'reforged_hotbuild_engineer', key = 'Alt-Q', name = 'Engineer (from factories)', cat = 'MOBILE ENGINEER' },
}

-- for the tests: the last press's family, what it started, and how many presses there were
State = { family = nil, built = nil, presses = 0 }

local byAction = {}
for _, f in Families do byAction[f.action] = f end

local last = { action = nil, at = -100, index = 0 }

-- a family's category (made once)
local function Category(f)
    if f.category == nil then
        local ok, c = pcall(ParseEntityCategory, f.cat)
        f.category = ok and c or false
        if not ok then WARN("Reforged hotbuild: " .. f.action .. ": " .. tostring(c)) end
    end
    return f.category
end

local function Tier(id)
    local c = categories
    if c.EXPERIMENTAL and EntityCategoryContains(c.EXPERIMENTAL, id) then return 4 end
    if c.TECH3 and EntityCategoryContains(c.TECH3, id) then return 3 end
    if c.TECH2 and EntityCategoryContains(c.TECH2, id) then return 2 end
    return 1
end

-- what the selection can build of a family, lowest tier first
function Choices(f, selection)
    local cat = Category(f)
    if not cat or not selection or not selection[1] then return {} end
    local _, _, buildable = GetUnitCommandData(selection)
    if not buildable then return {} end
    local list = {}
    for _, id in EntityCategoryGetUnitList(buildable) or {} do
        if EntityCategoryContains(cat, id) then table.insert(list, id) end
    end
    table.sort(list, function(a, b)
        local ta, tb = Tier(a), Tier(b)
        if ta ~= tb then return ta < tb end
        return a < b
    end)
    return list
end

local function NeedsPlacing(id)
    local bp = __blueprints[id]
    return (bp and bp.Physics and bp.Physics.MotionType == 'RULEUMT_None')
        or (categories.NEEDMOBILEBUILD and EntityCategoryContains(categories.NEEDMOBILEBUILD, id))
end

local function Refuse()
    PlaySound(Sound({ Cue = 'UI_Menu_Error_01', Bank = 'Interface' }))
end

-- The key action of a family pressed
function Press(action)
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return end  -- (a Vanilla game: mode.lua)
    local f = byAction[action]
    if not f then return end
    State.presses = State.presses + 1
    State.family = action
    local selection = GetSelectedUnits()
    local list = Choices(f, selection)
    if not list[1] then
        State.built = nil
        return Refuse()
    end
    local now = CurrentTime()
    local index = 1
    if last.action == action and now - last.at < 2 then index = math.mod(last.index, table.getn(list)) + 1 end
    last.action, last.at, last.index = action, now, index
    local id = list[index]
    State.built = id
    if NeedsPlacing(id) then
        import('/lua/ui/game/commandmode.lua').StartCommandMode("build", { name = id })
    else
        local count = (IsKeyDown('SHIFT') and 5) or 1
        IssueBlueprintCommand("UNITCOMMAND_BuildFactory", id, count)
    end
end

-- The key on an icon: the family's key for a blueprint, as the player's key map has it now ("A+E"), or nil
local keyCache, keyCacheAt = {}, -100
function KeyFor(id)
    if not id then return nil end
    local now = CurrentTime()
    if now - keyCacheAt > 2 then
        keyCache, keyCacheAt = {}, now
        local map = import('/lua/keymap/keymapper.lua').GetCurrentKeyMap() or {}
        for key, action in map do
            if byAction[action] and (not keyCache[action] or string.len(key) < string.len(keyCache[action])) then keyCache[action] = key end
        end
    end
    for _, f in Families do
        local cat = Category(f)
        if cat and keyCache[f.action] and EntityCategoryContains(cat, id) then
            local key = keyCache[f.action]
            local parts = {}
            for token in string.gfind(key, '[^-]+') do table.insert(parts, token) end
            local text = table.remove(parts)
            local short = { Ctrl = 'C', Shift = 'S', Alt = 'A' }
            for i = table.getn(parts), 1, -1 do text = (short[parts[i]] or parts[i]) .. '+' .. text end
            return text
        end
    end
    return nil
end
