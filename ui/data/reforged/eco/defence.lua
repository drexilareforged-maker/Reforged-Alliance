-- Reforged AI, the economy: the defence provider (ours, round 13 A, P3, 2026-12-04; archive/ai-plans/round-13-plan.md,
-- "A. Defence graft"; the level flag r13Def). Written for this project; nothing of it comes from another AI.
--
-- The current AI's own base defences (ai.lua's keep, strong points, fortify posts) as jobs on the board (board.lua's
-- 'defence' provider), so that on round 7's economy, where the board has the engineers, they are built at all: r12tml
-- had no defence all game, r6shadow (the current AI) 23 at 15:00 and 39 to 47 at 20 to 23 min. Each job's Start is
-- ai.lua's own placement (EcoApi.R13): it picks what is wanted and where, and orders it; a job that orders nothing is
-- left alone R.empty ticks. A job is listed again under its key while an engineer is on it (the factories' lesson:
-- a job gone from the list frees its engineer), and is done for that engineer when the build it ordered is over
-- (idle again after R.grace, or R.maxAge). Only the home zone lists them, from 9:00, while the defences take under 15%
-- of what we have spent since then (ai.lua's R13Share).
--   keep2     KeepBuilds by a tier-2 engineer: the seat's missile defences, tier-2 shields, tier-2 radar
--   strong    StrongBuilds: the hold point's missile defences and tier-2 guns, missile defences by the outer posts
--   approach  R13Approach: guns, anti-air, (tier 2) a missile defence and a shield on their approach line
--   ring      R13Ring: a gun and an anti-air at 6 points 45 out round home
--   keep1     KeepBuilds by a tier-1 engineer: the seat's anti-air
--   post      R13Post: a gun and an anti-air by each of our far extractors
-- With the flag off Jobs lists nothing.

local R = { from = 5400, bp = 5, grace = 50, maxAge = 1200, empty = 300, lines = 40 }
local Specs = {
    { name = 'keep2', fn = 'Keep', minTech = 2, prio = 35, n = 1, at = 'seat' },
    { name = 'strong', fn = 'Strong', minTech = 2, prio = 45, n = 1, at = 'hold' },
    { name = 'approach', fn = 'Approach', minTech = 1, prio = 50, n = 3, at = 'approach' },
    { name = 'ring', fn = 'Ring', minTech = 1, prio = 52, n = 3, at = 'home' },
    { name = 'keep1', fn = 'Keep', minTech = 1, prio = 55, n = 2, at = 'seat' },
    { name = 'post', fn = 'Post', minTech = 1, prio = 60, n = 5, at = 'home' },
}

local function State(st)
    st.eco = st.eco or {}
    local S = st.eco.defence
    if not S then
        S = { active = {}, empty = {}, started = {}, refused = {}, track = {}, logged = 0, ends = {} }
        st.eco.defence = S
    end
    return S
end

local function Place(st, A, at)
    if at == 'seat' then return A.R13.Seat(st) end
    if at == 'hold' then
        local C = st.cmd
        if C and C.hx then return C.hx, C.hz end
        return st.rx or st.x, st.rz or st.z
    end
    if at == 'approach' then return A.R13.ApproachPoint(st) end
    return st.x, st.z
end

local function Done(st, A, eng)
    if A.Gone(eng) then return true end
    local j = eng.ReforgedJob
    if not j or not A.R13.Kinds()[j.kind] then return true end
    local age = st.tick - (j.tick or 0)
    if age >= R.maxAge then return true end
    return age >= R.grace and eng:IsIdleState()
end

-- (the engineers this provider started, followed until they leave its jobs: how each left, and how far its building
-- got, a line each (R.lines at most) and a count by reason, for the minute line)
local function Follow(st, A, S)
    local keep = {}
    for _, t in S.track do
        local e = t.e
        local gone = A.Gone(e)
        local still = (not gone) and e.EcoJob and e.EcoJob.key == t.key
        local j = (not gone) and e.ReforgedJob
        if still and j == t.job then
            table.insert(keep, t)
        else
            local why
            if gone then why = 'engineer dead'
            elseif e.EcoRunUntil and e.EcoRunUntil > st.tick then why = 'ran (safety)'
            elseif j ~= t.job then why = 'order replaced (' .. tostring(j and j.kind) .. ')'
            elseif e.EcoJob then why = 'board gave it ' .. tostring(e.EcoJob.key)
            else why = 'freed by the board' end
            local frac = -1
            for _, u in (st.brain:GetUnitsAroundPoint(categories.STRUCTURE, { t.x, GetTerrainHeight(t.x, t.z), t.z }, 1.5, 'Ally') or {}) do
                if not A.Gone(u) and u:GetUnitId() == t.id then frac = u:GetFractionComplete() end
            end
            local short = string.gsub(why, ' %(.*', '')
            if frac >= 1 then short = 'built' end
            S.ends[short] = (S.ends[short] or 0) + 1
            if S.logged < R.lines then
                S.logged = S.logged + 1
                LOG(string.format('Reforged def army %d: %d:%02d %s %s at %.0f,%.0f left after %d s: %s; built %s', st.index, math.floor(st.tick / 600),
                    math.mod(math.floor(st.tick / 10), 60), t.key, t.id, t.x, t.z, math.floor((st.tick - t.tick) / 10), why,
                    frac >= 0 and string.format('%.0f%%', frac * 100) or 'not begun'))
            end
        end
    end
    S.track = keep
end

-- the minute line's part: jobs started and refused, and how their engineers left
function Summary(st)
    local S = st.eco and st.eco.defence
    if not S then return 'no jobs yet' end
    local parts = {}
    for i = 1, table.getn(Specs) do
        local key = 'def:' .. Specs[i].name
        table.insert(parts, string.format('%s %d/%d', Specs[i].name, S.started[key] or 0, S.refused[key] or 0))
    end
    local names = {}
    for k in S.ends do table.insert(names, k) end
    table.sort(names)
    local ends = {}
    for _, k in names do table.insert(ends, k .. ' ' .. S.ends[k]) end
    return 'jobs started/refused ' .. table.concat(parts, ', ') .. '; left: ' .. (ends[1] and table.concat(ends, ', ') or 'none')
end

function Jobs(st, A, zone, out)
    if not (st and st.L and st.L.r13Def) or not zone or not zone.home or not A or not A.R13 then return end
    if (st.tick or 0) < R.from then return end
    local S = State(st)
    Follow(st, A, S)
    local share, room = A.R13.Share(st)
    for i = 1, table.getn(Specs) do
        local spec = Specs[i]
        local key = 'def:' .. spec.name
        local active = S.active[key] and st.tick - S.active[key] < R.maxAge
        local resting = S.empty[key] and st.tick - S.empty[key] < R.empty
        if active or (room and not resting) then
            local x, z = Place(st, A, spec.at)
            table.insert(out, {
                key = key, priority = spec.prio, zone = zone, bp = R.bp * spec.n, minTech = spec.minTech, x = x, z = z,
                maxEngineers = spec.n,
                Start = function(st2, A2, eng)
                    local ok, res = pcall(A2.R13[spec.fn], st2, eng)
                    if ok and res then
                        S.active[key] = st2.tick
                        S.started[key] = (S.started[key] or 0) + 1
                        local j = eng.ReforgedJob
                        if j then table.insert(S.track, { e = eng, key = key, job = j, id = j.id or '?', x = j.x or 0, z = j.z or 0, tick = st2.tick }) end
                        return true
                    end
                    S.empty[key] = st2.tick
                    S.refused[key] = (S.refused[key] or 0) + 1
                    return false
                end,
                Done = Done,
            })
        end
    end
    -- (round 15 S, r15Siege: the siege set's job, eco/siege.lua, under the same share)
    if st.L.r15Siege then
        local ok, Siege = pcall(import, '/moho64ui/reforged/eco/siege.lua')
        if ok and Siege then Siege.Jobs(st, A, zone, out, Done, room) end
    end
end
