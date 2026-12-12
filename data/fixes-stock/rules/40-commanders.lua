-- [cmd] Commanders' new enhancement rows (ours, 2026-12-11; task Q3-sim area "Commanders", built from the plain-words
-- descriptions in the clean-room notes sim.md F-sim-208 to F-sim-211 and balance.md / balance.csv's rows for the two new
-- upgrades and the new fields). A file of the Reforged blueprint layer (data/fixes-stock/rules; its hook of
-- /lua/system/Blueprints.lua runs it in a Reforged game only, after the game's own blueprints and the balance rows,
-- before any mod's). The behaviours are the commanders' Reforged hooks (data/fixes-stock/reforged-hook/commanders/
-- units/<id>/<id>_script.lua). What it adds or changes:
--   - Cybran commander (url0001): a new middle step on the Back slot, Nano-Repair System (NanoRepairSystem: 1500 mass,
--     45000 energy, time 1500, 1500 more health, 50 regeneration; needs the stealth generator) and its removal (which
--     takes the stealth generator off too); the cloaking generator now needs it, and its removal takes all three off;
--     the torpedo launcher's sonar radius (NewSonarRadius 60);
--   - Aeon commander (ual0001): a second gun-range upgrade, Advanced Quantum Disruptor (CrysalisBeamAdvanced: 900 mass,
--     31000 energy, time 1100, range 35; needs the first, on the LCH slot) and its removal (both range upgrades off);
--   - Seraphim commander (xsl0001): for both regeneration auras, the units they reach (ReforgedUnitCategories), the
--     ceiling of the regeneration they give by kind (ReforgedRegenCaps) and the health the commander gains
--     (ReforgedOwnerHealth). (Their radius, rate, floor, health factor and the commander's regeneration are the
--     balance rows'.)
-- The names shown are the game's own text where it has one (its keys), else ours; the icons the original's.
-- An enhancement a mod took away is left alone (a row needs its base: a warning says which).

local function Copy(v)
    if type(v) ~= 'table' then return v end
    local c = {}
    for k, x in v do c[k] = Copy(x) end
    return c
end

local AuraUnits = { 'BUILTBYTIER3FACTORY', 'BUILTBYQUANTUMGATE', 'NEEDMOBILEBUILD', 'TRANSPORTATION', 'FIELDENGINEER' }

-- (one entry function, ReforgedCommanderRows(bps), so the tests can run it on a table of their own)
local function ReforgedCommanderRows(bps)
    local done = 0
    local function Enh(id, name)
        local bp = bps.Unit and bps.Unit[id]
        local e = bp and bp.Enhancements and bp.Enhancements[name]
        if not e then WARN('Reforged commanders: ', id, ' has no enhancement ', name, ': its rows left out') end
        return e, bp
    end

    -- Cybran commander
    local stealth, url = Enh('url0001', 'StealthGenerator')
    if stealth then
        url.Enhancements.NanoRepairSystem = {
            BuildCostEnergy = 45000, BuildCostMass = 1500, BuildTime = 1500,
            Icon = 'srs', Name = '<LOC enhancements_0099>Nano-Repair System',
            NewHealth = 1500, NewRegenRate = 50,
            Prerequisite = 'StealthGenerator', Slot = 'Back',
            ShowBones = Copy(stealth.ShowBones), UpgradeEffectBones = Copy(stealth.UpgradeEffectBones),
        }
        url.Enhancements.NanoRepairSystemRemove = {
            BuildCostEnergy = 1, BuildCostMass = 1, BuildTime = 0.1,
            Icon = 'srs', Name = '<LOC enhancements_0100>Remove Nano-Repair System',
            HideBones = Copy(stealth.ShowBones),
            Prerequisite = 'NanoRepairSystem', Slot = 'Back',
            RemoveEnhancements = { 'StealthGenerator', 'NanoRepairSystem', 'NanoRepairSystemRemove' },
        }
        done = done + 2
        local cloak = Enh('url0001', 'CloakingGenerator')
        if cloak then
            cloak.Prerequisite = 'NanoRepairSystem'
            done = done + 1
        end
        local cloakRemove = Enh('url0001', 'CloakingGeneratorRemove')
        if cloakRemove then
            cloakRemove.RemoveEnhancements = { 'StealthGenerator', 'NanoRepairSystem', 'CloakingGenerator', 'CloakingGeneratorRemove' }
            done = done + 1
        end
    end
    local torpedo = Enh('url0001', 'NaniteTorpedoTube')
    if torpedo then
        torpedo.NewSonarRadius = 60
        done = done + 1
    end

    -- Aeon commander
    local beam, ual = Enh('ual0001', 'CrysalisBeam')
    if beam then
        ual.Enhancements.CrysalisBeamAdvanced = {
            BuildCostEnergy = 31000, BuildCostMass = 900, BuildTime = 1100,
            Icon = 'cba', Name = 'Advanced Quantum Disruptor',
            NewMaxRadius = 35,
            Prerequisite = 'CrysalisBeam', Slot = 'LCH',
            ShowBones = Copy(beam.ShowBones), UpgradeEffectBones = Copy(beam.UpgradeEffectBones),
            UpgradeUnitAmbientBones = Copy(beam.UpgradeUnitAmbientBones),
        }
        ual.Enhancements.CrysalisBeamAdvancedRemove = {
            BuildCostEnergy = 1, BuildCostMass = 1, BuildTime = 0.1,
            Icon = 'cba', Name = 'Remove Advanced Quantum Disruptor',
            HideBones = Copy(beam.ShowBones),
            Prerequisite = 'CrysalisBeamAdvanced', Slot = 'LCH',
            RemoveEnhancements = { 'CrysalisBeam', 'CrysalisBeamAdvanced', 'CrysalisBeamAdvancedRemove' },
        }
        done = done + 2
    end

    -- Seraphim commander
    local auras = {
        RegenAura = { caps = { TECH1 = 10, TECH2 = 15, TECH3 = 25, EXPERIMENTAL = 40, SUBCOMMANDER = 30 }, health = 500 },
        AdvancedRegenAura = { caps = { TECH1 = 20, TECH2 = 50, TECH3 = 120, EXPERIMENTAL = 240, SUBCOMMANDER = 140 }, health = 1500 },
    }
    for _, name in { 'RegenAura', 'AdvancedRegenAura' } do
        local aura = Enh('xsl0001', name)
        if aura then
            aura.ReforgedUnitCategories = Copy(AuraUnits)
            aura.ReforgedRegenCaps = Copy(auras[name].caps)
            aura.ReforgedOwnerHealth = auras[name].health
            done = done + 1
        end
    end
    return done
end
-- (for the tests: the entry function as a global; rawset, as these states' globals are strict)
rawset(_G, 'ReforgedCommanderRows', ReforgedCommanderRows)

-- (globals are strict in these states: rawget, so a state without the layer reads nil)
local Step = rawget(_G, 'ReforgedBlueprintStep')
if Step then
    Step('commander enhancement rows', function(bps)
        LOG('Reforged commanders: ', ReforgedCommanderRows(bps), ' enhancement rows')
    end)
end
