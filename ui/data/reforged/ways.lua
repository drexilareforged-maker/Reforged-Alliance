-- Reforged AI: which starts are joined by land, known from the first second (ours, round 43, 2026-12-31; the level flag r43Way).
--
-- Why: isle.lua asks the first unit that walks on land only. On SCMP_001 that was at 6:37: seven land factories stood by then, idle
-- for the rest of the game; M28AI had two factories and twice our extractors. 15 of the 46 installed maps have such starts.
--
-- How: the engine's marker generator (Remastered.GenerateMarkers, src/sim/marker_gen.cpp) makes a net of nodes over the ground a land
-- unit can cross, joined where one can be reached from the next. Two starts in one joined part of the net: a way. It is a little
-- stricter than the engine on slopes, so its "no" is only believed until a real unit has been asked (isle.lua Look).
--
-- The same on every machine: the generator is whole-number work on the map, the lists here are walked in its order.

local Net

local function Make()
    if Net ~= nil then return Net end
    Net = false
    if not (Remastered and Remastered.GenerateMarkers) then return Net end
    local S = ScenarioInfo.Env and ScenarioInfo.Env.Scenario
    local markers = S and S.MasterChain and S.MasterChain._MASTERCHAIN_ and S.MasterChain._MASTERCHAIN_.Markers
    if not markers then return Net end
    local rows = {}
    for name, m in markers do
        if type(name) == 'string' and type(m) == 'table' and m.position then
            local _, _, n = string.find(name, '^ARMY_(%d+)$')
            if n then table.insert(rows, { tonumber(n), m.position[1], m.position[3] }) end
        end
    end
    table.sort(rows, function(a, b) return a[1] < b[1] end)
    if not rows[2] then return Net end
    local starts = {}
    for _, r in ipairs(rows) do table.insert(starts, { r[2], r[3] }) end
    local playable
    local pa = S.Areas and S.Areas['AREA_1'] and S.Areas['AREA_1'].rectangle
    if type(pa) == 'table' and type(pa[1]) == 'number' and type(pa[4]) == 'number' then playable = { pa[1], pa[2], pa[3], pa[4] } end
    local ok, list, stats = pcall(Remastered.GenerateMarkers, { starts = starts, mass = {}, hydro = {}, exp = {}, naval = {}, need = { Land = true }, playable = playable })
    if not ok or type(list) ~= 'table' then
        WARN('Reforged ways: ' .. tostring(list))
        return Net
    end
    local nodes, by = {}, {}
    for _, g in ipairs(list) do
        if g.type == 'Land Path Node' then
            table.insert(nodes, g)
            by[g.name] = g
        end
    end
    local parts = 0
    for _, g in ipairs(nodes) do
        if not g.part then
            parts = parts + 1
            local open, at = { g }, 1
            g.part = parts
            while open[at] do
                for name in string.gfind(open[at].adj or '', '%S+') do
                    local o = by[name]
                    if o and not o.part then
                        o.part = parts
                        table.insert(open, o)
                    end
                end
                at = at + 1
            end
        end
    end
    Net = { nodes = nodes, parts = parts, ms = stats and stats.ms or 0 }
    return Net
end

-- the joined part of the net a place belongs to: that of the nearest node within 48; nil: none there
function Part(x, z)
    local M = Make()
    if not M then return nil end
    local best, bestD
    for _, g in ipairs(M.nodes) do
        local d = VDist2(g.x, g.z, x, z)
        if d <= 48 and (not bestD or d < bestD) then best, bestD = g, d end
    end
    return best and best.part or nil
end

-- true, false, or nil (the net does not know)
function Net2(ax, az, bx, bz)
    local a, b = Part(ax, az), Part(bx, bz)
    if not a or not b then return nil end
    return a == b
end

-- ---- the search -------------------------------------------------------------------------------------------------------
-- The net's yes was right on every pair of starts of 54 maps but one (two seats of the same map in two sizes); its no was wrong on
-- seven maps with steep or narrow ramps (SCMP_012, 013, 014, 016, 030, 033, X1MP_011). So where it says no the ground is searched:
-- from a start outward in steps of `step`, over no unit of ground that rises or falls more than `slope`, through no water deeper than `wet`;
-- `per` places a tick, from its own thread.
local kSearch = { slope = 0.75, wet = 0.05, per = 2500, base = 2 }
local Regions = {}     -- of a start (its number): { done, has = { [start number] = true } }
local Starts

local function StartOf(x, z)
    if not Starts then
        Starts = {}
        local S = ScenarioInfo.Env and ScenarioInfo.Env.Scenario
        local markers = S and S.MasterChain and S.MasterChain._MASTERCHAIN_ and S.MasterChain._MASTERCHAIN_.Markers or {}
        for name, m in markers do
            if type(name) == 'string' and type(m) == 'table' and m.position then
                local _, _, n = string.find(name, '^ARMY_(%d+)$')
                if n then table.insert(Starts, { n = tonumber(n), x = m.position[1], z = m.position[3] }) end
            end
        end
        table.sort(Starts, function(a, b) return a.n < b.n end)
    end
    for _, s in ipairs(Starts) do if VDist2(s.x, s.z, x, z) < 8 then return s end end
    return nil
end

local function Search(from)
    local R = { done = false, has = { [from.n] = true }, seen = 0 }
    Regions[from.n] = R
    local w, h = ScenarioInfo.size[1], ScenarioInfo.size[2]
    local step = math.max(kSearch.base, math.floor(math.max(w, h) / 512))
    local slope, wet = kSearch.slope, kSearch.wet
    local T, S = GetTerrainHeight, GetSurfaceHeight
    local mark, near = {}, {}
    -- (a start is reached at any place within 8 of it)
    for _, s in ipairs(Starts) do
        for i = math.floor((s.x - 8) / step), math.floor((s.x + 8) / step) do
            for k = math.floor((s.z - 8) / step), math.floor((s.z + 8) / step) do near[i * 8192 + k] = s.n end
        end
    end
    local function Dry(x, z, g) return S(x, z) - g <= wet end
    ForkThread(function()
        local list, at, n = {}, 1, 0
        for key, who in near do if who == from.n then table.insert(list, key) end end
        table.sort(list)
        for _, key in ipairs(list) do mark[key] = true end
        n = table.getn(list)
        local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
        while at <= n do
            local stop = math.min(n, at + kSearch.per - 1)
            while at <= stop do
                local key = list[at]
                list[at] = false
                at = at + 1
                local i = math.floor(key / 8192)
                local k = key - i * 8192
                local x0, z0 = i * step, k * step
                local g0 = T(x0, z0)
                for d = 1, 4 do
                    local di, dk = dirs[d][1], dirs[d][2]
                    local to = key + di * 8192 + dk
                    local x1, z1 = x0 + di * step, z0 + dk * step
                    if not mark[to] and x1 > 4 and z1 > 4 and x1 < w - 4 and z1 < h - 4 then
                        local ok, g = true, g0
                        for q = 1, step do
                            local x, z = x0 + di * q, z0 + dk * q
                            local g1 = T(x, z)
                            if g1 - g > slope or g - g1 > slope or not Dry(x, z, g1) then ok = false break end
                            g = g1
                        end
                        if ok then
                            mark[to] = true
                            n = n + 1
                            list[n] = to
                            if near[to] then R.has[near[to]] = true end
                        end
                    end
                end
            end
            WaitTicks(1)
        end
        R.seen, R.done = n, true
        local got = {}
        for _, s in ipairs(Starts) do if R.has[s.n] then table.insert(got, tostring(s.n)) end end
        LOG(string.format('Reforged ways: from start %d %d places searched in steps of %d; joined by land with starts %s', from.n, n, step, table.concat(got, ' ')))
    end)
    return R
end

-- true: a way; false: none; nil: not known (yet)
function Joined(ax, az, bx, bz)
    local r = Net2(ax, az, bx, bz)
    if r then return true end
    local a, b = StartOf(ax, az), StartOf(bx, bz)
    if not a or not b then return nil end
    for _, s in ipairs(Starts) do
        local R = Regions[s.n]
        if R and R.has[a.n] and R.has[b.n] then return true end
        if R and R.done and (R.has[a.n] or R.has[b.n]) then return false end
    end
    -- (one search at a time)
    for _, s in ipairs(Starts) do if Regions[s.n] and not Regions[s.n].done then return nil end end
    Search(a)
    return nil
end

function Text()
    local M = Make()
    return M and string.format('%d nodes in %d parts, %.0f ms', table.getn(M.nodes), M.parts, M.ms) or 'no net'
end
