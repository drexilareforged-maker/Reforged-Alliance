-- Reforged AI economy (round 19, 2026-12-28; the level flag r19Parity): as many units as the neighbour shows.
--
-- The units' share grew by the clock: from 4:00, whole at 10:00 (grow.lua, UnitFloor). M28 on SCMP_007 had 45 land units
-- at 6:00 and 96 at 8:00; ours had 4 and 2, with a tier-2 factory and a tier-2 extractor begun, and the game was over at
-- 10:14 (A0M2). So: what is known of their land army (campaign.lua's Know: seen, and the roster less what we destroyed)
-- against ours says how far we are behind; the share, its ramp and the order of things follow that, not the clock. Who
-- meets nobody builds his economy as before. Fair: only what our side saw.

K = {
    from = 1200,       -- ticks
    pad = 1.15,        -- their army known, times this, is what we want
    least = 220,       -- known mass under this is no army
    near = 380, far = 800, farWeight = 0.45,   -- their start this near counts whole, this far that much
    share = 0.42,      -- the share this much higher when we are wholly behind
    most = 0.75,
    hold = 0.45,       -- behind by this much: no first tier-2 factory step, no extractor upgrade ...
    holdUntil = 5400,  -- ... until 9:00
}

local function Gone(u) return (not u) or u.Dead or u:BeenDestroyed() end

-- 0: level or better; 1: they have twice what we have, or more
function Behind(st)
    local S = st.eco.parity
    if not S then
        S = { tick = -100, v = 0, said = 0 }
        st.eco.parity = S
    end
    if st.tick - S.tick < 20 then return S.v end
    S.tick = st.tick
    local P = st.cmd and st.cmd.push
    local k = P and P.know
    if not k or st.tick < K.from then S.v = 0 return 0 end
    local theirs = math.max(k.seen or 0, k.roster or 0)
    local ours = 0
    for _, u in (st.brain:GetListOfUnits(st.cats.landArmy, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() >= 1 then
            local bp = u:GetBlueprint()
            ours = ours + ((bp.Economy or {}).BuildCostMass or 0) * u:GetHealth() / math.max(1, u:GetMaxHealth())
        end
    end
    local v = 0
    if theirs >= K.least then v = math.max(0, math.min(1, (theirs * K.pad - ours) / math.max(300, ours))) end
    if not S.w then
        local best
        for _, e in (st.enemies or {}) do
            local d = e.x and VDist2(e.x, e.z, st.x, st.z)
            if d and (not best or d < best) then best = d end
        end
        local f = best and math.max(0, math.min(1, (best - K.near) / (K.far - K.near))) or 1
        S.w = 1 - f * (1 - K.farWeight)
    end
    v = v * S.w
    -- (quickly up, slowly down)
    S.v = (v > S.v) and v or (S.v * 0.93 + v * 0.07)
    S.theirs, S.ours = theirs, ours
    if st.tick - S.said >= 600 then
        S.said = st.tick
        LOG(string.format('PARITY army %d %d:%02d: theirs known %.0f (seen %.0f, roster %.0f), ours %.0f: behind %.2f', st.index, math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60),
            theirs, k.seen or 0, k.roster or 0, ours, S.v))
    end
    return S.v
end

function Share(st, share)
    return math.max(share, math.min(K.most, share + K.share * Behind(st)))
end

function Hold(st)
    return st.tick < K.holdUntil and Behind(st) >= K.hold
end
