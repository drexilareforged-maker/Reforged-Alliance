-- The Novax satellite is no bomb (builder rules1, 2026-12-19; players' 15.12 #14). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. The satellite whose centre dies falls from where it hangs; its crash used to deal
-- 3000 area damage (its DeathImpact weapon), so a satellite parked over an enemy base was a bomb. In a Reforged game
-- the crash now does no damage (the fall, the drift and the wreck stay). Vanilla keeps the original (the crash hurts).
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
local rich = false
local function Rich(T, on)
    if not on then rich = false return end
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
local function Launched(T, c)
    local sat = nil
    T.waitFor(function()
        local u = c.ReforgedSatellite or c.UnitBeingBuilt
        if Alive(u) and u:GetUnitId() == 'xea0002' then sat = u end
        return sat ~= nil
    end, 20)
    if not sat then return nil end
    if not T.waitFor(function() return Alive(sat) and not sat:IsBeingBuilt() and sat:GetParent() == sat end, 60) then return nil end
    return sat
end
Q3Tests['rs 0 safe'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
end
Q3Tests['rs 1 satellite over an enemy base'] = function(T)
    local c = T.spawn('xeb2402', 40, 40)
    local sat
    Rich(T, true)
    if T.reforged then
        c:SetBuildRate(__blueprints.xea0002.Economy.BuildTime / 5)
        IssueBuildFactory({ c }, 'xea0002', 1)
        sat = Launched(T, c)
    else
        T.waitFor(function() return Alive(c.Satellite) end, 15)
        sat = c.Satellite
        WaitSeconds(15)
    end
    T.check('the satellite is out', Alive(sat), true)
    if Alive(sat) then
        -- an enemy base under it: a ring of structures around the hanging point, all unable to be hurt by anything
        -- else, their health read before and after
        local goal = T.pos(180, 180)
        IssueMove({ sat }, goal)
        T.waitFor(function()
            local p = sat:GetPosition()
            return VDist2(p[1], p[3], goal[1], goal[3]) < 10
        end, 70)
        WaitSeconds(3)
        local hang = sat:GetPosition()
        local base = {}
        local army = T.enemy
        for dx = -9, 9, 3 do
            for dz = -9, 9, 3 do
                local x, z = hang[1] + dx, hang[3] + dz
                local u = CreateUnitHPR('ueb2101', army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                if u then table.insert(base, u) end
            end
        end
        WaitTicks(5)
        local before = 0
        for _, u in ipairs(base) do before = before + u:GetHealth() end
        T.note(string.format('%d enemy structures under the satellite (%.1f, %.1f), health %.0f', table.getn(base), hang[1], hang[3], before))
        -- (the random drift of the package is switched off for this check, so that it falls onto the structures; the
        -- crash of the package, or the game's own in Vanilla, is read when it happens)
        local crash = nil
        if T.reforged then
            sat.ReforgedDriftThread = function() end
            local oldCI = sat.ReforgedCrashImpact
            sat.ReforgedCrashImpact = function(self, with)
                if not crash then crash = { left = self.ReforgedCrash and self.ReforgedCrash.left, radius = self.ReforgedCrash and self.ReforgedCrash.radius, pos = self:GetPosition() } end
                return oldCI(self, with)
            end
        else
            local oldOI = sat.OnImpact
            sat.OnImpact = function(self, with, other)
                if not crash then crash = { left = 3000, radius = 2, pos = self:GetPosition() } end
                return oldOI(self, with, other)
            end
        end
        c:Kill()
        T.waitFor(function() return sat.Dead or sat:BeenDestroyed() end, 5)
        T.waitFor(function() return sat:BeenDestroyed() end, 60)
        WaitSeconds(2)
        local after = 0
        for _, u in ipairs(base) do if Alive(u) then after = after + u:GetHealth() end end
        local dead = 0
        for _, u in ipairs(base) do if not Alive(u) then dead = dead + 1 end end
        T.note(string.format('after the fall: health %.0f of %.0f, %d of %d structures destroyed; crash seen: %s', after, before, dead, table.getn(base),
            crash and string.format('damage %s radius %s at %.1f, %.1f height %.1f over the ground %.1f (it hung at %.1f, %.1f height %.1f)', tostring(crash.left), tostring(crash.radius), crash.pos[1], crash.pos[3], crash.pos[2], GetTerrainHeight(crash.pos[1], crash.pos[3]), hang[1], hang[3], hang[2]) or 'none'))
        -- (control B: the crash's own arguments, an instigator of army 1 and no friendly flag: does the field get hurt?)
        do
            local acu = ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]
            local pre = 0
            for _, u in ipairs(base) do if Alive(u) then pre = pre + u:GetHealth() end end
            DamageArea(acu, { hang[1], GetTerrainHeight(hang[1], hang[3]), hang[3] }, 2, 1000, 'Normal', nil)
            WaitTicks(3)
            local post = 0
            for _, u in ipairs(base) do if Alive(u) then post = post + u:GetHealth() end end
            T.note(string.format('control B: the same with an instigator of army %d and no friendly flag takes %.0f health off (army %d structures; allied %s)', T.army, pre - post, T.enemy, tostring(IsAlly(T.army, T.enemy))))
        end
        -- (the control: the same area damage given by hand, to see that this field of structures can be hurt at all)
        do
            local pre = 0
            for _, u in ipairs(base) do if Alive(u) then pre = pre + u:GetHealth() end end
            DamageArea(nil, { hang[1], GetTerrainHeight(hang[1], hang[3]), hang[3] }, 2, 1000, 'Normal', true)
            WaitTicks(3)
            local post = 0
            for _, u in ipairs(base) do if Alive(u) then post = post + u:GetHealth() end end
            T.note(string.format('control: 1000 area damage of radius 2 by hand at the same place takes %.0f health off the structures', pre - post))
            T.check('the control damage hurts the structures (the field is a fair test)', post < pre, true)
        end
        if T.reforged then
            T.check('Reforged: the satellite crashed (its impact was seen)', crash ~= nil, true)
            T.check('Reforged: the crash damage is 0', crash and crash.left, 0)
            T.check('Reforged: the enemy structures under it are unhurt', after >= before - 1 and dead == 0, true)
        else
            -- (the original's satellite is never given a fall: DestroyNoFallRandomChance 1.1, it blows up in the air; written down only)
            T.note('Vanilla (the original): ' .. (crash and 'it crashed' or 'it did not crash, it blew up in the air') .. '; structures destroyed ' .. dead)
        end
        T.clear(base)
    end
    Rich(T, false)
    T.clear({ c })
end
