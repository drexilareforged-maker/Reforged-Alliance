-- TEST ONLY (builder gameplay4, 2026-12-19): pins what the ORIGINAL game does for five reports that are the original's own
-- rules (nothing was changed): PR-92 engineers repair a shield (hp full, shield low: the shield rises), PR-97 a Dive order
-- is a queued order, done when it reaches the head, PR-98 the carriers' build lists, PR-99 the commander cannot be given a
-- building its new tech level has not made buildable yet (the original's IssueBuildMobile asks Unit:CanBuild at the issue),
-- PR-103 the start energy storage (4000 in the original and in Vanilla, 3900 by Reforged's balance table). Appended after
-- reforged_q3_kit_sim.lua (-SimTest). Both modes run it; the lines that differ by mode say so.
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
local function Feed(T)
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 1000000)
    brain:GiveStorage('MASS', 100000)
    local feed = { on = true }
    ForkThread(function()
        while feed.on do
            brain:GiveResource('ENERGY', 5000)
            brain:GiveResource('MASS', 500)
            WaitTicks(1)
        end
    end)
    return feed
end

Q3Tests['g4 0 safe'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
end

Q3Tests['g4 1 start storage (PR-103)'] = function(T)
    local cdr = ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]
    local bp = cdr:GetBlueprint()
    T.check('commander energy storage ' .. (T.reforged and '(Reforged balance table)' or '(the original)'), bp.Economy.StorageEnergy, T.reforged and 3900 or 4000)
    T.check('commander mass storage', bp.Economy.StorageMass, 650)
    T.check('commander energy production per second', bp.Economy.ProductionPerSecondEnergy, 20)
    T.check('commander mass production per second', bp.Economy.ProductionPerSecondMass, 1)
end

Q3Tests['g4 2 carriers (PR-98)'] = function(T)
    for _, c in ipairs({ { 'uas0303', 'uaa0204', 'uaa0103', 'uaa0304' }, { 'urs0303', 'ura0204', 'ura0103', 'ura0304' }, { 'xss0303', 'xsa0204', 'xsa0103', 'xsa0304' } }) do
        local car = T.spawn(c[1], 0, 80)
        WaitTicks(5)
        local builder = car
        local exf = T.reforged and import('/lua/defaultunits.lua').ReforgedExFacOf
        if exf and exf(car) then builder = exf(car) end
        T.check(c[1] .. ' builds its T2 bomber ' .. c[2], builder:CanBuild(c[2]) and true or false, true)
        -- (2026-12-19, rules1: in a Reforged game the carriers build every bomber they can hold, rules/52-carrier-bombers.lua;
        -- Vanilla keeps the original's AIR ANTINAVY, INTELLIGENCE, ANTIAIR)
        T.check(c[1] .. (T.reforged and ' builds' or ' does not build') .. ' the T1 bomber ' .. c[3], builder:CanBuild(c[3]) and true or false, T.reforged and true or false)
        T.check(c[1] .. (T.reforged and ' builds' or ' does not build') .. ' the T3 bomber ' .. c[4], builder:CanBuild(c[4]) and true or false, T.reforged and true or false)
        T.clear({ car })
    end
    local atl = T.spawn('ues0401', 0, 80)
    WaitTicks(5)
    local b = atl
    local exf = T.reforged and import('/lua/defaultunits.lua').ReforgedExFacOf
    if exf and exf(atl) then b = exf(atl) end
    T.check('the UEF Atlantis builds the T1 bomber', b:CanBuild('uea0103') and true or false, true)
    T.check('the UEF Atlantis builds the T3 bomber', b:CanBuild('uea0304') and true or false, true)
    T.clear({ atl })
end

Q3Tests['g4 3 enhancement then building (PR-99)'] = function(T)
    local feed = Feed(T)
    local cdr = ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]
    T.check('before: the commander cannot build a T2 power generator', cdr:CanBuild('ueb1201') and true or false, false)
    IssueScript({ cdr }, { TaskName = 'EnhanceTask', Enhancement = 'AdvancedEngineering' })
    IssueBuildMobile({ cdr }, T.pos(0, -70), 'ueb1201', {})
    T.check('the build order behind the enhancement is refused at the issue (queue holds the enhancement only)', table.getn(cdr:GetCommandQueue()), 1)
    T.check('the enhancement finishes', T.waitFor(function() return cdr:HasEnhancement('AdvancedEngineering') end, 150), true)
    T.check('after: the commander can build it', cdr:CanBuild('ueb1201') and true or false, true)
    IssueBuildMobile({ cdr }, T.pos(0, -70), 'ueb1201', {})
    T.check('and the order is taken', table.getn(cdr:GetCommandQueue()), 1)
    IssueClearCommands({ cdr })
    feed.on = false
end

Q3Tests['g4 4 dive is queued (PR-97)'] = function(T)
    local x, z = 16, 16
    local sub = CreateUnitHPR('ues0203', T.army, x, GetTerrainHeight(x, z), z, 0, 1.5708, 0)
    WaitSeconds(2)
    local layer0 = sub:GetCurrentLayer()
    IssueMove({ sub }, { x + 56, GetSurfaceHeight(x + 56, z), z })
    WaitSeconds(2)
    IssueDive({ sub })
    T.check('the Dive order is behind the Move in the queue', table.getn(sub:GetCommandQueue()), 2)
    WaitSeconds(2)
    T.check('while the Move goes on the layer is not changed', sub:GetCurrentLayer(), layer0)
    T.check('the queue empties', T.waitFor(function() return table.getn(sub:GetCommandQueue()) == 0 end, 40), true)
    T.check('the Dive was done when it reached the head: the layer changed', T.waitFor(function() return sub:GetCurrentLayer() ~= layer0 end, 12), true)
    T.clear({ sub })
end

Q3Tests['g4 5 engineers repair a shield (PR-92)'] = function(T)
    local feed = Feed(T)
    local a = T.spawn('ueb4202', -20, 40)
    local b = T.spawn('ueb4202', 20, 40)
    WaitSeconds(3)
    local engs = {}
    for i = 1, 3 do engs[i] = T.spawn('uel0309', -4 + i * 3, 20) end
    WaitSeconds(2)
    for _, g in ipairs({ a, b }) do g.MyShield:SetHealth(g, 0.2 * g.MyShield:GetMaxHealth()) end
    IssueRepair(engs, a)
    WaitSeconds(20)
    T.check('the repaired shield rose above its first 20 percent', a.MyShield:GetHealth() > 0.2 * a.MyShield:GetMaxHealth() + 150, true)
    T.check('the shield nobody repaired stays where it was', b.MyShield:GetHealth() < 0.2 * b.MyShield:GetMaxHealth() + 50, true)
    feed.on = false
    T.clear({ a, b }) T.clear(engs)
end
