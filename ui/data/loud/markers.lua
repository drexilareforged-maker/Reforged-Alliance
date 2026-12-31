-- LOUD AI for Reforged: AI path markers for maps that lack them (written for this project; LOUD AI by Sprouto and the LOUD team,
-- see CREDITS, is the AI that reads them). /moho64ui/loud/markers.lua
--
-- The map file is never changed. At the start of a game with a LOUD army, Ensure() looks at the markers the map has and asks
-- the engine's generator (Remastered.GenerateMarkers, src/sim/marker_gen.cpp, method "LMG v1" in work/handoff/loudmarkers.md) for
-- the kinds it lacks, then adds them to the scenario's marker table, where the AI reads them. Everything the generator reads
-- is the same on every PC (terrain, water, map size, the start, mass and hydrocarbon markers, the map's own markers), and
-- everything it does is fixed-order integer work, so every PC in an online game makes the same markers.
--
-- (2026-12-30, TODO 286) LOUD's own maps carry a path node of each kind in nearly every block of the AI's threat map
-- (16 x 16 blocks a map); the original game's maps have them in 8 to 17 of 100. So the four path kinds are always made, and
-- where the map's own nodes of a kind reach less than SHARE of the blocks ours reach, ours take their place, the whole net of
-- that kind at once (its nodes are joined only to each other). A map as well covered as LOUD's keeps its own, sparse kinds too: its
-- air nodes tell (LOUD's maps have them in 36 to 100 of 100 blocks, nearly all in 80 or more, the originals' of 20 km and up in
-- 21 at most; smaller ones 55 at most against 89 and more). On a map without
-- deep water the amphibious net is the land net again, as on LOUD's dry maps. Then the Transport Markers: MakeTransport below.
-- The game option LOUDMarkersFill = '0' turns all of this off (then only a kind the map has none of is made).
--
-- The other kinds the map has are kept as they are. Such a kind is made only when the map has none of it:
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

local PathKinds = { 'Land Path Node', 'Amphibious Path Node', 'Water Path Node', 'Air Path Node' }

local SHARE = 0.8
local Clock = (rawget(_G, 'os') or {}).clock      -- (for the line in the log alone)

-- the blocks: those of the AI's threat map, 16 x 16 a map, but never smaller than our net's 64 units (LOUD's own small maps have a node
-- for about every 64 units too)
local function BlockSize()
    return math.max(64, math.floor(ScenarioInfo.size[1] / 16)), math.max(64, math.floor(ScenarioInfo.size[2] / 16))
end
local function Block(x, z)
    local bx, bz = BlockSize()
    return math.floor(x / bx) + 64 * math.floor(z / bz)
end

local function ArmyNumber(name)
    local _, _, n = string.find(name, '^ARMY_(%d+)$')
    return n and tonumber(n)
end

local function ByXZ(a, b)
    if a[1] ~= b[1] then return a[1] < b[1] end
    return a[2] < b[2]
end

-- Transport Markers: places where LOUD's transports may put a group down when its goal is held too strongly. LOUD's mappers set
-- them where no movement marker is (its maker's advice), and beside the mass points, half a block from the nearest node, so that a landing
-- comes in from the side. Ours:
--   1. one in every block without a movement marker, on the dry level ground nearest to its middle;
--   2. one behind every start and one at each of its flanks (seen from the middle of the map), a block and a half out;
--   3. one beside every mass point, 48 units off on the side furthest from the path nodes.
-- 2 and 3 only where no other Transport Marker is within a block. LOUD's own path check decides in the game which of them lead to
-- the goal. Read at whole coordinates in a fixed order: every PC makes the same.
local function MakeTransport(Markers, starts, sorted, playable)
    local floor, abs = math.floor, math.abs
    local sx, sz = ScenarioInfo.size[1], ScenarioInfo.size[2]
    local bx, bz = BlockSize()
    local gap = math.min(bx, 128)
    gap = gap * gap
    local taken, nodes, places = {}, {}, {}
    for _, m in Markers do
        if type(m) == 'table' and m.type and m.position then
            local t = m.type
            if t == 'Land Path Node' or t == 'Amphibious Path Node' then
                taken[Block(m.position[1], m.position[3])] = true
                table.insert(nodes, { m.position[1], m.position[3] })
            elseif t == 'Transport Marker' then
                taken[Block(m.position[1], m.position[3])] = true
                table.insert(places, { m.position[1], m.position[3] })
            end
        end
    end
    local x0, z0, x1, z1 = 12, 12, sx - 12, sz - 12
    if playable then x0, z0, x1, z1 = playable[1] + 12, playable[2] + 12, playable[3] - 12, playable[4] - 12 end

    -- dry and level for six units round, and no mass point under it
    local function Good(x, z)
        if x < x0 or z < z0 or x > x1 or z > z1 then return false end
        local low, high = nil, nil
        for dx = -6, 6, 3 do
            for dz = -6, 6, 3 do
                local h = GetTerrainHeight(x + dx, z + dz)
                if GetSurfaceHeight(x + dx, z + dz) > h then return false end
                if not low or h < low then low = h end
                if not high or h > high then high = h end
                if high - low > 1.5 then return false end
            end
        end
        for _, p in sorted do
            if abs(p[1] - x) < 8 and abs(p[2] - z) < 8 then return false end
        end
        return true
    end
    local function Nearest(list, x, z)
        local best = 1e9
        for _, p in list do
            local dx, dz = p[1] - x, p[2] - z
            local d = dx * dx + dz * dz
            if d < best then best = d end
        end
        return best
    end
    local made = 0
    local function Put(x, z)
        made = made + 1
        table.insert(places, { x, z })
        Markers[string.format('GenTransport%03d', made)] = {
            type = 'Transport Marker',
            position = Vector(x, GetTerrainHeight(x, z), z),
            orientation = Vector(0, 0, 0),
            color = 'ff808080',
            prop = '/env/common/props/markers/M_Blank_prop.bp',
            hint = true,
            generated = true,
        }
    end

    local hx, hz = floor(bx / 2), floor(bz / 2)
    for j = 0, floor(sz / bz) - 1 do
        for i = 0, floor(sx / bx) - 1 do
            if not taken[i + 64 * j] then
                local cx, cz = i * bx + hx, j * bz + hz
                local best, at, az = nil, nil, nil
                for dz = 4 - hz, hz - 4, 4 do
                    for dx = 4 - hx, hx - 4, 4 do
                        local d = dx * dx + dz * dz
                        if (not best or d < best) and Good(cx + dx, cz + dz) then best, at, az = d, cx + dx, cz + dz end
                    end
                end
                if best then Put(at, az) end
            end
        end
    end
    -- the place itself or the first good one in the squares round it, up to 16 units off
    local function Near(x, z)
        x, z = floor(x), floor(z)
        for r = 0, 16, 4 do
            for dz = -r, r, 4 do
                for dx = -r, r, 4 do
                    if (abs(dx) == r or abs(dz) == r) and Good(x + dx, z + dz) then return x + dx, z + dz end
                end
            end
        end
    end
    local out = math.min(floor(bx * 3 / 2), 160)
    for _, s in starts do
        -- the way to the middle of the map, as one of eight directions
        local dx, dz = sx / 2 - s[1], sz / 2 - s[2]
        local ux = (dx * 2 > abs(dz) and 1) or (-dx * 2 > abs(dz) and -1) or 0
        local uz = (dz * 2 > abs(dx) and 1) or (-dz * 2 > abs(dx) and -1) or 0
        local len = (ux ~= 0 and uz ~= 0) and floor(out * 7 / 10) or out
        for _, v in { { -ux, -uz }, { -uz, ux }, { uz, -ux } } do
            local x, z = Near(s[1] + v[1] * len, s[2] + v[2] * len)
            if x and Nearest(places, x, z) >= gap then Put(x, z) end
        end
    end
    for _, m in sorted do
        if Nearest(places, m[1], m[2]) >= gap then
            local best, at, az = -1, nil, nil
            for _, v in { { 48, 0 }, { 34, 34 }, { 0, 48 }, { -34, 34 }, { -48, 0 }, { -34, -34 }, { 0, -48 }, { 34, -34 } } do
                local x, z = floor(m[1]) + v[1], floor(m[2]) + v[2]
                if Good(x, z) then
                    local d = Nearest(nodes, x, z)
                    if d > best then best, at, az = d, x, z end
                end
            end
            if at then Put(at, az) end
        end
    end
    return made
end

-- (one block-by-block count: how many blocks of the threat map hold a node of this kind)
local function Blocks(list)
    local seen, n = {}, 0
    for _, p in list do
        local b = Block(p[1], p[2])
        if not seen[b] then seen[b] = true n = n + 1 end
    end
    return n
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

    local fill = (ScenarioInfo.Options or {}).LOUDMarkersFill ~= '0' and type(ScenarioInfo.size) == 'table'
    local began = Clock and Clock() or 0
    local own = {}
    for _, k in PathKinds do own[k] = {} end
    local have, starts, mass, hydro, exp, naval = {}, {}, {}, {}, {}, {}
    for name, m in Markers do
        if type(m) == 'table' and m.type and m.position then
            have[m.type] = (have[m.type] or 0) + 1
            local t = m.type
            if own[t] then table.insert(own[t], { m.position[1], m.position[3] }) end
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
    if fill then need.Land, need.Amphibious, need.Water, need.Air = true, true, true, true end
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
    local remade = false
    if fill then
        local ours, lists = {}, {}
        for _, k in PathKinds do ours[k] = {} end
        for _, g in list do if ours[g.type] then table.insert(ours[g.type], { g.x, g.z }) end end
        if not ours['Amphibious Path Node'][1] and ours['Land Path Node'][1] then
            local extra = {}
            for _, g in list do
                if g.type == 'Land Path Node' then
                    table.insert(extra, { name = string.gsub(g.name, 'GenLandPN', 'GenAmphPN'), type = 'Amphibious Path Node', graph = 'DefaultAmphibious',
                        x = g.x, y = g.y, z = g.z, adj = g.adj and string.gsub(g.adj, 'GenLandPN', 'GenAmphPN') })
                    table.insert(ours['Amphibious Path Node'], { g.x, g.z })
                end
            end
            for _, g in extra do table.insert(list, g) end
        end
        local keep, text = {}, {}
        local air = Blocks(own['Air Path Node']) / math.max(1, Blocks(ours['Air Path Node']))
        local dense = air >= (ScenarioInfo.size[1] >= 1024 and 0.3 or 0.6)
        for _, k in PathKinds do
            local o, g = Blocks(own[k]), Blocks(ours[k])
            keep[k] = g == 0 or (o > 0 and (dense or o >= g * SHARE))
            if not keep[k] and (k == 'Land Path Node' or k == 'Amphibious Path Node') then remade = true end
            table.insert(text, string.format('%s own %d in %d blocks, ours %d in %d: %s', k, table.getn(own[k]), o, table.getn(ours[k]), g, keep[k] and 'kept' or 'made anew'))
        end
        LOG("LOUD AI: path markers by block of the threat map" .. (dense and " (a map covered as LOUD's own): " or ": ") .. table.concat(text, '; '))
        local drop = {}
        for name, m in Markers do
            if type(m) == 'table' and own[m.type] and not keep[m.type] then table.insert(drop, name) end
        end
        for _, name in drop do Markers[name] = nil end
        for _, g in list do if not keep[g.type] then table.insert(lists, g) end end   -- (keep is nil for the other kinds)
        list = lists
    end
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
    if fill and (remade or not have['Transport Marker']) then
        local all = {}
        for _, p in mass do table.insert(all, p) end
        local okt, n = pcall(MakeTransport, Markers, st, all, playable)
        if okt then
            Info.counts['Transport Marker'] = n
            Info.made = Info.made + n
        else
            WARN("LOUD AI: making transport markers failed: " .. tostring(n))
        end
    end
    ScenarioInfo['Transport Marker'] = nil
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
    if (ScenarioInfo.Options or {}).LOUDMarkerDump == '1' then
        for i = 1, Info.counts['Transport Marker'] or 0 do
            local m = Markers[string.format('GenTransport%03d', i)]
            LOG(string.format("LOUDMK GenTransport%03d|Transport Marker|%d|%s|%d|", i, m.position[1], tostring(m.position[2]), m.position[3]))
        end
    end
    local text = {}
    if (Info.counts['Transport Marker'] or 0) > 0 then table.insert(text, 'Transport Marker=' .. Info.counts['Transport Marker']) end
    for _, k in Kinds do
        if (Info.counts[k] or 0) > 0 then table.insert(text, k .. '=' .. Info.counts[k]) end
    end
    LOG("LOUD AI: made " .. Info.made .. " path markers for this map (" .. table.concat(text, ', ') .. "), hash " .. tostring(stats.hash)
        .. ", " .. string.format('%.0f', stats.ms or 0) .. " ms, with the scripts " .. string.format('%.0f', 1000 * ((Clock and Clock() or 0) - began)) .. " ms")
    return Info
end
