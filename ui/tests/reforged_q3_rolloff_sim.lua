-- Roll-off points (builder fact, 2026-12-12; clean-room F-sim-314, 625). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. The point nearest the rally point, the guarded factory's rally point for an
-- assisting one, the point nearest the factory with none; a naval factory's point fitted to the ship, which leaves.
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
    -- the blueprint point nearest (x, z) as a world position
    local function Nearest(f, x, z)
        local pts = f:GetBlueprint().Physics.RollOffPoints
        local p = f:GetPosition()
        local best, bd = nil, nil
        for _, v in pts do
            local d = VDist2(x, z, v.X + p[1], v.Z + p[3])
            if not bd or d < bd then best, bd = v, d end
        end
        return best.X + p[1], best.Z + p[3]
    end
    local function Point(f)
        local ok, spin, x, y, z = pcall(f.CalculateRollOffPoint, f)
        if not ok then return nil end
        return x, z
    end
    local function Sea(T)
        local o = T.origin
        local brain = ArmyBrains[T.army]
        local w, h = GetMapSize()
        for r = 40, 400, 10 do
            for a = 0, 23 do
                local x, z = o[1] + r * math.cos(a * math.pi / 12), o[3] + r * math.sin(a * math.pi / 12)
                if x > 30 and z > 30 and x < w - 30 and z < h - 30 and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > 5
                    and brain:CanBuildStructureAt('ueb0103', { x, GetSurfaceHeight(x, z), z }) then
                    return { x, GetSurfaceHeight(x, z), z }
                end
            end
        end
        return nil
    end

    Q3Tests['rolloff 1 land points'] = function(T)
        local fac = T.spawn('ueb0101', 20, 70)
        local fac2 = T.spawn('ueb0101', 40, 70)
        WaitTicks(2)
        local p = fac:GetPosition()
        local back = { p[1], p[2], p[3] - 30 }
        IssueFactoryRallyPoint({ fac }, back)
        WaitTicks(2)
        local x, z = Point(fac)
        local wx, wz = Nearest(fac, back[1], back[3])
        T.note('the point for a rally point behind: ' .. tostring(x and (x - p[1])) .. ', ' .. tostring(z and (z - p[3])))
        if T.reforged then T.check('the point nearest the rally point behind', x == wx and z == wz, true) end
        IssueGuard({ fac2 }, fac)
        WaitTicks(10)
        T.note('the assisting factory guards: ' .. tostring(fac2:GetGuardedUnit() == fac))
        local x2, z2 = Point(fac2)
        local p2 = fac2:GetPosition()
        local ax, az = Nearest(fac2, back[1], back[3])
        T.note('the assisting factory: rally ' .. tostring(fac2:GetRallyPoint() and 'own' or 'none') .. ', point ' ..
            tostring(x2 and (x2 - p2[1])) .. ', ' .. tostring(z2 and (z2 - p2[3])))
        -- (the guard chain is read with GetGuardedUnit; a factory guarding a factory has none in this engine yet, so
        --  this is a note: ledger, engine batch)
        T.note('an assisting factory takes the rally point of the factory it guards: ' .. tostring(x2 == ax and z2 == az))
        T.clear({ fac, fac2 })
    end

    Q3Tests['rolloff 2 naval fitted'] = function(T)
        Feed(T, 1500)
        local sea = Sea(T)
        if not sea then T.note('no deep water near the player: the naval case is not run') return end
        local f = CreateUnitHPR('ueb0103', T.army, sea[1], sea[2], sea[3], 0, 0, 0)
        WaitTicks(2)
        f:SetBuildRate(200)
        IssueBuildFactory({ f }, 'ues0103', 2)
        local ship = nil
        T.waitFor(function()
            local b = f.UnitBeingBuilt
            if Alive(b) and b:GetUnitId() == 'ues0103' then ship = b end
            return ship ~= nil
        end, 20)
        T.check('the naval factory starts a frigate', ship ~= nil, true)
        if not ship then T.clear({ f }) return end
        local p = f:GetPosition()
        local pts = f:GetBlueprint().Physics.RollOffPoints
        T.note(string.format('ueb0103 points: (%s, %s) and (%s, %s)', tostring(pts[1].X), tostring(pts[1].Z),
            tostring(pts[2] and pts[2].X), tostring(pts[2] and pts[2].Z)))
        local x, z = Point(f)
        if x then
            local bone = f:GetBlueprint().Display.BuildAttachBone or 0
            local bx = f:GetPosition(bone)[1] - p[1]
            local sz = ship:GetBlueprint().SizeZ or 0
            T.note(string.format('the frigate\'s point: %.2f, %.2f from the factory (bone x %.2f, ship SizeZ %.2f)',
                x - p[1], z - p[3], bx, sz))
            if T.reforged then
                T.near('x is the build bone\'s offset', x - p[1], bx, 0.01)
                T.check('z is stretched by the ship\'s length', math.abs(math.abs(z - p[3]) - (1 + 0.1 * sz) * 8) < 0.01, true)
            end
        end
        T.waitFor(function() return not Alive(ship) or not ship:IsBeingBuilt() end, 60)
        local s0 = ship:GetPosition()
        local left = T.waitFor(function()
            local q = ship:GetPosition()
            return not Alive(ship) or VDist2(q[1], q[3], p[1], p[3]) > 12
        end, 30)
        T.note('the frigate left the dock within 30 s: ' .. tostring(left))
        if T.reforged then T.check('the frigate leaves the dock', left, true) end
        local next = T.waitFor(function()
            local b = f.UnitBeingBuilt
            return Alive(b) and b ~= ship and b:GetUnitId() == 'ues0103'
        end, 30)
        T.check('the factory starts the next frigate', next, true)
        T.clear({ f.UnitBeingBuilt, ship, f })
    end
    -- R-q5 Q25: the tech 2 and 3 naval factories' points (Reforged: the new values, Vanilla: the original's)
    Q3Tests['rolloff 3 naval points'] = function(T)
        local new = { urb0203 = { -3, 8 }, ueb0203 = { -2.5, 8 }, uab0203 = { -6, 8 }, xsb0203 = { 5.1, 8 },
                      urb0303 = { -3, 8 }, ueb0303 = { -3, 8 }, uab0303 = { -6, 8 }, xsb0303 = { 4.5, 8 } }
        local old = { urb0203 = { -2, 8 }, ueb0203 = { -2, 8 }, uab0203 = { -4, 10 }, xsb0203 = { -4, 10 },
                      urb0303 = { -2, 8 }, ueb0303 = { -3, 8 }, uab0303 = { -4, 10 }, xsb0303 = { -4, 10 } }
        for id, want in (T.reforged and new or old) do
            local pts = __blueprints[id] and __blueprints[id].Physics and __blueprints[id].Physics.RollOffPoints
            local ok = type(pts) == 'table' and pts[1] ~= nil
            for _, p in pts or {} do
                if p.X ~= want[1] or math.abs(p.Z) ~= want[2] then ok = false end
            end
            T.check((T.reforged and '' or 'Vanilla: ') .. id .. ' points X ' .. want[1] .. ', |Z| ' .. want[2], ok, true)
        end
    end
end
