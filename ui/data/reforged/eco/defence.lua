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
    -- ([r17-2a] step 2a, item 3: the volley's six tactical missile launchers at the hold point from 11:00, ai.lua
    -- VolleyBuilds, which only the old engineer stage ran; with st.L.volley. ai.lua's EcoStep fires them, Volley)
    { name = 'volley', fn = 'Volley', minTech = 2, prio = 48, n = 1, at = 'hold', flag = 'volley' },
    -- ([r17-2a] item 5: round 11's builds, which only the old engineer stage ran: with st.L.r11Navy the anti-air by
    -- each naval yard and torpedo launchers where their ships stood, with st.L.r11Tmd the missile defences by each
    -- cluster of our structures; ai.lua R11Builds)
    { name = 'r11', fn = 'R11', minTech = 1, prio = 46, n = 2, at = 'home', flags = { 'r11Navy', 'r11Tmd' } },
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
    -- ([r17-2a] the experimental jobs)
    for _, name in { 'exp', 'exphelp', 'radar' } do
        local key = 'def:' .. name
        if S.started[key] or S.refused[key] then table.insert(parts, string.format('%s %d/%d', name, S.started[key] or 0, S.refused[key] or 0)) end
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
    -- ([r17-2a] item 4, st.L.r17Radar: the level's radarAt (2:30), ai.lua R17Radar: one radar at home while none of
    -- ours stands, before the board's 9:00 and outside the defence share; resting a minute after a refusal)
    if st.L.r17Radar and A.R13.Radar and (st.tick or 0) >= (st.L.radarAt or 1e9) then
        local S0 = State(st)
        local key = 'def:radar'
        local rest = S0.empty[key] and st.tick - S0.empty[key] < 600
        if not rest and st.brain and st.cats and st.cats.radar and st.brain:GetCurrentUnits(st.cats.radar) < 1 then
            table.insert(out, {
                key = key, priority = 40, zone = zone, bp = R.bp, minTech = 1, x = st.x, z = st.z, maxEngineers = 1,
                Start = function(st2, A2, eng)
                    local ok, res = pcall(A2.R13.Radar, st2, eng)
                    if not ok then WARN('Reforged def army ' .. tostring(st2.index) .. ': ' .. key .. ': ' .. tostring(res)) end
                    if ok and res then
                        S0.started[key] = (S0.started[key] or 0) + 1
                        return true
                    end
                    S0.empty[key] = st2.tick
                    S0.refused[key] = (S0.refused[key] or 0) + 1
                    return false
                end,
                Done = Done,
            })
        end
    end
    -- (round 19, st.L.r19AntiAir: anti-air turrets by what they fly, beside the defence share and before the siege set (12
    -- to 60 in priority took the whole share: no turret all game against M28, lab game VA8). A job a turret, listed while
    -- its engineer is on it, at the place itself, so that the nearest engineer goes; ai.lua R19Jobs, R19Turret)
    if st.L.r19AntiAir and A.R13.AirJobs then
        local ok, list = pcall(A.R13.AirJobs, st)
        if not ok then WARN('Reforged def army ' .. tostring(st.index) .. ': air: ' .. tostring(list)) list = {} end
        for _, j0 in ipairs(list) do
            local j = j0
            table.insert(out, {
                key = j.key, priority = 11, zone = zone, bp = R.bp, minTech = j.tier, x = j.x, z = j.z, maxEngineers = 1,
                Start = function(st2, A2, eng)
                    if not j.new then return false end
                    local ok2, res = pcall(A2.R13.Air, st2, eng, j)
                    if not ok2 then WARN('Reforged def army ' .. tostring(st2.index) .. ': ' .. j.key .. ': ' .. tostring(res)) end
                    return ok2 and res and true or false
                end,
                -- (longer than R.maxAge while it still builds: a turret was left at 94%, lab game RZaM777)
                Done = function(st2, A2, eng)
                    return Done(st2, A2, eng) and not (not A2.Gone(eng) and (eng:IsUnitState('Building') or eng:IsUnitState('Repairing')))
                end,
            })
        end
    end
    -- (round 41, r41Tmd: missile defences by the clusters of our buildings, with a budget of their own)
    if st.L.r41Tmd then
        local ok, err = pcall(import('/moho64ui/reforged/eco/tmdnet.lua').Jobs, st, A, zone, out, Done)
        if not ok then WARN('Reforged def army ' .. tostring(st.index) .. ': missile defences: ' .. tostring(err)) end
    end
    if (st.tick or 0) < R.from then return end
    local S = State(st)
    Follow(st, A, S)
    local share, room = A.R13.Share(st)
    -- (round 18, eco/grow.lua: no more hands on them at once than their share of the income feeds, 5 a second each; a job once
    -- begun was listed for two minutes whatever the share, 14 hands from 9:00 on took half the income, lab game F5h)
    local G = st.L.r18Grow and st.eco.grow
    local hands, total, on = nil, 0, {}
    if G and G.b and G.K then
        for _, e in (st.engineers or {}) do
            local k = not A.Gone(e) and e.EcoJob and e.EcoJob.key
            if type(k) == 'string' and string.sub(k, 1, 4) == 'def:' then
                on[k] = (on[k] or 0) + 1
                total = total + 1
            end
        end
        hands = math.max(1, math.ceil(G.K.defShare * G.b.prod * (1 + math.min(1, G.threat or 0)) / 5))
    end
    for i = 1, table.getn(Specs) do
        local spec = Specs[i]
        local key = 'def:' .. spec.name
        local n = spec.n
        if hands then
            local more = room and math.max(0, math.min(spec.n - (on[key] or 0), hands - total)) or 0
            total = total + more
            n = (on[key] or 0) + more
        end
        local active = S.active[key] and st.tick - S.active[key] < R.maxAge
        local resting = S.empty[key] and st.tick - S.empty[key] < R.empty
        local off = spec.flag and not st.L[spec.flag]
        if spec.flags then
            off = true
            for _, f in ipairs(spec.flags) do if st.L[f] then off = false end end
        end
        if off or n < 1 then
            -- (a spec behind level flags of its own, off; or no hands for it)
        elseif active or (room and not resting) then
            local x, z = Place(st, A, spec.at)
            table.insert(out, {
                key = key, priority = spec.prio, zone = zone, bp = R.bp * n, minTech = spec.minTech, x = x, z = z,
                maxEngineers = n,
                Start = function(st2, A2, eng)
                    local ok, res = pcall(A2.R13[spec.fn], st2, eng)
                    -- ([r17-2a] a fault in a job's placement is said, not passed over)
                    if not ok then WARN('Reforged def army ' .. tostring(st2.index) .. ': ' .. key .. ': ' .. tostring(res)) end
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
    -- ([r17-2a] step 2a, items 3 and 4, st.L.r17Exp: the experimentals, ai.lua R17Experimental (TryExperimental's
    -- rules), outside the defence share: 'def:exp' begins one (a tier-3 engineer), 'def:exphelp' helps the one under way)
    if st.L.r17Exp and A.R13.ExperimentalWanted then
        local help, may = A.R13.ExperimentalWanted(st)
        -- (round 22: no land way to any enemy: 28,000 mass of a land experimental stood at home from 27:00 on, xb_gNX9: that is a
        -- launcher and its missile)
        if st.L.r22IsleNuke and st.isle and st.isle.air then may = false end
        local function ExpJob(key, n, minTech, prio)
            return {
                key = key, priority = prio, zone = zone, bp = R.bp * n, minTech = minTech, x = st.x, z = st.z, maxEngineers = n,
                Start = function(st2, A2, eng)
                    local ok, res = pcall(A2.R13.Experimental, st2, eng)
                    if not ok then WARN('Reforged def army ' .. tostring(st2.index) .. ': ' .. key .. ': ' .. tostring(res)) end
                    if ok and res then
                        S.started[key] = (S.started[key] or 0) + 1
                        return true
                    end
                    S.refused[key] = (S.refused[key] or 0) + 1
                    return false
                end,
                Done = function(st2, A2, eng)
                    if A2.Gone(eng) then return true end
                    local j = eng.ReforgedJob
                    if not j or j.kind ~= 'experimental' then return true end
                    local age = st2.tick - (j.tick or 0)
                    if j.help and (A2.Gone(j.help) or not j.help:IsUnitState('Building')) then return age >= R.grace end
                    if age >= 6000 then return true end
                    return age >= R.grace and eng:IsIdleState()
                end,
            }
        end
        if may then table.insert(out, ExpJob('def:exp', 1, 3, 42)) end
        -- (round 56, r56Exp: its hands come before a tier-3 engineer's other work, as its builder does; at 44 none came)
        if help > 0 then table.insert(out, ExpJob('def:exphelp', math.min(help, 6), st.L.r56Exp and 2 or 1, st.L.r56Exp and 15 or 44)) end
    end
    -- (round 22, r22IsleNuke: with no land way to any enemy a launcher for a strategic missile, isle.lua)
    if st.L.r22IsleNuke and st.isle and st.isle.on then import('/moho64ui/reforged/isle.lua').Jobs(st, A, zone, out) end
    -- (round 15 S, r15Siege: the siege set's job, eco/siege.lua, under the same share)
    if st.L.r15Siege then
        local ok, Siege = pcall(import, '/moho64ui/reforged/eco/siege.lua')
        if ok and Siege then Siege.Jobs(st, A, zone, out, Done, room) end
    end
end
