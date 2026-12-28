-- LOUD AI for Reforged: the small things the AI expects of the game's script environment. Done once, when the first
-- LOUD brain starts (LOUD AI by Sprouto and the LOUD team; see CREDITS). Written for this project.

local prepared = false

-- LOUD's own "*AI DEBUG ..." messages (the generator sends them here): printed only when the game option LOUDDebug is '1'
-- (they are plentiful: thousands of lines in a long game); the AI's real warnings are not touched.
local debugOn = nil
rawset(_G, 'LoudDebug', function(...)
    if debugOn == nil then
        debugOn = ((ScenarioInfo and ScenarioInfo.Options and ScenarioInfo.Options.LOUDDebug) == '1')
    end
    if debugOn then LOG(unpack(arg)) end
end)

function Prepare()
    if prepared then return end
    prepared = true
    -- the AI rounds with math.round (the original game's scripts have none)
    if not math.round then
        math.round = function(n, places)
            local m = 10 ^ (places or 0)
            return math.floor(n * m + 0.5) / m
        end
    end
    if not math.clamp then
        math.clamp = function(n, lo, hi) if n < lo then return lo elseif n > hi then return hi end return n end
    end
    -- the commander's thoughts over its head (LOUD's SimSync): the AI calls this in the middle of its fights and flights
    if rawget(_G, 'FloatingEntityText') == nil then rawset(_G, 'FloatingEntityText', function(id, text) end) end
    -- the categories the AI's scripts name that this game's blueprints never use (LOUD's own units carry some): empty
    -- categories, so that the scripts' sums and differences of categories work and match nothing; the names are logged
    local missing = {}
    for _, name in import('/moho64ui/loud/audit_ids.lua').Cats do
        if categories[name] == nil then
            categories[name] = categories.ALLUNITS - categories.ALLUNITS
            table.insert(missing, name)
        end
    end
    if missing[1] then LOG("LOUD AI: categories this game does not have, made empty: " .. table.concat(missing, ' ')) end
    -- the AI adds the blueprints' threat numbers (units that carry none count as 0, as the game's own threat sums do)
    local filled = 0
    for id, bp in __blueprints do
        local d = bp.Defense
        if d and bp.Economy then
            for _, k in { 'AirThreatLevel', 'SurfaceThreatLevel', 'SubThreatLevel', 'EconomyThreatLevel' } do
                if d[k] == nil then d[k] = 0 filled = filled + 1 end
            end
        end
    end
    if filled > 0 then LOG("LOUD AI: " .. filled .. " threat numbers missing in the blueprints are 0") end
    -- and the numbers LOUD's own rules are made for, beside them
    import('/moho64ui/loud/threat.lua').Apply()
    -- the AI's lists (builders, templates): into tables of their own
    import('/moho64ui/loud/registry.lua').Make()
    -- the cheat buffs' base definitions (our buff.lua, over the original's)
    import('/moho64ui/loud/buff.lua')
    local lok, lwhy = pcall(function() import('/moho64ui/loud/registry.lua').LoadAll() end)
    if not lok then WARN("LOUD AI: its lists did not load: " .. tostring(lwhy)) end
    -- the unit-id audit: which unit ids of the AI's lists this game cannot build (a line in the log)
    local ok, why = pcall(function() import('/moho64ui/loud/audit.lua').Run() end)
    if not ok then WARN("LOUD AI: the unit-id audit did not run: " .. tostring(why)) end
end
