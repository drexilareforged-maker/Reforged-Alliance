-- Structures (builder fact, 2026-12-11; clean-room F-sim-324, 330). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. The fire state structures (factories too), experimentals and commanders start in
-- (Ground Fire, 2), units a factory makes take its state, and a point defence on Ground Fire still shoots an enemy by
-- itself; a wall's
-- damage spills 20 % to the walls beside it, and no further.
do
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

    local rich = 0
    local function Rich(T, on)
        rich = rich + 1
        if not on then return end
        local mine = rich
        local brain = ArmyBrains[T.army]
        brain:GiveStorage('ENERGY', 20000)
        brain:GiveStorage('MASS', 5000)
        ForkThread(function()
            while rich == mine do
                brain:GiveResource('ENERGY', 20000)
                brain:GiveResource('MASS', 5000)
                WaitTicks(1)
            end
        end)
    end

    Q3Tests['structures 1 ground fire'] = function(T)
        local want = T.reforged and 2 or 0
        local mode = T.reforged and '' or 'Vanilla: '
        local cdr = ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]
        T.check(mode .. 'the commander starts on fire state ' .. want, cdr:GetFireState(), want)
        Rich(T, true)
        -- a point defence an engineer builds, a factory and its tank, an experimental, a plain tank
        local e = T.spawn('uel0309', 20, -20)
        local site = T.pos(24, -28)
        IssueBuildMobile({ e }, site, 'ueb2101', {})
        local pd = nil
        T.waitFor(function()
            local f = Alive(e) and e:GetFocusUnit()
            if f and f:GetUnitId() == 'ueb2101' then pd = f end
            return pd ~= nil
        end, 15)
        T.check('the engineer starts a point defence', pd ~= nil, true)
        if pd then
            T.check(mode .. 'the point defence being built is on fire state ' .. want, pd:GetFireState(), want)
            T.waitFor(function() return not Alive(pd) or not pd:IsBeingBuilt() end, 90)
            T.check('the point defence is finished', Alive(pd) and not pd:IsBeingBuilt(), true)
            T.check(mode .. 'the finished point defence is on fire state ' .. want, Alive(pd) and pd:GetFireState(), want)
        end
        local fac = T.spawn('ueb0101', 40, -40)
        T.check(mode .. 'a factory starts on fire state ' .. want, fac:GetFireState(), want)
        IssueBuildFactory({ fac }, 'uel0201', 1)
        local tank = nil
        T.waitFor(function()
            local b = fac.UnitBeingBuilt
            if Alive(b) and b:GetUnitId() == 'uel0201' then tank = b end
            return tank ~= nil and not tank:IsBeingBuilt()
        end, 40)
        T.check('the factory finishes a tank', tank ~= nil and not tank:IsBeingBuilt(), true)
        if tank then T.check(mode .. 'the tank from the factory takes its state ' .. want, tank:GetFireState(), want) end
        -- a factory the player sets to another state passes that one on (the engine)
        local other = 2 - want
        if Alive(fac) then
            fac:SetFireState(other)
            IssueBuildFactory({ fac }, 'uel0201', 1)
            local tank2 = nil
            T.waitFor(function()
                local b = fac.UnitBeingBuilt
                if Alive(b) and b ~= tank and b:GetUnitId() == 'uel0201' then tank2 = b end
                return tank2 ~= nil and not tank2:IsBeingBuilt()
            end, 40)
            T.note('a tank from a factory set to ' .. other .. ': fire state ' .. tostring(tank2 and tank2:GetFireState()))
            T.check('a factory set to fire state ' .. other .. ' passes it on (the engine)', tank2 and tank2:GetFireState(), other)
            T.clear({ tank2 })
        end
        local exp = T.spawn('url0402', -60, -60)
        WaitTicks(2)
        T.check(mode .. 'an experimental is on fire state ' .. want, exp:GetFireState(), want)
        local plain = T.spawn('uel0201', -30, 30)
        WaitTicks(2)
        T.check('a plain tank is on Return Fire (0)', plain:GetFireState(), 0)
        T.clear({ e, fac, tank, exp, plain })
        -- a point defence on its start state shoots an enemy tank in range by itself
        if pd and Alive(pd) then
            local p = pd:GetPosition()
            local enemy = CreateUnitHPR('url0106', T.enemy, p[1] + 14, GetTerrainHeight(p[1] + 14, p[3]), p[3], 0, 0, 0)
            enemy:SetFireState(1)
            local h0 = enemy:GetHealth()
            T.waitFor(function() return not Alive(enemy) or enemy:GetHealth() < h0 end, 10)
            T.check('the point defence on its start state fires at an enemy in range by itself',
                not Alive(enemy) or enemy:GetHealth() < h0, true)
            T.clear({ enemy, pd })
        end
        Rich(T, false)
    end

    -- how close a unit's facing is to the direction (dx, dz): 1 = the same, from its orientation against OrientFromDir's
    local function Facing(u, dx, dz)
        local a, b = u:GetOrientation(), OrientFromDir(Vector(dx, 0, dz))
        local function Q(q) return q[1] or q.x or 0, q[2] or q.y or 0, q[3] or q.z or 0, q[4] or q.w or 0 end
        local a1, a2, a3, a4 = Q(a)
        local b1, b2, b3, b4 = Q(b)
        local la = math.sqrt(a1 * a1 + a2 * a2 + a3 * a3 + a4 * a4)
        local lb = math.sqrt(b1 * b1 + b2 * b2 + b3 * b3 + b4 * b4)
        if la == 0 or lb == 0 then return 0 end
        return math.abs(a1 * b1 + a2 * b2 + a3 * b3 + a4 * b4) / (la * lb)
    end

    Q3Tests['structures 3 facing'] = function(T)
        Rich(T, true)
        local w, h = GetMapSize()
        local mode = T.reforged and '' or 'Vanilla: '
        -- an enemy tank 20 east of a point defence's place, seen by an engineer
        local site = T.pos(-60, -20)
        local e = T.spawn('uel0309', -64, -20)
        local tank = CreateUnitHPR('url0106', T.enemy, site[1] + 20, GetTerrainHeight(site[1] + 20, site[3]), site[3], 0, 0, 0)
        tank:SetFireState(1)
        WaitTicks(10)
        local blip = tank:GetBlip(T.army)
        T.note('the enemy tank seen: ' .. tostring(blip and blip:IsSeenEver(T.army)))
        IssueBuildMobile({ e }, site, 'ueb2101', {})
        local pd = nil
        T.waitFor(function()
            local f = Alive(e) and e:GetFocusUnit()
            if f and f:GetUnitId() == 'ueb2101' then pd = f end
            return pd ~= nil
        end, 15)
        T.check('the engineer starts the point defence', pd ~= nil, true)
        if pd then
            local p = pd:GetPosition()
            local east = Facing(pd, 1, 0)
            local centre = Facing(pd, w / 2 - p[1], h / 2 - p[3])
            T.note(string.format('point defence: facing east %.3f, the map centre %.3f, its default %.3f', east, centre, Facing(pd, 0, 1)))
            if T.reforged then
                T.near('the point defence faces the enemy tank to its east', east, 1, 0.01)
            else
                T.check('Vanilla: the point defence keeps the build direction, not east', east < 0.99, true)
            end
            T.waitFor(function() return not Alive(pd) or not pd:IsBeingBuilt() end, 90)
            if Alive(pd) and T.reforged then T.near('finished, it still faces east', Facing(pd, 1, 0), 1, 0.01) end
        end
        T.clear({ e, pd, tank })
        -- no enemy near: a point defence made faces the map's centre
        local q = T.pos(-60, 20)
        local pd2 = CreateUnitHPR('ueb2101', T.army, q[1], q[2], q[3], 0, 0, 0)
        WaitTicks(2)
        local c2 = Facing(pd2, w / 2 - q[1], h / 2 - q[3])
        T.note(string.format('a point defence made with no enemy near: facing the map centre %.3f', c2))
        if T.reforged then T.near('with no enemy near it faces the map centre', c2, 1, 0.01) end
        -- an anti-air turret with only a land enemy near: the map centre too
        local q3 = T.pos(-60, 40)
        local tank3 = CreateUnitHPR('url0106', T.enemy, q3[1] + 15, GetTerrainHeight(q3[1] + 15, q3[3]), q3[3], 0, 0, 0)
        tank3:SetFireState(1)
        local seer = T.spawn('uel0105', -62, 40)
        WaitTicks(10)
        local aa = CreateUnitHPR('ueb2104', T.army, q3[1], q3[2], q3[3], 0, 0, 0)
        WaitTicks(2)
        local c3 = Facing(aa, w / 2 - q3[1], h / 2 - q3[3])
        T.note(string.format('an anti-air turret with a land enemy east: map centre %.3f, east %.3f', c3, Facing(aa, 1, 0)))
        if T.reforged then T.near('an anti-air turret looks at aircraft only: the map centre', c3, 1, 0.01) end
        T.clear({ pd2, tank3, seer, aa })
        Rich(T, false)
    end

    Q3Tests['structures 2 wall spill'] = function(T)
        -- five walls in a row (1 apart), and one beside the middle one, 1 to the north
        local x0, z0 = math.floor(T.origin[1] - 40) + 0.5, math.floor(T.origin[3] + 50) + 0.5
        local function WallAt(x, z) return CreateUnitHPR('ueb5101', T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0) end
        local walls = {}
        for i = -2, 2 do
            walls[i] = WallAt(x0 + i, z0)
        end
        local side = WallAt(x0, z0 - 1)
        local diag = WallAt(x0 + 1, z0 - 1)
        WaitTicks(5)
        local h = {}
        for i = -2, 2 do h[i] = walls[i]:GetHealth() end
        local hs, hd = side:GetHealth(), diag:GetHealth()
        local shooter = T.spawn('url0106', -40, 80, T.enemy)
        shooter:SetFireState(1)
        Damage(shooter, walls[0]:GetPosition(), walls[0], 100, 'Normal')
        WaitTicks(3)
        local lost = function(u, before) return before - u:GetHealth() end
        T.near('the wall hit loses 100', lost(walls[0], h[0]), 100, 0.01)
        local spill = T.reforged and 20 or 0
        local mode = T.reforged and '' or 'Vanilla: '
        T.near(mode .. 'the wall west of it loses ' .. spill, lost(walls[-1], h[-1]), spill, 0.01)
        T.near(mode .. 'the wall east of it loses ' .. spill, lost(walls[1], h[1]), spill, 0.01)
        T.near(mode .. 'the wall north of it loses ' .. spill, lost(side, hs), spill, 0.01)
        T.near('the wall corner to corner with it loses nothing', lost(diag, hd), 0, 0.01)
        T.near('the walls beyond lose nothing (west)', lost(walls[-2], h[-2]), 0, 0.01)
        T.near('the walls beyond lose nothing (east)', lost(walls[2], h[2]), 0, 0.01)
        if T.reforged then
            T.note('the shooter is the spilled damage\'s instigator: the west wall\'s damage record holds it: '
                .. tostring(walls[-1].ReforgedDamagers ~= nil))
        end
        T.clear({ walls[-2], walls[-1], walls[0], walls[1], walls[2], side, diag, shooter })
    end
end
