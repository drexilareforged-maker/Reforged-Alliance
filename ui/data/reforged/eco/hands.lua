-- Reforged AI economy (round 29, 2026-12-30; ours): engineers first (r29Hands). On for Advanced and Extreme since ui-110 (ai.lua R35).
--
-- Why. Against M28AI on three large maps, 16 games, measured in our logs: level at 4:00 (14 engineers each, 11 extractors each). At
-- 8:00 42 of our engineers stood to its 60 (SCMP_009) and 31 to 83 (SCMP_015), 1,329 mass taken from wrecks and rocks to 3,685, and
-- 2,386 to 7,307. From 4:00 to 7:00 four tenths of our mass went into the first tier-2 factory and into tier-2 extractors; the other
-- had none of either before 7:00. An engineer is 52 mass and brings about 0.7 a second while there is something to take.
--
-- The rule. While fewer engineers stand than there is work for (free points, mass lying on our side), no factory and no extractor
-- goes up a tier, the factories make engineers first, and a larger part of them gathers. It ends when the hands are there, at the
-- latest at `to`; at once with a full store, or when the enemy stands at home.
--
-- The same on every machine: no table is walked in an order of its own, nothing of the interface is read.

local K = {
    from = 1800, to = 4800,     -- 3:00 to 8:00
    base = 8, own = 0.35, open = 0.7,   -- engineers wanted: these, with each of our extractors, with each free point
    per = 160, rec = 34,        -- one more for so much mass lying in reach, and so many for it at most
    most = 64,
    way = 260,                  -- in reach: this far from our start at most
    enough = 0.85,              -- the hold ends with this part of them
    store = 0.6,                -- and with the mass store so full
    share = 0.4, shareMin = 500,  -- the part of the engineers that gathers, while so much lies there
    threat = 0.6,               -- the enemy at home
}
local function N(st, k)
    local v = st.L and st.L['r29_' .. k]
    if v == nil then return K[k] end
    return v
end

local function D(x, z, x2, z2) return math.sqrt((x - x2) * (x - x2) + (z - z2) * (z - z2)) end

local function State(st)
    local H = st.eco.hands
    if not H then
        H = { tick = -1000, open = 0, own = 0, mass = 0, want = 0, up = 0, tech = 0 }
        st.eco.hands = H
    end
    return H
end

-- is a zone one we may work in: nearer us than any enemy start, no enemy seen there, nobody ran from it lately
local function Safe(st, z)
    if z.pathable == false or z.ownership == 'theirs' or z.enemyCombat or (z.danger or 0) > 80 then return false end
    if z.lastRunTick and st.tick - z.lastRunTick < 300 then return false end
    local d = D(z.x, z.z, st.x, st.z)
    if d > N(st, 'way') then return false end
    for _, e in ipairs(st.enemies or {}) do
        if e.x and D(z.x, z.z, e.x, e.z) < d then return false end
    end
    return true
end

function On(st)
    if not st.L.r29Hands or not st.eco or st.tick < N(st, 'from') or st.tick > N(st, 'to') then return false end
    if st.isle and st.isle.on then return false end
    return not (st.r15m and st.r15m.small) or st.L.r29_small == true
end

-- the work there is, counted anew every five seconds
local function Look(st)
    local H = State(st)
    if st.tick - H.tick < 50 then return H end
    H.tick = st.tick
    local open, own, mass = 0, 0, 0
    for _, z in ipairs(st.eco.zones or {}) do
        own = own + (z.ourMex or 0)
        if Safe(st, z) then
            open = open + table.getn(z.empty or {})
            mass = mass + (z.reclaimMass or 0)
        end
    end
    H.open, H.own, H.mass = open, own, mass
    H.want = math.min(N(st, 'most'), N(st, 'base') + N(st, 'own') * own + N(st, 'open') * open + math.min(N(st, 'rec'), mass / N(st, 'per')))
    return H
end

-- the engineers wanted (eco/grow.lua EngineersWant's least)
function Want(st)
    if not On(st) then return 0 end
    return Look(st).want
end

function Threat29(st) return import('/moho64ui/reforged/eco/grow.lua').Threat(st) or 0 end

-- does this step up wait for the hands? (eco/grow.lua MayStart)
function Hold(st, cls, threat)
    if not On(st) or (cls ~= 'up' and cls ~= 'tech') then return false end
    if (st.massRatio or 0) >= N(st, 'store') or (threat or 0) >= N(st, 'threat') then return false end
    local H = Look(st)
    local n = st.eco.live and st.eco.live.engAll or 99
    if n >= N(st, 'enough') * H.want then return false end
    H[cls] = H[cls] + 1
    return true
end

-- does an engineer come before the units at this factory's turn? (eco/factories.lua R18Want) Measured 2026-12-30, SCMP_009 at 5:00 to
-- 6:00: 57 engineers wanted, 25 there, 29 extractor jobs without a hand, the mass store half full, and all five factories
-- made tanks: the units' account was owed, and then every turn is theirs. While the hands are missing a part of the land
-- factories (turn, r29_turn) makes engineers all the same. making: engineers under way now; lands: the land factories standing
function Turn(st, n, making, lands)
    local part = st.L.r29_turn
    if not part or not On(st) or Threat29(st) >= N(st, 'threat') then return false end
    if n >= N(st, 'enough') * Look(st).want then return false end
    return making < math.ceil(part * lands - 0.01)
end

-- (round 31, r31Early; off) energy ahead in the opening. Measured 2026-12-30 against M28AI, 24 games: from 2:30 to 3:30 our mass store
-- stood 56 to 62% full (its 20 to 35%), with 1.9 generators at 2:30 and 2.6 at 3:00 (its 4.5 and 6.0); extractors and engineers were
-- level to 4:00, and from 4:30 on it made more of both. While the mass lies unused the generators follow this line, energy a second
local Line31 = { { 700, 30 }, { 1200, 125 }, { 1500, 170 }, { 1800, 205 }, { 2400, 235 }, { 3000, 290 } }
function EnergyEarly(st)
    local t = st.tick or 0
    if not st.L.r31Early or t < 700 or t > 3000 or (st.massRatio or 0) < (st.L.r31_store or 0.3) then return 0 end
    if st.isle and st.isle.on then return 0 end
    -- (round 34: r31_lead ticks ahead. The line is energy MADE, and it was held against made and coming: what it ordered stood
    -- half a minute late, +150 against +148 at 3:00 without the rule)
    t = math.min(3000, t + (st.L.r31_lead or 0))
    for i = 2, table.getn(Line31) do
        local a, b = Line31[i - 1], Line31[i]
        if t <= b[1] then return (a[2] + (b[2] - a[2]) * (t - a[1]) / (b[1] - a[1])) * (st.L.r31_part or 1) end
    end
    return 0
end

-- the gatherers wanted of n engineers (eco/board.lua's floor)
function Floor(st, n)
    if not On(st) or n < 8 then return 0 end
    local H = Look(st)
    if H.mass < N(st, 'shareMin') then return 0 end
    return math.min(math.ceil(n * N(st, 'share')), math.ceil(H.mass / N(st, 'per')))
end

function Status(st)
    local H = st.eco and st.eco.hands
    if not H then return '' end
    return string.format('; hands wanted %.0f (ours %d, free points %d, mass in reach %.0f), steps held: extractors %d, factories %d', H.want, H.own, H.open, H.mass, H.up, H.tech)
end
