-- Buff rules (builder fact, 2026-12-12; clean-room F-sim-334). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. Taking off a buff the unit does not have does nothing; an insignificant unit is
-- never buffed (where the game has the category).
do
    Q3Tests['unitbuffs 1 remove and insignificant'] = function(T)
        local B = import('/lua/sim/Buff.lua')
        local names = {}
        for n, def in Buffs do
            if type(n) == 'string' and type(def) == 'table' and def.BuffType and def.Affects and def.Affects.MaxHealth
                and not def.EntityCategory and not def.BuffCheckFunction then
                table.insert(names, n)
            end
        end
        table.sort(names)
        local name = names[1]
        T.check('a max-health buff found', name ~= nil, true)
        if not name then return end
        local tank = T.spawn('uel0201', -70, -40)
        WaitTicks(2)
        local ok, err = pcall(B.RemoveBuff, tank, name)
        if T.reforged then
            T.check('taking off a buff the unit does not have does nothing', ok, true)
        else
            T.note('Vanilla: taking off a buff the unit does not have: ' .. (ok and 'no error' or ('error ' .. tostring(err))))
        end
        B.ApplyBuff(tank, name)
        T.check('the buff goes on an ordinary unit', B.HasBuff(tank, name), true)
        B.RemoveBuff(tank, name)
        T.check('and comes off', B.HasBuff(tank, name), false)
        local cat = categories.INSIGNIFICANTUNIT
        local id = nil
        if cat then
            local ids = {}
            for i, bp in __blueprints do
                if type(i) == 'string' and type(bp) == 'table' and bp.Categories and bp.Economy and bp.General then
                    for _, c in bp.Categories do
                        if c == 'INSIGNIFICANTUNIT' then table.insert(ids, i) break end
                    end
                end
            end
            table.sort(ids)
            id = ids[1]
        end
        if id then
            local u = T.spawn(id, -74, -40)
            WaitTicks(2)
            B.ApplyBuff(u, name)
            if T.reforged then
                T.check('an insignificant unit (' .. id .. ') is never buffed', B.HasBuff(u, name), false)
            else
                T.note('Vanilla: an insignificant unit buffed: ' .. tostring(B.HasBuff(u, name)))
            end
            T.clear({ u })
        else
            T.note('no unit of the category INSIGNIFICANTUNIT in this game')
        end
        T.clear({ tank })
    end
    -- R-q5 Q26b d: a unit with the field ImmuneToStun cannot be stunned (direct, and by a stun buff)
    Q3Tests['unitbuffs 2 stun immunity'] = function(T)
        local a = T.spawn('uel0106', 60, -60)
        local b = T.spawn('uel0106', 64, -60)
        WaitTicks(3)
        a.ImmuneToStun = true
        a:SetStunned(3)
        b:SetStunned(3)
        WaitTicks(2)
        if T.reforged then
            T.check('an immune unit is not stunned', a:IsStunned() and true or false, false)
        else
            T.check('Vanilla: the field means nothing, the unit is stunned', a:IsStunned() and true or false, true)
        end
        T.check('an ordinary unit is stunned', b:IsStunned() and true or false, true)
        T.clear({ a, b })
    end
end
