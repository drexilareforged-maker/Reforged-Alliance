-- [supcom-fork] (2026-12-11, builder fact) Reforged mode: HQ and support factories, the blueprint half. Run by the Reforged
-- blueprint layer (data/fixes-stock/hook/lua/system/Blueprints.lua) in a Reforged game only, after 10-balance.lua,
-- once the game's own blueprints are loaded and before any mod's. The rules in play are the sim's half
-- (data/fixes-stock/hook/lua/sim/Unit.lua, "HQ and support factories"); the interface's is
-- /moho64ui/reforged/factories_ui.lua.
--
-- What it does to the blueprints:
--   * The game's own tech 2 and tech 3 factories (<faction>0201..0203, 0301..0303) become the HQs: the category
--     REFORGEDHQ, the numbers of factories/data.lua, and ReforgedFactory = { kind = 'hq', ... }.
--   * 24 support factories of our own ids, one per faction, tech and layer: <faction>0211..0213 (tech 2 land, air,
--     naval) and <faction>0311..0313 (tech 3). Each is its HQ's blueprint, with its own numbers, the HQ's model,
--     script and icons (the player's own install's, read where the HQ's are), and:
--       - tech 2: upgraded from the tech 1 factory (General.UpgradesFrom), built directly by tech 2/3 engineers and
--         commanders with the tech 2/3 engineering suite; it upgrades to the tech 3 support factory;
--       - tech 3: upgraded from the tech 2 support factory only (BUILTBYREFORGEDSUPPORT), built directly by tech 3
--         engineers and commanders; an HQ never offers it.
--     The armies' restrictions (no support factory without an HQ, what a support factory may build) are the sim's.
--   * Economy.ReforgedUpgradeDifference = true on the HQs, the support factories and the other units the balance
--     table flags (the Cybran tech 1 land factory, shield chain and engineering stations, the UEF tech 2 engineering
--     station): an upgrade into one costs the difference in mass and energy (the sim's GetBuildCosts).
--   * The UEF air and naval factories (HQ and support) also build the UEF field engineer, by the category it has.
doscript '/lua/reforged/rules/factories/data.lua'

-- (the original's four factions: the id prefix and the faction category)
local Factions = { { 'ueb', 'UEF' }, { 'uab', 'AEON' }, { 'urb', 'CYBRAN' }, { 'xsb', 'SERAPHIM' } }
-- (the layers: the id's last digit, the category, the words)
local Layers = { { '1', 'LAND' }, { '2', 'AIR' }, { '3', 'NAVAL' } }
-- the other units an upgrade into which costs the difference (the balance table's rows of that rule)
local AlsoDifference = { 'urb0101', 'urb4204', 'urb4205', 'urb4206', 'urb4207', 'xeb0204', 'xrb0204', 'xrb0304' }

local function SetPath(bp, path, value)
    local t, from = bp, 1
    while true do
        local dot = string.find(path, '.', from, true)
        if not dot then break end
        local key = string.sub(path, from, dot - 1)
        if type(t[key]) ~= 'table' then t[key] = {} end
        t = t[key]
        from = dot + 1
    end
    t[string.sub(path, from)] = value
end

local function ApplyRows(bp, id)
    local n = 0
    for _, row in ipairs(ReforgedFactoryRows[id] or {}) do
        SetPath(bp, row[1], row[2])
        n = n + 1
    end
    return n
end

local function Has(list, value)
    for _, v in ipairs(list or {}) do
        if v == value then return true end
    end
    return false
end

local function Add(list, value)
    if not Has(list, value) then table.insert(list, value) end
end

local function Without(list, drop)
    local out = {}
    for _, v in ipairs(list or {}) do
        if not drop[v] then table.insert(out, v) end
    end
    return out
end

-- '<LOC key>Words' -> 'Words'
local function Plain(text)
    if type(text) ~= 'string' then return nil end
    return (string.gsub(text, '^<LOC [^>]*>', ''))
end

-- One support factory made from its HQ's blueprint (the HQ as the game loaded it: before the HQ's own changes below).
local function MakeSupport(hq, fac, cat, tech, layer, layerCat)
    local hqId = fac .. '0' .. tech .. '0' .. layer
    local id = fac .. '0' .. tech .. '1' .. layer
    local t1 = fac .. '010' .. layer
    local bp = table.deepcopy(hq)
    bp.BlueprintId = id
    bp.Source = '/units/' .. id .. '/' .. id .. '_unit.bp'
    bp.Merge = nil

    -- the HQ's model, script and wreck: the mesh blueprints the HQ's own inline mesh becomes (Blueprints.lua
    -- ExtractMeshBlueprint and the wreck and build meshes made from it), named here so the order the loader takes
    -- the units in doesn't matter
    local mesh = string.gsub(string.lower(hq.Source), '_[a-z]+%.bp$', '_mesh')
    bp.Display = bp.Display or {}
    bp.Display.Mesh = nil
    bp.Display.MeshBlueprint = mesh
    bp.Display.MeshBlueprintWrecked = mesh .. '_wreck'
    bp.Display.BuildMeshBlueprint = mesh .. '_build'
    bp.ScriptModule = string.gsub(string.lower(hq.Source), '_[a-z]+%.bp$', '_script.lua')
    bp.ScriptClass = nil

    -- what it is and what builds it
    local drop = { REFORGEDHQ = true }
    if tech == 3 then drop.BUILTBYTIER2FACTORY = true end
    bp.Categories = Without(hq.Categories, drop)
    Add(bp.Categories, 'REFORGEDSUPPORT')
    if tech == 2 then
        Add(bp.Categories, 'BUILTBYTIER2ENGINEER')
        Add(bp.Categories, 'BUILTBYTIER2COMMANDER')
    else
        Add(bp.Categories, 'BUILTBYREFORGEDSUPPORT')
    end
    Add(bp.Categories, 'BUILTBYTIER3ENGINEER')
    Add(bp.Categories, 'BUILTBYTIER3COMMANDER')

    -- what it builds: its HQ's list; a tech 2 one upgrades to the tech 3 support factory, not the HQ
    bp.Economy = bp.Economy or {}
    if tech == 2 then
        local hqUpgrade = 'BUILTBYTIER2FACTORY ' .. cat .. ' STRUCTURE ' .. layerCat
        local list = {}
        for _, line in ipairs(bp.Economy.BuildableCategory or {}) do
            if line == hqUpgrade then
                table.insert(list, 'BUILTBYREFORGEDSUPPORT ' .. cat .. ' STRUCTURE ' .. layerCat)
            else
                table.insert(list, line)
            end
        end
        bp.Economy.BuildableCategory = list
    end
    -- [rebuild141] the wrecks it is rebuilt on: its own, its HQ's, and a tech 2 one those of tech 3, as the original's
    -- tech 1 factory takes the wrecks of tech 2 and 3 (Apply below adds the support factories' to that one)
    bp.Economy.RebuildBonusIds = { id, hqId }
    if tech == 2 then
        table.insert(bp.Economy.RebuildBonusIds, fac .. '031' .. layer)
        table.insert(bp.Economy.RebuildBonusIds, fac .. '030' .. layer)
    end

    bp.General = bp.General or {}
    if tech == 2 then
        bp.General.UpgradesFrom = t1
        bp.General.UpgradesTo = fac .. '031' .. layer
    else
        bp.General.UpgradesFrom = fac .. '021' .. layer
        bp.General.UpgradesTo = nil
    end
    bp.General.UpgradesFromBase = nil

    -- its name: "Support" and the HQ's words, "Support Land Factory" (plain words: no line of the game's string tables
    -- names it)
    bp.Description = 'Support ' .. (Plain(hq.Description) or 'Factory')
    bp.Interface = bp.Interface or {}
    bp.Interface.HelpText = bp.Description
    if hq.UpgradeDesc then
        local text, n = string.gsub(Plain(hq.UpgradeDesc), 'Tech (%d) ', 'Tech %1 Support ', 1)
        bp.UpgradeDesc = n > 0 and text or (text .. ' (Support)')
    end

    bp.ReforgedFactory = { kind = 'support', faction = cat, layer = layerCat, tech = tech, hq = hqId }
    return bp
end

local function Apply(bps)
    local units = bps.Unit
    local made, hqs, rows = 0, 0, 0
    for _, f in ipairs(Factions) do
        local fac, cat = f[1], f[2]
        for tech = 2, 3 do
            for _, l in ipairs(Layers) do
                local layer, layerCat = l[1], l[2]
                local hqId = fac .. '0' .. tech .. '0' .. layer
                local hq = units[hqId]
                if not hq or type(hq.Source) ~= 'string' then
                    WARN('Reforged factories: no blueprint ', hqId, ': its support factory is not made')
                else
                    local support = MakeSupport(hq, fac, cat, tech, layer, layerCat)
                    local id = support.BlueprintId
                    rows = rows + ApplyRows(support, id)
                    support.Economy.ReforgedUpgradeDifference = true
                    if cat == 'UEF' and layerCat ~= 'LAND' then
                        Add(support.Economy.BuildableCategory, 'BUILTBYLANDTIER' .. tech .. 'FACTORY UEF MOBILE CONSTRUCTION')
                    end
                    if ReforgedNewUnit(support) then
                        made = made + 1
                        local first = units[fac .. '010' .. layer]  -- [rebuild141]
                        if first and first.Economy and first.Economy.RebuildBonusIds then Add(first.Economy.RebuildBonusIds, id) end
                    end

                    -- the HQ
                    rows = rows + ApplyRows(hq, hqId)
                    hq.Categories = hq.Categories or {}
                    Add(hq.Categories, 'REFORGEDHQ')
                    hq.Economy = hq.Economy or {}
                    hq.Economy.ReforgedUpgradeDifference = true
                    if cat == 'UEF' and layerCat ~= 'LAND' then
                        hq.Economy.BuildableCategory = hq.Economy.BuildableCategory or {}
                        Add(hq.Economy.BuildableCategory, 'BUILTBYLANDTIER' .. tech .. 'FACTORY UEF MOBILE CONSTRUCTION')
                    end
                    hq.ReforgedFactory = { kind = 'hq', faction = cat, layer = layerCat, tech = tech, hq = hqId }
                    hqs = hqs + 1
                end
            end
        end
    end
    for _, id in ipairs(AlsoDifference) do
        local bp = units[id]
        if bp then
            bp.Economy = bp.Economy or {}
            bp.Economy.ReforgedUpgradeDifference = true
        end
    end
    LOG('Reforged factories: ', hqs, ' HQ(s), ', made, ' support factories, ', rows, ' value(s) set')
    ReforgedFactoryRows = nil
end

ReforgedBlueprintStep('factories', Apply)
