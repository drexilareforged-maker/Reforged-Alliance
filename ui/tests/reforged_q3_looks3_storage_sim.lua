-- TEST ONLY (builder looks3, 2026-12-19): PR-63, the T1 storages do not look fuller as they fill. The game's scripts call
-- CreateStorageManip(unit, bone, resource, minX,minY,minZ, maxX,maxY,maxZ), which our engine had as an empty stub; the
-- fix (data/fixes-stock/hook/lua/simInit.lua, both modes) moves the bone from the minimum (empty) to the maximum (full)
-- with the army's stored ratio. Appended after reforged_q3_kit_sim.lua. For three storages (UEF energy, Aeon energy,
-- Seraphim mass) the bone's place is read with the stores nearly empty and nearly full: it must move, and the middle
-- must lie between.
local function Pos(u, bone) local p = u:GetPosition(bone) return { p[1], p[2], p[3] } end
local function Dist(a, b)
    local x, y, z = a[1] - b[1], a[2] - b[2], a[3] - b[3]
    return math.sqrt(x * x + y * y + z * z)
end

Q3Tests['looks3 storages follow the stored amount'] = function(T)
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 50000)
    brain:GiveStorage('MASS', 10000)
    local specs = { { 'ueb1105', 'B01', 'ENERGY' }, { 'uab1105', 'Center_Pod', 'ENERGY' }, { 'xsb1106', 'B01', 'MASS' }, { 'uab1106', 'B01', 'MASS' } }
    local units = {}
    for i, s in specs do units[i] = T.spawn(s[1], 10 + i * 6, 40) end
    WaitSeconds(3)
    local function Settle(ratioWanted)
        local e, m = 0, 0
        for _ = 1, 40 do
            local cap = { ENERGY = brain:GetEconomyStored('ENERGY') / math.max(0.0001, brain:GetEconomyStoredRatio('ENERGY')),
                          MASS = brain:GetEconomyStored('MASS') / math.max(0.0001, brain:GetEconomyStoredRatio('MASS')) }
            for _, r in { 'ENERGY', 'MASS' } do
                local have = brain:GetEconomyStored(r)
                local want = cap[r] * ratioWanted
                if want > have then brain:GiveResource(r, want - have) else brain:TakeResource(r, have - want) end
            end
            WaitTicks(10)
        end
    end
    local at = {}
    for _, f in { 0.02, 0.5, 0.98 } do
        Settle(f)
        at[f] = {}
        for i, s in specs do at[f][i] = Pos(units[i], s[2]) end
        T.note(string.format('stored ratio energy %.2f mass %.2f', brain:GetEconomyStoredRatio('ENERGY'), brain:GetEconomyStoredRatio('MASS')))
    end
    for i, s in specs do
        local lo, mid, hi = at[0.02][i], at[0.5][i], at[0.98][i]
        local total = Dist(lo, hi)
        T.note(string.format('  lo %.3f %.3f %.3f hi %.3f %.3f %.3f', lo[1], lo[2], lo[3], hi[1], hi[2], hi[3]))
        T.note(string.format('%s %s %s: empty->full moves %.4f (middle %.4f from empty)', s[1], s[2], s[3], total, Dist(lo, mid)))
        if T.reforged or true then
            T.check(s[1] .. ' bone moves between 2% and 98%', total > 0.02, true)
            T.check(s[1] .. ' bone at 50% lies between', Dist(lo, mid) > 0.3 * total and Dist(lo, mid) < 0.7 * total, true)
        end
    end
    T.clear(units)
end
