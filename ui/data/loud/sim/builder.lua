-- Builders: the LOUD AI's "jobs to be done" (units for a factory to build, platoons to form, tasks for engineers).
-- Our own file for the LOUD AI folder, 2026; written from what LOUD's version does.
--
-- A builder spec is a table:
--   Priority = number, BuilderName = string, BuilderType = string, BuilderData = table,
--   BuilderConditions = list of { function, { arguments } } (or { name, function, { arguments } })

-- the arguments of a condition that are the word 'LocationType' are replaced by the real location's name
local function FillLocation(args, locationType)
    if args then
        for i, word in args do
            if word == 'LocationType' then args[i] = locationType end
        end
    end
end

-- a copy of a builder's data with the word 'LocationType' replaced by the location's name; false when the data is empty
local function ResolveData(self, locationType, data)
    data = data or LoudBuilders[self.BuilderName].BuilderData
    local out = false
    for key, value in data do
        out = out or {}
        if type(value) == 'table' then
            out[key] = ResolveData(self, locationType, value)
        elseif value == 'LocationType' then
            out[key] = locationType
        else
            out[key] = value
        end
    end
    return out or nil
end

-- true when a spec is for this army's faction (a spec with no FactionIndex is for every faction)
local function ForMyFaction(data, brain)
    return (not data.FactionIndex) or data.FactionIndex == brain.FactionIndex
end

Builder = Class {

    Create = function(self, brain, data, locationType, builderType)
        self.Priority = data.Priority
        self.PriorityFunction = data.PriorityFunction
        self.BuilderName = data.BuilderName
        self.BuilderType = builderType
        self.RTBLocation = data.RTBLocation
        self:SetupBuilderConditions(brain, data, locationType)
        return true
    end,

    -- every condition becomes a key of the army's conditions monitor, which evaluates it now and then
    SetupBuilderConditions = function(self, aiBrain, data, locationType)
        self.BuilderConditions = {}
        if not data.BuilderConditions then return end
        local monitor = aiBrain.ConditionsMonitor
        local n = 0
        for _, spec in data.BuilderConditions do
            local cond = table.deepcopy(spec)
            if type(cond[1]) == 'function' then
                FillLocation(cond[2], locationType)
            else
                FillLocation(cond[3], locationType)    -- (a condition may have no arguments)
            end
            n = n + 1
            self.BuilderConditions[n] = monitor.GetConditionKey(monitor, unpack(cond))
        end
    end,

    -- a priority change is temporary (the old value is kept so it can come back) or permanent
    SetPriority = function(builder, val, temporary)
        if ScenarioInfo.PriorityDialog then
            LOG("*AI DEBUG " .. builder.BuilderName .. " Set to " .. val .. "  from " .. builder.Priority .. " temporary is " .. repr(temporary) .. " on tick " .. GetGameTick())
        end
        if temporary then
            builder.OldPriority = builder.OldPriority or builder.Priority
        else
            builder.OldPriority = nil
        end
        builder.Priority = val
    end,

    -- back to the priority the builder had before a temporary change; nothing happens when there was none
    ResetPriority = function(self, manager)
        local old = self.OldPriority
        if not old then return end
        if ScenarioInfo.PriorityDialog then
            LOG("*AI DEBUG " .. manager.ManagerType .. " " .. manager.LocationType .. " " .. self.BuilderName .. " Reset to " .. old .. " on tick " .. GetGameTick())
        end
        manager:SetBuilderPriority(self.BuilderName, old, false)
        self.OldPriority = nil
    end,

    GetBuilderData = function(self, locationType, builderData)
        return ResolveData(self, locationType, builderData)
    end,
}

function CreateBuilder(brain, data, locationType, builderType)
    local made = Builder()
    if made:Create(brain, data, locationType, builderType) then return made end
    return false
end

local BuilderCreate = Builder.Create

-- Factory builders: what a factory is told to build.
FactoryBuilder = Class(Builder) {
    Create = function(self, brain, data, locationType)
        if ForMyFaction(data, brain) then
            BuilderCreate(self, brain, data, locationType)
            return true
        end
        return false
    end,
}

function CreateFactoryBuilder(brain, data, locationType)
    local made = FactoryBuilder()
    if made and made:Create(brain, data, locationType) then return made end
    return false
end

-- When a platoon made by a builder is destroyed its instance is given back to the builder it came from.
local function ReleaseInstance(brain, platoon)
    local aiBrain = brain or platoon:GetBrain()
    local which = platoon.BuilderManager
    local managerName = 'PlatoonFormManager'
    if which == 'EM' then managerName = 'EngineerManager' end
    if which == 'FBM' then managerName = 'FactoryManager' end
    local list = aiBrain.BuilderManagers[platoon.BuilderLocation][managerName]['BuilderData'][platoon.BuilderType]['Builders']
    if not list then return end
    for _, b in list do
        if b.BuilderName == platoon.BuilderName then
            b.InstanceAvailable = b.InstanceAvailable + 1
            b.InstanceCount[platoon.BuilderInstance] = false
            if ScenarioInfo.InstanceDialog then
                LOG("*AI DEBUG " .. aiBrain.Nickname .. " resetting " .. platoon.BuilderName .. " instances to " .. b.InstanceAvailable)
            end
            return
        end
    end
end

-- Platoon builders: platoons to form. A builder has a number of "instances": platoons of it that may exist at once.
PlatoonBuilder = Class(Builder) {

    Create = function(builder, manager, brain, data, locationType)
        if not ForMyFaction(data, brain) then return false end
        BuilderCreate(builder, brain, data, locationType)
        local count = data.InstanceCount or 1
        builder.InstanceCount = {}
        for i = 1, count do builder.InstanceCount[i] = false end
        builder.InstanceAvailable = count
        return true
    end,

    -- Uses up a free instance for a platoon that is about to be formed (false when none is free). Two engineers may reach
    -- for the same instance; one gets it and the other passes through without setting anything.
    -- The platoon's destroy callback is what gives the instance back.
    StoreHandle = function(builder, platoon, manager, BuilderType)
        for i, taken in builder.InstanceCount do
            if not taken then
                builder.InstanceCount[i] = true
                platoon.BuilderName = builder.BuilderName
                platoon.BuilderType = BuilderType
                platoon.BuilderLocation = manager.LocationType
                platoon.BuilderManager = manager.ManagerType
                platoon.BuilderInstance = i
                platoon.EventCallbacks.OnDestroyed = platoon.EventCallbacks.OnDestroyed or {}
                table.insert(platoon.EventCallbacks.OnDestroyed, ReleaseInstance)
                builder.InstanceAvailable = builder.InstanceAvailable - 1
                return true
            end
        end
        return false
    end,
}

local PlatoonBuilderCreate = PlatoonBuilder.Create

function CreatePlatoonBuilder(manager, brain, data, locationType)
    local made = PlatoonBuilder()
    if made:Create(manager, brain, data, locationType) then return made end
    return false
end

-- Engineer builders: a task for engineers.
EngineerBuilder = Class(PlatoonBuilder) {
    Create = function(self, manager, brain, data, locationType)
        if not ForMyFaction(data, brain) then return false end
        PlatoonBuilderCreate(self, manager, brain, data, locationType)
        return true
    end,

    -- (the list of kinds this army can build: the shared entry in LoudBuilders stays whole for the other armies)
    GetBuilderData = function(self, locationType, builderData)
        local out = ResolveData(self, locationType, builderData)
        if out and not builderData and self.BuildStructures and out.Construction then
            out.Construction.BuildStructures = table.copy(self.BuildStructures)
        end
        return out
    end,
}

-- May the structure stand on or in water? Air pads, power plants, fabricators, anti-nukes and the tech 2 guns may in LOUD, here
-- on land only: LOUD's layouts of naval bases put them on water, where such a job would be tried again and again.
-- (the engine gives the layers as one name or as bits: 1 land, 2 seabed, 4 below the surface, 8 water)
local function OnWater(id)
    local caps = __blueprints[id].Physics.BuildOnLayerCaps
    if caps == 'Seabed' or caps == 'Sub' or caps == 'Water' then return true end
    local bits = tonumber(caps)
    return bits ~= nil and math.mod(math.floor(bits / 2), 8) > 0
end
local WaterLayouts = { NavalExpansionBase = true, NavalDefensivePoint = true, NavalPerimeterDefenseTemplate = true }

-- The structures an engineer task lists are kinds ('T1Resource'); they become, for this army's faction, the real unit ids
-- the army may build (restricted ones left out, and the faction's own replacement added). A task with no unit it can
-- build is not made.
function CreateEngineerBuilder(manager, brain, data, locationType)
    local made = EngineerBuilder()
    if not made then return false end

    local wanted = data.BuilderData.Construction.BuildStructures
    if wanted then
        local Game = import('/moho64ui/loud/game.lua')
        local GetTemplateReplacement = import('/moho64ui/loud/ai/altaiutilities.lua').GetTemplateReplacement
        local table_of_kinds = import('/moho64ui/loud/buildingtemplates.lua').BuildingTemplates[brain.FactionIndex]
        local custom = ScenarioInfo.CustomUnits
        local idLists, kinds = {}, {}
        local wet = WaterLayouts[data.BuilderData.Construction.BaseTemplate or false]

        for _, kind in wanted do
            local ids = {}
            for _, row in table_of_kinds do
                if row[1] == kind and row[2] ~= nil and __blueprints[row[2]] and not Game.UnitRestricted(false, row[2]) and (not wet or OnWater(row[2])) then
                    table.insert(ids, row[2])
                end
            end
            if custom[kind][brain.FactionName] then
                local swap = GetTemplateReplacement(kind, brain.FactionName, custom[kind][brain.FactionName])
                if swap and not Game.UnitRestricted(false, swap[1][2]) then
                    table.insert(ids, swap[1][2])
                end
            end
            if ids[1] then
                table.insert(idLists, ids)
                table.insert(kinds, kind)
            end
        end

        if not idLists[1] then return false end
        if wanted[1] == 'T4EconExperimental' and kinds[1] ~= wanted[1] then return false end -- (its shields and guns alone are no job)
        made.BuildStructures = kinds
    end

    if made:Create(manager, brain, data, locationType) then return made end
    return false
end
