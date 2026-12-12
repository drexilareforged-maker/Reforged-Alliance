-- Reforged's unit restrictions (ours, 2026-12-11; U4, built from the clean-room notes balance.md 3.12 and sim.md
-- F-sim-432 to 435, ui.md F-ui-137). The launcher's Unit Manager (Skirmish and online lobbies) hands the game the
-- chosen names in ScenarioInfo.Options.RestrictedCategories; our fixes' simInit.lua (its restriction block) reads them
-- here in a Reforged game. A Vanilla game keeps the 16 presets it always had (that block's own table).
--
-- An entry of the list is one of:
--   - a preset name below (93 of them, in the launcher's order and groups);
--   - a unit's blueprint id (the launcher's per-unit grid): that unit, and the ready-fitted support commanders made
--     from it (<id>_rf_<name>);
--   - an enhancement name (a unit's upgrade, e.g. Teleporter);
--   - a name of the original game's own list (its 20 presets): left to the game's own BeginSession, as before.
-- What is restricted then (Resolve):
--   - the units of every preset and id, and every unit that upgrades from one of them, all along the chain (a unit's
--     General.UpgradesFrom; a structure's upgrade, never what an engineer or commander builds): restricting tech 1
--     extractors also restricts the tech 2 and tech 3 extractors made from them, so an extractor given by an ally
--     cannot be upgraded either;
--   - the enhancements the presets name, each with its removal step (<name>Remove).
-- Units received by gift or capture keep working: a restriction only stops building. Every army gets the same list.
-- Only blueprints and the options decide, so every player's game and every replay restricts the same units.

-- The presets: { key, group, units = function(c) -> category (c: the game's categories, an unknown name empty),
-- test = function(bp, has) -> bool (a unit blueprint and its categories as a set), enh = { enhancement names } }.
-- "Builders" below are engineers, commanders and support commanders (the ENGINEER category holds all three).
local function Presets()
    local list = {}
    local function P(key, group, units, enh, test)
        table.insert(list, { key = key, group = group, units = units, enh = enh, test = test })
    end
    local function Layer(c, layer) return c.MOBILE * c[layer] - c.ENGINEER end
    local function Base(c) return c.STRUCTURE - c.FACTORY - c.ECONOMIC end
    local Tier = { 'TECH1', 'TECH2', 'TECH3' }

    -- tech levels (engineers, factories and economy left out, so a game can still be played)
    P('T1', 'tech', function(c) return c.TECH1 - c.MOBILE * c.ENGINEER - c.STRUCTURE * c.FACTORY - c.ECONOMIC end)
    P('T2', 'tech', function(c) return c.TECH2 - c.MOBILE * c.ENGINEER - c.STRUCTURE * c.FACTORY - c.ECONOMIC end)
    P('T3', 'tech', function(c) return c.TECH3 - c.MOBILE * c.ENGINEER - c.STRUCTURE * c.FACTORY - c.ECONOMIC + c.SUBCOMMANDER end)
    P('T4', 'tech', function(c) return c.EXPERIMENTAL end)
    -- kinds of unit
    P('LANDUNITS', 'kind', function(c) return Layer(c, 'LAND') end)
    P('AIR', 'kind', function(c) return c.AIR end)
    P('NAVAL', 'kind', function(c) return c.NAVAL end)
    P('BASE', 'kind', function(c) return Base(c) end)
    P('HOVER', 'kind', function(c) return c.MOBILE * c.HOVER - c.ENGINEER end)
    P('AMPHIBIOUS', 'kind', nil, nil, function(bp, has)
        local m = bp.Physics and bp.Physics.MotionType
        return has.MOBILE and has.LAND and not has.ENGINEER and (m == 'RULEUMT_Amphibious' or m == 'RULEUMT_AmphibiousFloating')
    end)
    P('SUBS', 'kind', function(c) return c.MOBILE * c.NAVAL * c.SUBMERSIBLE end)
    P('BOTS', 'kind', function(c) return c.MOBILE * c.BOT - c.ENGINEER end)
    -- each tech level of each layer
    for t = 1, 3 do
        local tier = Tier[t]
        P('LANDT' .. t, 'spam', function(c) return Layer(c, 'LAND') * c[tier] end)
        P('AIRT' .. t, 'spam', function(c) return Layer(c, 'AIR') * c[tier] end)
        P('NAVALT' .. t, 'spam', function(c) return Layer(c, 'NAVAL') * c[tier] end)
        P('BASET' .. t, 'spam', function(c) return Base(c) * c[tier] end)
    end
    -- shields, stealth, intelligence
    P('SHIELDLAND', 'shields', function(c) return c.MOBILE * c.LAND * c.SHIELD - c.DIRECTFIRE end, { 'ShieldGeneratorField' })
    P('SHIELDAIR', 'shields', function(c) return c.AIR * c.SHIELD end)
    P('SHIELDNAVAL', 'shields', function(c) return c.MOBILE * c.NAVAL * c.SHIELD end)
    P('SHIELDBASE', 'shields', function(c) return c.STRUCTURE * c.SHIELD end)
    P('STEALTHLAND', 'stealth', function(c) return c.MOBILE * c.LAND * c.COUNTERINTELLIGENCE - c.DIRECTFIRE - c.SCOUT end,
        { 'StealthGenerator', 'CloakingGenerator' })
    P('STEALTHAIR', 'stealth', function(c) return c.AIR * c.COUNTERINTELLIGENCE end)
    P('STEALTHNAVAL', 'stealth', function(c) return c.MOBILE * c.NAVAL * c.COUNTERINTELLIGENCE - c.DIRECTFIRE - c.ANTIAIR - c.ANTINAVY end)
    P('STEALTHBASE', 'stealth', function(c) return c.STRUCTURE * c.COUNTERINTELLIGENCE end)
    P('INTELLAND', 'intel', function(c) return c.MOBILE * c.LAND * c.SCOUT end)
    P('INTELAIR', 'intel', function(c) return c.MOBILE * c.AIR * (c.SCOUT + c.INTELLIGENCE) - c.EXPERIMENTAL end)
    P('INTELNAVAL', 'intel', function(c) return c.MOBILESONAR end)
    P('INTELBASE', 'intel', function(c) return c.STRUCTURE * (c.RADAR + c.SONAR + c.OMNI + c.OPTICS + c.INTELLIGENCE) - c.COUNTERINTELLIGENCE end)
    -- units made to kill one target
    P('SNIPEAIR', 'snipe', function(c) return c.AIR * (c.BOMBER + c.GROUNDATTACK) * c.TECH3 end)
    P('MINES', 'snipe', function(c) return c.MINE + c.xrb2308 end)
    P('SNIPERBOTS', 'snipe', function(c) return c.xal0305 + c.xsl0305 end)
    P('MOBILEBOMBS', 'snipe', function(c) return c.xrl0302 end)
    -- by weapon
    P('AALAND', 'antiair', function(c) return c.MOBILE * c.LAND * c.ANTIAIR - c.EXPERIMENTAL - c.ENGINEER end)
    P('AAAIR', 'antiair', function(c) return c.MOBILE * c.AIR * c.ANTIAIR - c.GROUNDATTACK - c.BOMBER - c.EXPERIMENTAL end)
    P('AANAVAL', 'antiair', function(c) return c.MOBILE * c.NAVAL * c.ANTIAIR - c.EXPERIMENTAL end)
    P('AABASE', 'antiair', function(c) return c.STRUCTURE * c.ANTIAIR end)
    P('TORPLAND', 'torpedo', function(c) return c.MOBILE * c.LAND * c.ANTINAVY - c.EXPERIMENTAL end)
    P('TORPAIR', 'torpedo', function(c) return c.AIR * c.ANTINAVY end)
    P('TORPNAVAL', 'torpedo', function(c) return c.MOBILE * c.NAVAL * c.ANTINAVY - c.EXPERIMENTAL end)
    P('TORPBASE', 'torpedo', function(c) return c.STRUCTURE * c.ANTINAVY end)
    P('DFLAND', 'direct', function(c) return c.MOBILE * c.LAND * c.DIRECTFIRE - c.ENGINEER end)
    P('DFBOTS', 'direct', function(c) return c.MOBILE * c.LAND * c.DIRECTFIRE * c.BOT end)
    P('DFAIR', 'direct', function(c) return c.AIR * c.BOMBER - c.ANTINAVY end)
    P('GUNSHIPS', 'direct', function(c) return c.AIR * c.GROUNDATTACK end)
    P('DFNAVAL', 'direct', function(c) return c.MOBILE * c.NAVAL * c.DIRECTFIRE end)
    P('DFBASE', 'direct', function(c) return c.STRUCTURE * c.DIRECTFIRE end)
    P('PDT1', 'direct', function(c) return c.STRUCTURE * c.DIRECTFIRE * c.TECH1 end)
    P('PDT2', 'direct', function(c) return c.STRUCTURE * c.DIRECTFIRE * c.TECH2 end)
    P('PDT3', 'direct', function(c) return c.STRUCTURE * c.DIRECTFIRE * c.TECH3 end)
    -- missiles
    P('TMD', 'missiles', function(c) return c.STRUCTURE * c.ANTIMISSILE * c.TECH2 end)
    P('TMLBASE', 'missiles', function(c) return c.STRUCTURE * c.TACTICALMISSILEPLATFORM end)
    P('TMLMOBILE', 'missiles', function(c) return c.MOBILE * c.LAND * c.SILO - c.ENGINEER - c.EXPERIMENTAL end)
    P('TMLNAVAL', 'missiles', function(c) return c.MOBILE * c.NAVAL * (c.SILO + c.INDIRECTFIRE) - c.NUKE + c.xas0306 end)
    P('NUKET3DEF', 'missiles', function(c) return c.STRUCTURE * c.ANTIMISSILE * c.TECH3 end)
    P('NUKET3ML', 'missiles', function(c) return c.STRUCTURE * c.NUKE * c.TECH3 end)
    P('NUKENAVAL', 'missiles', function(c) return c.NAVAL * c.NUKE end)
    P('NUKET4ML', 'missiles', function(c) return c.STRUCTURE * c.NUKE * c.EXPERIMENTAL end)
    -- artillery
    P('ARTYT1', 'artillery', function(c) return c.ARTILLERY * c.TECH1 end)
    P('ARTYT2', 'artillery', function(c) return c.ARTILLERY * c.TECH2 end)
    P('T3ARTY', 'artillery', function(c) return c.STRUCTURE * c.ARTILLERY * c.TECH3 end)
    P('T4ARTY', 'artillery', function(c) return c.ARTILLERY * c.EXPERIMENTAL end)
    -- single big items and tech 3 groups
    P('SATELLITE', 'big', function(c) return c.SATELLITE + c.ORBITALSYSTEM end)
    P('BOMBERST3', 'big', function(c) return c.AIR * c.BOMBER * c.TECH3 end)
    P('GUNSHIPST3', 'big', function(c) return c.AIR * c.GROUNDATTACK * c.TECH3 end)
    P('AAT3MOBILE', 'big', function(c) return c.MOBILE * c.LAND * c.ANTIAIR * c.TECH3 - c.ENGINEER + c.rrl0312 end)
    P('ARTYT3MOBILE', 'big', function(c) return c.MOBILE * c.LAND * c.INDIRECTFIRE * c.TECH3 - c.SILO - c.ENGINEER + c.xrl0005 end)
    -- economy
    P('MEX', 'economy', function(c) return c.STRUCTURE * c.MASSEXTRACTION end)
    P('PGEN', 'economy', function(c) return c.STRUCTURE * c.ENERGYPRODUCTION - c.xab1401 end)
    P('MASSFAB', 'economy', function(c) return c.STRUCTURE * c.MASSFABRICATION - c.xab1401 end)
    P('PARAGON', 'economy', function(c) return c.xab1401 end)
    -- builders and helpers
    P('ENGINEERS', 'builders', function(c) return c.MOBILE * c.ENGINEER - c.COMMAND - c.SUBCOMMANDER - c.POD end)
    P('ENGSTATIONS', 'builders', function(c) return c.ENGINEERSTATION end)
    P('ENGDRONES', 'builders', function(c) return c.POD end, { 'LeftPod', 'RightPod', 'Pod' })
    P('SACU', 'builders', function(c) return c.SUBCOMMANDER + c.GATE end)
    P('SUPPORTFACTORIES', 'builders', function(c) return c.REFORGEDSUPPORT end)
    P('TRANSPORTS', 'builders', function(c) return c.AIR * c.TRANSPORTATION - c.GROUNDATTACK end)
    -- upgrades of commanders and support commanders (no unit)
    P('ENHTELEPORT', 'upgrades', nil, { 'Teleporter' })
    P('ENHRAS', 'upgrades', nil, { 'ResourceAllocation', 'ResourceAllocationAdvanced' })
    P('ENHTML', 'upgrades', nil, { 'TacticalMissile', 'Missile', 'NaniteMissileSystem' })
    P('ENHNUKE', 'upgrades', nil, { 'TacticalNukeMissile' })
    P('ENHCLOAK', 'upgrades', nil, { 'CloakingGenerator' })
    -- factions (the original game's own names: whole factions; commanders are never built anyway)
    P('UEF', 'factions', function(c) return c.UEF end)
    P('AEON', 'factions', function(c) return c.AEON end)
    P('CYBRAN', 'factions', function(c) return c.CYBRAN end)
    P('SERAPHIM', 'factions', function(c) return c.SERAPHIM end)
    return list
end

-- the presets by key (made once a game: the categories are the session's)
local byKey = nil
function PresetList()
    if not byKey then
        byKey = { list = Presets() }
        for _, p in byKey.list do byKey[p.key] = p end
    end
    return byKey.list
end
function Preset(key)
    PresetList()
    return byKey[key]
end

-- every unit blueprint id the game has (a sorted list) and its blueprint
local function UnitIds()
    local ids = {}
    for _, id in EntityCategoryGetUnitList(categories.ALLUNITS) or {} do
        local low = type(id) == 'string' and string.lower(id)
        if low and __blueprints[low] then table.insert(ids, low) end
    end
    table.sort(ids)
    return ids
end
local function CategorySet(bp)
    local has = {}
    for _, k in bp.Categories or {} do has[k] = true end
    return has
end

-- The list resolved: { units = { [id] = true }, ids = sorted list, category = the units as one category (or nil),
-- enh = sorted enhancement names with their removal steps, presets = keys used, chained = ids added by upgrades,
-- unknown = names neither ours nor a unit or an enhancement, theirs = the original game's own names }.
-- `original`: the original game's own list (restrictedUnitsData's keys), names it keeps.
function Resolve(names, original)
    local none = categories.ALLUNITS - categories.ALLUNITS
    local c = setmetatable({}, { __index = function(_, name) return categories[name] or none end })
    local all = UnitIds()
    local bps, known = {}, {}
    for _, id in all do bps[id] = __blueprints[id]; known[id] = true end
    -- every enhancement name a unit has
    local enhNames = {}
    for _, id in all do
        for name, e in (bps[id].Enhancements or {}) do
            if type(name) == 'string' and type(e) == 'table' and name ~= 'Slots' then enhNames[name] = true end
        end
    end
    local out = { units = {}, ids = {}, enh = {}, presets = {}, chained = {}, unknown = {}, theirs = {} }
    local units, enh, cat = out.units, {}, nil
    local function AddUnit(id) units[id] = true end
    for _, raw in names or {} do
        local name = type(raw) == 'string' and raw or tostring(raw)
        local p = Preset(name)
        local low = string.lower(name)
        if p then
            table.insert(out.presets, name)
            if p.units then
                local pc = p.units(c)
                cat = cat and (cat + pc) or pc
            end
            if p.test then
                for _, id in all do
                    if p.test(bps[id], CategorySet(bps[id])) then AddUnit(id) end
                end
            end
            for _, e in p.enh or {} do enh[e] = true end
        elseif known[low] then
            AddUnit(low)
            -- (the ready-fitted support commanders made from it)
            for _, id in all do
                if string.find(id, low .. '_rf_', 1, true) == 1 then AddUnit(id) end
            end
        elseif enhNames[name] then
            enh[name] = true
        elseif original and original[name] then
            table.insert(out.theirs, name)
        else
            table.insert(out.unknown, name)
        end
    end
    if cat then
        for _, id in EntityCategoryGetUnitList(cat) or {} do
            if type(id) == 'string' then AddUnit(string.lower(id)) end
        end
    end
    -- the upgrade chain: a unit upgraded from a restricted structure is restricted, all along the chain
    local direct = {}
    for id in units do direct[id] = true end
    local grew = true
    while grew do
        grew = false
        for _, id in all do
            local from = bps[id].General and bps[id].General.UpgradesFrom
            from = type(from) == 'string' and string.lower(from) or nil
            if not units[id] and from and from ~= 'none' and units[from] then
                local fromHas = CategorySet(bps[from])
                if fromHas.STRUCTURE then
                    units[id] = true
                    grew = true
                end
            end
        end
    end
    for _, id in all do
        if units[id] then
            table.insert(out.ids, id)
            if not direct[id] then table.insert(out.chained, id) end
        end
    end
    for _, id in out.ids do
        out.category = out.category and (out.category + c[id]) or c[id]
    end
    for name in enh do
        table.insert(out.enh, name)
        table.insert(out.enh, name .. 'Remove')
    end
    table.sort(out.enh)
    return out
end
