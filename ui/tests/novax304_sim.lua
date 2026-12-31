-- (ours, 2026-12-30; TODO 304) test callback Novax304: a centre built by an engineer has its satellite at once, for nothing; no second one by
-- giving, capturing or a script; a lost one is built and paid; the unit cap; an AI's order for one.
local fails, feed = 0, true
local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
local function Alive(u) return u and not u:BeenDestroyed() and not u:IsDead() end
local function Of(army, cat) local out = {} for _, u in GetArmyBrain(army):GetListOfUnits(cat, false) or {} do if Alive(u) then table.insert(out, u) end end return out end
local function N(army) return table.getn(Of(army, categories.xea0002)) end
local function Wait(f, s) for i = 1, s * 10 do if f() then return i / 10 end WaitTicks(1) end return f() and s or false end
Callbacks.Novax304 = function()
    ForkThread(function()
        local van = not rawget(_G, '__reforged_rules')
        local b = GetArmyBrain(1)
        local home = Of(1, categories.COMMAND)[1]:GetPosition()
        for a = 1, 2 do GetArmyBrain(a):GiveStorage('ENERGY', 2000000) GetArmyBrain(a):GiveStorage('MASS', 200000) end
        WaitTicks(2)
        local function Full(a) GetArmyBrain(a):GiveResource('ENERGY', 2000000) GetArmyBrain(a):GiveResource('MASS', 200000) end
        ForkThread(function() while true do if feed then Full(1) end WaitTicks(1) end end)
        -- flat places round home
        local spots = {}
        for r = 30, 160, 8 do for k = 0, 23 do
            local x, z = math.floor(home[1] + r * math.cos(k * 0.2618)) + 0.0, math.floor(home[3] + r * math.sin(k * 0.2618)) + 0.0
            if x > 20 and z > 20 and x < ScenarioInfo.size[1] - 20 and z < ScenarioInfo.size[2] - 20 and b:CanBuildStructureAt('xeb2402', { x, GetTerrainHeight(x, z), z }) then
                local ok = true
                for _, s in spots do if VDist2(s[1], s[3], x, z) < 26 then ok = false end end
                if ok then table.insert(spots, { x, GetTerrainHeight(x, z), z }) end
            end
        end end
        LOG('TEST note places ' .. table.getn(spots) .. ', vanilla ' .. tostring(van))
        local c1, s1 = __blueprints.xeb2402.Economy, __blueprints.xea0002.Economy
        LOG(string.format('TEST note costs: the centre %d mass %d energy, the satellite %d mass %d energy', c1.BuildCostMass, c1.BuildCostEnergy, s1.BuildCostMass, s1.BuildCostEnergy))
        -- 1. built by an engineer
        local p = spots[1]
        local e = CreateUnitHPR('uel0301', 1, p[1], p[2], p[3] + 9, 0, 0, 0)
        e:SetBuildRate(3000)
        Full(1)
        IssueBuildMobile({ e }, Vector(p[1], p[2], p[3]), 'xeb2402', {})
        local c
        Wait(function() local l = Of(1, categories.xeb2402) c = l[1] return c and not c:IsBeingBuilt() end, 60)
        if not c or c:IsBeingBuilt() then Check('the centre is built', false, c and c:GetFractionComplete()) Sync.Novax304Done = { failed = fails } return end
        Full(1)
        local mass0 = b:GetArmyStat('Economy_TotalConsumed_Mass', 0.0).Value
        local early = N(1)
        local function Sat() return van and c.Satellite or c.ReforgedSatellite end
        local t = Wait(function() return Alive(Sat()) end, 30)
        Check('the satellite is there (seconds after the centre)', t, t)
        local s = Sat()
        local t2 = Wait(function() return Alive(s) and s:GetParent() == s end, 30)
        Check('it flies out (seconds later)', t2 and s:GetParent() == s and not s:IsBeingBuilt(), t2)
        Check('exactly one', N(1) == 1, N(1))
        WaitSeconds(6)
        local spent = b:GetArmyStat('Economy_TotalConsumed_Mass', 0.0).Value - mass0
        Check('it cost nothing (mass used since)', spent < 100, spent)
        if van then Sync.Novax304Done = { failed = fails } return end
        Check('it flies high', s:GetPosition()[2] - GetTerrainHeight(s:GetPosition()[1], s:GetPosition()[3]) > 15, s:GetPosition()[2])
        Check('no other may be ordered', not c:CanBuild('xea0002') and c:GetNumBuildOrders(categories.SATELLITE) == 0 and not c:IsUnitState('Busy'), c:GetNumBuildOrders(categories.SATELLITE))
        Sync.Novax304Look = { id = c:GetEntityId(), what = 'satellite out', want = 0 } WaitSeconds(2)
        IssueMove({ s }, { p[1] + 20, 0, p[3] + 20 }) WaitSeconds(4)
        Check('it takes orders', VDist2(s:GetPosition()[1], s:GetPosition()[3], p[1], p[3]) > 5, VDist2(s:GetPosition()[1], s:GetPosition()[3], p[1], p[3]))
        -- 2. an AI's order for one while its satellite is out, or due: dropped, no double
        IssueBuildFactory({ c }, 'xea0002', 1) WaitSeconds(3)
        Check('an order beside the living satellite makes none', N(1) == 1, N(1))
        -- 3. given away, then captured back: one satellite, no free second
        local U = import('/lua/SimUtils.lua')
        local n = U.TransferUnitsOwnership({ c }, 2)
        c = n and n[1] WaitSeconds(12)
        Check('given: the new owner has one, the old none', N(2) == 1 and N(1) == 0, N(2) .. ' and ' .. N(1))
        local cap = CreateUnitHPR('uel0105', 1, p[1], p[2], p[3] + 10, 0, 0, 0) WaitTicks(2)
        c:OnCaptured(cap) WaitSeconds(12)
        Check('captured back: one here, none there', N(1) == 1 and N(2) == 0, N(1) .. ' and ' .. N(2))
        for _, u in Of(1, categories.xeb2402) do c = u end
        -- 4. lost: built and paid as before
        Full(1) c:SetBuildRate(s1.BuildTime / 20)  -- (20 s: the last ticks of a building are paid whole, 50 mass each here)
        mass0 = b:GetArmyStat('Economy_TotalConsumed_Mass', 0.0).Value
        c.ReforgedSatellite:Kill()
        Check('a lost one is ordered again', Wait(function() return c:GetNumBuildOrders(categories.SATELLITE) >= 1 or Alive(c.UnitBeingBuilt) end, 5), 'yes')
        Check('and launched', Wait(function() local x = c.ReforgedSatellite return Alive(x) and x:GetParent() == x end, 60), 'yes')
        spent = b:GetArmyStat('Economy_TotalConsumed_Mass', 0.0).Value - mass0
        Check('and paid (mass)', math.abs(spent - s1.BuildCostMass) < 300, spent)
        -- lost again before the arms have closed, and once on the cradle: the next one comes all the same
        c:SetBuildRate(s1.BuildTime / 4)
        for _, how in { 'let go', 'arms closing', 'on the cradle' } do
            local old
            c.ReforgedSatellite:Destroy()
            Wait(function() old = c.ReforgedSatellite return Alive(old) and (how == 'on the cradle' or old:GetParent() == old) end, 60)
            if how == 'arms closing' then WaitTicks(8) end
            if Alive(old) then old:Destroy() end
            Check('lost ' .. how .. ': the next is launched', Wait(function() local x = c.ReforgedSatellite return x ~= old and Alive(x) and x:GetParent() == x end, 60), 'yes')
            Wait(function() return not c:IsUnitState('Busy') end, 20) WaitTicks(5)
            Check('the centre is free again, one satellite', not c:IsUnitState('Busy') and N(1) == 1, N(1))
        end
        -- 5. made by a script, given away before its arms are open: the free one comes with the new owner, once; at the unit cap
        SetArmyUnitCap(2, GetArmyUnitCostTotal(2) + (__blueprints.xeb2402.General.CapCost or 1))
        p = spots[2]
        local d = CreateUnitHPR('xeb2402', 1, p[1], p[2], p[3], 0, 0, 0) WaitTicks(3)
        IssueBuildFactory({ d }, 'xea0002', 1)
        WaitTicks(3)
        n = U.TransferUnitsOwnership({ d }, 2) d = n and n[1]
        Check('a new centre given at once', Alive(d) and d:GetArmy() == 2, d and d:GetArmy())
        WaitSeconds(20)
        Check('its free satellite is the new owner\'s, one, at the full unit cap', N(2) == 1 and N(1) == 1 and Alive(d.ReforgedSatellite), N(2) .. ' and ' .. N(1) .. ', units ' .. GetArmyUnitCostTotal(2) .. ' of ' .. GetArmyUnitCap(2))
        -- 6. an order given while the arms open: one satellite only
        p = spots[3]
        d = CreateUnitHPR('xeb2402', 1, p[1], p[2], p[3], 0, 0, 0) WaitTicks(5)
        IssueBuildFactory({ d }, 'xea0002', 2) WaitSeconds(25)
        Check('an order while the arms open makes no second', N(1) == 2 and d:GetNumBuildOrders(categories.SATELLITE) == 0 and not d:IsUnitState('Busy'), N(1))
        d:Kill() WaitSeconds(2)
        Check('the centre dead, its satellite too', N(1) == 1, N(1))
        Sync.Novax304Done = { failed = fails }
    end)
end
