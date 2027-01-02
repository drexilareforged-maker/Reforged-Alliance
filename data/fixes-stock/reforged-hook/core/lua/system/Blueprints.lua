-- [reforged-rules] (2026-12-11, builder bal) The Reforged blueprint layer. A Reforged hook (package "core"): the engine
-- joins it to the end of the original game's /lua/system/Blueprints.lua (one chunk: this sees its file-level locals)
-- only in the rules state of a Reforged game (the lobby's ReforgedMode is not 'vanilla'), which the engine always
-- loads with its fixes (Sim::RulesFixesWanted, Sim::JoinReforgedHooks). A Vanilla game never reads this file, and its
-- LoadBlueprints stays the original's.
--
-- The engine also sets the global __reforged_rules = true in every state of a Reforged game that has the layer (the
-- rules states before /lua/ruleinit.lua, the sim state before /lua/simInit.lua), for scripts shared by both modes that
-- need to know. Globals are strict (config.lua), so read it with rawget(_G, '__reforged_rules').
--
-- In a Reforged game the load runs in this order:
--   1. the game's own .bp files (the original's loop);
--   2. the Reforged rules: each .lua file at the top of data/fixes-stock/rules, in sorted order (the engine gives
--      them to this state as its own scripts at /lua/reforged/rules/<file>, and lists them in __reforged_rules_files;
--      files in its subfolders are modules for those files to doscript, never run by the layer itself). A file
--      registers its changes with ReforgedBlueprintStep(name, function(bps) ... end); the steps then run in the
--      order they were registered, each given the loader's table (bps.Unit[id], bps.Projectile[id], ...; unit ids
--      lower case);
--   3. the mods' .bp files (replacements and Merge = true), the mesh blueprints, ModBlueprints (mods' hooks), and
--      the registration, all as the original does them. ([campaign141] The original's own campaign mod excepted: what
--      a weapon may shoot at stays the Reforged rules', KeepTargets below, and the few numbers of KeptFields.)
--   4. steps registered with ReforgedModUnitsStep(name, function(bps, ids) ... end): after all of it, for the units the mods
--      brought (ids: theirs, sorted), things every building of the game has and a mod may have left out (70-range-rings.lua).
-- So the Reforged rules are the base, and every mod's change lands on top of them.
--
-- Reforged changes to the game's scripts (the sim's units, weapons, shields...) are hooks of the same kind in
-- data/fixes-stock/reforged-hook/<package>/<game path>.lua, joined after the engine's fix files in every state of a
-- Reforged game, one package after another in name order (this file is package "core"; the balance's is "balance").

local ReforgedSteps = {}
local ReforgedModSteps = {}
local OwnUnits = {}   -- id -> true: the units there are before the mods'

-- A change of the Reforged rules: fn(bps) runs once, after the game's own blueprints are loaded and before any
-- mod's. Steps run in the order they are registered (the files' sorted order, then each file's own order).
function ReforgedBlueprintStep(name, fn)
    if type(name) ~= 'string' or type(fn) ~= 'function' then
        WARN('Reforged rules: ReforgedBlueprintStep wants a name and a function, got ', tostring(name), ', ', tostring(fn))
        return
    end
    table.insert(ReforgedSteps, { name = name, fn = fn })
end

-- The same for the units mods bring: fn(bps, ids) runs once after the mods' files and hooks, just before the registration.
function ReforgedModUnitsStep(name, fn)
    table.insert(ReforgedModSteps, { name = name, fn = fn })
end

local function RunModUnitsSteps()
    local ids = {}
    for id, bp in original_blueprints.Unit do
        if type(id) == 'string' and type(bp) == 'table' and not OwnUnits[id] then table.insert(ids, id) end
    end
    table.sort(ids)
    if ids[1] then
        for _, step in ipairs(ReforgedModSteps) do
            safecall('Reforged rules, units of mods: ' .. step.name, step.fn, original_blueprints, ids)
        end
    end
    ReforgedModSteps, OwnUnits = {}, {}
end

-- A unit of the Reforged rules' own (for a step): bp.BlueprintId (lower case) and bp.Source (the path a unit of
-- that id would have, e.g. '/units/xyz0001/xyz0001_unit.bp') must be given, since a file of ours has no path in
-- the game's files to name it by. Returns the blueprint stored, or nil.
function ReforgedNewUnit(bp)
    if type(bp) ~= 'table' or type(bp.BlueprintId) ~= 'string' or type(bp.Source) ~= 'string' then
        WARN('Reforged rules: ReforgedNewUnit wants a blueprint with BlueprintId and Source')
        return nil
    end
    bp.BlueprintId = string.lower(bp.BlueprintId)
    StoreBlueprint('Unit', bp)
    return original_blueprints.Unit[bp.BlueprintId]
end

local function RunReforgedRules()
    local files = rawget(_G, '__reforged_rules_files') or {}
    local run = 0
    for _, file in ipairs(files) do
        -- (only the folder's own files: /lua/reforged/rules/<name>.lua, no further '/')
        if not string.find(string.sub(file, string.len('/lua/reforged/rules/') + 1), '/', 1, true) then
            safecall('Reforged rules file ' .. file, doscript, file)
            run = run + 1
        end
    end
    for _, step in ipairs(ReforgedSteps) do
        BlueprintLoaderUpdateProgress()
        safecall('Reforged rules step ' .. step.name, step.fn, original_blueprints)
    end
    LOG('Reforged rules: ', run, ' file(s), ', table.getn(ReforgedSteps), ' step(s) applied to the game\'s own blueprints')
    ReforgedSteps = {}
    for id in original_blueprints.Unit do OwnUnits[id] = true end
end

-- [campaign141] (2026-12-26, bug post 1586554130011394151) A mission runs with the original's "Campaign Branch" mod, its unit
-- numbers of 2007. Its weapon entries also carry what each weapon may not shoot at, as it was then: the Fatboy's, the
-- Monkeylord's and the Czar's torpedoes went for hovercraft, which no torpedo can hit, and the Colossus' claws for commanders
-- and buildings. In a Reforged game the numbers are the mission's, those rules are not: remembered before the mod's files
-- and put back after them (by the weapon's label).
local CampaignBranchUid = '6aafe20a-e851-11db-b8be-ecc755d89593'
local TargetFields = { 'TargetRestrictDisallow', 'TargetRestrictOnlyAllow' }
local function KeepTargets()
    local kept = {}
    for id, bp in original_blueprints.Unit do
        local rows = {}
        for _, w in bp.Weapon or {} do
            if type(w) == 'table' and type(w.Label) == 'string' and not rows[w.Label] then
                rows[w.Label] = { w.TargetRestrictDisallow or '', w.TargetRestrictOnlyAllow or '' }
            end
        end
        kept[id] = rows
    end
    return function()
        local n = 0
        for id, rows in kept do
            for _, w in (original_blueprints.Unit[id] or {}).Weapon or {} do
                local row = type(w) == 'table' and rows[w.Label or '']
                if row then
                    for i, field in TargetFields do
                        if (w[field] or '') ~= row[i] then
                            w[field] = row[i]
                            n = n + 1
                        end
                    end
                end
            end
        end
        LOG('Reforged rules: a mission: ', n, ' weapon target rule(s) kept')
    end
end

-- Single numbers the mission's mod sets back that stay the Reforged rules' (a list: only what is named here).
local KeptFields = {
    -- (TODO 271) the Novax satellite's real size, for the build effects (rules/54-novax.lua)
    { unit = 'xea0002', part = 'Physics', fields = { 'MeshExtentsX', 'MeshExtentsY', 'MeshExtentsZ' } },
    -- (suggestion post 1586043050444988497) the Aeon tier 2 gunship's burst: four strong shots every 4.8 s where the mod has
    -- a steady stream, the same damage per second (65). Its range, health and price stay the mission's.
    { unit = 'uaa0203', weapon = 'Turret', fields = { 'Damage', 'DamageRadius', 'MuzzleSalvoDelay', 'MuzzleVelocity', 'RateOfFire' } },
}
local function KeepFields()
    local function Part(row)
        local bp = original_blueprints.Unit[row.unit] or {}
        if row.part then return bp[row.part] end
        for _, w in bp.Weapon or {} do
            if type(w) == 'table' and w.Label == row.weapon then return w end
        end
    end
    local kept = {}
    for i, row in ipairs(KeptFields) do
        local from = Part(row)
        kept[i] = {}
        for _, f in ipairs(row.fields) do kept[i][f] = from and from[f] end
    end
    return function()
        for i, row in ipairs(KeptFields) do
            local to = Part(row)
            for _, f in ipairs(row.fields) do
                if to and kept[i][f] ~= nil then to[f] = kept[i][f] end
            end
        end
    end
end

-- The original's LoadBlueprints with step 2 between the game's own blueprints and the mods'.
function LoadBlueprints()
    LOG('Loading blueprints...')
    InitOriginalBlueprints()

    for i, dir in {'/effects', '/env', '/meshes', '/projectiles', '/props', '/units'} do
        for k, file in DiskFindFiles(dir, '*.bp') do
            BlueprintLoaderUpdateProgress()
            safecall("loading blueprint " .. file, doscript, file)
        end
    end

    RunReforgedRules()

    for i, m in __active_mods do
        local restore = type(m.uid) == 'string' and string.lower(m.uid) == CampaignBranchUid and KeepTargets()
        local fields = restore and KeepFields()
        for k, file in DiskFindFiles(m.location, '*.bp') do
            BlueprintLoaderUpdateProgress()
            LOG("applying blueprint mod " .. file)
            safecall("loading mod blueprint " .. file, doscript, file)
        end
        if restore then
            safecall('keeping the weapon target rules', restore)
            safecall('keeping the Reforged numbers a mission takes', fields)
            -- (TODO 246: the support commanders' presets get the mission's numbers too, rules/30-presets.lua)
            local AsPlain = rawget(_G, 'ReforgedPresetsAsPlain')
            if AsPlain then
                safecall('support commander presets in a mission', function()
                    LOG('Reforged presets: a mission: ', table.getn(AsPlain(original_blueprints)), ' support commander presets take its numbers')
                end)
            end
        end
    end

    BlueprintLoaderUpdateProgress()
    LOG('Extracting mesh blueprints.')
    ExtractAllMeshBlueprints()

    BlueprintLoaderUpdateProgress()
    LOG('Modding blueprints.')
    ModBlueprints(original_blueprints)
    RunModUnitsSteps()

    BlueprintLoaderUpdateProgress()
    LOG('Registering blueprints...')
    RegisterAllBlueprints(original_blueprints)
    original_blueprints = nil

    LOG('Blueprints loaded')
end
