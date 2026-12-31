-- Reforged AI (round 57, 2026-12-31; ours): an answer to their tier-3 aircraft (r57Sky). On for Advanced and Extreme (ai.lua, R40).
--
-- Why. SCMP_009 against LOUD's AI, seed 4631, to 35:00, every loss written: from 24:00 on we lost 131,930 mass, 73% of it to two or
-- three strategic bombers, with 900 mass a second of income, twelve air factories and not one above tier 2. The first rule for it
-- ("their tier-3 aircraft seen: an air factory to tier 3 at once", eco/factories.lua) is never reached since the live calculator
-- says the steps (round 15), and the wing wanted no fighters once their tier-3 ones flew, since ours were tier 1. The wing flew
-- only over home and our extractors, never over the army, which stood and was bombed: 228,000 mass did not end 28,000.
--
-- TechWant: one air factory to tier 3 (by tier 2) when their tier-3 aircraft are known or the income is large.
-- Fighters: tier-3 ones from that factory by what they fly, a few before the first bomber comes.
-- Post: where the wing waits (the army's middle once they have tier-3 aircraft); Over: aircraft by the army are the wing's too.
-- The same on every machine: lists in their own order, plain arithmetic, nothing of the interface is read.

local K = {
    inc = 350, incSeen = 120,       -- the income (mass a second) from which a tier-3 air factory: anyway, and with theirs known
    floor = 5, floorSeen = 8,       -- tier-3 fighters at least: before and after their tier-3 aircraft are known
    fight = 1.3, hit = 0.8,         -- their mass wanted for one of their fighters', of their bombers' and gunships'
    most = 0.12,                    -- of all mass made so far
    armyR = 90, armyMass = 3000,    -- the army: aircraft this near its middle are over it; from this mass on
    moved = 40,                     -- its middle this far from the wing's round: the round goes there
}
local function N(st, k)
    local v = st.L['r57_' .. k]
    if v == nil then return K[k] end
    return v
end

function On(st) return st.L.r57Sky and st.eco and not (st.isle and st.isle.on) and true or false end

local function Known(st) return st.r19 and (st.r19.tech or 0) >= 3 end

function TechWant(st, C, inc, airUp)
    if airUp > 0 or C.airTier[3] > 0 or C.landTier[2] + C.landTier[3] == 0 then return nil end
    local known = Known(st)
    if inc < (known and N(st, 'incSeen') or N(st, 'inc')) then return nil end
    if C.airTier[2] > 0 then return 'air3' end
    if C.airTier[1] > 0 then return 'air2' end
    return nil
end

-- an air factory's turn. true: it ordered one, or it waits; false: the other rules; nil: as before this rule
function Order(st, A, f, S, made)
    if (st.airTech or 0) < 3 then return nil end
    local id = A.Best(st, f, 'fighter')
    if S.r57Tick ~= st.tick then
        S.r57Tick = st.tick
        S.r57N, S.r57Mass = 0, 0
        for _, u in (st.brain:GetListOfUnits(st.cats.fighter, false) or {}) do
            local F = not A.Gone(u) and A.Fact(u:GetUnitId())
            if F and F.tech >= 3 then S.r57N, S.r57Mass = S.r57N + 1, S.r57Mass + F.mass * u:GetFractionComplete() end
        end
        S.fWant = math.min(N(st, 'fight') * S.fight + N(st, 'hit') * S.hit, N(st, 'most') * made)
    end
    local short = S.r57N < (Known(st) and N(st, 'floorSeen') or N(st, 'floor')) or S.r57Mass < S.fWant
    if not short then return false end
    -- (a lower factory makes no fighters against them: 28 interceptors went to 10 in half a minute and killed nothing)
    if not id or A.Fact(id).tech < 3 then return true end
    if not A.Order(st, f, 'fighter') then return false end
    S.r57N, S.r57Mass, S.r57Made = S.r57N + 1, S.r57Mass + A.Fact(id).mass, (S.r57Made or 0) + 1
    return true
end

-- the army's middle and mass, once a step
function Army(st, A)
    local S = st.r57
    if not S then S = {} st.r57 = S end
    if S.tick == st.tick then return S.x, S.z end
    S.tick, S.x, S.z = st.tick, nil, nil
    local x, z, m, n = 0, 0, 0, 0
    for _, u in ((st.cmd and st.cmd.body) or {}) do
        if not A.Gone(u) then
            local ux, uz = A.PosOf(u)
            x, z, m, n = x + ux, z + uz, m + A.Fact(u:GetUnitId()).mass, n + 1
        end
    end
    if n > 0 and m >= N(st, 'armyMass') then S.x, S.z = x / n, z / n end
    return S.x, S.z
end

function Over(st, A, x, z)
    local ax, az = Army(st, A)
    return ax and A.Dist(x, z, ax, az) <= N(st, 'armyR') or false
end

-- where the wing waits, and whether its round has to be given anew
function Post(st, A)
    if not (Known(st) and (st.airTech or 0) >= 3) then return st.x, st.z, false end
    local ax, az = Army(st, A)
    local S = st.r57
    if not ax then ax, az = st.x, st.z end
    if S.px and A.Dist(S.px, S.pz, ax, az) <= N(st, 'moved') then return S.px, S.pz, false end
    S.px, S.pz = ax, az
    return ax, az, true
end
