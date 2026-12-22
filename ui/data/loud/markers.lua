-- LOUD AI for Reforged: AI path markers for maps that lack them (written for this project; LOUD AI by Sprouto and the LOUD team,
-- see CREDITS, is the AI that reads them). /moho64ui/loud/markers.lua
--
-- The map file is never changed. At the start of a game with a LOUD army, Ensure() looks at the markers the map has and asks
-- the engine's generator (Remastered.GenerateMarkers, src/sim/marker_gen.cpp, method "LMG v1" in work/handoff/loudmarkers.md) for
-- the kinds it lacks, then adds them to the scenario's marker table, where the AI reads them. Everything the generator reads
-- is the same on every PC (terrain, water, map size, the start, mass and hydrocarbon markers, the map's own markers), and
-- everything it does is fixed-order integer work, so every PC in an online game makes the same markers.
--
-- Kinds the map has are kept as they are, whatever else is missing. A kind is made only when the map has none of it:
--   Land / Amphibious / Water / Air Path Node, Expansion Area + Large Expansion Area (both absent), Defensive Point,
--   Rally Point, Naval Area, Naval Defensive Point, Naval Rally Point.
-- (Points made from other points, such as the Defensive Points round the expansion sites, use the map's own sites when it
-- has them.) Mass, Hydrocarbon and the start markers are the map's and are never made.

local Info = nil

local Kinds = {
    'Land Path Node', 'Amphibious Path Node', 'Water Path Node', 'Air Path Node',
    'Expansion Area', 'Large Expansion Area', 'Defensive Point', 'Rally Point',
    'Naval Area', 'Naval Defensive Point', 'Naval Rally Point',
}

local function ArmyNumber(name)
    local _, _, n = string.find(name, '^ARMY_(%d+)$')
    return n and tonumber(n)
end

local function ByXZ(a, b)
    if a[1] ~= b[1] then return a[1] < b[1] end
    return a[2] < b[2]
end

-- the result of the first call is kept: { made = n, counts = {kind = n made}, have = {kind = n the map has}, hash, ms }
function Ensure()
    if Info then return Info end
    Info = { made = 0, counts = {}, have = {}, ran = false }
    ScenarioInfo.LoudMarkers = Info
    local Markers = import('/lua/sim/ScenarioUtilities.lua').GetMarkers()
    if type(Markers) ~= 'table' then return Info end

    -- a test switch: the game option LOUDMarkersForce = '1' removes the map's own markers of the kinds below first, so that the
    -- generated ones can be compared with them on the same map (never set in a normal game)
    if (ScenarioInfo.Options or {}).LOUDMarkersForce == '1' then
        local drop = {}
        for name, m in Markers do
            if type(m) == 'table' then
                for _, k in Kinds do if m.type == k then table.insert(drop, name) end end
            end
        end
        for _, name in drop do Markers[name] = nil end
        LOG("LOUD AI: test switch LOUDMarkersForce: " .. table.getn(drop) .. " of the map's own markers removed")
    end

    local have, starts, mass, hydro, exp, naval = {}, {}, {}, {}, {}, {}
    for name, m in Markers do
        if type(m) == 'table' and m.type and m.position then
            have[m.type] = (have[m.type] or 0) + 1
            local t = m.type
            if t == 'Mass' then table.insert(mass, { m.position[1], m.position[3] })
            elseif t == 'Hydrocarbon' then table.insert(hydro, { m.position[1], m.position[3] })
            elseif t == 'Expansion Area' or t == 'Large Expansion Area' then table.insert(exp, { m.position[1], m.position[3] })
            elseif t == 'Naval Area' then table.insert(naval, { m.position[1], m.position[3] })
            end
            local n = ArmyNumber(name)
            if n then table.insert(starts, { n, m.position[1], m.position[3] }) end
        end
    end
    Info.have = have
    table.sort(starts, function(a, b) return a[1] < b[1] end)
    local st = {}
    for _, s in starts do table.insert(st, { s[2], s[3] }) end
    table.sort(mass, ByXZ)
    table.sort(hydro, ByXZ)
    table.sort(exp, ByXZ)
    table.sort(naval, ByXZ)

    local need = {
        Land = (have['Land Path Node'] or 0) == 0,
        Amphibious = (have['Amphibious Path Node'] or 0) == 0,
        Water = (have['Water Path Node'] or 0) == 0,
        Air = (have['Air Path Node'] or 0) == 0,
        Expansion = (have['Expansion Area'] or 0) == 0 and (have['Large Expansion Area'] or 0) == 0,
        Defensive = (have['Defensive Point'] or 0) == 0,
        Rally = (have['Rally Point'] or 0) == 0,
        NavalArea = (have['Naval Area'] or 0) == 0,
        NavalDefensive = (have['Naval Defensive Point'] or 0) == 0,
        NavalRally = (have['Naval Rally Point'] or 0) == 0,
    }
    local any = false
    for _, v in need do if v then any = true end end
    if not any then return Info end
    if not (Remastered and Remastered.GenerateMarkers) then
        WARN("LOUD AI: this engine cannot make path markers (Remastered.GenerateMarkers is missing)")
        return Info
    end

    -- the area the map's script makes the playable one (its AREA_1, as SetPlayableArea('AREA_1') does; the script runs it after the
    -- AIs are made, so the engine still has the whole map): markers are made inside it
    local playable = nil
    local pa = ScenarioInfo.Env and ScenarioInfo.Env.Scenario and ScenarioInfo.Env.Scenario.Areas
    pa = pa and pa['AREA_1'] and pa['AREA_1'].rectangle
    if type(pa) == 'table' and type(pa[1]) == 'number' and type(pa[2]) == 'number' and type(pa[3]) == 'number' and type(pa[4]) == 'number' then
        playable = { pa[1], pa[2], pa[3], pa[4] }
    end

    local ok, list, stats = pcall(Remastered.GenerateMarkers, { starts = st, mass = mass, hydro = hydro, exp = exp, naval = naval, need = need, playable = playable })
    if not ok then
        WARN("LOUD AI: making path markers failed: " .. tostring(list))
        return Info
    end
    Info.ran = true
    for _, g in list do
        local name = g.name
        if not Markers[name] then
            local m = {
                type = g.type,
                position = Vector(g.x, g.y, g.z),
                orientation = Vector(0, 0, 0),
                color = 'ff808080',
                prop = '/env/common/props/markers/M_Blank_prop.bp',
                hint = true,
                generated = true,
            }
            if g.graph then m.graph = g.graph end
            if g.adj then m.adjacentTo = g.adj end
            Markers[name] = m
            Info.made = Info.made + 1
            Info.counts[g.type] = (Info.counts[g.type] or 0) + 1
        end
    end
    -- lists the AI made from the marker table earlier (if any) are made again
    for _, k in Kinds do ScenarioInfo[k] = nil end
    Info.hash, Info.ms = stats.hash, stats.ms
    Info.playable = playable
    -- a test switch: the game option LOUDMarkerDump = '1' logs every marker made, one line each (name|type|x|y|z|adjacent)
    if (ScenarioInfo.Options or {}).LOUDMarkerDump == '1' then
        for _, g in list do
            LOG(string.format("LOUDMK %s|%s|%d|%s|%d|%s", g.name, g.type, g.x, tostring(g.y), g.z, g.adj or ''))
        end
    end
    local text = {}
    for _, k in Kinds do
        if (Info.counts[k] or 0) > 0 then table.insert(text, k .. '=' .. Info.counts[k]) end
    end
    LOG("LOUD AI: made " .. Info.made .. " path markers for this map (" .. table.concat(text, ', ') .. "), hash " .. tostring(stats.hash)
        .. ", " .. string.format('%.0f', stats.ms or 0) .. " ms")
    return Info
end
