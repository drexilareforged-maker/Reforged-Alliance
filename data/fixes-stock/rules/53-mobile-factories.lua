-- [reforged-rules] (2026-12-11, builder fact) Mobile factories build through a factory of their own (clean-room sim.md
-- group D: F-sim-374, with 376 to 378), the blueprint half. Run by the Reforged blueprint layer in a Reforged game
-- only. The behaviour is in the Reforged hook package "mobile-factories"
-- (data/fixes-stock/reforged-hook/mobile-factories: /lua/defaultunits.lua and the seven units' scripts), the
-- interface's half in /moho64ui/reforged/mobilefactories.lua.
--   * zxa0002, the factory helper (the balance table's rows for it): a hidden, untargetable tech 3 factory
--     structure with 100000 health, no footprint, no size, no vision and no unit cap cost, buildable on every layer.
--   * Each mobile factory (the Fatboy, the Atlantis, the Tempest, the CZAR and the three carriers) is marked
--     EXTERNALFACTORY and gets its own factory, <id>f: the helper with the unit's build rate, what it can build, its
--     faction, name and help text, and a selection box over the back of the unit (0.95 of its width, a quarter of its
--     depth, its centre 0.35 of the depth behind the middle), where its brackets show when it is selected (the order
--     panel's button selects it: /moho64ui/reforged/mobilefactories.lua; a box drawn over the unit takes the unit).
local Parents = { 'uel0401', 'ues0401', 'uas0401', 'uaa0310', 'uas0303', 'urs0303', 'xss0303' }

local Factions = { UEF = true, AEON = true, CYBRAN = true, SERAPHIM = true }

local function Copy(v)
    if type(v) ~= 'table' then return v end
    local c = {}
    for k, x in v do c[k] = Copy(x) end
    return c
end

-- the helper: the balance table's values, and what every factory unit needs besides
local function Helper(mesh)
    return {
        BlueprintId = 'zxa0002',
        Source = '/units/zxa0002/zxa0002_unit.bp',
        ScriptModule = '/lua/defaultunits.lua',
        ScriptClass = 'ReforgedExternalFactoryUnit',
        Description = 'Factory module',
        Categories = { 'CONSTRUCTION', 'DRAGBUILD', 'EXTERNALFACTORYUNIT', 'FACTORY', 'RALLYPOINT', 'SELECTABLE',
            'SHOWQUEUE', 'SORTCONSTRUCTION', 'STRUCTURE', 'TECH3', 'UNSPAWNABLE', 'UNTARGETABLE' },
        Defense = { ArmorType = 'Normal', Health = 100000, MaxHealth = 100000 },
        Display = mesh,
        Economy = {
            BuildCostEnergy = 1600, BuildCostMass = 160, BuildRate = 0, BuildTime = 400,
            MaxBuildDistance = 10000, BuildableCategory = {},
        },
        Footprint = { SizeX = 0, SizeZ = 0, OccupancyCaps = 0 },
        General = {
            CapCost = 0,
            Classification = 'RULEUC_Factory',
            CommandCaps = {
                RULEUCC_Guard = true, RULEUCC_Move = true, RULEUCC_Patrol = true, RULEUCC_Pause = true,
                RULEUCC_RetaliateToggle = true, RULEUCC_Stop = true,
            },
            -- (a box drawn over its unit takes the unit alone: the box keeps the units of the lowest priority, and
            -- the factory's sits beside its unit's)
            SelectionPriority = 6,
            TechLevel = 'RULEUTL_Secret',
            UnitName = 'Factory module',
        },
        Intel = { VisionRadius = 0, WaterVisionRadius = 0 },
        Interface = { HelpText = 'Factory module' },
        LifeBarRender = false,
        LifeBarHeight = 0,
        LifeBarSize = 0,
        Physics = {
            BuildOnLayerCaps = {
                LAYER_Air = true, LAYER_Land = true, LAYER_Orbit = true, LAYER_Seabed = true, LAYER_Sub = true,
                LAYER_Water = true,
            },
            MotionType = 'RULEUMT_None',
        },
        SelectionYOffset = 0,
        SizeSphere = 0,
        SizeX = 0,
        SizeY = 0,
        SizeZ = 0,
    }
end

-- (the model of the unit itself, hidden by the factory's script: a factory unit must have one; the mesh blueprint the
-- unit's own inline mesh becomes, Blueprints.lua ExtractMeshBlueprint, named so the loader's order doesn't matter.
-- Uniform scale 1.6, the notes' value for the factory's model; a hidden model is neither drawn nor pointed at, and
-- only its root bone, where the factory hangs, is used)
local function Mesh(parent)
    local d = parent.Display or {}
    local mesh = type(d.MeshBlueprint) == 'string' and d.MeshBlueprint
        or string.gsub(string.lower(parent.Source), '_[a-z]+%.bp$', '_mesh')
    return { MeshBlueprint = mesh, UniformScale = 1.6, BuildAttachBone = 0 }
end

ReforgedBlueprintStep('mobile factories', function(bps)
    local made = 0
    local first = nil
    for _, id in ipairs(Parents) do
        local p = bps.Unit[id]
        if p then
            first = first or p
            local fid = id .. 'f'
            local bp = Helper(Mesh(p))
            bp.BlueprintId = fid
            bp.Source = '/units/' .. fid .. '/' .. fid .. '_unit.bp'
            bp.Economy.BuildRate = p.Economy and p.Economy.BuildRate or 0
            bp.Economy.BuildableCategory = Copy(p.Economy and p.Economy.BuildableCategory or {})
            bp.General.FactionName = p.General and p.General.FactionName
            bp.General.Icon = p.General and p.General.Icon
            bp.General.UnitName = p.General and p.General.UnitName or bp.General.UnitName
            bp.Description = p.Description or bp.Description
            bp.Interface.HelpText = p.Interface and p.Interface.HelpText or p.Description or bp.Interface.HelpText
            for _, c in p.Categories or {} do
                if Factions[c] then table.insert(bp.Categories, c) end
            end
            local w = p.SelectionSizeX or p.SizeX or 1
            local d = p.SelectionSizeZ or p.SizeZ or 1
            bp.SelectionSizeX = 0.95 * w
            bp.SelectionSizeZ = 0.25 * d
            bp.SelectionCenterOffsetX = 0
            -- (the factory itself stands 1 past the back of the unit's collision box, ReforgedExFacBehind in the
            -- package's /lua/defaultunits.lua: its box is put back over the unit)
            local behind = (p.SizeZ or 0) * 0.5 - (p.CollisionOffsetZ or 0) + 1
            bp.SelectionCenterOffsetZ = behind - 0.35 * d
            bp.SelectionThickness = p.SelectionThickness
            bp.Reforged = { ExternalFactoryOf = id }
            if ReforgedNewUnit(bp) then
                made = made + 1
                p.Categories = p.Categories or {}
                table.insert(p.Categories, 'EXTERNALFACTORY')
                p.Reforged = p.Reforged or {}
                p.Reforged.ExternalFactory = fid
            end
        end
    end
    if first then ReforgedNewUnit(Helper(Mesh(first))) end
    LOG('Reforged mobile factories: ', made, ' of ', table.getn(Parents), ' given a factory')
end)
