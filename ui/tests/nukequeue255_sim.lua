-- (ours, 2026-12-29; TODO 255) test callback NQ255: launchers of every faction and the Yolona Oss, three places; each launch is noted
-- with the place it goes to ('123' = one to each, in the order given).
local list, fails, at, site, eng = {}, 0, {}, nil, nil
local Launchers = { 'ueb2305', 'uab2305', 'urb2305', 'xsb2305', 'xsb2401', 'ueb2108', 'uab2108', 'urb2108', 'xsb2108' }
local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
local function Q(u) return table.getn(u:GetCommandQueue() or {}) end
local function Give(u, n) if u.T.nuke then u:GiveNukeSiloAmmo(n) else u:GiveTacticalSiloAmmo(n) end end
local function Ammo(u) return u.T.nuke and u:GetNukeSiloAmmoCount() or u:GetTacticalSiloAmmoCount() end
local function Watch(u, bp)
    u.T = { log = '', nuke = EntityCategoryContains(categories.NUKE, u), bp = bp }
    u:SetCanTakeDamage(false) u:SetCanBeKilled(false)
    for n = 1, u:GetWeaponCount() do
        local gun = u:GetWeapon(n) local own = gun.CreateProjectileAtMuzzle
        gun.CreateProjectileAtMuzzle = function(self, m)
            local p, best, far = self:GetCurrentTargetPos(), '?', 5
            for i, a in at do if p and VDist2(p[1], p[3], a[1], a[3]) < far then best = i end end
            u.T.log = u.T.log .. best
            return own(self, m)
        end
    end
end
local function Wait(test, seconds) local t = 0 while t < seconds * 10 and not test() do WaitTicks(5) t = t + 5 end end
local function All(test) return function() for _, u in list do if not test(u) then return false end end return true end end
local function Clear() for _, u in list do IssueClearCommands({ u }) u.T.log = '' end WaitTicks(150) for _, u in list do u:StopSiloBuild() Give(u, -Ammo(u)) end end

local Steps = {
    make = function()
        local h = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local cx, cz = GetMapSize() cx = cx / 2 cz = cz / 2
        local d = VDist2(cx, cz, h[1], h[3]) local dx, dz = (cx - h[1]) / d, (cz - h[3]) / d
        for i = 1, 3 do
            local x, z = h[1] + dx * 170 - dz * (i - 2) * 30, h[3] + dz * 170 + dx * (i - 2) * 30
            at[i] = { x, GetSurfaceHeight(x, z), z }
        end
        local ids = { at = at, nuke = {}, tml = {} }
        for i, bp in Launchers do
            local x, z = h[1] - 40 + i * 9, h[3] + 14
            local u = CreateUnitHPR(bp, 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            Watch(u, bp) u:SetAutoMode(false)
            table.insert(list, u) table.insert(u.T.nuke and ids.nuke or ids.tml, u:GetEntityId())
        end
        WaitTicks(20)
        Sync.NQ255 = ids
    end,
    kept = function()
        WaitTicks(20)
        for _, u in list do Check(u.T.bp .. ' without a missile keeps the three orders', Q(u) == 3 and u.T.log == '', 'queue ' .. Q(u) .. ' launched ' .. u.T.log) end
    end,
    one = function(i)
        for _, u in list do Give(u, 1 - Ammo(u)) end
        Wait(All(function(u) return Q(u) == 3 - i end), 60) WaitTicks(50)
        local want = string.sub('123', 1, i)
        for _, u in list do Check(u.T.bp .. ' missile ' .. i .. ' goes to place ' .. i, u.T.log == want and Q(u) == 3 - i, 'launched ' .. u.T.log .. ' queue ' .. Q(u)) end
    end,
    store = function() Clear() for _, u in list do Give(u, 3) end end,
    all = function()
        Wait(All(function(u) return Q(u) == 0 end), 300) WaitTicks(50)
        for _, u in list do Check(u.T.bp .. ' with three in store: one to each place', u.T.log == '123' and Q(u) == 0 and Ammo(u) == 0, 'launched ' .. u.T.log .. ' queue ' .. Q(u) .. ' store ' .. Ammo(u)) end
        Clear()
    end,
    stopped = function()
        for _, u in list do Check(u.T.bp .. ' Stop clears every order', Q(u) == 0, Q(u)) Give(u, 1 - Ammo(u)) end
        WaitTicks(300)
        for _, u in list do Check(u.T.bp .. ' launches nothing after Stop', u.T.log == '', 'launched ' .. u.T.log) end
        Clear()
    end,
    auto = function()
        ForkThread(function() while true do for _, r in { 'MASS', 'ENERGY' } do GetArmyBrain(1):GiveResource(r, 1000000) end WaitTicks(1) end end)
        GetArmyBrain(1):GiveStorage('MASS', 1000000) GetArmyBrain(1):GiveStorage('ENERGY', 10000000)
        -- (the order has started a missile at the usual speed, 300 s: begun again at 20 times that)
        for _, u in list do u:StopSiloBuild() local fast = u:GetBlueprint().Economy.BuildRate * 20 u.GetEconomyBuildRate = function() return fast end u.GetEnergyBuildAdjMod = function() return 0.001 end u.GetMassBuildAdjMod = u.GetEnergyBuildAdjMod u:SetAutoMode(true) end
        Wait(All(function(u) return Q(u) == 0 end), 240)
        for _, u in list do Check(u.T.bp .. ' building by itself: one to each place', u.T.log == '123' and Q(u) == 0, 'launched ' .. u.T.log .. ' queue ' .. Q(u)) end
        Wait(All(function(u) return Ammo(u) > 0 end), 120)
        for _, u in list do Check(u.T.bp .. ' goes on building by itself', Ammo(u) > 0 and u.T.log == '123', 'store ' .. Ammo(u) .. ' launched ' .. u.T.log) end
    end,
    site = function()
        local h = list[1]:GetPosition()
        eng = CreateUnitHPR('uel0309', 1, h[1], h[2], h[3] + 22, 0, 0, 0)
        IssueBuildMobile({ eng }, { h[1] + 8, h[2], h[3] + 30 }, 'ueb2305', {})
        local function Find() for _, u in GetArmyBrain(1):GetListOfUnits(categories.ueb2305, false) do if u ~= list[1] then site = u end end return site end
        Wait(Find, 60)
        IssueClearCommands({ eng })
        if site then
            WaitTicks(3) Watch(site, 'ueb2305 being built')
            for i = 1, 3 do IssueNuke({ site }, at[i]) end
        else Check('a launcher being built', false, 'none') end
    end,
    -- (the original refuses a launch order to a launcher that is still being built, 0x6efabe: so in Vanilla. Reforged keeps them since ui-110, TODO 304 point 6)
    sitekept = function()
        WaitTicks(20)
        Check(ScenarioInfo.Options.ReforgedMode == 'vanilla' and 'a launcher being built takes no orders and launches nothing' or 'a launcher being built keeps its orders and launches nothing', site:GetFractionComplete() < 1 and Q(site) == (ScenarioInfo.Options.ReforgedMode == 'vanilla' and 0 or 3) and site.T.log == '', 'built ' .. site:GetFractionComplete() .. ' queue ' .. Q(site) .. ' launched ' .. site.T.log)
    end,
    sitedone = function()
        eng:SetBuildRate(5000) IssueRepair({ eng }, site)
        Wait(function() return site:GetFractionComplete() >= 1 end, 100) WaitTicks(50)
        if ScenarioInfo.Options.ReforgedMode == 'vanilla' then for i = 1, 3 do IssueNuke({ site }, at[i]) end end WaitTicks(20)
        Check('finished, without a missile, it keeps them', site:GetFractionComplete() >= 1 and Q(site) == 3 and site.T.log == '', 'built ' .. site:GetFractionComplete() .. ' queue ' .. Q(site) .. ' launched ' .. site.T.log)
        Give(site, 3) Wait(function() return Q(site) == 0 end, 150)
        Check('with missiles: one to each place', site.T.log == '123' and Q(site) == 0, 'launched ' .. site.T.log .. ' queue ' .. Q(site))
    end,
    done = function() LOG('TEST done: ' .. fails .. ' failed in the simulation') end,
}
Callbacks.NQ255 = function(data)
    ForkThread(function()
        Steps[data.what](data.more)
        Sync.NQ255Stage = data.what
    end)
end
