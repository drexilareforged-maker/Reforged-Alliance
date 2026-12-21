-- LOUD AI for Reforged: the tables of the AI's builders (written for this project; the lists themselves are LOUD's).
-- /moho64ui/loud/registry.lua
-- LOUD's builder files call global constructors (Builder, BuilderGroup, PlatoonTemplate, BaseBuilderTemplate) that store
-- what they are given in global tables. The original game has such tables of its own, for its own AIs, under the same
-- names. Here the AI's files use names of their own (Loud...: made when this folder was made) and this file makes
-- them: a game with the LOUD AI keeps the original's tables as they were.

local loaded = false

local function Callable(fn)
    local t = {}
    setmetatable(t, { __call = function(self, def) return fn(def) end })
    return t
end

local function Merge(into, from)
    for k, v in from do into[k] = v end
end

function Make()
    if rawget(_G, 'LoudBuilders') then return end
    rawset(_G, 'LoudBuilders', {})
    rawset(_G, 'LoudBuilderGroups', {})
    rawset(_G, 'LoudPlatoonTemplates', {})
    rawset(_G, 'LoudBaseBuilderTemplates', {})

    rawset(_G, 'LoudBuilder', Callable(function(def)
        if type(def) ~= 'table' or not def.BuilderName or not def.Priority or not def.BuilderType then
            WARN("LOUD AI: a Builder lacks its name, priority or type: " .. tostring(type(def) == 'table' and def.BuilderName))
            return
        end
        local all = LoudBuilders
        if all[def.BuilderName] then Merge(all[def.BuilderName], def) else all[def.BuilderName] = def end
        if not def.BuilderData then def.BuilderData = {} end
        return def.BuilderName
    end))

    rawset(_G, 'LoudBuilderGroup', Callable(function(def)
        if type(def) ~= 'table' or not def.BuilderGroupName or not def.BuildersType then
            WARN("LOUD AI: a BuilderGroup lacks its name or type")
            return
        end
        local t = def.BuildersType
        if t ~= 'EngineerBuilder' and t ~= 'FactoryBuilder' and t ~= 'PlatoonFormBuilder' then
            WARN("LOUD AI: a BuilderGroup of a wrong type: " .. tostring(def.BuilderGroupName))
            return
        end
        local all = LoudBuilderGroups
        if all[def.BuilderGroupName] then Merge(all[def.BuilderGroupName], def) else all[def.BuilderGroupName] = def end
        return def.BuilderGroupName
    end))

    rawset(_G, 'LoudPlatoonTemplate', Callable(function(def)
        if type(def) ~= 'table' or not def.Name or (not def.GlobalSquads and not def.FactionSquads) then
            WARN("LOUD AI: a PlatoonTemplate lacks its name or squads")
            return
        end
        LoudPlatoonTemplates[def.Name] = def
        return def.Name
    end))

    rawset(_G, 'LoudBaseBuilderTemplate', Callable(function(def)
        if type(def) ~= 'table' or not def.BaseTemplateName or not def.Builders or not def.ExpansionFunction or not def.BaseSettings then
            WARN("LOUD AI: a BaseBuilderTemplate is not complete: " .. tostring(type(def) == 'table' and def.BaseTemplateName))
            return
        end
        local all = LoudBaseBuilderTemplates
        if all[def.BaseTemplateName] then Merge(all[def.BaseTemplateName], def) else all[def.BaseTemplateName] = def end
        return def.BaseTemplateName
    end))
end

-- the files of the AI's lists, in the order its start-up had: platoon templates, builders, base templates
function LoadAll()
    if loaded then return end
    loaded = true
    Make()
    for _, dir in { 'platoontemplates', 'aibuilders', 'aibasetemplates' } do
        for _, file in DiskFindFiles('/moho64ui/loud/ai/' .. dir, '*.lua') do
            import(file)
        end
    end
    local counts = { 0, 0, 0, 0 }
    for _ in LoudBuilders do counts[1] = counts[1] + 1 end
    for _ in LoudBuilderGroups do counts[2] = counts[2] + 1 end
    for _ in LoudPlatoonTemplates do counts[3] = counts[3] + 1 end
    for _ in LoudBaseBuilderTemplates do counts[4] = counts[4] + 1 end
    LOG(string.format("LOUD AI: lists loaded: %d builders, %d builder groups, %d platoon templates, %d base templates",
        counts[1], counts[2], counts[3], counts[4]))
    -- the groups a base template names must exist
    for name, t in LoudBaseBuilderTemplates do
        for _, g in t.Builders do
            if not LoudBuilderGroups[g] then WARN("LOUD AI: base template " .. name .. " names a builder group that is not there: " .. tostring(g)) end
        end
    end
end
