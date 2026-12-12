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
--      the registration, all as the original does them.
-- So the Reforged rules are the base, and every mod's change lands on top of them.
--
-- Reforged changes to the game's scripts (the sim's units, weapons, shields...) are hooks of the same kind in
-- data/fixes-stock/reforged-hook/<package>/<game path>.lua, joined after the engine's fix files in every state of a
-- Reforged game, one package after another in name order (this file is package "core"; the balance's is "balance").

local ReforgedSteps = {}

-- A change of the Reforged rules: fn(bps) runs once, after the game's own blueprints are loaded and before any
-- mod's. Steps run in the order they are registered (the files' sorted order, then each file's own order).
function ReforgedBlueprintStep(name, fn)
    if type(name) ~= 'string' or type(fn) ~= 'function' then
        WARN('Reforged rules: ReforgedBlueprintStep wants a name and a function, got ', tostring(name), ', ', tostring(fn))
        return
    end
    table.insert(ReforgedSteps, { name = name, fn = fn })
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
        for k, file in DiskFindFiles(m.location, '*.bp') do
            BlueprintLoaderUpdateProgress()
            LOG("applying blueprint mod " .. file)
            safecall("loading mod blueprint " .. file, doscript, file)
        end
    end

    BlueprintLoaderUpdateProgress()
    LOG('Extracting mesh blueprints.')
    ExtractAllMeshBlueprints()

    BlueprintLoaderUpdateProgress()
    LOG('Modding blueprints.')
    ModBlueprints(original_blueprints)

    BlueprintLoaderUpdateProgress()
    LOG('Registering blueprints...')
    RegisterAllBlueprints(original_blueprints)
    original_blueprints = nil

    LOG('Blueprints loaded')
end
