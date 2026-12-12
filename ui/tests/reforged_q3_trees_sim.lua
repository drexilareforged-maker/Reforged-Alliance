-- Props and trees (builder fact, 2026-12-12; clean-room F-sim-321, 322, 323). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. A rock's reclaim time follows the maximum values; a prop made under the ground
-- stands on it; a tree group's trees hold its whole value; damage takes nothing from a tree; a knocked tree falls and
-- lets shots pass; fire on a tree spreads to trees only.
do
    local function Pick(test)
        local ids = {}
        for id, bp in __blueprints do
            if type(id) == 'string' and type(bp) == 'table' and test(id, bp) then table.insert(ids, id) end
        end
        table.sort(ids)
        return ids[1]
    end
    local function Prop(id, x, y, z)
        return CreatePropHPR(id, x, y, z, 0, 0, 0)
    end
    local function Near(x, z, r)
        local out = {}
        for _, e in pairs(GetReclaimablesInRect(x - r, z - r, x + r, z + r) or {}) do
            if not IsUnit(e) and not e:BeenDestroyed() then table.insert(out, e) end
        end
        return out
    end

    Q3Tests['trees 1 reclaim time and place'] = function(T)
        local rock = Pick(function(id, bp)
            local e = bp.Economy
            return string.find(string.lower(id), 'rock', 1, true) and e and (e.ReclaimMassMax or 0) >= 15
                and (e.ReclaimMassMax or 0) <= 40 and not string.find(string.lower(id), 'group', 1, true)
        end)
        T.check('a rock blueprint of 15-40 mass found', rock ~= nil, true)
        if not rock then return end
        local p = T.pos(-60, 60)
        local r = Prop(rock, p[1], p[2], p[3])
        local eng = T.spawn('uel0105', -56, 60)
        WaitTicks(2)
        local mass, energy = r.MaxMassReclaim, r.MaxEnergyReclaim
        local mult = r.ReclaimTimeMassMult or 1
        local rate = eng:GetBuildRate()
        local want = mult * math.max(mass, energy) / rate / 10
        T.note(string.format('%s: mass %.1f energy %.1f, mult %.2f, engineer rate %.1f', rock, mass, energy, mult, rate))
        T.near('the rock\'s reclaim time follows the formula', (eng:GetReclaimCosts(r)), want, 0.0001)
        if T.reforged then
            T.check('the rock\'s max health is max(50, 2 x mass)', r:GetMaxHealth(), math.max(50, 2 * __blueprints[rock].Economy.ReclaimMassMax))
        end
        r:SetReclaimValues(mult, mult, mass / 2, energy / 2)
        local t2 = eng:GetReclaimCosts(r)
        if T.reforged then
            T.near('half its value left: the time still from the maximum values', t2, want, 0.0001)
        else
            T.note(string.format('Vanilla: half its value left: time %.4f (full %.4f)', t2, want))
        end
        -- made under the ground
        local q = T.pos(-60, 70)
        local low = Prop(rock, q[1], q[2] - 3, q[3])
        WaitTicks(1)
        local _, y = low:GetPositionXYZ()
        if T.reforged then
            T.near('a prop made 3 under the ground stands on it', y, GetTerrainHeight(q[1], q[3]), 0.05)
        else
            T.note(string.format('Vanilla: a prop made 3 under the ground: %.2f below it', GetTerrainHeight(q[1], q[3]) - y))
        end
        r:Destroy()
        low:Destroy()
        T.clear({ eng })
    end

    Q3Tests['trees 2 groups, damage, fall and fire'] = function(T)
        local gid = Pick(function(id, bp)
            return bp.ScriptClass == 'TreeGroup' and bp.Economy and (bp.Economy.ReclaimMassMax or 0) > 0
        end)
        T.check('a tree group blueprint found', gid ~= nil, true)
        if not gid then return end
        local cdr = ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]
        local function Hit(e, amount, type) Damage(cdr, cdr:GetPosition(), e, amount, type) end
        local Burning = rawget(import('/lua/proptree.lua'), 'ReforgedTreesBurning') or function() return -1 end
        local p = T.pos(-90, 90)
        local g = Prop(gid, p[1], p[2], p[3])
        WaitTicks(1)
        local gm, ge = g.MaxMassReclaim, g.MaxEnergyReclaim
        Hit(g, 1, 'Normal')
        WaitTicks(2)
        local trees, sm, se = {}, 0, 0
        for _, e in Near(p[1], p[3], 6) do
            if e.OnDamage and e ~= g and e:GetBlueprint().ScriptClass == 'Tree' then
                table.insert(trees, e)
                sm = sm + (e.MassReclaim or 0)
                se = se + (e.EnergyReclaim or 0)
            end
        end
        T.note(string.format('%s: mass %.2f energy %.2f -> %d trees holding mass %.2f energy %.2f', gid, gm, ge, table.getn(trees), sm, se))
        if not T.reforged then
            T.note('Vanilla: the group ' .. (g:BeenDestroyed() and 'broke up' or 'still stands') .. ' after one hit')
            for _, e in Near(p[1], p[3], 8) do e:Destroy() end
            return
        end
        T.check('one hit breaks the group up', g:BeenDestroyed() and table.getn(trees) > 0, true)
        T.near('its trees hold the group\'s mass', sm, gm, 0.01 + gm * 0.001)
        T.near('its trees hold the group\'s energy', se, ge, 0.01 + ge * 0.001)
        if table.getn(trees) < 3 then
            for _, e in Near(p[1], p[3], 8) do e:Destroy() end
            return
        end
        -- damage takes nothing from a tree
        local t1, t2, t3 = trees[1], trees[2], trees[3]
        local h = t1:GetHealth()
        Hit(t1, 5000, 'Normal')
        WaitTicks(1)
        T.check('a tree hit for 5000 still stands', not t1:BeenDestroyed(), true)
        T.check('and keeps its health', not t1:BeenDestroyed() and t1:GetHealth() == h, true)
        -- a knocked tree falls: no collision, no fire
        Hit(t2, 1, 'Force')
        WaitTicks(1)
        T.check('a knocked tree lets things pass', not t2:BeenDestroyed() and t2:OnCollisionCheck(cdr), false)
        -- (the trees of this group are looked at one by one: the count of all burning trees also moves with trees the
        --  other armies set alight on the map)
        for i = 1, 60 do Hit(t2, 1, 'Fire') WaitTicks(1) end
        T.check('a fallen tree does not burn', t2.ReforgedBurning == nil, true)
        -- fire: a standing tree catches, a tank beside it loses nothing
        local lit = false
        for i = 1, 400 do
            Hit(t3, 1, 'Fire') WaitTicks(1)
            if t3.ReforgedBurning then lit = true break end
        end
        T.check('fire sets a standing tree burning', lit, true)
        local tx, ty, tz = t3:GetPositionXYZ()
        local tank = CreateUnitHPR('uel0201', T.army, tx + 1.2, GetTerrainHeight(tx + 1.2, tz), tz, 0, 0, 0)
        WaitTicks(2)
        local th = tank:GetHealth()
        T.waitFor(function() return t3:BeenDestroyed() end, 40)
        T.check('the burnt tree is gone in the end', t3:BeenDestroyed(), true)
        T.check('the tank beside it lost nothing', not T.gone(tank) and tank:GetHealth() == th, true)
        T.note('trees burning at the end: ' .. Burning())
        for _, e in Near(p[1], p[3], 8) do e:Destroy() end
        T.clear({ tank })
    end
end
