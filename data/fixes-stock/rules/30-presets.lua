-- [cmd] Support commander presets (ours, 2026-12-11; task AQ item 1, built from the plain-words descriptions in
-- the clean-room notes sim-p1.md F-sim-007 and F-sim-008 and ui-p1.md F-ui-006). A file of the Reforged blueprint
-- layer (data/fixes-stock/rules; its hook of /lua/system/Blueprints.lua runs it in a Reforged game only, after the
-- game's own blueprints and before any mod's). Beside each faction's plain support commander the quantum gateway
-- builds ready-made ones that come out already fitted with a set of the game's own enhancements:
--   - each is a copy of the faction's support commander (uel0301, ual0301, url0301, xsl0301): the same gateways build
--     it, it keeps every category of the plain one (SUBCOMMANDER and the rest), its model and its script;
--   - its mass, energy and build time are the plain one's plus its enhancements' own;
--   - its teleport costs what the plain one's does (its teleport factors scaled down by plain cost over its cost), and
--     it gains veterancy as a plain one with the same upgrades does (Reforged.VetMassMult scaled the same way);
--   - it carries a category per enhancement (the enhancement's own name), REFORGEDPRESET for them all and one of its
--     own (REFORGEDPRESET_<KEY>), so a restriction can take out a preset, all presets, or every preset holding an
--     enhancement;
--   - it sorts right after the plain one in the gateway's menu, in the order below; its name says the preset, its
--     help text and its abilities list the upgrades;
--   - ReforgedPreset = { Base = plain id, Key = our key, Enhancements = { ... } } tells the simulation (our hook of
--     /lua/sim/Unit.lua) to fit them one tick after it is finished, at no cost, and what to show while it is built.
-- Our own ids, stable because replays and build queues store them: <plain id>_rf_<key> (uel0301_rf_eco ...). An
-- enhancement a preset names that the plain unit lacks (a mod's change) is left out with a warning; a preset left with
-- none is not made.
-- (One entry function, ReforgedMakePresets(bps), so the tests can run it on a table of their own.)

local Presets = {
    uel0301 = {
        { key = 'eco', name = 'Resource', enhancements = { 'ResourceAllocation' } },
        { key = 'combat', name = 'Combat', enhancements = { 'AdvancedCoolingUpgrade', 'HighExplosiveOrdnance' } },
        { key = 'engineer', name = 'Engineer', enhancements = { 'Pod' } },
        { key = 'heavy', name = 'Heavy Combat', enhancements = { 'AdvancedCoolingUpgrade', 'HighExplosiveOrdnance', 'Shield' } },
        { key = 'bubble', name = 'Bubble Shield', enhancements = { 'Shield', 'ShieldGeneratorField' } },
        { key = 'intel', name = 'Intel and Jamming', enhancements = { 'RadarJammer', 'SensorRangeEnhancer' } },
    },
    ual0301 = {
        { key = 'eco', name = 'Resource', enhancements = { 'ResourceAllocation' } },
        { key = 'combat', name = 'Light Combat', enhancements = { 'StabilitySuppressant' } },
        { key = 'engineer', name = 'Engineer', enhancements = { 'EngineeringFocusingModule' } },
        { key = 'regen', name = 'Regenerating Combat', enhancements = { 'StabilitySuppressant', 'SystemIntegrityCompensator' } },
        { key = 'shield', name = 'Shielded Combat', enhancements = { 'StabilitySuppressant', 'Shield' } },
        { key = 'heavy', name = 'Heavy Shielded Combat', enhancements = { 'StabilitySuppressant', 'Shield', 'ShieldHeavy' } },
    },
    url0301 = {
        { key = 'eco', name = 'Resource', enhancements = { 'ResourceAllocation' } },
        { key = 'combat', name = 'Combat', enhancements = { 'EMPCharge', 'FocusConvertor' } },
        { key = 'engineer', name = 'Engineer', enhancements = { 'Switchback' } },
        { key = 'heavy', name = 'Self-Repairing Combat', enhancements = { 'EMPCharge', 'FocusConvertor', 'SelfRepairSystem' } },
        { key = 'stealth', name = 'Stealth', enhancements = { 'StealthGenerator' } },
        { key = 'cloak', name = 'Cloaked Combat', enhancements = { 'FocusConvertor', 'StealthGenerator', 'CloakingGenerator' } },
        { key = 'antiair', name = 'Anti-Air', enhancements = { 'NaniteMissileSystem' } },
    },
    xsl0301 = {
        { key = 'combat', name = 'Combat', enhancements = { 'EnhancedSensors' } },
        { key = 'engineer', name = 'Engineer', enhancements = { 'EngineeringThroughput' } },
        { key = 'regen', name = 'Regenerating Combat', enhancements = { 'EnhancedSensors', 'DamageStabilization' } },
        { key = 'advanced', name = 'Advanced Combat', enhancements = { 'EnhancedSensors', 'DamageStabilization', 'Overcharge' } },
        { key = 'heavy', name = 'Heavy Shielded Combat', enhancements = { 'Overcharge', 'Shield', 'DamageStabilization' } },
        { key = 'missile', name = 'Missile', enhancements = { 'EngineeringThroughput', 'Missile' } },
    },
}
-- the place in the gateway's menu after the plain one, by key (the lighter first, then the heavier)
local Order = { eco = 1, combat = 2, engineer = 3, heavy = 4, regen = 4, shield = 5, advanced = 5, bubble = 5,
    stealth = 5, cloak = 6, intel = 6, missile = 7, antiair = 8 }

local function Copy(t)
    if type(t) ~= 'table' then return t end
    local out = {}
    for k, v in t do out[k] = Copy(v) end
    return out
end

-- a game text without its translation tag ("<LOC x>Personal Shield" -> "Personal Shield")
local function Plain(text)
    if type(text) ~= 'string' then return '' end
    return (string.gsub(text, '^<LOC [^>]*>', ''))
end

-- the enhancements in an order where each one's prerequisite (when the preset has it too) comes before it
local function InOrder(list, all)
    local out, placed = {}, {}
    local function Place(name, depth)
        if placed[name] or depth > 8 then return end
        local pre = all[name] and all[name].Prerequisite
        for _, other in list do
            if other == pre then Place(pre, depth + 1) end
        end
        placed[name] = true
        table.insert(out, name)
    end
    for _, name in list do Place(name, 0) end
    return out
end

-- What a preset costs, from the plain one's blueprint as it stands: writes into bp.Economy and bp.Reforged
local function Costs(bp, base, fitted)
    local all, econ = base.Enhancements or {}, base.Economy or {}
    -- the cost: the plain one's and its enhancements'
    local mass, energy, time = econ.BuildCostMass or 0, econ.BuildCostEnergy or 0, econ.BuildTime or 0
    for _, name in fitted do
        local e = all[name]
        mass = mass + (e.BuildCostMass or 0)
        energy = energy + (e.BuildCostEnergy or 0)
        time = time + (e.BuildTime or 0)
    end
    bp.Economy = bp.Economy or {}
    bp.Economy.BuildCostMass = mass
    bp.Economy.BuildCostEnergy = energy
    bp.Economy.BuildTime = time
    -- a teleport as cheap as the plain one's (the cost is the unit's cost times these factors)
    if mass > 0 then bp.Economy.TeleportMassMod = (econ.TeleportMassMod or 0.01) * (econ.BuildCostMass or 0) / mass end
    if energy > 0 then bp.Economy.TeleportEnergyMod = (econ.TeleportEnergyMod or 0.01) * (econ.BuildCostEnergy or 0) / energy end
    -- veterancy as a plain one's with the same upgrades fitted by hand: the Reforged balance's veterancy goes by
    -- mass killed, its levels its Reforged.VetMassMult times the unit's mass (2 for a support commander that
    -- names none), so the factor is scaled down by plain cost over its cost (levels given as masses stay)
    if mass > 0 and (econ.BuildCostMass or 0) > 0 then
        bp.Reforged = bp.Reforged or {}
        if not bp.Reforged.VetMassLevels then
            bp.Reforged.VetMassMult = ((base.Reforged and base.Reforged.VetMassMult) or 2) * econ.BuildCostMass / mass
        end
    end
end

-- The presets of one plain support commander: the new blueprints, made with `store` (ReforgedNewUnit in a game)
local function Make(baseId, base, list, store)
    local made = {}
    local all = base.Enhancements or {}
    for _, p in list do
        local fitted = {}
        for _, name in p.enhancements do
            if type(all[name]) == 'table' then
                table.insert(fitted, name)
            else
                WARN('Reforged presets: ', baseId, ' has no enhancement ', name, ' for its ', p.key, ' preset: left out')
            end
        end
        if fitted[1] then
            fitted = InOrder(fitted, all)
            local id = baseId .. '_rf_' .. p.key
            local bp = Copy(base)
            bp.BlueprintId = id
            bp.Source = '/units/' .. baseId .. '/' .. id .. '_unit.bp'
            -- the plain one's script and model (a file of ours has none of its own)
            bp.ScriptModule = '/units/' .. baseId .. '/' .. baseId .. '_script.lua'
            bp.Display = bp.Display or {}
            bp.Display.MeshBlueprint = '/units/' .. baseId .. '/' .. baseId .. '_mesh'
            bp.Display.Mesh = nil
            Costs(bp, base, fitted)
            local names = {}
            for _, name in fitted do table.insert(names, Plain(all[name].Name)) end
            -- the categories: the plain one's, each enhancement's, all presets', this preset's
            bp.Categories = bp.Categories or {}
            for _, name in fitted do table.insert(bp.Categories, name) end
            table.insert(bp.Categories, 'REFORGEDPRESET')
            table.insert(bp.Categories, 'REFORGEDPRESET_' .. string.upper(p.key))
            -- the menu: right after the plain one, in our order
            bp.BuildIconSortPriority = (base.BuildIconSortPriority or 10) + (Order[p.key] or 9) / 10
            local plainName = Plain(base.Description)
            if plainName == '' then plainName = 'Support Armored Command Unit' end
            bp.Description = plainName .. ' (' .. p.name .. ' preset)'
            bp.General = bp.General or {}
            bp.Interface = bp.Interface or {}
            bp.Interface.HelpText = plainName .. ' (' .. p.name .. ' preset). Comes out of the gateway fitted with: ' .. table.concat(names, ', ') .. '.'
            bp.Display.Abilities = bp.Display.Abilities or {}
            for _, n in names do table.insert(bp.Display.Abilities, 'Upgrade: ' .. n) end
            bp.ReforgedPreset = { Base = baseId, Key = p.key, Name = p.name, Enhancements = fitted }
            local stored = store(bp)
            if stored then table.insert(made, id) end
        end
    end
    return made
end

-- The entry function: every faction's presets into the loader's table `bps` (bps.Unit[id]); `store` makes one (a
-- game's ReforgedNewUnit unless given). Returns the ids made.
local function ReforgedMakePresets(bps, store)
    store = store or rawget(_G, 'ReforgedNewUnit')
    if not store then return {} end
    local made = {}
    for _, baseId in { 'uel0301', 'ual0301', 'url0301', 'xsl0301' } do
        local base = bps and bps.Unit and bps.Unit[baseId]
        if base then
            for _, id in Make(baseId, base, Presets[baseId], store) do table.insert(made, id) end
        end
    end
    return made
end

-- TODO 246 A mission lays the original's mod "Campaign Branch" over these rules: the plain support commanders get the mission's
-- numbers (health, damage, cost ...), and it does not know our presets. The parts of a unit that mod has are taken over from the
-- plain one as it then is; the upgrades' cost comes on top as always. Called by the loader after that mod (package "core"),
-- so in no other game. Returns the ids changed.
local MissionParts = { 'AI', 'Defense', 'Economy', 'Intel', 'Physics', 'Weapon' }
local function ReforgedPresetsAsPlain(bps)
    local done = {}
    for _, baseId in { 'uel0301', 'ual0301', 'url0301', 'xsl0301' } do
        local base = bps.Unit[baseId]
        for _, p in Presets[baseId] do
            local bp = bps.Unit[baseId .. '_rf_' .. p.key]
            if base and bp and bp.ReforgedPreset then
                for _, part in MissionParts do bp[part] = Copy(base[part]) end
                Costs(bp, base, bp.ReforgedPreset.Enhancements)
                table.insert(done, bp.BlueprintId)
            end
        end
    end
    return done
end
rawset(_G, 'ReforgedPresetsAsPlain', ReforgedPresetsAsPlain)

-- (for the tests: the entry function as a global; rawset, as these states' globals are strict)
rawset(_G, 'ReforgedMakePresets', ReforgedMakePresets)

-- (globals are strict in these states: rawget, so a state without the layer reads nil)
local Step = rawget(_G, 'ReforgedBlueprintStep')
if Step then
    Step('support commander presets', function(bps)
        local made = ReforgedMakePresets(bps)
        LOG('Reforged presets: ', table.getn(made), ' support commander presets')
    end)
end
