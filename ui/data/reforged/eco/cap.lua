-- Reforged AI, the economy: room under the unit limit (ours, round 22, 2026-12-29; the level flag r22Cap). Written for this
-- project; nothing of it comes from another AI.
--
-- SCMP_009 at a limit of 250 (faf_c250, xc0_c250): from 12:00 to 40:00 both armies stood at the limit with a full store. One held
-- 78 tier-1 engineers, 20 to 46 tier-1 generators, 12 land scouts and 44 tier-1 tanks, 15 factories idle, the energy at nothing
-- because no larger generator had a place, 9,400 mass lost to the full store by 16:00; the army 2,747 at 13:00 and 1,720 at 16:00.
--
-- So, once a step of K.every ticks:
--   from K.near of the limit   engineers and scouts by their share of the limit; no storage from K.tight on
--   at the limit (K.full)      the spare tier-1 engineers and land scouts are let go, K.batch a step, by the self-destruct every
--                              player has. (First they were taken back into the store by an engineer at home: 84 orders in 19
--                              minutes and the share of 30 reached 18 minutes after the limit, xcr_009b: the marked ones got
--                              other orders on the way. The store is full then, their 52 mass is nothing.)
--                              The generators of the lower tier go once the higher one carries the base (eco/power.lua's own
--                              job, which waited behind everything else); no more tier-1 fighting aircraft
--   K.keep of the limit stays free of units while a generator or an experimental waits for its place.
-- Nothing of it below K.near; at the usual limit of 1,000 the engineers' and scouts' shares are over what is ever wanted.
-- Lists in entity-id order.

K = {
    every = 20, near = 0.6, tight = 0.85, full = 0.94,
    eng = 0.16, engTight = 0.12, engLeast = 24,     -- engineers, of the limit; the second from K.tight on
    scouts = 0.024, scoutLeast = 4,
    batch = 2, fresh = 100,         -- so many let go in a step; a scout no younger than that
    keep = 0.985, keepLow = 0.25,   -- units wait over the first while the energy store is under the second
    facs = 2,                       -- land factories above tier 1, for the end of the tier-1 aircraft
}

local function Gone(u) return (not u) or u.Dead or u:BeenDestroyed() end
local function Id(u) return tonumber(u:GetEntityId()) or 0 end
local function Clock(t) return string.format('%d:%02d', math.floor(t / 600), math.mod(math.floor(t / 10), 60)) end

local function State(st)
    local S = st.r22cap
    if not S then
        S = { tick = -999, fill = 0, cap = 0, said = 0, gone = 0, goneMass = 0, scouts = 0, held = 0 }
        st.r22cap = S
    end
    return S
end

local function On(st) return st and st.L and st.L.r22Cap end

-- how full, looked at once a second
function Fill(st)
    local S = State(st)
    if st.tick - S.tick >= 10 or st.tick < S.tick then
        S.tick = st.tick
        S.cap = GetArmyUnitCap(st.index) or 0
        S.fill = S.cap > 0 and (GetArmyUnitCostTotal(st.index) or 0) / S.cap or 0
    end
    return S.fill, S.cap
end

-- the engineers the limit has room for (nil: no word from here)
function Engineers(st)
    if not On(st) then return nil end
    local fill, cap = Fill(st)
    if fill < K.near then return nil end
    return math.max(K.engLeast, math.floor((fill >= K.tight and K.engTight or K.eng) * cap))
end

function Scouts(st, want)
    if not On(st) then return want end
    local _, cap = Fill(st)
    return math.min(want, math.max(K.scoutLeast, math.floor(K.scouts * cap)))
end

function Storage(st)
    return not (On(st) and Fill(st) >= K.tight)
end

-- a unit may be begun (false: the last places are a generator's or an experimental's)
function MayUnit(st)
    if not On(st) then return true end
    local S = State(st)
    if Fill(st) >= K.keep and (st.energyRatio or 1) < K.keepLow then
        S.held = S.held + 1
        return false
    end
    return true
end

-- at the limit a tier-1 air factory makes no more fighting aircraft once two land factories above tier 1 stand (39 tier-1
-- aircraft held a sixth of 250 places from 30:00 on, 16 tier-3 land factories idle, xc4_c250r)
function NoOldAir(st, tech)
    if tech >= 2 or not On(st) or Fill(st) < K.full then return false end
    local c = categories
    return (st.brain:GetCurrentUnits(c.STRUCTURE * c.FACTORY * c.LAND * (c.TECH2 + c.TECH3)) or 0) >= K.facs
end

-- the lower generators go before other work at the limit (eco/power.lua's old job)
function Full(st) return On(st) and Fill(st) >= K.full or false end

-- the spare ones: tier-1 engineers over the share (the idle, then the nearest home; none that builds), and land scouts over
-- theirs, one of each kind a step while both are too many
local function LetGo(st, S)
    if S.fill < K.full then return end
    local list = {}
    local scouts = st.brain:GetListOfUnits(st.cats.landScout, false) or {}
    local function by(a, b)
        if a.busy ~= b.busy then return a.busy < b.busy end
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end
    local function Row(u, busy)
        local x, _, z = u:GetPositionXYZ()
        return { u = u, busy = busy, d = VDist2(x, z, st.x, st.z), id = Id(u) }
    end
    local ns, sc = 0, {}
    for _, u in scouts do
        -- (not the siege group's own, eco/siege.lua, which it would make anew: 93 let go in five minutes, xcc_c250_009b; a new
        -- one has its name from there a moment after it stands)
        if not Gone(u) and not u.R15Duel and u:GetFractionComplete() >= 1 then
            u.R22At = u.R22At or st.tick
            if st.tick - u.R22At >= K.fresh then
                ns = ns + 1
                table.insert(sc, Row(u, 0))
            end
        end
    end
    if ns > Scouts(st, 999) then
        table.sort(sc, by)
        table.insert(list, sc[1].u)
        S.scouts = S.scouts + 1
    end
    local n, en = 0, {}
    for _, e in (st.engineers or {}) do
        if not Gone(e) and e:GetFractionComplete() >= 1 then
            n = n + 1
            -- (nor the commander's helpers, r22Mend, commander.lua Crew: it would take another in his place)
            if EntityCategoryContains(categories.TECH1, e) and not (e.EcoJob and e.EcoJob.acu) and not e:IsUnitState('Building') and not e:IsUnitState('Repairing') then
                table.insert(en, Row(e, e:IsIdleState() and 0 or 1))
            end
        end
    end
    local over = n - (Engineers(st) or n)
    if over > 0 and en[1] then
        table.sort(en, by)
        for i = 1, math.min(over, K.batch - table.getn(list), table.getn(en)) do table.insert(list, en[i].u) end
    end
    for _, u in ipairs(list) do
        S.gone = S.gone + 1
        S.goneMass = S.goneMass + (((u:GetBlueprint() or {}).Economy or {}).BuildCostMass or 0)
        u:Kill()
    end
end

-- what was let go is no loss in a fight (campaign.lua's books)
function LetGoMass(st) return st.r22cap and st.r22cap.goneMass or 0 end

function Step(st, A)
    if not On(st) then return end
    local S = State(st)
    if st.tick - (S.stepTick or -999) < K.every then return end
    S.stepTick = st.tick
    local fill, cap = Fill(st)
    LetGo(st, S)
    if fill >= K.near and st.tick - S.said >= 600 then
        S.said = st.tick
        LOG(string.format('Reforged r22 army %d: %s unit limit %.0f%% of %d: engineers %d (room for %s), let go %d (%d of them scouts, %.0f mass), units held for a building %d times',
            st.index, Clock(st.tick), 100 * fill, cap, table.getn(st.engineers or {}), tostring(Engineers(st)), S.gone, S.scouts, S.goneMass, S.held))
        S.held = 0
    end
end
