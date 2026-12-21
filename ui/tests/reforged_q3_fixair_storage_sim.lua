-- TEST ONLY (builder fix-air, 2026-12-21): PR-63 again, "the storages move but how full they look does not match what is
-- stored". The original's eight tier 1 storage scripts call CreateStorageManip(unit, bone, resource, min..., max...) with
-- offsets of 0.3 to 0.8 (one number set for every faction, though the models' UniformScale runs from 0.05 to 0.375): they
-- are WORLD units. The first fix (looks3) made a slider that scaled them by UniformScale, so the bones moved 3 to 20 times
-- too little (UEF energy 0.087 instead of 0.6). For every one of the eight storages the bone's travel from nearly empty to
-- nearly full must be the script's own length (0.96 of it, the stored ratio being 0.02 and 0.98), the middle half way.
-- Run (appended after reforged_q3_kit_sim.lua): fact_tests.ps1 -Test reforged_q3.lua -SimTest reforged_q3_kit_sim.lua,reforged_q3_fixair_storage_sim.lua
local function Pos(u, bone) local p = u:GetPosition(bone) return { p[1], p[2], p[3] } end
local function Dist(a, b)
    local x, y, z = a[1] - b[1], a[2] - b[2], a[3] - b[3]
    return math.sqrt(x * x + y * y + z * z)
end

Q3Tests['fixair storages move by the scripts own world distances'] = function(T)
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 50000)
    brain:GiveStorage('MASS', 10000)
    -- blueprint, bone, resource, the script's own length (min to max offset)
    local specs = {
        { 'ueb1105', 'B01', 'ENERGY', 0.6 }, { 'ueb1106', 'Block', 'MASS', 0.3 },
        { 'uab1105', 'Center_Pod', 'ENERGY', 0.3 }, { 'uab1106', 'B01', 'MASS', 0.41 },
        { 'urb1105', 'Lift', 'ENERGY', 0.8 }, { 'urb1106', 'B01', 'MASS', 0.61 },
        { 'xsb1105', 'B01', 'ENERGY', 0.7 }, { 'xsb1106', 'B01', 'MASS', 0.75 },
    }
    local units = {}
    for i, s in specs do units[i] = T.spawn(s[1], 8 + math.mod(i - 1, 4) * 6, 40 + math.floor((i - 1) / 4) * 8) end
    WaitSeconds(3)
    local function Settle(f)
        for _ = 1, 20 do
            for _, r in { 'ENERGY', 'MASS' } do
                local cap = brain:GetArmyStat('Economy_MaxStorage_' .. (r == 'ENERGY' and 'Energy' or 'Mass'), 0).Value or 0
                brain:TakeResource(r, brain:GetEconomyStored(r))
                brain:GiveResource(r, cap * f)
            end
            WaitTicks(5)
        end
        WaitSeconds(3)
    end
    local at = {}
    for _, f in { 0.02, 0.5, 0.98 } do
        Settle(f)
        at[f] = {}
        for i, s in specs do at[f][i] = Pos(units[i], s[2]) end
        T.note(string.format('stored ratio energy %.2f mass %.2f', brain:GetEconomyStoredRatio('ENERGY'), brain:GetEconomyStoredRatio('MASS')))
        T.check(string.format('stored ratio %.2f reached for energy and mass', f),
            math.abs(brain:GetEconomyStoredRatio('ENERGY') - f) < 0.03 and math.abs(brain:GetEconomyStoredRatio('MASS') - f) < 0.03, true)
    end
    for i, s in specs do
        local lo, mid, hi = at[0.02][i], at[0.5][i], at[0.98][i]
        local total, half = Dist(lo, hi), Dist(lo, mid)
        T.note(string.format('%s %s %s: empty->full %.3f (script %.2f, 96 percent of it %.3f), half way %.3f', s[1], s[2], s[3], total, s[4], s[4] * 0.96, half))
        T.check(s[1] .. ' ' .. s[2] .. ' travels the script\'s own distance', math.abs(total - s[4] * 0.96) < 0.1 * s[4], true)
        T.check(s[1] .. ' ' .. s[2] .. ' at 50 percent is half way', math.abs(half - total * 0.5) < 0.1 * s[4], true)
    end
    T.clear(units)
end
