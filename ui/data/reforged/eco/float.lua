-- Reforged AI economy (round 61, 2026-12-31; ours): no factory waits while mass lies unused (r61Float). Off by default.
--
-- Why. Against M28AI, 12 games on six maps from both seats: level at 5:00 (12 extractors to 13, 24 engineers to 24). From 5:00 to 8:00 a
-- factory of ours made 3.2, 3.0, 2.1 and 2.0 units a minute, one of its 4.0, 3.9, 3.1 and 2.8, with our mass store 41 to 58 % full and its
-- 27 to 35 %; 6 land units stood to its 20 at 6:00. The units' account was in debt, so factories stood idle beside the mass
-- (grow.lua MayUnit lets units through only over 70 %), and to 6:00 only one factory at a time was the army's.
--
-- The rule, 3:00 to 10:00. With the store over `store` and the energy there: every `every`th turn of a land factory is a unit's once
-- `hands` engineers stand, whatever the clock's share says, and a unit is not refused for the account's sake.

local K = { from = 1800, till = 6000, store = 0.35, energy = 0.25, hands = 12, every = 2, say = 600 }
local function N(st, k)
    local v = st.L and st.L['r61_' .. k]
    if v == nil then return K[k] end
    return v
end

local function State(st)
    local S = st.r61
    if not S then
        S = { turns = 0, passed = 0, said = 0 }
        st.r61 = S
    end
    return S
end

function On(st)
    if not (st.L and st.L.r61Float) or st.tick < N(st, 'from') or st.tick > N(st, 'till') then return false end
    if st.isle and st.isle.air then return false end
    local S = State(st)
    if st.tick - S.said >= N(st, 'say') then
        S.said = st.tick
        LOG(string.format('Reforged r61 army %d: %d:%02d: factory turns given to units %d, units let through past the account %d (store %.0f%%, energy %.0f%%)',
            st.index, math.floor(st.tick / 600), math.floor(math.mod(st.tick, 600) / 10), S.turns, S.passed, 100 * (st.massRatio or 0), 100 * (st.energyRatio or 0)))
    end
    return (st.massRatio or 0) >= N(st, 'store') and (st.energyRatio or 0) >= N(st, 'energy')
end

-- is this turn of the factory a unit's? n: the engineers standing and under way (eco/factories.lua R18Want)
function Turn(st, factory, n)
    if not On(st) or n < N(st, 'hands') then return false end
    factory.R61Turn = (factory.R61Turn or 0) + 1
    if math.mod(factory.R61Turn, N(st, 'every')) ~= 0 then return false end
    State(st).turns = State(st).turns + 1
    return true
end

-- may a unit be begun though the units' account is in debt? (eco/grow.lua MayUnit)
function May(st)
    if not On(st) then return false end
    State(st).passed = State(st).passed + 1
    return true
end
