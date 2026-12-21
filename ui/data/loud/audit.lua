-- LOUD AI for Reforged: start-up checks (written for this project).
-- /moho64ui/loud/audit.lua
--   Run()          the unit ids the AI's lists name (audit_ids.lua, made when this folder was made) against this game's
--                  blueprints: a line in the log with the ids this game cannot build (not there, or a unit that cannot be
--                  built, as the Reforged mode or a mod changed them). The AI still starts; a builder whose unit is
--                  missing is skipped by its own build conditions.
--   MarkerCoverage()  how many markers of each kind the map has
--   MapSupported() true when the map has markers the AI paths by (see the note in the handoff): else the lobby's LOUD
--                  entry falls back to the Reforged AI, with a warning in the log

local Done = false

function Run()
    if Done then return end
    Done = true
    local ids = import('/moho64ui/loud/audit_ids.lua').Ids
    local missing, unbuildable, total = {}, {}, 0
    for id, uses in ids do
        total = total + 1
        local bp = __blueprints[id]
        if not bp then
            table.insert(missing, id)
        elseif not bp.Economy or not bp.Economy.BuildCostMass or bp.Economy.BuildCostMass <= 0 then
            if not (bp.CategoriesHash and bp.CategoriesHash.COMMAND) then table.insert(unbuildable, id) end
        end
    end
    table.sort(missing)
    table.sort(unbuildable)
    LOG(string.format("LOUD AI: unit-id audit: %d ids in the AI's lists, %d not in this game's blueprints, %d without a build cost",
        total, table.getn(missing), table.getn(unbuildable)))
    if missing[1] then LOG("LOUD AI: ids not in this game's blueprints: " .. table.concat(missing, ' ')) end
    if unbuildable[1] then LOG("LOUD AI: ids with no build cost: " .. table.concat(unbuildable, ' ')) end
end

local Kinds = {
    'Land Path Node', 'Amphibious Path Node', 'Water Path Node', 'Air Path Node',
    'Expansion Area', 'Large Expansion Area', 'Naval Area', 'Defensive Point', 'Naval Defensive Point',
    'Rally Point', 'Naval Rally Point', 'Mass', 'Hydrocarbon',
}

function MarkerCoverage()
    local count = {}
    local ok, markers = pcall(function() return import('/lua/sim/ScenarioUtilities.lua').GetMarkers() end)
    if ok and type(markers) == 'table' then
        for name, m in markers do
            local t = type(m) == 'table' and m.type
            if t then count[t] = (count[t] or 0) + 1 end
        end
    end
    return count
end

-- LOUD's base layouts need room round the start: the smallest of them wants 50 from the edge of the map. An army whose start
-- is nearer plays the Reforged AI (LOUD's own answer there is to destroy all its units).
function StartSupported(brain)
    local x, z = brain:GetArmyStartPos()
    local sx, sz = GetMapSize()
    if not x or not sx then return false end
    local margin = math.min(x, z, sx - x, sz - z)
    if margin < 50 then
        LOG(string.format("LOUD AI: army %d starts %.0f from the map's edge (LOUD's bases need 50)", brain:GetArmyIndex(), margin))
        return false
    end
    return true
end

-- The AI's attack paths are made from the path nodes of the map (land or amphibious): none, no LOUD AI there.
function MapSupported()
    if (ScenarioInfo.Options or {}).LOUDImportAll == '1' then ImportAll() end
    local c = MarkerCoverage()
    local nodes = (c['Land Path Node'] or 0) + (c['Amphibious Path Node'] or 0)
    local text = {}
    for _, k in Kinds do text[table.getn(text) + 1] = k .. '=' .. tostring(c[k] or 0) end
    LOG("LOUD AI: map markers: " .. table.concat(text, ', '))
    return nodes > 0, c
end

-- a test switch: the game option LOUDImportAll = '1' imports every file of this folder at the start and logs the ones that
-- fail to load (a syntax error or a missing module), all at once
local Files = {
    'adaptive','audit_ids','basetemplates','brain','brainmethods','buff','buildingtemplates','core','enhancedlobby','game','loudutilities',
    'platoon','registry','scenariotriggers','setup','setupparts','unithooks','utilities',
    'ai/aiaddbuildertable','ai/aiarchetype-managerloader','ai/aiattackutilities','ai/aibehaviors','ai/aibuildstructures',
    'ai/aiutilities','ai/altaiutilities','ai/extrasai','ai/sorianutilities','ai/transportutilities',
    'editor/economybuildconditions','editor/miscbuildconditions','editor/threatbuildconditions','editor/unitcountbuildconditions',
    'sim/brainconditionsmonitor','sim/builder','sim/buildermanager','sim/engineermanager','sim/factorybuildermanager','sim/platoonformmanager',
}

function ImportAll()
    import('/moho64ui/loud/core.lua').Prepare()
    local bad = 0
    for _, f in Files do
        local ok, why = pcall(import, '/moho64ui/loud/' .. f .. '.lua')
        if not ok then
            bad = bad + 1
            WARN("LOUD AI: import test: " .. f .. ": " .. tostring(why))
        end
    end
    LOG("LOUD AI: import test: " .. table.getn(Files) .. " files, " .. bad .. " failed")
end
