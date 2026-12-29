-- Reforged AI economy (round 19, 2026-12-28; the level flag r19First): the extractors first.
--
-- A tier-1 extractor costs 36 mass and gives 2 a second: it has paid for itself after 18 seconds. An empty store pays every
-- builder the same share of what he asks, so a tier-2 factory (890), an extractor's upgrade (900) and generators slowed the
-- extractors that would have paid for all of them. Measured in a lab game without an enemy (RA6, SCMP_007, minutes 5 to 7):
-- 33% of the mass went to the tier-2 factory, 29% to power, 2% to extractors; 21 extractors begun in one minute, 9
-- engineers standing on unfinished ones, 10, 11 and 11 of them finished at 5:00, 6:00 and 7:00; M28 had 27 at 6:00.
-- So: while engineers build tier-1 extractors and the store cannot pay everybody, what is dear and can wait is paused, the
-- least hurried first, until the extractors are paid in full; then all goes on. Never longer than K.most at a time.

K = {
    until_ = 12000,    -- ticks: to 20:00 (later an extractor is a small part of what is spent)
    empty = 0.06,      -- the store under this share, or under `few`, and
    few = 45,
    paid = 0.93,       -- less than this share of what is asked being paid
    full = 0.15,       -- all goes on over this share of the store
    most = 400,        -- ticks held at a time, at most ...
    rest = 60,         -- ... then so long not
    nearly = 0.12,     -- what is this near its end is left to finish
    least = 0.4,       -- extractors asking at least this
}
-- what waits, the first to stop first
local Order = { up = 1, store = 2, tech = 3, fac = 4, power = 5 }

local function Gone(u) return (not u) or u.Dead or u:BeenDestroyed() end

local function Let(S, id)
    local h = S.held[id]
    S.held[id] = nil
    if not h or Gone(h.u) then return end
    h.u.EcoPaused = nil
    if h.u:IsPaused() and not h.u.ReforgedShed then h.u:SetPaused(false) end
end

local function Ids(S)
    local ids = {}
    for id in S.held do table.insert(ids, id) end
    table.sort(ids)
    return ids
end

function Step(st, G)
    local b = G.b
    if not b then return end
    local S = st.eco.first
    if not S then
        S = { held = {}, secs = 0, times = 0, said = st.tick }
        st.eco.first = S
    end
    -- (who was held and has other work now, or none)
    for _, id in ipairs(Ids(S)) do
        local h = S.held[id]
        if Gone(h.u) or not h.u:IsPaused() then
            if not Gone(h.u) then h.u.EcoPaused = nil end
            S.held[id] = nil
        else
            local f = h.u:GetFocusUnit()
            if Gone(f) or tostring(f:GetEntityId()) ~= h.target then Let(S, id) end
        end
    end
    local brain = st.brain
    -- (the engine says both a tick)
    local ask = (brain:GetEconomyRequested('MASS') or 0) * 10
    local use = (brain:GetEconomyUsage('MASS') or 0) * 10
    local any = next(S.held) ~= nil
    local mex = b.ask.mex
    local stop = mex < K.least or st.tick > K.until_ or b.m > math.max(2 * K.few, K.full * b.cm)
    if any then
        S.secs = S.secs + 1
        if stop then S.calm = (S.calm or 0) + 1 else S.calm = 0 end
        if S.calm >= 2 or st.tick - (S.since or 0) > K.most then
            if S.calm < 2 then S.coolUntil = st.tick + K.rest end
            for _, id in ipairs(Ids(S)) do Let(S, id) end
            return
        end
    end
    if stop or (S.coolUntil and st.tick < S.coolUntil) then return end
    local short = (b.m < K.few or b.m < K.empty * b.cm) and ask > 0.5 and use < K.paid * ask
    if short then
        -- (so much must stop that the rest is paid by what comes in)
        local over = ask - (b.pm + b.pmu + math.min(G.rate or 0, G.naive or 0) * 0.5)
        local list = {}
        for i, j in ipairs(b.jobs) do
            local o = j.kind and Order[j.kind]
            if o and j.builders and j.m > 0 and (j.left or 1) > K.nearly and not (j.kind == 'power' and (st.energyRatio or 1) < 0.4) then
                table.insert(list, { o = o, m = j.m, j = j, i = i })
            end
        end
        table.sort(list, function(x, y)
            if x.o ~= y.o then return x.o < y.o end
            return x.i < y.i
        end)
        for _, it in ipairs(list) do
            if over <= 0 then break end
            over = over - it.m
            local target = tostring(it.j.unit:GetEntityId())
            for _, u in ipairs(it.j.builders) do
                if not Gone(u) and not u:IsPaused() and not u.EcoPaused and not u.ReforgedShed then
                    u:SetPaused(true)
                    u.EcoPaused = true
                    if next(S.held) == nil then S.since = st.tick S.times = S.times + 1 S.calm = 0 end
                    S.held[tostring(u:GetEntityId())] = { u = u, target = target }
                end
            end
        end
    end
    if st.tick - S.said >= 600 then
        S.said = st.tick
        LOG(string.format('FIRST army %d %d:%02d: held %d times, %d s so far; extractors ask %.1f of %.1f asked, %.1f used, store %.0f', st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60),
            S.times, S.secs, mex, ask, use, b.m))
    end
end
