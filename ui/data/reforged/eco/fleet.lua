-- Reforged AI economy (round 41, 2026-12-31; ours): what the shipyards build (r41Fleet). Off by default.
--
-- Why. The rule before (ai.lua, bpNavy with r11Navy) made submarines only, until a destroyer of theirs was seen, and no yard ever went
-- up a tier. M28AI on SCMP_009: four to six yards from 5:30 on, tier 2 from 11:00, twenty ships by 15:00.
--
-- The rule. A budget: a share of all the mass made, more while they have ships near and ours weigh less. Tier 1: two frigates to a
-- submarine. A yard to tier 2 once the first ships are out and the income carries it; then destroyers, a cruiser to every three.
--
-- The same on every machine: counts and sums over the brain's own lists.

local K = {
    share = 0.12, shareWar = 0.25, floor = 1800, near = 320,
    upFrom = 4800, upIncome = 45, upShips = 4, up2Income = 110,
    subs = 3,                    -- every so many-th small ship a submarine
    cruiser = 4,                 -- every so many-th large ship a cruiser
    say = 600,
}
local function N(st, k)
    local v = st.L and st.L['r41f_' .. k]
    if v == nil then return K[k] end
    return v
end

local function State(st)
    local S = st.r41f
    if not S then
        S = { spent = 0, n = {}, small = 0, large = 0, ups = 0, said = 0, theirs = 0, ours = 0, tick = -1, most = 0 }
        st.r41f = S
    end
    return S
end

local function Look(st, A, S)
    if S.tick == st.tick then return end
    S.tick = st.tick
    local theirs = 0
    if st.cmd and st.cmd.T then
        local T = st.cmd.T
        for _, id in T.order do
            local m = T.mem[id]
            if m.naval and m.mobile and st.tick - m.tick <= 1800 and VDist2(m.x, m.z, st.x, st.z) <= N(st, 'near') then
                theirs = theirs + ((m.stats and m.stats.mass) or 300)
            end
        end
    end
    local ours, count = 0, 0
    for _, u in (st.brain:GetListOfUnits(st.cats.navy, false) or {}) do
        if not A.Gone(u) then
            ours = ours + (A.Fact(u:GetUnitId()).mass or 0) * u:GetFractionComplete()
            count = count + 1
        end
    end
    S.theirs, S.ours, S.count = theirs, ours, count
    local made = A.AirSee(st).made or 0
    S.budget = math.max(N(st, 'floor'), N(st, theirs > ours and 'shareWar' or 'share') * made)
end

local function Say(st, S)
    if st.tick - S.said < N(st, 'say') then return end
    S.said = st.tick
    local parts = {}
    for _, k in { 'frigate', 'sub', 'destroyer', 'cruiser' } do table.insert(parts, k .. ' ' .. (S.n[k] or 0)) end
    LOG(string.format('Reforged fleet army %d: %d:%02d: ordered %s; %.0f mass of %.0f; standing %d ships, %.0f mass; theirs near %.0f; yards gone up %d', st.index,
        math.floor(st.tick / 600), math.floor(math.mod(st.tick, 600) / 10), table.concat(parts, ', '), S.spent, S.budget or 0, S.count or 0, S.ours, S.theirs, S.ups))
end

local function Make(st, A, S, f, kind)
    local id
    for _, c in (A.Choices(st, f, kind) or {}) do
        if (A.Fact(c).tech or 1) <= 2 then id = c break end
    end
    if not id then return false end
    IssueBuildFactory({ f }, id, 1)
    local m = A.Fact(id).mass or 0
    S.spent, S.n[kind] = S.spent + m, (S.n[kind] or 0) + 1
    st.spent.army = (st.spent.army or 0) + m
    st.navyOrders = (st.navyOrders or 0) + 1
    return true
end

-- ai.lua, a shipyard with nothing to do
function Order(st, A, f, inc)
    local S = State(st)
    Look(st, A, S)
    Say(st, S)
    st.navyWant = 30
    local fact = A.Fact(f:GetUnitId())
    local tech = fact.tech or 1
    -- up a tier: the first once ships are out, the others from a larger income on
    if tech == 1 and fact.up and f:CanBuild(fact.up) and st.tick >= N(st, 'upFrom') and (st.energyRatio or 0) > 0.3 then
        local top, going = 0, false
        for _, o in (st.factories or {}) do
            if not A.Gone(o) and EntityCategoryContains(categories.NAVAL, o) then
                if o:IsUnitState('Upgrading') then going = true end
                if (A.Fact(o:GetUnitId()).tech or 1) >= 2 then top = top + 1 end
            end
        end
        if not going and (S.small or 0) >= N(st, 'upShips') and inc >= N(st, top > 0 and 'up2Income' or 'upIncome') then
            IssueUpgrade({ f }, fact.up)
            S.ups = S.ups + 1
            LOG(string.format('Reforged fleet army %d: %d:%02d: a yard goes up, %s, income %.0f', st.index, math.floor(st.tick / 600),
                math.floor(math.mod(st.tick, 600) / 10), tostring(fact.up), inc))
            return true
        end
    end
    if S.spent >= S.budget or (st.massRatio or 0) < 0.02 and S.theirs <= S.ours then return true end
    if tech >= 2 then
        S.large = S.large + 1
        local first, second = 'destroyer', 'cruiser'
        if math.mod(S.large, N(st, 'cruiser')) == 0 then first, second = second, first end
        if Make(st, A, S, f, first) or Make(st, A, S, f, second) then return true end
    end
    S.small = S.small + 1
    local first, second = 'frigate', 'sub'
    if math.mod(S.small, N(st, 'subs')) == 0 then first, second = second, first end
    return Make(st, A, S, f, first) or Make(st, A, S, f, second) or true
end
