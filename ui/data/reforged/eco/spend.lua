-- Reforged AI economy (round 42, 2026-12-31; ours): the first minutes' mass is spent, not stored (r42Spend). Off by default.
--
-- Why. Against M28AI, seven games on four maps: from 3:00 to 7:00 our mass store stood 45 to 92 % full, its 18 to 40 %. SCMP_015 at 5:29: 25 of 34
-- engineers gathering wreckage into a store nine tenths full, 9 building, 8 land units out; M28AI 31 units, 10 factories and 21
-- extractors against 7 and 13. A spare hand helps a factory only when the store is rich (eco/grow.lua Rich: thousands of mass), and
-- the first store holds 650.
--
-- The rule, to 10:00. The store over `on`, the energy there: spare hands, and those gathering near home, help the factories at work,
-- and more factories are asked for; until the store is under `off`.

local K = { from = 1500, till = 6000, on = 0.6, off = 0.3, energy = 0.25, more = 0.12, most = 4, cap = 16, home = 110, pull = 2, say = 600,
    hands = 1,           -- 0: factories only, nobody sent to help
    least = 0.45 }       -- the store for a factory more
local function N(st, k)
    local v = st.L and st.L['r42_' .. k]
    if v == nil then return K[k] end
    return v
end

local function State(st)
    local S = st.r42
    if not S then
        S = { on = false, tick = -1, ticks = 0, hands = 0, called = 0, fac = 0, said = 0, pulled = 0 }
        st.r42 = S
    end
    return S
end

-- is there mass lying about to be spent?
function On(st)
    if not (st.L and st.L.r42Spend) then return false end
    local S = State(st)
    if S.tick == st.tick then return S.on end
    local before = S.tick
    S.tick, S.pulled = st.tick, 0
    local m, e = st.massRatio or 0, st.energyRatio or 0
    if st.tick < N(st, 'from') or st.tick > N(st, 'till') or e < N(st, 'energy') * 0.6 then
        S.on = false
    elseif S.on then
        S.on = m >= N(st, 'off')
    else
        S.on = m >= N(st, 'on') and e >= N(st, 'energy')
    end
    if S.on and before >= 0 then S.ticks = S.ticks + math.min(20, st.tick - before) end
    if st.tick - S.said >= N(st, 'say') and st.tick <= N(st, 'till') + 600 then
        S.said = st.tick
        LOG(string.format('Reforged r42 army %d: %d:%02d: spending %d s so far, now %s (store %.0f%%, energy %.0f%%); hands to factories %d, called off the wreckage %d, factories asked for beyond the income %d',
            st.index, math.floor(st.tick / 600), math.floor(math.mod(st.tick, 600) / 10), math.floor(S.ticks / 10), tostring(S.on), m * 100, e * 100, S.hands, S.called, S.fac))
    end
    return S.on
end

-- (the hands' half of the rule)
function Hands(st) return N(st, 'hands') > 0 and On(st) end

function Sent(st) State(st).hands = State(st).hands + 1 end

-- a gatherer near home called to the factories, few at a time
function Call(st, x, z)
    if not Hands(st) then return false end
    local S = State(st)
    if S.pulled >= N(st, 'pull') or VDist2(x, z, st.x, st.z) > N(st, 'home') then return false end
    S.pulled, S.called = S.pulled + 1, S.called + 1
    return true
end

-- factories beyond what the income keeps busy
function Factories(st, n)
    local m = st.massRatio or 0
    if not On(st) or m < N(st, 'least') then return n end
    local add = math.min(N(st, 'most'), 1 + math.floor((m - N(st, 'least')) / N(st, 'more')))
    local S = State(st)
    local want = math.max(n, math.min(N(st, 'cap'), n + add))
    S.fac = math.max(S.fac, want - n)
    return want
end
