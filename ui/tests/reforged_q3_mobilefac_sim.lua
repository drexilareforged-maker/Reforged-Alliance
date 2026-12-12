-- Mobile factories (builder fact, 2026-12-11; clean-room F-sim-374 to 378). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua (see there); its interface side is ui/tests/reforged_q3_ui.lua (Sync.TestQ3Do).
local DoN = 0
-- asks the interface to act as the player (ui/tests/reforged_q3_ui.lua)
local function Do(r)
    DoN = DoN + 1
    r.n = DoN
    Sync.TestQ3Do = Sync.TestQ3Do or {}
    table.insert(Sync.TestQ3Do, r)
end

local function Dist(a, b)
    local p, q = a:GetPosition(), b:GetPosition()
    return VDist2(p[1], p[3], q[1], q[3])
end

local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

-- the factory f stands where it should behind its unit u (within `slack`: its anchor follows a tick behind)
local function OnBack(f, u, slack)
    local back = u:CalculateWorldPositionFromRelative({ 0, 0, -import('/lua/defaultunits.lua').ReforgedExFacBehind(u:GetBlueprint()) })
    local p = f:GetPosition()
    return VDist2(back[1], back[3], p[1], p[3]) < slack
end

-- the army's finished units of a blueprint, not held by anything
local function Free(T, id)
    local out = {}
    for _, u in ArmyBrains[T.army]:GetListOfUnits(categories[id], false) or {} do
        if Alive(u) and not u:IsBeingBuilt() and u:GetParent() == u then table.insert(out, u) end
    end
    return out
end

-- the nearest deep water to the player's start (at least `depth` deep), or nil
local function Water(T, depth)
    for r = 20, 240, 10 do
        for a = 0, 35 do
            local x = T.origin[1] + r * math.cos(a * 0.1745)
            local z = T.origin[3] + r * math.sin(a * 0.1745)
            if GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > depth then return { x, z } end
        end
    end
    return nil
end

-- the player's storage kept full while these checks run (the Fatboy's shield alone empties a starting army's
-- energy, and a stalled build barely moves); until the last check stops it
local rich = false
local function Rich(T, on)
    if not on then
        rich = false
        return
    end
    if rich then return end
    rich = true
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 20000)
    brain:GiveStorage('MASS', 5000)
    ForkThread(function()
        while rich do
            brain:GiveResource('ENERGY', 100000)
            brain:GiveResource('MASS', 100000)
            WaitTicks(1)
        end
    end)
end

-- the finished units stored in a carrier (the unit it is building hangs on it too)
local function StoredIn(c)
    local out = {}
    for _, u in c:GetCargo() or {} do
        if Alive(u) and not u:IsBeingBuilt() then table.insert(out, u) end
    end
    return out
end

-- the unit a factory starts on, once it has some progress and while it is still being built (nil after `seconds`)
local function Started(f, id, seconds)
    local got = nil
    for i = 1, seconds * 10 do
        local u = f.UnitBeingBuilt
        if Alive(u) and u:GetUnitId() == id and u:IsBeingBuilt() and u:GetFractionComplete() > 0 then
            got = u
            break
        end
        WaitTicks(1)
    end
    return got
end

-- F-sim-374, 375, 376: the Fatboy
Q3Tests['mobilefac 1 fatboy'] = function(T)
    local fat = T.spawn('uel0401', 0, 70)
    WaitTicks(5)
    if not T.reforged then
        T.check('Vanilla: the Fatboy has no factory of its own', fat.ReforgedExternalFactory == nil, true)
        T.check('Vanilla: no factory blueprint', __blueprints.uel0401f == nil, true)
        T.clear({ fat })
        return
    end
    Rich(T, true)
    local f = fat.ReforgedExternalFactory
    T.check('the Fatboy has its factory', Alive(f) or false, true)
    if not Alive(f) then
        T.clear({ fat })
        return
    end
    T.check('its factory is uel0401f', f:GetUnitId(), 'uel0401f')
    T.check('the factory cannot be targeted', f:IsValidTarget() and true or false, false)
    T.check('the factory cannot be damaged', f.CanTakeDamage, false)
    T.check('the factory model is drawn at 1.6', f:GetBlueprint().Display.UniformScale, 1.6)
    T.check('the factory is left out of a box over its unit', f:GetBlueprint().General.SelectionPriority, 6)
    WaitTicks(2)
    T.check('the factory stands just behind the Fatboy', OnBack(f, fat, 0.5), true)
    Do({ kind = 'factoryof', id = fat:GetEntityId(), want = f:GetEntityId() })
    Do({ kind = 'others', id = fat:GetEntityId(), want = f:GetEntityId() })
    Do({ kind = 'icon', bp = 'uel0401f' })
    WaitSeconds(3)  -- (the select button's check selects units in turn: done before the build order selects the Fatboy)
    -- the build menu's order to the Fatboy goes to its factory
    local asked = GetGameTick()
    Do({ kind = 'build', id = fat:GetEntityId(), bp = 'uel0101', count = 2 })
    T.check('an order to the standing Fatboy goes to its factory, which starts', T.waitFor(function()
        return f:IsUnitState('Building') and Alive(f.UnitBeingBuilt) and f.UnitBeingBuilt:GetUnitId() == 'uel0101'
    end, 6), true)
    T.note('the factory started ' .. (GetGameTick() - asked) .. ' ticks after the order was asked of the interface')
    T.check('the Fatboy itself does not build', fat:IsUnitState('Building'), false)
    T.check('the Fatboy had no orders of its own', table.getn(fat:GetCommandQueue() or {}), 0)    -- it moves and builds
    local x0, z0 = fat:GetPosition()[1], fat:GetPosition()[3]
    IssueMove({ fat }, T.pos(0, 110))
    T.check('it moves while its factory builds', T.waitFor(function()
        local p = fat:GetPosition()
        return VDist2(x0, z0, p[1], p[3]) > 3
    end, 8), true)
    T.check('the factory goes with it', OnBack(f, fat, 1), true)
    -- (the hook package "units" wraps the same class after this one: its crushing runs while it moves)
    if fat.ReforgedCrushThread ~= nil then
        T.check('the other hook of the Fatboy runs too (crushing while it moves)', true, true)
    else
        T.note('no crushing thread on the moving Fatboy (the hook package "units" is not in this tree)')
    end
    T.check('a scout is finished', T.waitFor(function() return Free(T, 'uel0101')[1] ~= nil end, 40), true)
    T.check('both are finished and let go', T.waitFor(function() return table.getn(Free(T, 'uel0101')) >= 2 end, 40), true)
    T.check('the factory is idle again', T.waitFor(function() return not f:IsUnitState('Building') and not f:IsUnitState('Busy') end, 10), true)
    -- paused together
    fat:SetPaused(true)
    WaitTicks(1)
    T.check('the Fatboy paused: its factory too', f:IsPaused() and true or false, true)
    f:SetPaused(false)
    WaitTicks(1)
    T.check('its factory unpaused: the Fatboy too', fat:IsPaused() and true or false, false)
    -- on the sea bed it may not build (its queue cleared), back on land it may again (F-sim-376)
    local sea = Water(T, 8)
    if sea then
        IssueStop({ fat })
        IssueBuildFactory({ f }, 'uel0303', 1)
        T.check('it starts a unit before the sea', Started(f, 'uel0303', 10) ~= nil, true)
        local lx, lz = fat:GetPosition()[1], fat:GetPosition()[3]
        local building = f.UnitBeingBuilt
        Warp(fat, { sea[1], GetTerrainHeight(sea[1], sea[2]), sea[2] })
        T.check('on the sea bed', T.waitFor(function() return fat:GetCurrentLayer() == 'Seabed' end, 5), true)
        T.check('on the sea bed its factory may not build', T.waitFor(function() return not f:CanBuild('uel0101') end, 3), true)
        T.check('and its queue is cleared', T.waitFor(function() return not f:IsUnitState('Building') end, 5), true)
        T.check('the unfinished unit is gone', T.waitFor(function() return not Alive(building) end, 3), true)
        Warp(fat, { lx, GetTerrainHeight(lx, lz), lz })
        T.check('back on land', T.waitFor(function() return fat:GetCurrentLayer() == 'Land' end, 8), true)
        T.note('the Fatboy is on the layer ' .. tostring(fat:GetCurrentLayer()))
        T.check('back on land its factory may build again', T.waitFor(function() return f:CanBuild('uel0101') end, 3), true)
        T.check('the factory is idle after the cleared queue', T.waitFor(function() return not f:IsUnitState('Busy') end, 5), true)
    else
        T.note('no deep water near the start: the sea bed is not checked')
    end
    -- killed while building: the unfinished unit dies, the factory goes, the killer is credited (F-sim-375); the
    -- death's blasts (F-sim-376)
    IssueBuildFactory({ f }, 'uel0303', 1)
    local titan = Started(f, 'uel0303', 10)
    T.check('it starts a bigger unit', titan ~= nil, true)
    T.waitFor(function() return titan and titan:GetFractionComplete() > 0.1 end, 10)
    local killer = T.spawn('url0107', 60, 70, T.enemy)
    WaitTicks(2)
    local before = killer.ReforgedVetMass or 0
    local worth = titan and titan:GetBlueprint().Economy.BuildCostMass * titan:GetHealth() / titan:GetMaxHealth() or 0
    fat:Kill(killer, 'Normal', 0)
    T.check('the Fatboy killed: the unfinished unit dies', T.waitFor(function() return not Alive(titan) end, 2), true)
    T.check('and its factory is gone', T.waitFor(function() return f:BeenDestroyed() end, 2), true)
    if killer.ReforgedAddVetMass then
        local credited = (killer.ReforgedVetMass or 0) - before
        T.check('its killer is credited the unfinished unit (at most a level)', credited > 0, true)
        LOG(string.format('TEST note the killer credited %.1f of the unfinished unit\'s %.1f', credited, worth))
    else
        T.note('no mass veterancy in this tree (the balance): the killer\'s credit is not checked')
    end
    T.check('its death blasts go off', T.waitFor(function() return (fat.ReforgedDeathBlasts or 0) >= 1 end, 3), true)
    for _, u in Free(T, 'uel0101') do u:Destroy() end
    T.clear({ fat, killer })
end

-- F-sim-374, 377: the CZAR stores what it builds, unless auto-deploy is on; a deploy order keeps the unit being built
Q3Tests['mobilefac 2 czar'] = function(T)
    if not T.reforged then
        T.note('Vanilla: the CZAR builds as the original')
        return
    end
    local czar = T.spawn('uaa0310', 0, -70)
    WaitTicks(5)
    local f = czar.ReforgedExternalFactory
    T.check('the CZAR has its factory', Alive(f) or false, true)
    if not Alive(f) then
        T.clear({ czar })
        return
    end
    T.check('auto-deploy starts off', czar.ReforgedAutoDeploy, nil)
    T.check('auto-deploy is no unit statistic', czar:GetStat('ReforgedAutoDeploy', -1).Value, -1)
    local function Cargo() return table.getn(StoredIn(czar)) end
    IssueBuildFactory({ f }, 'uaa0101', 1)
    T.check('a finished scout is stored', T.waitFor(function() return Cargo() == 1 end, 30), true)
    local stored = StoredIn(czar)[1]
    WaitTicks(3)
    T.check('the stored scout has no orders', stored and table.getn(stored:GetCommandQueue() or {}) or -1, 0)
    T.check('the factory is free again', T.waitFor(function() return not f:IsUnitState('Busy') end, 3), true)
    -- auto-deploy on, as the player's right click on the deploy button
    Do({ kind = 'autodeploy', ids = { czar:GetEntityId() } })
    T.check('right click: auto-deploy on', T.waitFor(function() return czar.ReforgedAutoDeploy == true end, 3), true)
    WaitTicks(3)
    Do({ kind = 'autodeploystate', id = czar:GetEntityId(), want = true })
    IssueBuildFactory({ f }, 'uaa0101', 1)
    local second = Started(f, 'uaa0101', 10)
    T.check('a second scout starts', second ~= nil, true)
    T.check('with auto-deploy on, the next scout flies off', T.waitFor(function()
        for _, u in Free(T, 'uaa0101') do
            if u == second then return true end
        end
        return false
    end, 30), true)
    T.check('the first one stays stored', Alive(stored) and stored:GetParent() == czar or false, true)
    T.check('and the second is not stored', Cargo(), 1)
    Do({ kind = 'autodeploy', ids = { czar:GetEntityId() } })
    T.check('right click again: auto-deploy off', T.waitFor(function() return czar.ReforgedAutoDeploy == nil end, 3), true)
    WaitTicks(3)
    Do({ kind = 'autodeploystate', id = czar:GetEntityId(), want = false })
    -- a deploy order while it builds: the stored scout goes, the unit being built stays (F-sim-376)
    IssueBuildFactory({ f }, 'uaa0303', 1)
    local asf = Started(f, 'uaa0303', 10)
    T.check('it starts an air superiority fighter', asf ~= nil, true)
    if asf then
        IssueTransportUnload({ czar }, czar:GetPosition())
        WaitSeconds(3)
        T.check('through a deploy order the unit being built is still being built', Alive(asf) and asf:IsBeingBuilt() or false, true)
        T.check('and still on the CZAR', Alive(asf) and asf:GetParent() == czar or false, true)
        T.check('and the factory still builds it', f.UnitBeingBuilt == asf and f:IsUnitState('Building') or false, true)
    end
    IssueClearCommands({ f })
    WaitTicks(3)
    for _, u in Free(T, 'uaa0101') do u:Destroy() end
    for _, u in Free(T, 'uaa0303') do u:Destroy() end
    T.clear({ czar })
end

-- F-sim-374, 377: a carrier and the Atlantis on water (the map's nearest water to the player's start)
Q3Tests['mobilefac 3 carrier'] = function(T)
    if not T.reforged then return end
    local found = Water(T, 6)
    if not found then
        T.note('no water near the start: the carriers are not checked')
        return
    end
    local carrier = CreateUnitHPR('uas0303', T.army, found[1], GetSurfaceHeight(found[1], found[2]), found[2], 0, 0, 0)
    WaitTicks(5)
    local f = carrier.ReforgedExternalFactory
    T.check('the Aeon carrier has its factory', Alive(f) or false, true)
    if not Alive(f) then
        T.clear({ carrier })
        return
    end
    Do({ kind = 'build', id = carrier:GetEntityId(), bp = 'uaa0101', count = 1 })
    T.check('its build order goes to its factory', T.waitFor(function() return f:IsUnitState('Building') end, 4), true)
    T.check('the finished aircraft is stored', T.waitFor(function() return table.getn(StoredIn(carrier)) == 1 end, 30), true)
    for _, u in carrier:GetCargo() or {} do u:Destroy() end
    T.clear({ carrier })
    -- the Atlantis: its factory goes with it (its own idle state lets go of what is on its root bone)
    local atl = CreateUnitHPR('ues0401', T.army, found[1], GetSurfaceHeight(found[1], found[2]), found[2], 0, 0, 0)
    WaitTicks(5)
    local g = atl.ReforgedExternalFactory
    T.check('the Atlantis has its factory', Alive(g) or false, true)
    if Alive(g) then
        local x0, z0 = atl:GetPosition()[1], atl:GetPosition()[3]
        IssueMove({ atl }, { T.origin[1], GetSurfaceHeight(T.origin[1], T.origin[3]), T.origin[3] })
        T.waitFor(function()
            local p = atl:GetPosition()
            return VDist2(x0, z0, p[1], p[3]) > 6
        end, 10)
        T.check('the factory goes with the Atlantis', OnBack(g, atl, 1), true)
        IssueStop({ atl })
        IssueBuildFactory({ g }, 'uea0102', 1)
        T.check('the Atlantis stores what it builds', T.waitFor(function() return table.getn(StoredIn(atl)) == 1 end, 30), true)
        -- killed while building: the unfinished unit dies (F-sim-375)
        IssueBuildFactory({ g }, 'uea0303', 1)
        local asf = Started(g, 'uea0303', 10)
        T.check('it starts an air superiority fighter', asf ~= nil, true)
        atl:Kill()
        T.check('the Atlantis killed: the unfinished fighter dies', T.waitFor(function() return not Alive(asf) end, 3), true)
        T.check('and its factory is gone', T.waitFor(function() return g:BeenDestroyed() end, 3), true)
    end
    T.clear({ atl })
end

-- F-sim-374, 378: the Tempest builds on the surface only
Q3Tests['mobilefac 4 tempest'] = function(T)
    if not T.reforged then return end
    local found = Water(T, 12)
    if not found then
        T.note('no deep water near the start: the Tempest is not checked')
        Rich(T, false)
        return
    end
    local tem = CreateUnitHPR('uas0401', T.army, found[1], GetSurfaceHeight(found[1], found[2]), found[2], 0, 0, 0)
    WaitTicks(5)
    local f = tem.ReforgedExternalFactory
    T.check('the Tempest has its factory', Alive(f) or false, true)
    if not Alive(f) then
        T.clear({ tem })
        Rich(T, false)
        return
    end
    T.check('on the surface its factory may build', f:CanBuild('uas0102') and true or false, true)
    IssueBuildFactory({ f }, 'uas0102', 1)
    T.check('it builds a ship', Started(f, 'uas0102', 10) ~= nil, true)
    T.check('the ship is finished, sent behind and let go', T.waitFor(function()
        local s = Free(T, 'uas0102')[1]
        return s ~= nil and Dist(s, tem) > 4
    end, 40), true)
    T.check('the factory is idle again', T.waitFor(function() return not f:IsUnitState('Busy') end, 5), true)
    IssueDive({ tem })
    T.check('dived: its factory may not build', T.waitFor(function() return not f:CanBuild('uas0102') end, 15), true)
    T.check('nor the Tempest itself', tem:CanBuild('uas0102') and true or false, false)
    T.check('it is under water', T.waitFor(function() return tem:GetCurrentLayer() == 'Sub' end, 20), true)
    WaitSeconds(1)
    IssueDive({ tem })
    T.check('surfaced: its factory may build again', T.waitFor(function() return f:CanBuild('uas0102') end, 30), true)
    T.note('the Tempest is on the layer ' .. tostring(tem:GetCurrentLayer()))
    T.check('and the Tempest itself', tem:CanBuild('uas0102') and true or false, true)
    for _, u in Free(T, 'uas0102') do u:Destroy() end
    T.clear({ tem })
    Rich(T, false)
end
