-- Bombs from bombers that are out of fuel (builder rules1, 2026-12-19; sheet row 82, PR-102). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. An out-of-fuel aircraft flies at 0.35 of its speed (0.25 in the original) and a bomb
-- takes the bomber's speed with it, so it used to creep to the ground about 3 times (5 in the original) slower than the
-- same bomb with fuel. In a Reforged game the bomb is made as if the bomber flew at its full speed: same speed, same fall,
-- same impact place. Vanilla keeps the original. Each case: one bomber on a bombing run on an enemy structure that
-- cannot be hurt; the bomb's release, speed, fall time and impact place are written down (the bomb's own OnImpact).
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
local function Flat(a, b) return VDist2(a[1], a[3], b[1], b[3]) end
-- mode: 'fuel' (full tank), 'empty' (out of fuel before the run), 'mid' (the tank empties 150 from the target)
local function Run(T, bp, mode, dist)
    local tpos = T.pos(dist or 260, 140)
    local tgt = CreateUnitHPR('ueb1101', T.enemy, tpos[1], tpos[2], tpos[3], 0, 0, 0)
    local b = T.spawn(bp, -30, 100)
    WaitTicks(3)
    if not Alive(tgt) or not Alive(b) then T.note(bp .. ': not made') return end
    tgt:SetCanTakeDamage(false)
    b:SetCanTakeDamage(false)
    local rec = { rel = {}, imp = {} }
    for i = 1, b:GetWeaponCount() do
        local w = b:GetWeapon(i)
        local wbp = w:GetBlueprint()
        if wbp.NeedToComputeBombDrop or (wbp.Label and string.find(string.lower(wbp.Label), 'bomb')) then
            local old = w.CreateProjectileAtMuzzle
            w.CreateProjectileAtMuzzle = function(self, muzzle)
                local p = old(self, muzzle)
                if p and not p:BeenDestroyed() then
                    local vx, vy, vz = p:GetVelocity()
                    local bx, by, bz = b:GetVelocity()
                    local pp = p:GetPosition()
                    local relRec = { tick = GetGameTick(), pv = 10 * math.sqrt(vx * vx + vz * vz), bv = 10 * math.sqrt(bx * bx + bz * bz),
                        h = pp[2] - GetSurfaceHeight(pp[1], pp[3]), dist = Flat(pp, tpos) }
                    table.insert(rec.rel, relRec)
                    -- (the bomb's own velocity is zero in the beat it is made; read it a beat later)
                    ForkThread(function()
                        WaitTicks(3)
                        if not p:BeenDestroyed() then
                            local qx, qy, qz = p:GetVelocity()
                            relRec.pv = 10 * math.sqrt(qx * qx + qz * qz)
                        end
                    end)
                    local oldImpact = p.OnImpact
                    p.OnImpact = function(self2, tt, te)
                        local ip = self2:GetPosition()
                        table.insert(rec.imp, { tick = GetGameTick(), x = ip[1], z = ip[3], rel = relRec })
                        return oldImpact(self2, tt, te)
                    end
                end
                return p
            end
        end
    end
    IssueAttack({ b }, tgt)
    local empty = false
    local t0 = GetGameTick()
    local lastHit = nil
    for i = 1, 1800 do
        WaitTicks(1)
        if not Alive(b) then break end
        local p = b:GetPosition()
        if not empty and mode ~= 'fuel' then
            local air = p[2] - GetSurfaceHeight(p[1], p[3]) > 6
            if air and (mode == 'empty' or Flat(p, tpos) < 150) then
                b:SetFuelRatio(0.0001)
                empty = true
            end
        end
        for _, h in ipairs(rec.imp) do
            if not lastHit and Flat({ h.x, 0, h.z }, tpos) < 40 then lastHit = GetGameTick() end
        end
        if lastHit and GetGameTick() - lastHit > 40 then break end
    end
    local mine = rec.imp
    -- the bomb that landed nearest the target is the one measured (a bomber also drops on what else it meets)
    local bestImp, best = nil, 1e9
    for _, h in ipairs(mine) do
        local d = Flat({ h.x, 0, h.z }, tpos)
        if d < best then best, bestImp = d, h end
    end
    local out = { bp = bp, mode = mode, bombs = table.getn(rec.rel), hits = table.getn(mine) }
    if bestImp and best < 40 then
        local r1 = bestImp.rel
        out.rel = r1
        out.fall = (bestImp.tick - r1.tick) / 10
        out.best = best
        T.note(string.format('%s %-5s: %d bombs, %d impacts; the bomb nearest the target: bomber speed %.1f, bomb speed %.1f per second, released %.1f up and %.1f out, fell %.1f s, landed %.1f from the target',
            bp, mode, out.bombs, out.hits, r1.bv, r1.pv, r1.h, r1.dist, out.fall, best))
    else
        T.note(string.format('%s %-5s: %d bombs, %d impacts (none within 40 of the target)', bp, mode, out.bombs, out.hits))
    end
    T.clear({ b, tgt })
    return out
end
-- (dra0202, the Cybran tech 2 fighter-bomber, makes no bomb run in this setting with or without fuel: left out)
local List = { 'uea0103', 'uaa0103', 'ura0103', 'xsa0103', 'dea0202', 'xsa0202', 'uea0304', 'uaa0304', 'ura0304', 'xsa0304' }
Q3Tests['rz 0 safe'] = function(T)
    -- (what earlier checks of this sim left standing, units of any army but the commanders, is swept away: a bomber
    -- also drops on what else it meets, and in one long run the leftovers drew the first bombers' bombs off the target)
    for _, a in { T.army, T.ally, T.enemy } do
        for _, u in ArmyBrains[a]:GetListOfUnits(categories.ALLUNITS - categories.COMMAND, false) do
            if u and not u:BeenDestroyed() then u:Destroy() end
        end
    end
    WaitTicks(5)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
end
Q3Tests['rz 1 bombs with and without fuel'] = function(T)
    for _, bp in ipairs(List) do
        local a = Run(T, bp, 'fuel')
        local e = Run(T, bp, 'empty')
        if a.rel and e.rel then
            local ratioV = e.rel.pv / a.rel.pv
            local ratioT = e.fall / a.fall
            T.note(string.format('%s: out of fuel / with fuel: bomb speed x%.2f, fall time x%.2f, nearest impact %.1f vs %.1f', bp, ratioV, ratioT, e.best, a.best))
            if T.reforged then
                T.check(bp .. ': out of fuel the bomb flies at the speed it has with fuel', math.abs(ratioV - 1) < 0.12, true)
                T.check(bp .. ': out of fuel the bomb is not slower to land than with fuel', ratioT < 1.15, true)
                T.check(bp .. ': out of fuel the bomb lands on the target (nearest impact within 9)', e.best < 9, true)
            end
        else
            T.note(bp .. ': no comparison (bomber dropped nothing in one of the runs)')
            if T.reforged then T.check(bp .. ': dropped bombs with and without fuel', (a.rel ~= nil) and (e.rel ~= nil), true) end
        end
    end
end
Q3Tests['rz 2 fuel runs out during the run'] = function(T)
    for _, bp in ipairs({ 'uea0103', 'uaa0103', 'ura0103', 'xsa0103', 'uea0304', 'xsa0304' }) do
        local a = Run(T, bp, 'fuel')
        local m = Run(T, bp, 'mid')
        if a.rel and m.rel then
            local ratioT = m.fall / a.fall
            T.note(string.format('%s: mid-run empty / with fuel: bomb speed x%.2f, fall time x%.2f, nearest impact %.1f vs %.1f', bp, m.rel.pv / a.rel.pv, ratioT, m.best, a.best))
            if T.reforged then
                T.check(bp .. ': fuel out mid-run: the bomb flies at the speed it has with fuel', math.abs(m.rel.pv / a.rel.pv - 1) < 0.12, true)
                T.check(bp .. ': fuel out mid-run: the bomb lands on the target (within 9)', m.best < 9, true)
            end
        end
    end
end
