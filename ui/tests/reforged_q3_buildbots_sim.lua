-- Cybran build drones (builder fact, 2026-12-12; clean-room F-sim-312). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. A Cybran engineer shows min(ceil((10 + its build rate) / 15), 10) drones, keeps
-- the same ones for its next job, calls them back when idle (gone at it), and they go when it dies.
do
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
    local function Feed(T, ticks)
        local brain = ArmyBrains[T.army]
        brain:GiveStorage('ENERGY', 50000)
        brain:GiveStorage('MASS', 10000)
        ForkThread(function()
            for i = 1, ticks do
                brain:GiveResource('ENERGY', 50000)
                brain:GiveResource('MASS', 10000)
                WaitTicks(1)
            end
        end)
    end
    local function Bots(T)
        local out = {}
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories.ura0001, false) or {} do
            if not u:BeenDestroyed() then table.insert(out, u) end
        end
        return out
    end
    local function Build(T, e, id, dx, dz)
        IssueBuildMobile({ e }, T.pos(dx, dz), id, {})
        local b = nil
        T.waitFor(function()
            local f = Alive(e) and e:GetFocusUnit()
            if f and f:GetUnitId() == id then b = f end
            return b ~= nil
        end, 15)
        return b
    end

    Q3Tests['buildbots 1 kept by the builder'] = function(T)
        Feed(T, 1500)
        for _, b in Bots(T) do b:Destroy() end
        local e = T.spawn('url0309', -20, -60)
        local rate = e:GetBlueprint().Economy.BuildRate or 0
        local want = math.min(math.ceil((10 + rate) / 15), 10)
        e:SetBuildRate(4)
        local w1 = Build(T, e, 'urb1101', -14, -66)
        T.check('the engineer starts a generator', w1 ~= nil, true)
        WaitTicks(15)
        local first = Bots(T)
        T.note('drones while building: ' .. table.getn(first) .. ' (rate ' .. rate .. ', the rule gives ' .. want .. ')')
        if T.reforged then T.check('the engineer shows the rule\'s number of drones', table.getn(first), want) end
        if first[1] then
            local h = first[1]:GetHealth()
            local enemy = ArmyBrains[T.enemy]:GetListOfUnits(categories.COMMAND, false)[1]
            DamageArea(enemy, first[1]:GetPosition(), 2, 50, 'Normal', true, false)
            WaitTicks(1)
            T.check('a drone takes no damage', Alive(first[1]) and first[1]:GetHealth() == h, true)
        end
        if w1 then
            e:SetBuildRate(300)
            T.waitFor(function() return w1:BeenDestroyed() or not w1:IsBeingBuilt() end, 30)
        end
        -- the next job at once: the same drones
        e:SetBuildRate(4)
        local w2 = Build(T, e, 'urb1101', -26, -66)
        WaitTicks(15)
        local second = Bots(T)
        local same = 0
        for _, a in first do for _, b in second do if a == b then same = same + 1 end end end
        T.note('drones on the next job: ' .. table.getn(second) .. ', the same as before: ' .. same)
        if T.reforged then T.check('the next job keeps the same drones', same, table.getn(first)) end
        if w2 then
            e:SetBuildRate(300)
            T.waitFor(function() return w2:BeenDestroyed() or not w2:IsBeingBuilt() end, 30)
        end
        -- idle: called back, gone at the builder
        local gone = T.waitFor(function() return not Bots(T)[1] end, 20)
        T.check('an idle builder\'s drones are gone', gone, true)
        -- the builder dies while building: its drones go
        e:SetBuildRate(4)
        Build(T, e, 'urb1101', -20, -72)
        WaitTicks(15)
        local had = table.getn(Bots(T))
        e:Kill()
        local after = T.waitFor(function() return not Bots(T)[1] end, 5)
        T.note('drones when the builder died: ' .. had .. '; all gone within 5 s: ' .. tostring(after))
        T.check('a dead builder\'s drones are gone', after, true)
        for _, u in ArmyBrains[T.army]:GetUnitsAroundPoint(categories.urb1101, T.pos(-20, -66), 12, 'Ally') or {} do u:Destroy() end
    end
end
