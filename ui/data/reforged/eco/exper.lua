-- Reforged AI economy (round 56, 2026-12-31; ours): an experimental out of a large income (r56Exp).
--
-- Why. A player: the AI should use its resources better and notice when players reach tier 4 instead of leaning on tier 3 units.
-- In 40 games against ourselves to 30:00 it began five, with 350 mass a second at 30:00 on the mean and up to 960: the rule of
-- round 19 (eco/grow.lua MayExp) waits for a store 60% full or 8,000 in it, and since the outlet spends what comes in, the store
-- never is. That rule came from the opposite fault: begun at 130 to 240 of income by as many as came, up to four at a time
-- stood unfinished to 40:00.
--
-- The rule. From an income that can carry one, one at a time has a share of that income, whatever the store: as many hands as
-- that share pays for, no more. It is counted as units (eco/grow.lua Books), so the factories make that much less meanwhile.
--
-- The same on every machine: lists in their own order, plain arithmetic, nothing of the interface is read.

local K = {
    inc = 300,        -- the income (mass a second) from which one may begin
    share = 0.3,      -- its part of the income
    energy = 0.3,     -- not with less in the energy store
    near = 0.6,       -- not while the threat to home is this high
    most = 14,        -- hands on one at most
    top = 9,          -- tier-3 engineers in all at most while one is built
}
local function N(st, k)
    local v = st.L['r56_' .. k]
    if v == nil then return K[k] end
    return v
end

function On(st) return st.L.r56Exp and st.eco and true or false end

-- may one begin (the caller sees to it that none of ours stands unfinished)
function May(st, G, threat)
    return G.b.prod >= N(st, 'inc') and (st.energyRatio or 0) >= N(st, 'energy') and (threat or 0) < N(st, 'near')
end

-- what the hands on it build at together (points a second), and how many: its builder, those who help or carry on, spare hands
local function On1(st, u, builder)
    local rate, n = 0, 0
    for _, e in ipairs(st.engineers or {}) do
        if e and not e.Dead then
            local j, s = e.ReforgedJob, e.EcoJob
            if e == builder or (j and j.kind == 'experimental' and (j.on == u or (builder and j.help == builder))) or (s and s.exp and s.target == u) then
                rate, n = rate + e:GetBuildRate(), n + 1
            end
        end
    end
    return rate, n
end

-- the rate the share pays for. With the store empty everything built gets the same part of what it asks for: that much
-- more is asked, so that the share is what comes (measured: 72 points built 14 to 38 mass a second)
function Want(st, u)
    local eco = u:GetBlueprint().Economy or {}
    local per = (eco.BuildCostMass or 0) / math.max(1, eco.BuildTime or 1)   -- (mass for a point of building)
    local G = import('/moho64ui/reforged/eco/grow.lua').State(st)
    if per <= 0 or not G.b then return 0 end
    local part = 1
    if (st.massRatio or 0) < 0.1 and (st.massAsk or 0) > 0 then part = math.max(0.4, math.min(1, (st.massIn or 0) / st.massAsk)) end
    return N(st, 'share') * G.b.prod / per / part
end

-- how many more hands the share pays for on this one now (a tier-2 engineer's counted for one)
function Short(st, u, builder)
    for _, p in (st.exps or {}) do
        local e = not builder and p.builder
        if e and not e.Dead and e:GetFocusUnit() == u then builder = e end
    end
    local want = Want(st, u)
    local have, n = On1(st, u, builder)
    if n >= N(st, 'most') or have >= 0.9 * want then return 0 end
    return math.min(N(st, 'most') - n, math.ceil((want - have) / 12))
end

function More(st, builder)
    local u = builder:IsUnitState('Building') and builder:GetFocusUnit()
    if not u or u.Dead then return 0 end
    return Short(st, u, builder)
end

-- for the log, once a minute: each of ours standing unfinished, how far it is, and the hands on it
function Say(st)
    local out = {}
    for _, u in (st.brain:GetListOfUnits(categories.EXPERIMENTAL * categories.MOBILE, false) or {}) do
        if not u.Dead and u:GetFractionComplete() < 1 then
            local rate, n = 0, 0
            for _, e in ipairs(st.engineers or {}) do
                if e and not e.Dead and e:GetFocusUnit() == u then rate, n = rate + e:GetBuildRate(), n + 1 end
            end
            table.insert(out, string.format('%s %.1f%% done, %d hands at it, rate %.0f of %.0f wanted', u:GetUnitId(), 100 * u:GetFractionComplete(), n, rate, Want(st, u)))
        end
    end
    return table.getn(out) > 0 and '; ' .. table.concat(out, '; ') or ''
end

-- the tier-3 engineers wanted in all while one stands unfinished (three stood beside 75 of tier 1 at 24:00, and four hands built
-- where five times their rate was paid for): what its share pays for, and two for the other work only they do
function Top(st)
    local want = 0
    for _, u in (st.brain:GetListOfUnits(categories.EXPERIMENTAL * categories.MOBILE, false) or {}) do
        if not u.Dead and u:GetFractionComplete() < 1 then want = want + Want(st, u) end
    end
    if want == 0 then return 0 end
    return math.min(N(st, 'top'), 2 + math.ceil(want / 30))
end
