-- Reforged AI economy (round 41, 2026-12-31; ours): the shipyard where a sea is worth one (r41Yard). Off by default.
--
-- Why. SCMP_009 against M28AI, thirteen games from the first start: a yard ordered 78 to 123 times a game, never one finished; from the
-- other start one at most. Their first ships came at 7:00, twenty by 15:00, and the cruisers took a quarter of all we lost. The rule
-- before (eco/live.lua) looked from 5:00 on for the water nearest home, the same place every time, with two engineers at a late rank.
--
-- The rule. The map's waters measured once, on a grid. A water large enough with our home by its shore: a yard from 4:00 on, five
-- engineers. The place: near home, away from their ships as remembered, not where one was lost or left before.
--
-- The same on every machine: the grid row by row, sorted by plain numbers.

local K = {
    from = 2400, income = 12,
    cell = 16, deep = 1.5, least = 90,      -- a sea: so many cells of the grid
    reach = 230, step = 12,                 -- places this near home
    ships = 110, shipCost = 60,             -- each of their ships this near a place: as good as so much farther off
    fail = 40, failCost = 80, failRest = 3000,
    hands = 5, bp = 25, prio = 14, age = 2400,
    second = 40, secondFrom = 3900,         -- a second yard from this income on
    third = 110, thirdFrom = 6000,
    help = 4, helpPrio = 22, helpIncome = 25,   -- engineers helping at each yard (a frigate took one yard alone 105 seconds)
    say = 600,
}
local function N(st, k)
    local v = st.L and st.L['r41y_' .. k]
    if v == nil then return K[k] end
    return v
end

local Seas

-- the map's waters: each cell's water, each water's size in cells
local function Measure()
    if Seas then return Seas end
    local c = K.cell
    local w, h = 0, 0
    if ScenarioInfo and ScenarioInfo.size then w, h = ScenarioInfo.size[1], ScenarioInfo.size[2] end
    local nx, nz = math.floor(w / c), math.floor(h / c)
    local wet, of, size = {}, {}, {}
    for i = 0, nx - 1 do
        for k = 0, nz - 1 do
            local x, z = (i + 0.5) * c, (k + 0.5) * c
            if GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > K.deep then wet[i * 4096 + k] = true end
        end
    end
    local n = 0
    for i = 0, nx - 1 do
        for k = 0, nz - 1 do
            local key = i * 4096 + k
            if wet[key] and not of[key] then
                n = n + 1
                local list, at, count = { key }, 1, 0
                of[key] = n
                while list[at] do
                    local a = list[at]
                    at, count = at + 1, count + 1
                    for _, b in { a - 4096, a + 4096, a - 1, a + 1 } do
                        if wet[b] and not of[b] then
                            of[b] = n
                            table.insert(list, b)
                        end
                    end
                end
                size[n] = count
            end
        end
    end
    Seas = { of = of, size = size, w = w, h = h }
    return Seas
end

local function State(st)
    local S = st.r41y
    if not S then
        S = { tries = {}, fails = {}, places = false, sent = 0, built = 0, ends = {}, said = 0, logged = 0 }
        st.r41y = S
    end
    return S
end

-- the places by our home in a water large enough, once
local function Places(st, S)
    if S.places then return S.places end
    local M = Measure()
    local out, best = {}, 0
    local R, s = N(st, 'reach'), N(st, 'step')
    local n = math.floor(R / s)
    for i = -n, n do
        for k = -n, n do
            local x, z = math.floor(st.x + i * s) + 0.5, math.floor(st.z + k * s) + 0.5
            local d = VDist2(x, z, st.x, st.z)
            if d <= R and x > 12 and z > 12 and x < M.w - 12 and z < M.h - 12 then
                local sea = M.of[math.floor(x / K.cell) * 4096 + math.floor(z / K.cell)]
                if sea and M.size[sea] >= N(st, 'least') and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > K.deep then
                    table.insert(out, { x = x, z = z, d = d, nr = table.getn(out) + 1 })
                    best = math.max(best, M.size[sea])
                end
            end
        end
    end
    S.places, S.size = out, best
    LOG(string.format('Reforged yard army %d: %d places for a shipyard within %d of home, the largest water %d cells', st.index, table.getn(out), R, best))
    return out
end

local function Choose(st, A, S, id)
    local ships = (st.cmd and st.cmd.ships) or {}
    local rows = {}
    for _, p in ipairs(Places(st, S)) do
        local v = p.d
        for _, m in ships do
            if m.x and VDist2(m.x, m.z, p.x, p.z) < N(st, 'ships') then v = v + N(st, 'shipCost') end
        end
        for _, f in ipairs(S.fails) do
            if f.untilTick > st.tick and VDist2(f.x, f.z, p.x, p.z) < N(st, 'fail') then v = v + N(st, 'failCost') end
        end
        table.insert(rows, { p = p, v = v })
    end
    table.sort(rows, function(a, b)
        if a.v ~= b.v then return a.v < b.v end
        return a.p.nr < b.p.nr
    end)
    for i = 1, math.min(80, table.getn(rows)) do
        local p = rows[i].p
        if st.brain:CanBuildStructureAt(id, A.Ground(p.x, p.z)) then return p.x, p.z, rows[i].v end
    end
    return nil
end

local function Yard(st, A, x, z)
    for _, u in (st.brain:GetUnitsAroundPoint(categories.NAVAL * categories.FACTORY, A.Ground(x, z), 4, 'Ally') or {}) do
        if not A.Gone(u) then return u end
    end
    return nil
end

local function Follow(st, A, S)
    local keep = {}
    for _, t in ipairs(S.tries) do
        local u = Yard(st, A, t.x, t.z)
        local frac = u and u:GetFractionComplete() or 0
        t.most = math.max(t.most or 0, frac)
        local on, dead, ran, other = 0, 0, 0, 0
        for _, e in ipairs(t.eng) do
            if A.Gone(e) then dead = dead + 1
            elseif e.EcoJob and e.EcoJob.key == t.key then on = on + 1
            elseif e.EcoRunUntil and e.EcoRunUntil > st.tick then ran = ran + 1
            else other = other + 1 end
        end
        if frac >= 1 or ((on == 0 or (t.most > 0 and not u)) and st.tick - t.tick > 10) or st.tick - t.tick > N(st, 'age') then
            local why = frac >= 1 and 'built' or (t.most > 0 and not u and 'yard lost') or (on == 0 and 'left') or 'too long'
            S.ends[why] = (S.ends[why] or 0) + 1
            if frac >= 1 then S.built = S.built + 1 else
                table.insert(S.fails, { x = t.x, z = t.z, untilTick = st.tick + N(st, 'failRest') })
                if table.getn(S.fails) > 8 then table.remove(S.fails, 1) end
            end
            if S.logged < 40 then
                S.logged = S.logged + 1
                LOG(string.format('Reforged yard army %d: %d:%02d: at %.0f,%.0f after %d s: %s, %.0f%% done; engineers %d: on it %d, dead %d, ran %d, other work %d', st.index,
                    math.floor(st.tick / 600), math.floor(math.mod(st.tick, 600) / 10), t.x, t.z, math.floor((st.tick - t.tick) / 10), why, 100 * t.most,
                    table.getn(t.eng), on, dead, ran, other))
            end
        else
            table.insert(keep, t)
        end
    end
    S.tries = keep
end

-- hands at each yard at work
function Help(st, A, S, zone, out, inc)
    if inc < N(st, 'helpIncome') or (st.energyRatio or 0) < 0.1 then return end
    local n = N(st, 'help')
    for _, f0 in (st.factories or {}) do
        local f = f0
        if not A.Gone(f) and EntityCategoryContains(categories.NAVAL, f) and f:GetFractionComplete() >= 1 then
            if not f:IsIdleState() then f.R41Busy = st.tick end
            if st.tick - (f.R41Busy or -999) < 50 then
                local x, z = A.PosOf(f)
                table.insert(out, {
                    key = 'live:yardhelp:' .. tostring(f:GetEntityId()), priority = N(st, 'helpPrio'), zone = zone, bp = 5 * n, minTech = 1, x = x, z = z, maxEngineers = n,
                    Start = function(st2, A2, eng)
                        if A2.Gone(eng) or A2.Gone(f) then return false end
                        IssueClearCommands({ eng })
                        IssueGuard({ eng }, f)
                        eng.ReforgedJob = { kind = 'help', tick = st2.tick, target = f }
                        S.helped = (S.helped or 0) + 1
                        return true
                    end,
                    Done = function(st2, A2, eng)
                        return A2.Gone(f) or st2.tick - (f.R41Busy or -999) > 100
                    end,
                })
            end
        end
    end
end

-- eco/live.lua, the home zone's jobs; true: this rule has the yard
function Jobs(st, A, zone, out, inc)
    if st.tick < 600 then return true end
    local S = State(st)
    if table.getn(Places(st, S)) == 0 then return true end
    Follow(st, A, S)
    local ships = table.getn((st.cmd and st.cmd.ships) or {})
    local want = 0
    if (st.tick >= N(st, 'from') and inc >= N(st, 'income')) or ships > 0 then want = 1 end
    if want == 1 and st.tick >= N(st, 'secondFrom') and inc >= N(st, 'second') then want = 2 end
    if want == 2 and st.tick >= N(st, 'thirdFrom') and inc >= N(st, 'third') then want = 3 end
    Help(st, A, S, zone, out, inc)
    if st.tick - S.said >= N(st, 'say') then
        S.said = st.tick
        LOG(string.format('Reforged yard army %d: %d:%02d: wanted %d, standing or begun %d, orders %d, built %d, hands sent to help %d; their ships remembered %d', st.index,
            math.floor(st.tick / 600), math.floor(math.mod(st.tick, 600) / 10), want, st.navalFactories or 0, S.sent, S.built, S.helped or 0, ships))
    end
    local t = S.tries[1]
    if not t and (st.navalFactories or 0) >= want then return true end
    local key = t and t.key or ('live:yard:' .. (S.sent + 1))
    table.insert(out, {
        key = key, priority = N(st, 'prio'), zone = zone, bp = N(st, 'bp'), minTech = 1, x = t and t.x or st.x, z = t and t.z or st.z, maxEngineers = N(st, 'hands'),
        Start = function(st2, A2, eng)
            if A2.Gone(eng) then return false end
            local tr = S.tries[1]
            if tr then
                -- (one more hand: the same building, or the one going up)
                local u = Yard(st2, A2, tr.x, tr.z)
                if u then
                    if u:GetFractionComplete() >= 1 then return false end
                    IssueClearCommands({ eng })
                    IssueRepair({ eng }, u)
                    eng.ReforgedJob = { kind = 'factory', tick = st2.tick, id = tr.id, x = tr.x, z = tr.z }
                elseif not A2.Build(st2, eng, 'factory', tr.id, tr.x, tr.z, 600) then return false end
                table.insert(tr.eng, eng)
                return true
            end
            local list = A2.Choices(st2, eng, 'navalFactory') or {}
            local id = list[table.getn(list)]
            if not id then return false end
            local x, z, v = Choose(st2, A2, S, id)
            if not x or not A2.Build(st2, eng, 'factory', id, x, z, 600) then return false end
            S.sent = S.sent + 1
            table.insert(S.tries, { key = key, id = id, x = x, z = z, tick = st2.tick, eng = { eng } })
            if S.logged < 40 then
                local ex, ez = A2.PosOf(eng)
                LOG(string.format('Reforged yard army %d: %d:%02d: order %d at %.0f,%.0f, %.0f from home, the engineer %.0f off (worth %.0f)', st2.index,
                    math.floor(st2.tick / 600), math.floor(math.mod(st2.tick, 600) / 10), S.sent, x, z, VDist2(x, z, st2.x, st2.z), VDist2(ex, ez, x, z), v))
            end
            return true
        end,
        Done = function(st2, A2, eng)
            if A2.Gone(eng) then return true end
            return eng:IsIdleState() and true or false
        end,
    })
    return true
end
