-- (ours, 2026-12-29; TODO 239) test callback Units239, see units239.lua.
local R = rawget(_G, '__reforged_rules') and true or false
local fails, left, sites, only = 0, 0, {}, 'all'
local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
local function Note(s) LOG('TEST note: ' .. s) end
local function Make(bp, x, z) return CreateUnitHPR(bp, 1, x, GetTerrainHeight(x, z), z, 0, 0, 0) end
local function Part(name) return only == 'all' or only == name end
local function Run(f) left = left + 1 ForkThread(function() f() left = left - 1 end) end

-- the aura: a full tank keeps its health and the Hive beside it has nothing to repair once the raised maximum is filled
local function Aura(enh, x, z, away)
    local acu, tank, hive = Make('xsl0001', x, z), Make('xsl0201', x + 8, z), Make('xrb0104', x + 8, z + 10)
    local repairs = 0
    local own = hive.OnStartBuild
    hive.OnStartBuild = function(self, u, order) repairs = repairs + 1 return own(self, u, order) end
    acu:CreateEnhancement(enh)
    WaitSeconds(20)
    repairs = 0
    local lowMax, low, high, spent = 1e9, 1e9, 0, 0
    for i = 1, 600 do
        local h, m = tank:GetHealth(), tank:GetMaxHealth()
        lowMax = math.min(lowMax, m) low = math.min(low, h) high = math.max(high, m)
        spent = spent + hive:GetConsumptionPerSecondMass() / 10
        WaitTicks(1)
    end
    local said = string.format('lowest health %d, lowest maximum %d of %d, repairs begun %d, mass spent by the Hive %.1f', low, lowMax, high, repairs, spent)
    if R then
        -- (the share of the unit's own maximum, not of the one the aura raised: 10 and not 12 for the advanced one)
        local a, bb = acu:GetBlueprint().Enhancements[enh], tank:GetBlueprint().Defense
        local want, has = math.floor(math.min(bb.MaxHealth * a.RegenPerSecond, a.ReforgedRegenCaps.TECH1) + 0.5), 0
        for _, v in tank.Buffs.Affects.Regen or {} do has = has + v.Add * v.Count end
        Check(enh .. ': the regeneration is the share of the plain maximum', has == want, has .. ' wanted ' .. want .. ' of ' .. bb.MaxHealth)
        Check(enh .. ': the full tank stays full for 60 s', low == high and lowMax == high, said)
        Check(enh .. ': the Hive has nothing to repair', repairs == 0, repairs)
        local bp = tank:GetBlueprint().Defense.MaxHealth
        Check(enh .. ': the maximum is raised', high > bp, high .. ' of ' .. bp)
        Warp(tank, Vector(x + away, GetTerrainHeight(x + away, z), z))
        WaitSeconds(12)
        Check(enh .. ': a tank that left the aura loses it', tank:GetMaxHealth() == bp and tank:GetHealth() <= bp, tank:GetHealth() .. ' of ' .. tank:GetMaxHealth())
    else Note(enh .. ' (Vanilla): ' .. said) end
end

-- artillery alone and with a tier 3 power generator on each side
local function Artillery(bp, gap, aim, x, z)
    local function Gun(x, z, gens)
        local u = Make(bp, x, z)
        if gens then for _, d in { { gap, 0 }, { -gap, 0 }, { 0, gap }, { 0, -gap } } do Make('urb1301', x + d[1], z + d[2]) end end
        u.T = {}
        for n = 1, u:GetWeaponCount() do
            local gun = u:GetWeapon(n) local own = gun.CreateProjectileAtMuzzle
            gun.CreateProjectileAtMuzzle = function(self, m) table.insert(u.T, GetGameTick()) return own(self, m) end
        end
        return u
    end
    local alone, four = Gun(x, z, false), Gun(x + 40, z, true)
    Check(bp .. ': the guns stand on land', alone:GetCurrentLayer() == 'Land' and four:GetCurrentLayer() == 'Land', alone:GetCurrentLayer() .. ' ' .. four:GetCurrentLayer())
    WaitSeconds(3)
    for _, u in { alone, four } do
        u:SetFireState(0)
        local p = u:GetPosition()
        IssueAttack({ u }, Vector(p[1] + aim[1], GetSurfaceHeight(p[1] + aim[1], p[3] + aim[2]), p[3] + aim[2]))
    end
    WaitSeconds(60)
    for i, u in { alone, four } do
        local w, p = u:GetWeapon(1), u:GetPosition()
        if table.getn(u.T) == 0 then Note(string.format('%s number %d has not fired: at %.1f %.1f %.1f, dead %s, orders %d, can fire %s, state %s', bp, i, p[1], p[2], p[3],
            tostring(u.Dead), table.getn(u:GetCommandQueue() or {}), tostring(w:CanFire()), tostring(w.IdleState and w.EconDrain))) end
    end
    WaitSeconds(100)
    local function Every(u)
        local n = table.getn(u.T)
        return n > 2 and (u.T[n] - u.T[1]) / (n - 1) / 10 or 0, n
    end
    local function Buffs(u, kind) local n = 0 for _, b in u.Buffs.Affects[kind] or {} do n = n + b.Count end return n end
    local a, na = Every(alone) local b, nb = Every(four)
    Note(string.format('%s: alone a shot every %.2f s (%d shots), with four generators every %.2f s (%d shots); bonuses on it: rate of fire %d, energy of the shot %d',
        bp, a, na, b, nb, Buffs(four, 'RateOfFire'), Buffs(four, 'EnergyWeapon')))
end

-- a centre's satellite: when it is there, finished and let go
local function Satellite(how, c, from)
    local first, done, out
    for i = 1, 2500 do
        local s = c.Satellite or c.ReforgedSatellite or c.UnitBeingBuilt
        if s and not s:BeenDestroyed() and s:GetUnitId() == 'xea0002' then
            local t = (GetGameTick() - from) / 10
            first = first or t
            if not done and s:GetFractionComplete() >= 1 then done = t end
            if done and s:GetParent() == s then out = t break end
        end
        WaitTicks(1)
    end
    if not out then
        local q = c:GetCommandQueue() or {}
        Note(string.format('dead %s, health %s, finished %s, at %.0f %.0f, orders %d, build orders %d, can build %s, focus %s, busy %s, idle %s, paused %s', tostring(c.Dead), tostring(c:GetHealth()),
            tostring(c:GetFractionComplete()), c:GetPosition()[1], c:GetPosition()[3], table.getn(q), R and c:GetNumBuildOrders(categories.SATELLITE) or 0, tostring(R and c:CanBuild('xea0002')),
            tostring(c:GetFocusUnit()), tostring(c:IsUnitState('Busy')), tostring(c:IsIdleState()), tostring(c:IsPaused())))
    end
    Note(string.format('%s: satellite begun after %s s, finished after %s s, free after %s s', how, tostring(first), tostring(done), tostring(out)))
    Check(how .. ': the satellite comes by itself', out ~= nil, out)
end

Callbacks.Units239 = function(data)
    local b = GetArmyBrain(1)
    if data.what == 'make' then
        only = data.only
        local x, z = b:GetArmyStartPos()
        local mx, mz = GetMapSize()
        local sx, sz = x < mx / 2 and 1 or -1, z < mz / 2 and 1 or -1
        x, z = math.floor(x) + 0.5, math.floor(z) + 0.5
        sites = { x = x, z = z, sx = sx, sz = sz }
        b:GiveStorage('ENERGY', 1000000) b:GiveStorage('MASS', 100000)
        ForkThread(function() while true do b:GiveResource('MASS', 100000) b:GiveResource('ENERGY', 1000000) WaitTicks(1) end end)
        local nx, nz = x + sx * 50, z + sz * 15
        Sync.Units239 = { novax = Part('novax') and { nx, GetSurfaceHeight(nx, nz), nz } or nil, any = true }
    elseif data.what == 'watch' then
        local s = sites
        Note((R and 'Reforged' or 'Vanilla') .. ' game')
        if Part('novax') then
            local c = b:GetListOfUnits(categories.xeb2402, false)[1]
            Check('the create-unit command made a centre', c ~= nil, c and c:GetUnitId())
            if c then Run(function() Satellite('centre from the create-unit command', c, GetGameTick()) end) end
            Run(function()
                local e = Make('uel0301', s.x + s.sx * 20, s.z + s.sz * 86)
                e:SetBuildRate(100000)
                local at = Vector(s.x + s.sx * 20, 0, s.z + s.sz * 100) at[2] = GetTerrainHeight(at[1], at[3])
                IssueBuildMobile({ e }, at, 'xeb2402', {})
                local built
                for i = 1, 600 do
                    for _, u in b:GetListOfUnits(categories.xeb2402, false) do if u ~= c and u:GetFractionComplete() >= 1 then built = u end end
                    if built then break end
                    WaitTicks(1)
                end
                Check('a support commander built a centre', built ~= nil, built and built:GetUnitId())
                if built then Satellite('centre that was built', built, GetGameTick()) end
            end)
        end
        if Part('aura') then
            Run(function() Aura('RegenAura', s.x + s.sx * 30, s.z - s.sz * 30, s.sx * -60) end)
            Run(function() Aura('AdvancedRegenAura', s.x + s.sx * 130, s.z - s.sz * 30, s.sx * 90) end)
        end
        if Part('arty') then
            local far, near = { s.sx * 400, 0 }, { s.sx * 90, 0 }
            Run(function() Artillery('urb2302', 8, far, s.x + s.sx * 60, s.z + s.sz * 60) end)
            Run(function() Artillery('ueb2303', 5, near, s.x + s.sx * 100, s.z + s.sz * 100) end)
            Run(function() Artillery('xab2307', 9, far, s.x + s.sx * 100, s.z + s.sz * 140) end)
        end
        ForkThread(function()
            while left > 0 do WaitTicks(5) end
            LOG('TEST done: ' .. fails .. ' failed') Sync.Units239Done = true
        end)
    end
end
