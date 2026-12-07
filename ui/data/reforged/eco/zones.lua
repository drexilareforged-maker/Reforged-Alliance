-- Reforged AI: the zone map of the round-7 economy (ours, 2026-12-03 night; the user: "Lets start building in
-- everything we got from the m28 analysis"). Written for this project from a plain-words description
-- (archive/ai-plans/m28-clean-room-economy.md, "Units"); nothing of it comes from another AI. The contract:
-- archive/ai-plans/round-7-build-contract.md, "Zones".
--
-- A zone is a cluster of the map's resource points (mass points and hydrocarbon points; points within kChain of each
-- other chain into one cluster) and the ground round it. The ground is a coarse grid (cells of kCell), grown out from
-- every cluster at once along walkable ground (a multi-source shortest walk over the cells: straight steps cost 5,
-- diagonal ones 7), so each walkable cell belongs to the cluster nearest it by walking. A cell is walkable when its
-- centre is not under water; a step to a neighbouring cell is walkable when the height between the two centres is at
-- most kMaxStep and the edge's midpoint is neither under water nor more than kMaxHalfStep from either centre (that
-- catches walls and sharp cliffs the centres alone miss). Zones whose regions meet across a walkable step are
-- neighbours; a zone is pathable when one of its points can be walked to from our start.
--
-- Shared (read by the other modules): st.eco.zones (the records, ids 1..N by distance from our start; set only once
-- complete), st.eco.zonesReady, st.eco.homeZone (the home zone's id). Each record: the contract's fields, and also
--   radius        the farthest of its points from its centre, at least kMinRadius
--   pos           { x, y, z } of its centre (for engine calls)
--   cells         how many grid cells its region holds (0 without a grid)
--   ourHydro, enemyHydro   hydrocarbon plants on its points (ours or allied / theirs seen)
--   emptyHydro    its hydrocarbon points with no plant of anyone and nothing reserved (zone.empty holds mass points only)
--   updated       the tick its counts were last refreshed
-- and each point { x, z, x = , z = , hydro = bool, zone = id, pos = { x, y, z }, pathable = bool }.
-- Own state: st.eco.zonemap (the grid of owners for ZoneAt, the update cursor).
--
-- Build(st, A)      at game start, spread over the first calls (most maps: one); sets st.eco.zonesReady when done
-- Update(st, A)     each call: a slice of the zones refreshed, each zone about every kUpdateTicks
-- ZoneAt(st, x, z)  the zone whose region holds the place, else the zone with the nearest centre (nil before ready)

local kCell = 16            -- the grid's cell (map units): 4096 cells on a 1024 map, 65536 on a 4096 one
local kChain = 25           -- resource points this near each other chain into one zone
local kDupe = 1             -- two markers of one kind nearer than this are one point
local kMaxWade = 0.1        -- water over the ground deeper than this is not land (land units' footprints allow 0.05)
local kMaxStep = 6          -- the most height between neighbouring cells' centres (16 apart) land units are taken to climb
local kMaxHalfStep = 6      -- the most height from a centre to its edge's midpoint (8 apart: land units' 0.75 a unit)
local kOrth = 5             -- the walking cost of a straight step between cells
local kDiag = 7             -- and of a diagonal one (7/5, about the square root of 2)
local kMinReach = 4         -- our start's walkable ground smaller than this many cells: the home points seed it too
local kMinRadius = 15       -- a zone's radius at least
local kPointR = 2           -- an extractor or hydrocarbon plant this near a point stands on it; a reservation too
local kDangerPad = 20       -- the threat map is read over the zone's radius and this
local kCombatPad = 20       -- seen enemy combat units within the zone's radius and this
local kUpdateTicks = 20     -- each zone's counts refreshed about this often
local kLogTicks = 600       -- one status line a minute at most
local kWork = 40000         -- the grid's work a call (about one engine call a unit)
local kStartTicks = 100     -- before this tick (the commander's warp-in, nothing else running) ...
local kStartMul = 5         -- ... a call may do this many times kWork
local kFallbackReach = 150  -- without a grid: zones whose centres are this near are neighbours ...
local kFallbackMax = 6      -- ... the nearest this many
local kOldTick = -100000

-- one line in the log
local function Say(st, A, text)
    if A and A.Log then
        A.Log(st, 'zones', text)
    else
        LOG(string.format('Reforged eco zones army %d: %s', st.index or 0, text))
    end
end

local function State(st)
    st.eco = st.eco or {}
    local M = st.eco.zonemap
    if not M then
        M = { phase = 'points', lastLog = kOldTick }
        st.eco.zonemap = M
    end
    return M
end

-- a resource point's place: { x = , z = } or { x, z } or { x, y, z }
local function Coord(p)
    if type(p) ~= 'table' then return nil end
    local x, z = p.x, p.z
    if x == nil then
        x = p[1]
        z = p[3]
        if type(z) ~= 'number' then z = p[2] end
    end
    if type(x) ~= 'number' or type(z) ~= 'number' then return nil end
    return x, z
end

-- the grid cell of a place (outside the map: the edge's cell)
local function CellOf(M, x, z)
    local i = math.floor(x / kCell)
    local k = math.floor(z / kCell)
    if i < 0 then i = 0 elseif i >= M.nx then i = M.nx - 1 end
    if k < 0 then k = 0 elseif k >= M.nz then k = M.nz - 1 end
    return k * M.nx + i + 1
end

local function NewZone(id, x, z, points, r, dist)
    return {
        id = id, x = x, z = z, points = points, neighbours = {}, home = false, dist = dist, pathable = true,
        radius = math.max(kMinRadius, r), pos = { x, GetTerrainHeight(x, z), z }, cells = 0,
        ourMex = 0, enemyMex = 0, ourHydro = 0, enemyHydro = 0, empty = {}, emptyHydro = {},
        danger = 0, enemyCombat = false, ownership = 'free',
        reclaimMass = 0, reclaimBig = 0, bpWanted = 0, lastRunTick = kOldTick, updated = kOldTick,
    }
end

-- ---------------------------------------------------------------------------------------------------------------
-- the clusters

-- the points chained into clusters: points within kChain of each other join (buckets of kChain, so each point looks
-- only at the 3x3 buckets round it); a second marker of one kind on the same spot is dropped. Returns the kept points
-- and the clusters (arrays of indices into the kept points, in the order of their first point)
local function Cluster(raw)
    local kept, parent, buckets = {}, {}, {}
    local count = 0
    local function Find(i)
        while parent[i] ~= i do
            parent[i] = parent[parent[i]]
            i = parent[i]
        end
        return i
    end
    local reach2, dupe2 = kChain * kChain, kDupe * kDupe
    for _, p in ipairs(raw) do
        local bx, bz = math.floor(p.x / kChain), math.floor(p.z / kChain)
        local links, dupe = {}, false
        for dx = -1, 1 do
            for dz = -1, 1 do
                local bucket = buckets[(bx + dx) * 100000 + (bz + dz)]
                if bucket then
                    for _, j in ipairs(bucket) do
                        local q = kept[j]
                        local ex, ez = q.x - p.x, q.z - p.z
                        local d2 = ex * ex + ez * ez
                        if d2 < dupe2 and q.hydro == p.hydro then dupe = true end
                        if d2 <= reach2 then table.insert(links, j) end
                    end
                end
            end
        end
        if not dupe then
            count = count + 1
            kept[count] = p
            parent[count] = count
            local key = bx * 100000 + bz
            if not buckets[key] then buckets[key] = {} end
            table.insert(buckets[key], count)
            for _, j in ipairs(links) do
                local ra, rb = Find(count), Find(j)
                if ra ~= rb then
                    if ra < rb then parent[rb] = ra else parent[ra] = rb end
                end
            end
        end
    end
    local groups, of = {}, {}
    for i = 1, count do
        local r = Find(i)
        local g = of[r]
        if not g then
            g = {}
            of[r] = g
            table.insert(groups, g)
        end
        table.insert(g, i)
    end
    return kept, groups
end

-- phase 'points': the zones' records from the map's markers, ids by distance from our start; the grid's tables made
local function Points(st, A, M)
    local w, h = st.mapW, st.mapH
    if type(w) ~= 'number' or type(h) ~= 'number' then w, h = GetMapSize() end
    local ox, oz = st.x, st.z
    local spots = nil
    if A and A.Spots then spots = A.Spots() end
    spots = spots or {}
    local raw = {}
    for _, src in ipairs({ { spots.mass, false }, { spots.hydro, true } }) do
        for _, p in ipairs(src[1] or {}) do
            local x, z = Coord(p)
            if x and x >= 0 and z >= 0 and x <= w and z <= h then
                table.insert(raw, { x = x, z = z, hydro = src[2] })
            end
        end
    end
    local kept, groups = Cluster(raw)
    local list = {}
    for _, g in ipairs(groups) do
        local sx, sz = 0, 0
        for _, j in ipairs(g) do
            sx = sx + kept[j].x
            sz = sz + kept[j].z
        end
        local cnt = table.getn(g)
        local cx, cz = sx / cnt, sz / cnt
        table.insert(list, { x = cx, z = cz, members = g, first = g[1], dist = VDist2(cx, cz, ox, oz) })
    end
    table.sort(list, function(a, b)
        if a.dist ~= b.dist then return a.dist < b.dist end
        return a.first < b.first
    end)
    local zones = {}
    local nMass, nHydro = 0, 0
    for id, c in ipairs(list) do
        local pts, r = {}, 0
        for _, j in ipairs(c.members) do
            local q = kept[j]
            local p = { q.x, q.z }
            p.x, p.z, p.hydro, p.zone, p.pathable = q.x, q.z, q.hydro, id, true
            p.pos = { q.x, GetTerrainHeight(q.x, q.z), q.z }
            table.insert(pts, p)
            if q.hydro then nHydro = nHydro + 1 else nMass = nMass + 1 end
            r = math.max(r, VDist2(q.x, q.z, c.x, c.z))
        end
        table.insert(zones, NewZone(id, c.x, c.z, pts, r, c.dist))
    end
    -- (no markers at all: one zone at our start, holding all the ground we can walk)
    if not zones[1] then
        table.insert(zones, NewZone(1, ox, oz, {}, 0, 0))
        M.virtual = true
    end
    M.massCount, M.hydroCount = nMass, nHydro
    M.w, M.hgt = w, h
    M.nx = math.max(1, math.ceil(w / kCell))
    M.nz = math.max(1, math.ceil(h / kCell))
    M.total = M.nx * M.nz
    M.h, M.land, M.hmE, M.hmS, M.forced, M.pE, M.pS = {}, {}, {}, {}, {}, {}, {}
    M.owner, M.dist = {}, {}
    -- (round 12, P2, st.L.eco_r12board: the water's surface kept too, for the engineers that cross water)
    M.r12 = (st.L and st.L.eco_r12board) and true or false
    if M.r12 then M.surf = {} end
    M.at = 1
    M.zones = zones
    M.phase = 'sample'
    return table.getn(raw) * 4 + 10
end

-- ---------------------------------------------------------------------------------------------------------------
-- the grid

-- phase 'sample': each cell's height and whether it is land; for land cells the heights at the midpoints of the
-- edges to the east and south neighbours (false: under water). Returns the work done and whether all are done
local function Sample(M, budget)
    local nx, nz, total = M.nx, M.nz, M.total
    local w, hgt = M.w, M.hgt
    local H, land, hmE, hmS = M.h, M.land, M.hmE, M.hmS
    local work = 0
    local c = M.at
    while c <= total and work < budget do
        local i = math.mod(c - 1, nx)
        local k = (c - 1 - i) / nx
        local x = math.min((i + 0.5) * kCell, w - 0.5)
        local z = math.min((k + 0.5) * kCell, hgt - 0.5)
        local ht = GetTerrainHeight(x, z)
        H[c] = ht
        local sh = GetSurfaceHeight(x, z)
        local isLand = sh - ht <= kMaxWade
        land[c] = isLand
        if M.surf then M.surf[c] = sh end
        work = work + 2
        if isLand then
            if i < nx - 1 then
                local mx = (i + 1) * kCell
                local mt = GetTerrainHeight(mx, z)
                if GetSurfaceHeight(mx, z) - mt <= kMaxWade then hmE[c] = mt else hmE[c] = false end
                work = work + 2
            end
            if k < nz - 1 then
                local mz = (k + 1) * kCell
                local mt = GetTerrainHeight(x, mz)
                if GetSurfaceHeight(x, mz) - mt <= kMaxWade then hmS[c] = mt else hmS[c] = false end
                work = work + 2
            end
        end
        c = c + 1
    end
    M.at = c
    return work, c > total
end

-- the cell of a place that stands on land is land, though its centre be under water (a point or a start on the
-- shore): its height is the place's, and its steps are judged by the heights alone
local function Force(M, x, z)
    local c = CellOf(M, x, z)
    if not M.land[c] then
        local ht = GetTerrainHeight(x, z)
        if GetSurfaceHeight(x, z) - ht <= kMaxWade then
            M.land[c] = true
            M.forced[c] = true
            M.h[c] = ht
        end
    end
    return c
end

-- can a land unit step from cell a to its neighbour b (hm: the edge's midpoint height, false under water)?
local function Edge(M, a, b, hm)
    local land = M.land
    if not land[a] or not land[b] then return false end
    local ha, hb = M.h[a], M.h[b]
    if math.abs(ha - hb) > kMaxStep then return false end
    if M.forced[a] or M.forced[b] then return true end
    if not hm then return false end
    return math.abs(ha - hm) <= kMaxHalfStep and math.abs(hm - hb) <= kMaxHalfStep
end

-- the step from cell a to the cell east of it (the caller makes sure there is one), remembered
local function PassE(M, a)
    local v = M.pE[a]
    if v == nil then
        v = Edge(M, a, a + 1, M.hmE[a])
        M.pE[a] = v
    end
    return v
end

-- the step from cell a to the cell south of it (the caller makes sure there is one), remembered
local function PassS(M, a)
    local v = M.pS[a]
    if v == nil then
        v = Edge(M, a, a + M.nx, M.hmS[a])
        M.pS[a] = v
    end
    return v
end

-- phase 'seed': every point's cell starts its zone's region at walking distance 0 (the zone without points: our
-- start's cell); the walk's buckets made (Dial's way: one list of cells per distance)
local function Seed(st, M)
    local first = {}
    local B = {}
    B[0] = first
    for id, zone in ipairs(M.zones) do
        local cells = {}
        if zone.points[1] then
            for _, p in ipairs(zone.points) do table.insert(cells, Force(M, p.x, p.z)) end
        else
            table.insert(cells, Force(M, zone.x, zone.z))
        end
        for _, c in ipairs(cells) do
            local o = M.owner[c]
            if o == nil then
                M.dist[c] = 0
                M.owner[c] = id
                table.insert(first, c)
            elseif id < o then
                M.owner[c] = id
            end
        end
    end
    M.startCell = Force(M, st.x, st.z)
    M.buckets = B
    M.curD, M.curB, M.curI, M.curN, M.maxD = 0, first, 1, table.getn(first), 0
end

-- a cell reached at walking distance d by zone o: kept if nearer than before (a tie goes to the lower id)
local function Offer(M, c, d, o)
    local old = M.dist[c]
    if old == nil or d < old then
        M.dist[c] = d
        M.owner[c] = o
        local b = M.buckets[d]
        if not b then
            b = {}
            M.buckets[d] = b
        end
        table.insert(b, c)
        if d > M.maxD then M.maxD = d end
    elseif d == old and o < M.owner[c] then
        M.owner[c] = o
    end
end

-- the cells one step from cell c: four straight, and four diagonal ones where one of the two straight ways round
-- the corner is walkable (so a diagonal never joins ground the straight steps do not)
local function Relax(M, c)
    local nx = M.nx
    local i = math.mod(c - 1, nx)
    local k = (c - 1 - i) / nx
    local hasE, hasW, hasS, hasN = i < nx - 1, i > 0, k < M.nz - 1, k > 0
    local pe = hasE and PassE(M, c)
    local pw = hasW and PassE(M, c - 1)
    local ps = hasS and PassS(M, c)
    local pn = hasN and PassS(M, c - nx)
    local d, o = M.dist[c], M.owner[c]
    local d1, d2 = d + kOrth, d + kDiag
    if pe then Offer(M, c + 1, d1, o) end
    if pw then Offer(M, c - 1, d1, o) end
    if ps then Offer(M, c + nx, d1, o) end
    if pn then Offer(M, c - nx, d1, o) end
    if hasE and hasS and ((pe and PassS(M, c + 1)) or (ps and PassE(M, c + nx))) then Offer(M, c + nx + 1, d2, o) end
    if hasW and hasS and ((pw and PassS(M, c - 1)) or (ps and PassE(M, c + nx - 1))) then Offer(M, c + nx - 1, d2, o) end
    if hasE and hasN and ((pe and PassS(M, c - nx + 1)) or (pn and PassE(M, c - nx))) then Offer(M, c - nx + 1, d2, o) end
    if hasW and hasN and ((pw and PassS(M, c - nx - 1)) or (pn and PassE(M, c - nx - 1))) then Offer(M, c - nx - 1, d2, o) end
end

-- phase 'grow': the walk, nearest cells first, bucket by bucket (a bucket is complete when its turn comes: steps
-- add 5 or 7). Returns the work done and whether every reachable cell is settled
local function Grow(M, budget)
    local work = 0
    while work < budget do
        if M.curI <= M.curN then
            local c = M.curB[M.curI]
            M.curI = M.curI + 1
            if M.dist[c] == M.curD then
                Relax(M, c)
                work = work + 12
            else
                work = work + 1   -- (a cell since reached nearer)
            end
        else
            M.buckets[M.curD] = nil
            if M.curD >= M.maxD then return work, true end
            M.curD = M.curD + 1
            M.curB = M.buckets[M.curD]
            M.curI = 1
            M.curN = M.curB and table.getn(M.curB) or 0
            work = work + 1
        end
    end
    return work, false
end

local function Push(M, c)
    if M.land[c] and not M.reach[c] then
        M.reach[c] = true
        M.reachCount = M.reachCount + 1
        M.qTail = M.qTail + 1
        M.queue[M.qTail] = c
    end
end

-- the home zone (the one whose region holds our start; none: the nearest centre, which is zone 1) and the walk from
-- our start begun
local function StartFlood(st, M)
    local home = M.owner[M.startCell]
    if not home or not M.zones[home] then home = 1 end
    M.home = home
    M.reach, M.queue, M.qHead, M.qTail, M.reachCount = {}, {}, 1, 0, 0
    Push(M, M.startCell)
end

-- (our start's ground came out too small, a slip of the coarse grid: the home zone's points walk too)
local function Reseed(M)
    M.reseeded = true
    for _, p in ipairs(M.zones[M.home].points) do Push(M, CellOf(M, p.x, p.z)) end
end

-- phase 'reach': every cell our engineers can walk to from our start (straight steps; diagonals join nothing more)
local function Flood(M, budget)
    local work = 0
    local nx, nz = M.nx, M.nz
    while M.qHead <= M.qTail and work < budget do
        local c = M.queue[M.qHead]
        M.queue[M.qHead] = nil
        M.qHead = M.qHead + 1
        local i = math.mod(c - 1, nx)
        local k = (c - 1 - i) / nx
        if i < nx - 1 and PassE(M, c) then Push(M, c + 1) end
        if i > 0 and PassE(M, c - 1) then Push(M, c - 1) end
        if k < nz - 1 and PassS(M, c) then Push(M, c + nx) end
        if k > 0 and PassS(M, c - nx) then Push(M, c - nx) end
        work = work + 5
    end
    return work, M.qHead > M.qTail
end

local function Touch(M, a, b)
    M.adj[a][b] = true
    M.adj[b][a] = true
end

-- phase 'scan': each region's size, and the zones whose regions meet across a walkable step
local function Scan(M, budget)
    local nx, total = M.nx, M.total
    local owner, zones = M.owner, M.zones
    local work = 0
    local c = M.at
    while c <= total and work < budget do
        local a = owner[c]
        if a then
            local zone = zones[a]
            zone.cells = zone.cells + 1
            if math.mod(c - 1, nx) < nx - 1 then
                local b = owner[c + 1]
                if b and b ~= a and PassE(M, c) then Touch(M, a, b) end
            end
            if c + nx <= total then
                local b = owner[c + nx]
                if b and b ~= a and PassS(M, c) then Touch(M, a, b) end
            end
            work = work + 3
        else
            work = work + 1
        end
        c = c + 1
    end
    M.at = c
    return work, c > total
end

-- (round 12, P2, st.L.eco_r12board) a step for an engineer that crosses water (hover or amphibious): a dry step as
-- for any land unit; over water always; onto or off the shore when the land side stands no more than kMaxStep from
-- the water's surface (a cliff over the water is no way up)
local function WetStep(M, a, b, dry)
    local land = M.land
    if land[a] and land[b] then return dry end
    if not land[a] and not land[b] then return true end
    local l, w = a, b
    if not land[a] then l, w = b, a end
    local s = (M.surf and M.surf[w]) or M.h[w]
    return math.abs(M.h[l] - s) <= kMaxStep
end

-- (round 12, P2) the cells such an engineer reaches from our start (and the home points), by straight steps
local function WetFlood(M)
    local nx, nz = M.nx, M.nz
    local wet, queue, head, tail = {}, {}, 1, 0
    local seeds = { M.startCell }
    for _, p in ipairs(M.zones[M.home].points) do table.insert(seeds, CellOf(M, p.x, p.z)) end
    for _, c in ipairs(seeds) do
        if not wet[c] then
            wet[c] = true
            tail = tail + 1
            queue[tail] = c
        end
    end
    while head <= tail do
        local c = queue[head]
        queue[head] = nil
        head = head + 1
        local i = math.mod(c - 1, nx)
        local k = (c - 1 - i) / nx
        local nbrs = {}
        if i < nx - 1 then table.insert(nbrs, { c + 1, WetStep(M, c, c + 1, PassE(M, c)) }) end
        if i > 0 then table.insert(nbrs, { c - 1, WetStep(M, c, c - 1, PassE(M, c - 1)) }) end
        if k < nz - 1 then table.insert(nbrs, { c + nx, WetStep(M, c, c + nx, PassS(M, c)) }) end
        if k > 0 then table.insert(nbrs, { c - nx, WetStep(M, c, c - nx, PassS(M, c - nx)) }) end
        for _, q in ipairs(nbrs) do
            local d = q[1]
            if q[2] and not wet[d] then
                wet[d] = true
                tail = tail + 1
                queue[tail] = d
            end
        end
    end
    return wet
end

-- the records finished: home, pathable (per point and per zone), neighbours nearest first; the working tables let
-- go (the owners stay, for ZoneAt)
local function Finish(st, M)
    local zones = M.zones
    -- (round 12, P2: also each point's and zone's reach for engineers that cross water, p.wetPath / zone.wetPath)
    local wet = M.r12 and WetFlood(M) or nil
    local nDry, nWet, nAll = 0, 0, 0
    for id, zone in ipairs(zones) do
        zone.home = (id == M.home)
        local any, anyWet = false, false
        for _, p in ipairs(zone.points) do
            p.pathable = M.reach[CellOf(M, p.x, p.z)] == true
            if p.pathable then any = true end
            if wet then
                p.wetPath = p.pathable or wet[CellOf(M, p.x, p.z)] == true
                if p.wetPath then anyWet = true end
                if not p.hydro then
                    nAll = nAll + 1
                    if p.pathable then nDry = nDry + 1 end
                    if p.wetPath then nWet = nWet + 1 end
                end
            end
        end
        zone.pathable = any or zone.home
        if wet then zone.wetPath = anyWet or zone.home end
        local list, dd = {}, {}
        for b in pairs(M.adj[id]) do
            dd[b] = VDist2(zone.x, zone.z, zones[b].x, zones[b].z)
            table.insert(list, b)
        end
        table.sort(list, function(a, b)
            if dd[a] ~= dd[b] then return dd[a] < dd[b] end
            return a < b
        end)
        zone.neighbours = list
    end
    if wet then
        Say(st, nil, string.format('r12: mass points reached on dry land %d, by engineers that cross water %d, of %d', nDry, nWet, nAll))
    end
    M.h, M.land, M.hmE, M.hmS, M.forced, M.pE, M.pS, M.dist = nil, nil, nil, nil, nil, nil, nil, nil
    M.buckets, M.curB, M.queue, M.reach, M.adj = nil, nil, nil, nil, nil
    M.surf = nil
    M.phase = 'ready'
end

-- the build, phase after phase, as far as this call's work allows
local function Advance(st, A, M)
    local budget = kWork
    if (st.tick or 0) < kStartTicks then budget = kWork * kStartMul end
    local spent = 0
    while spent < budget and M.phase ~= 'ready' do
        local left = budget - spent
        local used, done = 0, false
        if M.phase == 'points' then
            used = Points(st, A, M)
        elseif M.phase == 'sample' then
            used, done = Sample(M, left)
            if done then
                Seed(st, M)
                M.phase = 'grow'
            end
        elseif M.phase == 'grow' then
            used, done = Grow(M, left)
            if done then
                StartFlood(st, M)
                M.phase = 'reach'
            end
        elseif M.phase == 'reach' then
            used, done = Flood(M, left)
            if done then
                if M.reachCount < kMinReach and not M.reseeded then
                    Reseed(M)
                else
                    M.adj = {}
                    for id = 1, table.getn(M.zones) do M.adj[id] = {} end
                    M.at = 1
                    M.phase = 'scan'
                end
            end
        elseif M.phase == 'scan' then
            used, done = Scan(M, left)
            if done then Finish(st, M) end
        else
            M.phase = 'ready'
        end
        spent = spent + math.max(1, used)
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the counts

-- the reservations still standing (ai.lua's st.reserved: places held for builds on their way)
local function Reservations(st)
    local out = {}
    local tick = st.tick or 0
    for _, r in ipairs(st.reserved or {}) do
        if type(r) == 'table' and type(r.x) == 'number' and type(r.z) == 'number' and ((not r.untilTick) or r.untilTick > tick) then
            table.insert(out, r)
        end
    end
    return out
end

local function Reserved(resv, x, z)
    local r2 = kPointR * kPointR
    for _, r in ipairs(resv) do
        local dx, dz = r.x - x, r.z - z
        if dx * dx + dz * dz <= r2 then return true end
    end
    return false
end

-- one zone's counts: our and their (seen) extractors and hydrocarbon plants on its points, its empty points, the
-- threat map's danger over it, seen enemy combat units in or next to it, and whose it is
local function Refresh(st, A, M, zone, resv)
    local brain = st.brain
    if not M.cats then
        local hyd = categories.HYDROCARBON
        M.cats = { mex = categories.MASSEXTRACTION, hydro = hyd and (categories.STRUCTURE * hyd) or false }
    end
    local ourMex, enemyMex, ourHydro, enemyHydro = 0, 0, 0, 0
    local empty, emptyHydro = {}, {}
    for _, p in ipairs(zone.points) do
        local cat = M.cats.mex
        if p.hydro then cat = M.cats.hydro end
        local mine, theirs = 0, 0
        if cat then
            mine = brain:GetNumUnitsAroundPoint(cat, p.pos, kPointR, 'Ally') or 0
            if mine == 0 then theirs = brain:GetNumUnitsAroundPoint(cat, p.pos, kPointR, 'Enemy') or 0 end
        end
        if p.hydro then
            if mine > 0 then ourHydro = ourHydro + 1 elseif theirs > 0 then enemyHydro = enemyHydro + 1 end
        else
            if mine > 0 then ourMex = ourMex + 1 elseif theirs > 0 then enemyMex = enemyMex + 1 end
        end
        if mine == 0 and theirs == 0 and not Reserved(resv, p.x, p.z) then
            if p.hydro then table.insert(emptyHydro, p) else table.insert(empty, p) end
        end
    end
    local danger = 0
    if A and A.Danger then danger = A.Danger(st, zone.x, zone.z, zone.radius + kDangerPad) or 0 end
    local combat = false
    local fight = st.cats and st.cats.enemyFighting
    if fight then
        combat = (brain:GetNumUnitsAroundPoint(fight, zone.pos, zone.radius + kCombatPad, 'Enemy') or 0) > 0
    end
    local hold, held = ourMex + ourHydro, enemyMex + enemyHydro
    local own
    if hold > 0 and (held > 0 or combat) then
        own = 'contested'
    elseif hold > 0 or zone.home then
        own = 'ours'
    elseif held > 0 then
        own = 'theirs'
    else
        own = 'free'
    end
    zone.ourMex, zone.enemyMex, zone.ourHydro, zone.enemyHydro = ourMex, enemyMex, ourHydro, enemyHydro
    zone.empty, zone.emptyHydro = empty, emptyHydro
    zone.danger, zone.enemyCombat, zone.ownership = danger, combat, own
    zone.updated = st.tick or 0
end

-- the zones handed out: shared, the summary logged, every zone counted at once
local function Publish(st, A, M, how)
    local zones = M.zones
    local tick = st.tick or 0
    st.eco.zones = zones
    st.eco.homeZone = M.home
    st.eco.zonesReady = true
    M.cursor, M.lastUpdate, M.lastLog = 1, tick, tick
    local path = 0
    for _, zone in ipairs(zones) do
        if zone.pathable then path = path + 1 end
    end
    local home = zones[M.home]
    Say(st, A, string.format('%d zones from %d mass and %d hydrocarbon points; home %d (%d points, radius %.0f); %d pathable; %s',
        table.getn(zones), M.massCount or 0, M.hydroCount or 0, M.home, table.getn(home.points), home.radius, path, how))
    local resv = Reservations(st)
    for _, zone in ipairs(zones) do Refresh(st, A, M, zone, resv) end
end

-- the grid failed (an error in a phase): the zones without regions (ZoneAt by the nearest centre), every zone taken
-- as pathable, neighbours by the distance of their centres
local function Fallback(st, A, M, err)
    M.error = tostring(err)
    WARN(string.format('Reforged eco zones army %d: the zone grid failed (%s); zones without regions', st.index or 0, M.error))
    if not M.zones or not M.zones[1] then
        M.zones = {}
        table.insert(M.zones, NewZone(1, st.x or 0, st.z or 0, {}, 0, 0))
    end
    local zones = M.zones
    M.owner = nil
    if not M.home or not zones[M.home] then M.home = 1 end
    for id, zone in ipairs(zones) do
        zone.home = (id == M.home)
        zone.pathable = true
        zone.cells = 0
        for _, p in ipairs(zone.points) do p.pathable = true end
        local list, dd = {}, {}
        for b, other in ipairs(zones) do
            local d = VDist2(zone.x, zone.z, other.x, other.z)
            if b ~= id and d <= kFallbackReach then
                dd[b] = d
                table.insert(list, b)
            end
        end
        table.sort(list, function(a, b)
            if dd[a] ~= dd[b] then return dd[a] < dd[b] end
            return a < b
        end)
        while table.getn(list) > kFallbackMax do table.remove(list) end
        zone.neighbours = list
    end
    M.h, M.land, M.hmE, M.hmS, M.forced, M.pE, M.pS, M.dist = nil, nil, nil, nil, nil, nil, nil, nil
    M.buckets, M.curB, M.queue, M.reach, M.adj = nil, nil, nil, nil, nil
    M.phase = 'ready'
end

-- the minute's status line
local function Status(st, A, M, zones, tick)
    if tick - (M.lastLog or kOldTick) < kLogTicks then return end
    M.lastLog = tick
    local ours, contested, theirs, free = 0, 0, 0, 0
    local mex, enemy, empty, walk, fight = 0, 0, 0, 0, 0
    for _, zone in ipairs(zones) do
        local o = zone.ownership
        if o == 'ours' then ours = ours + 1
        elseif o == 'contested' then contested = contested + 1
        elseif o == 'theirs' then theirs = theirs + 1
        else free = free + 1 end
        mex = mex + zone.ourMex
        enemy = enemy + zone.enemyMex
        local e = table.getn(zone.empty)
        empty = empty + e
        if zone.pathable then walk = walk + e end
        if zone.enemyCombat then fight = fight + 1 end
    end
    Say(st, A, string.format('%d zones: ours %d, contested %d, theirs %d, free %d; extractors ours %d, theirs seen %d; empty points %d (%d walkable); enemy combat in %d',
        table.getn(zones), ours, contested, theirs, free, mex, enemy, empty, walk, fight))
end

-- ---------------------------------------------------------------------------------------------------------------
-- the module's functions

function Build(st, A)
    if not st or not st.brain then return end
    st.eco = st.eco or {}
    if st.eco.zonesReady then return end
    if st.L and st.L.eco_zones == false then return end
    local M = State(st)
    M.calls = (M.calls or 0) + 1
    if not M.startTick then M.startTick = st.tick or 0 end
    if M.phase ~= 'ready' then
        local ok, err = pcall(Advance, st, A, M)
        if not ok then Fallback(st, A, M, err) end
    end
    if M.phase == 'ready' then
        local how
        if M.owner then
            how = string.format('grid %dx%d of %d, %d of its cells reached from our start; built in %d calls, ticks %d to %d',
                M.nx, M.nz, kCell, M.reachCount or 0, M.calls, M.startTick, st.tick or 0)
        else
            how = 'no grid: ' .. tostring(M.error)
        end
        Publish(st, A, M, how)
    end
end

function Update(st, A)
    local E = st and st.eco
    if not E or not E.zonesReady or not E.zones then return end
    if st.L and st.L.eco_zones == false then return end
    local M = E.zonemap
    if not M then return end
    local zones = E.zones
    local N = table.getn(zones)
    if N == 0 then return end
    local tick = st.tick or GetGameTick()
    local elapsed = tick - (M.lastUpdate or kOldTick)
    if elapsed <= 0 then return end
    M.lastUpdate = tick
    -- (a share of the zones by the ticks gone, so each comes round about every kUpdateTicks whatever the step)
    local count = math.min(N, math.ceil(N * elapsed / kUpdateTicks))
    local resv = Reservations(st)
    if not M.cursor or M.cursor > N then M.cursor = 1 end
    for j = 1, count do
        Refresh(st, A, M, zones[M.cursor], resv)
        M.cursor = math.mod(M.cursor, N) + 1
    end
    Status(st, A, M, zones, tick)
end

function ZoneAt(st, x, z)
    local E = st and st.eco
    local zones = E and E.zonesReady and E.zones
    if not zones or not zones[1] or type(x) ~= 'number' or type(z) ~= 'number' then return nil end
    local M = E.zonemap
    if M and M.owner then
        local id = M.owner[CellOf(M, x, z)]
        if id and zones[id] then return zones[id] end
    end
    local best, bestD = nil, nil
    for _, zone in ipairs(zones) do
        local dx, dz = zone.x - x, zone.z - z
        local d = dx * dx + dz * dz
        if not bestD or d < bestD then best, bestD = zone, d end
    end
    return best
end
