-- The Novax centre and its satellite (builder fact, 2026-12-11; clean-room F-sim-383). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua (see there).
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

-- the distance on the map between two units or places (a place has a first number; a unit has none)
local function Flat(a, b)
    local p = a[1] and a or a:GetPosition()
    local q = b[1] and b or b:GetPosition()
    return VDist2(p[1], p[3], q[1], q[3])
end

-- an army's satellites alive (being built or not)
local function Sats(army)
    local out = {}
    for _, u in ArmyBrains[army]:GetListOfUnits(categories.xea0002, false) or {} do
        if Alive(u) then table.insert(out, u) end
    end
    return out
end

-- where a unit is now (a copy: kept as it is when the unit moves on)
local function At(u)
    local p = u:GetPosition()
    return { p[1], p[2], p[3] }
end

-- the player's storage kept full while the checks run (a satellite costs 160000 energy)
local rich = false
local function Rich(T, on)
    if not on then
        rich = false
        return
    end
    if rich then return end
    rich = true
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 50000)
    brain:GiveStorage('MASS', 10000)
    ForkThread(function()
        while rich do
            brain:GiveResource('ENERGY', 100000)
            brain:GiveResource('MASS', 100000)
            WaitTicks(1)
        end
    end)
end

-- the satellite the centre starts on (nil after `seconds`)
local function Started(c, seconds)
    for i = 1, seconds * 10 do
        local u = c.UnitBeingBuilt
        if Alive(u) and u:GetUnitId() == 'xea0002' and u:IsBeingBuilt() and u:GetFractionComplete() > 0 then return u end
        WaitTicks(1)
    end
    return nil
end

-- a satellite built and launched by the centre (the order given here unless `ordered`); nil when it is not
local function Launched(T, c, ordered)
    if not ordered then IssueBuildFactory({ c }, 'xea0002', 1) end
    local sat = nil
    T.waitFor(function()
        local u = c.ReforgedSatellite or c.UnitBeingBuilt
        if Alive(u) and u:GetUnitId() == 'xea0002' then sat = u end
        return sat ~= nil
    end, 15)
    if not sat then return nil end
    if not T.waitFor(function() return Alive(sat) and not sat:IsBeingBuilt() and sat:GetParent() == sat end, 40) then return nil end
    return sat
end

Q3Tests['novax 1 centre'] = function(T)
    local c = T.spawn('xeb2402', 0, 40)
    WaitSeconds(8)
    if not T.reforged then
        T.check('Vanilla: the centre made its free satellite', T.waitFor(function() return Alive(c.Satellite) end, 15), true)
        T.check('Vanilla: no satellite link of ours', c.ReforgedSatellite == nil, true)
        T.check('Vanilla: the centre is no factory', EntityCategoryContains(categories.FACTORY, c), false)
        local s = c.Satellite
        if Alive(s) then s:Destroy() end
        T.clear({ c })
        return
    end
    -- (2026-12-30, TODO 304) the first one is there without cost, built, and flies out by itself; the later ones are built and paid
    T.check('its first satellite is there, built', T.waitFor(function() return Alive(c.ReforgedSatellite) and not c.ReforgedSatellite:IsBeingBuilt() end, 15), true)
    T.check('and is let go', T.waitFor(function() return Alive(c.ReforgedSatellite) and c.ReforgedSatellite:GetParent() == c.ReforgedSatellite end, 40), true)
    T.check('nothing is ordered for it', c:GetNumBuildOrders(categories.SATELLITE), 0)
    c.ReforgedSatellite:Destroy()
    WaitTicks(5)
    T.check('the centre is a factory', EntityCategoryContains(categories.FACTORY, c), true)
    T.check('it may build its satellite', c:CanBuild('xea0002'), true)
    Rich(T, true)
    c:SetBuildRate(__blueprints.xea0002.Economy.BuildTime / 5)  -- (5 s a satellite)
    local rally = T.pos(40, 40)
    IssueClearFactoryCommands({ c })
    IssueFactoryRallyPoint({ c }, rally)
    IssueBuildFactory({ c }, 'xea0002', 2)
    local sat = Started(c, 15)
    T.check('a satellite is begun', sat ~= nil, true)
    if not sat then
        Rich(T, false)
        T.clear({ c })
        return
    end
    T.check('it is built on the launch cradle', sat:GetParent() == c and Flat(sat, c:GetPosition('Attachpoint01')) < 1.5, true)
    T.check('it is finished', T.waitFor(function() return Alive(sat) and not sat:IsBeingBuilt() end, 20), true)
    WaitTicks(2)
    T.check('finished, it is held on the cradle while it is launched', sat:GetParent() == c, true)
    T.check('meanwhile the centre may not build another', c:CanBuild('xea0002'), false)
    local t0 = GetGameTick()
    T.check('it is let go', T.waitFor(function() return sat:GetParent() == sat end, 20), true)
    T.note('the launch took ' .. (GetGameTick() - t0) .. ' ticks')
    T.check('the second order is dropped', T.waitFor(function() return c:GetNumBuildOrders(categories.SATELLITE) == 0 end, 15), true)
    T.check('and no second satellite was begun', table.getn(Sats(T.army)), 1)
    local rp = c:GetRallyPoint()
    T.note("the centre's rally point " .. (rp and string.format('%.1f, %.1f', rp[1], rp[3]) or 'none') .. ', asked '
        .. string.format('%.1f, %.1f', rally[1], rally[3]) .. "; the satellite's orders: " .. table.getn(sat:GetCommandQueue() or {}))
    T.check('it goes to the rally point', T.waitFor(function() return Flat(sat, rally) < 8 end, 30), true)
    T.check('it is still untargetable', EntityCategoryContains(categories.UNTARGETABLE, sat), true)
    T.check('the centre is idle again', T.waitFor(function() return not c:IsUnitState('Busy') end, 20), true)
    T.check('and still may not build another', c:CanBuild('xea0002'), false)
    -- area damage hurts it, and kills it; the centre lives and orders a new one
    local enemy = T.spawn('uel0101', 80, 80, T.enemy)
    WaitTicks(1)
    local h0 = sat:GetHealth()
    DamageArea(enemy, sat:GetPosition(), 3, 30, 'Normal', false)
    WaitTicks(1)
    T.check('area damage hurts it', sat:GetHealth() < h0, true)
    DamageArea(enemy, sat:GetPosition(), 10, 100000, 'Normal', false)
    T.check('area damage kills it', T.waitFor(function() return sat.Dead or sat:BeenDestroyed() end, 2), true)
    T.check('the centre lives', Alive(c), true)
    T.check('the centre orders a new one by itself', T.waitFor(function()
        return c:GetNumBuildOrders(categories.SATELLITE) >= 1 or (Alive(c.UnitBeingBuilt) and c.UnitBeingBuilt ~= sat)
    end, 3), true)
    T.check('and may build it', c:CanBuild('xea0002'), true)
    -- destroyed: the same
    local sat2 = Launched(T, c, true)
    T.check('the new one is built and launched', sat2 ~= nil, true)
    if not sat2 then
        Rich(T, false)
        T.clear({ c, enemy })
        return
    end
    sat2:Destroy()
    T.check('destroyed, a new one is ordered', T.waitFor(function()
        return c:GetNumBuildOrders(categories.SATELLITE) >= 1 or Alive(c.UnitBeingBuilt)
    end, 3), true)
    -- killed standing still, it drifts as it falls
    local sat3 = Launched(T, c, true)
    T.check('a third is built and launched', sat3 ~= nil, true)
    if sat3 then
        T.waitFor(function() return Flat(sat3, rally) < 8 end, 30)
        local still = T.waitFor(function()
            local vx, vy, vz = sat3:GetVelocity()
            return vx * vx + vz * vz < 0.0004
        end, 20)
        T.check('it comes to a stop', still, true)
        local p0 = At(sat3)
        local h = p0[2] - GetSurfaceHeight(p0[1], p0[3])
        sat3:Kill()
        WaitTicks(10)
        T.check('killed, it falls (not gone at once)', sat3:BeenDestroyed(), false)
        local d10 = Flat(sat3, p0)
        LOG(string.format('TEST note killed %.1f above the ground; drifted %.2f in 10 ticks', h, d10))
        T.check('killed standing still, it drifts as it falls', d10 > 1.5, true)
        local last = At(sat3)
        T.waitFor(function()
            if not sat3:BeenDestroyed() then last = At(sat3) end
            return sat3:BeenDestroyed() or sat3:GetCurrentLayer() ~= 'Air'
        end, 20)
        LOG(string.format('TEST note it came down %.2f from where it was killed', Flat(last, p0)))
        T.check('a new one is ordered', T.waitFor(function()
            return c:GetNumBuildOrders(categories.SATELLITE) >= 1 or Alive(c.UnitBeingBuilt)
        end, 3), true)
    end
    -- given or captured, the centre takes its satellite along; a satellite is not given by itself
    local sat4 = Launched(T, c, true)
    T.check('a fourth is built and launched', sat4 ~= nil, true)
    if sat4 then
        local SimUtils = import('/lua/SimUtils.lua')
        local r = SimUtils.TransferUnitsOwnership({ sat4 }, T.ally)
        WaitTicks(1)
        T.check('a satellite is not given by itself', table.getn(r or {}) == 0 and Alive(sat4) and sat4:GetArmy() == T.army, true)
        r = SimUtils.TransferUnitsOwnership({ c }, T.ally)
        local nc = r and r[1]
        T.check('the centre is given (one unit answered)', table.getn(r or {}) == 1 and nc and nc:GetArmy() == T.ally, true)
        local ns = nc and nc.ReforgedSatellite
        T.check('its satellite went along', Alive(ns) and ns:GetArmy() == T.ally and ns.ReforgedCentre == nc, true)
        T.check('the old satellite is gone', T.waitFor(function() return sat4:BeenDestroyed() end, 2), true)
        T.check('the given centre may not build another', nc and nc:CanBuild('xea0002'), false)
        WaitSeconds(8)
        T.check('the given centre (an AI army\'s) orders none: it has its satellite', nc and nc:GetNumBuildOrders(categories.SATELLITE), 0)
        T.check('the given satellite lives', Alive(ns), true)
        -- captured back by an engineer of the player
        local eng = T.spawn('uel0105', 10, 20)
        WaitTicks(2)
        if nc then nc:OnCaptured(eng) end
        WaitTicks(2)
        local back = nil
        for _, u in ArmyBrains[T.army]:GetListOfUnits(categories.xeb2402, false) or {} do
            if Alive(u) then back = u end
        end
        T.check('captured, the centre changes army', back ~= nil, true)
        local bs = back and back.ReforgedSatellite
        T.check('captured, its satellite goes with it', Alive(bs) and bs:GetArmy() == T.army and bs.ReforgedCentre == back, true)
        -- the centre killed: its satellite falls (not destroyed at once)
        if back and Alive(bs) then
            back:Kill()
            WaitTicks(3)
            T.check('the centre killed: its satellite dies too', bs.Dead and true or false, true)
            T.check('and falls (not gone at once)', bs:BeenDestroyed(), false)
            T.check('and is gone once down', T.waitFor(function() return bs:BeenDestroyed() end, 30), true)
        end
        T.clear({ eng, back })
    end
    Rich(T, false)
    T.clear({ c, enemy })
    for _, a in { T.army, T.ally } do
        for _, u in ArmyBrains[a]:GetListOfUnits(categories.xeb2402 + categories.xea0002, false) or {} do
            if Alive(u) then u:Destroy() end
        end
    end
end

-- an AI army's centre has its first satellite free (TODO 304)
Q3Tests['novax 2 ai centre'] = function(T)
    if not T.reforged then return end
    local c = T.spawn('xeb2402', -40, 40, T.ally)
    T.check('an AI army\'s centre has its first satellite', T.waitFor(function() return Alive(c) and Alive(c.ReforgedSatellite) end, 20), true)
    WaitSeconds(3)
    T.check('and orders no second', c:GetNumBuildOrders(categories.SATELLITE), 0)
    local u = c.ReforgedSatellite
    T.clear({ u, c })
end

-- (2026-12-19, units2, PR-94) a player's centre builds and launches its first satellite with no order from the player
Q3Tests['novax 3 player first satellite by itself'] = function(T)
    if not T.reforged then return end
    Rich(T, true)
    local c = T.spawn('xeb2402', 40, 40)
    c:SetBuildRate(__blueprints.xea0002.Economy.BuildTime / 5)  -- (5 s a satellite)
    local sat = nil
    T.check('a satellite is begun with no order given', T.waitFor(function()
        local u = c.ReforgedSatellite or c.UnitBeingBuilt
        if Alive(u) and u:GetUnitId() == 'xea0002' then sat = u end
        return sat ~= nil
    end, 30), true)
    if sat then
        T.check('it is finished and launched', T.waitFor(function() return Alive(sat) and not sat:IsBeingBuilt() and sat:GetParent() == sat end, 60), true)
        T.check('exactly one satellite was made', table.getn(Sats(T.army)), 1)
        T.check('the centre may not build another', c:CanBuild('xea0002'), false)
    end
    Rich(T, false)
    T.clear({ sat, c })
end

-- (2026-12-19, units2, PR-96) after the centre is destroyed, where does its satellite fall? It was held out by the game's
-- own rule: the centre's death kills the satellite and it falls from where it hangs (Vanilla: straight down). Reforged
-- adds a random drift while it falls (package novax: ReforgedDriftThread, 0.2 to 0.5 a tick up to 20 s). Pinned, not changed.
Q3Tests['novax 4 where the satellite falls'] = function(T)
    local c = T.spawn('xeb2402', 40, 40)
    local sat
    if T.reforged then
        Rich(T, true)
        c:SetBuildRate(__blueprints.xea0002.Economy.BuildTime / 5)
        IssueBuildFactory({ c }, 'xea0002', 1)
        sat = Launched(T, c, true)
    else
        T.waitFor(function() return Alive(c.Satellite) end, 15)
        sat = c.Satellite
        WaitSeconds(15)
    end
    T.check('the satellite is out', sat ~= nil and Alive(sat), true)
    if not (sat and Alive(sat)) then Rich(T, false) T.clear({ c }) return end
    -- sent 120 away from its centre and given time to get there
    local goal = T.pos(160, 160)
    IssueMove({ sat }, goal)
    T.waitFor(function() return Flat(sat, goal) < 12 end, 60)
    WaitSeconds(3)
    local hang = At(sat)
    T.note(string.format('the satellite hangs at %.1f %.1f height %.1f (the centre at %.1f %.1f)', hang[1], hang[3], hang[2], c:GetPosition()[1], c:GetPosition()[3]))
    c:Kill()
    local last = hang
    for i = 1, 400 do
        WaitTicks(1)
        if sat.Dead or sat:BeenDestroyed() then break end
        last = At(sat)
    end
    T.waitFor(function() return sat:BeenDestroyed() end, 30)
    local fall = Flat(last, hang)
    T.note(string.format('the satellite last seen at %.1f %.1f height %.1f, %.1f from where it hung (%s)', last[1], last[3], last[2], fall, T.reforged and 'Reforged' or 'Vanilla'))
    T.check('the satellite died with its centre', sat.Dead or sat:BeenDestroyed(), true)
    if T.reforged then
        T.check('Reforged: it fell within 120 of where it hung (random drift)', fall < 120, true)
    else
        T.check('Vanilla (the game\'s own): it fell where it hung (within 6)', fall < 6, true)
    end
    Rich(T, false)
    T.clear({ c })
end
