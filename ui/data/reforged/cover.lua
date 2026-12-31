-- Reforged AI (round 28, 2026-12-30; ours): tier-2 mobile flak that marches with the army, and enough of it before their tier-2
-- aircraft fly (r28Cover). Off by default.
--
-- Why. SCMP_009 against M28AI, four seeds to 15:00, measured in our logs: of 8,676 mass lost a game 3,075 fell to aircraft, nearly all
-- to tier-2 gunships after 12:00; two thirds of the tanks lost had nothing of ours in reach that could answer the killer. Its aircraft
-- went from 270 to 1,205 mass within a minute; ours was sized by what had been seen (250 to 600 mass, mostly tier 1, which kills no
-- gunship), and the body (command.lua Army) takes only units that hit the ground: no anti-air ever went with it.
--
-- Want(st): the flak wanted, in mass: a share of the land army's from `from` on, more once their tier-2 aircraft are known.
-- Step(st, A): `body` of all anti-air of the right tier goes with the body, each on its place round the body's centre, a little on the
-- home side; the rest is R19Posts' (home and the outer extractors). No body, or one under `least`: they are given back.
-- The same on every machine: units in the brain's own order, nothing of the interface is read.

local K = {
    from = 5400,                -- from 9:00
    share = 0.15, share2 = 0.25,    -- of the land army's mass without its anti-air: before and after their tier-2 aircraft are known
    floor = 320, top = 4000,    -- mass, least and most
    body = 0.6,                 -- of the anti-air with the army
    least = 500,                -- the body's mass from which it gets an escort
    back = 6, ring = 9,         -- their places: so far towards home from the centre, so far round that
    off = 8, every = 20,        -- further than this from its place: told again, at most every so many ticks
    say = 600,
}
local function N(st, k)
    local v = st.L and st.L['r28_' .. k]
    if v == nil then return K[k] end
    return v
end

local function State(st)
    local S = st.r28
    if not S then
        S = { units = {}, said = 0, at = 0, made = 0, told = 0 }
        st.r28 = S
    end
    return S
end

function On(st)
    return (st.L.r28Cover and not (st.r15m and st.r15m.small) and not (st.isle and st.isle.on)) and true or false
end

function Want(st, armyMass, tier)
    if st.tick < N(st, 'from') then return 0 end
    local share = N(st, tier >= 2 and 'share2' or 'share')
    if share <= 0 then return 0 end
    return math.min(N(st, 'top'), math.max(N(st, 'floor'), share * armyMass))
end

function Made(st) local S = State(st) S.made = S.made + 1 end

-- (how many of the anti-air stay at home before R19Posts sends any out)
function Home(n) return math.max(1, math.floor(n / 5)) end

local function Release(S)
    for _, u in S.units do u.R28Cover, u.ReforgedGuard, u.R28Told = nil, nil, nil end
    S.units = {}
end

function Step(st, A, tier)
    local S = State(st)
    local kept = {}
    for _, u in S.units do if not A.Gone(u) then table.insert(kept, u) end end
    S.units = kept
    local bx, bz, bm, bn = 0, 0, 0, 0
    for _, u in ((st.cmd and st.cmd.body) or {}) do
        if not A.Gone(u) then
            local x, z = A.PosOf(u)
            bx, bz, bn = bx + x, bz + z, bn + 1
            bm = bm + A.Fact(u:GetUnitId()).mass
        end
    end
    if bn == 0 or bm < N(st, 'least') then
        if S.units[1] then
            local back = S.units
            Release(S)
            IssueClearCommands(back)
            IssueMove(back, A.Ground(st.gx, st.gz))
        end
    else
        bx, bz = bx / bn, bz / bn
        -- (who: the anti-air of the right tier, those with the body already first, then the nearest)
        local n, free = 0, {}
        for _, u in (st.brain:GetListOfUnits(st.cats.mobileAA, false) or {}) do
            if not A.Gone(u) and u:GetFractionComplete() == 1 and not u.R15Duel and A.Fact(u:GetUnitId()).tech >= tier then
                n = n + 1
                if not (u.R28Cover or u.R19Post or u.ReforgedGuard) then table.insert(free, u) end
            end
        end
        local want = math.floor(n * N(st, 'body') + 0.5)
        local have = table.getn(S.units)
        while have < want and free[1] do
            local b, bd
            for i, u in ipairs(free) do
                local x, z = A.PosOf(u)
                local d = A.Dist(x, z, bx, bz)
                if not bd or d < bd then b, bd = i, d end
            end
            local u = free[b]
            table.remove(free, b)
            u.R28Cover, u.ReforgedGuard = true, 'r28'   -- (ReforgedGuard: no other rule of ours moves it)
            table.insert(S.units, u)
            have = have + 1
        end
        -- (each to its place)
        local hx, hz = st.x - bx, st.z - bz
        local hd = math.max(1, math.sqrt(hx * hx + hz * hz))
        local cx, cz = bx + hx / hd * N(st, 'back'), bz + hz / hd * N(st, 'back')
        for i, u in ipairs(S.units) do
            local px, pz = cx, cz
            if have > 1 then
                local a = (i - 1) * 2 * math.pi / have
                px, pz = cx + math.cos(a) * N(st, 'ring'), cz + math.sin(a) * N(st, 'ring')
            end
            local x, z = A.PosOf(u)
            local t = u.R28Told
            if A.Dist(x, z, px, pz) > N(st, 'off') and (not t or (st.tick - t.tick >= N(st, 'every') and (A.Dist(t.x, t.z, px, pz) > 4 or st.tick - t.tick >= 100))) then
                u.R28Told = { x = px, z = pz, tick = st.tick }
                IssueClearCommands({ u })
                IssueMove({ u }, A.Ground(px, pz))
                S.told = S.told + 1
            end
        end
    end
    if st.tick - S.said >= N(st, 'say') then
        S.said = st.tick
        local near = 0
        for _, u in S.units do
            local x, z = A.PosOf(u)
            if bn > 0 and A.Dist(x, z, bx, bz) <= 25 then near = near + 1 end
        end
        LOG(string.format('Reforged cover army %d: %d:%02d: %d with the body (%d near it; body %d units, %.0f mass), flak ordered %d, moves %d',
            st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), table.getn(S.units), near, bn, bm, S.made, S.told))
        S.told = 0
    end
end
