-- (ours, 2026-12-30; TODO 304) test callback Aim304: guns and launchers under construction near the commander, their builders all but idle until
-- 'finish'; 'look' tells the interface what the simulation holds of each.
local made, builders, shots, X, Z = {}, {}, {}, nil, nil
local function Dead(u) return not u or u:BeenDestroyed() or u:IsDead() end
local function Look()
    local out = {}
    for name, u in made do
        local t = { name = name, id = 'dead', shots = shots[name] or 0 }
        if not Dead(u) then
            local p = u:GetPosition()
            t.id, t.x, t.y, t.z, t.fraction, t.army, t.paused = u:GetEntityId(), p[1], p[2], p[3], u:GetFractionComplete(), u:GetArmy(), u:IsPaused()
            t.q = {}
            for _, c in u:GetCommandQueue() or {} do table.insert(t.q, { type = c.commandType, x = c.x, z = c.z, target = c.targetId and true or false }) end
            t.nukes, t.tacs, t.work = u:GetNukeSiloAmmoCount(), u:GetTacticalSiloAmmoCount(), u:GetWorkProgress()
        end
        out[name] = t
    end
    Sync.Aim304 = out
end
Callbacks.Aim304 = function(data)
    if data.what == 'look' then return Look() end
    if data.what == 'finish' then
        for name, e in builders do if name == data.name and not Dead(e) then e:SetBuildRate(20000) end end
        return Look()
    end
    if data.what == 'ammo' then made[data.name]:GiveNukeSiloAmmo(1) return Look() end
    if data.what == 'script' then
        -- a script's orders: the computer player's site takes none, a finished building's orders are not touched
        local p = made.ai:GetPosition()
        IssueAttack({ made.ai }, { p[1] + 60, p[2], p[3] }) IssueUpgrade({ made.plant }, 'ueb1301')
        IssueAttack({ made.plant }, { p[1] + 60, p[2], p[3] }) IssueGuard({ made.gun }, made.done) IssueSiloBuildTactical({ made.tml })
        return Look()
    end
    ForkThread(function()
        local b = GetArmyBrain(1)
        local home = b:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        for a = 1, 2 do GetArmyBrain(a):GiveStorage('ENERGY', 9000000) GetArmyBrain(a):GiveStorage('MASS', 900000) end
        ForkThread(function() while true do for a = 1, 2 do GetArmyBrain(a):GiveResource('ENERGY', 9000000) GetArmyBrain(a):GiveResource('MASS', 900000) end WaitTicks(1) end end)
        local plan = { { 'gun', 1, 'ueb2302', -30, -22 }, { 'gun2', 1, 'ueb2302', -14, -22 }, { 'plant', 1, 'ueb1201', 2, -22 }, { 'power', 1, 'ueb1101', 14, -22, true },
            { 'tml', 1, 'ueb2108', -30, 14 }, { 'nuke', 1, 'ueb2305', -16, 14 }, { 'done', 1, 'ueb2303', 0, 14, true }, { 't2', 1, 'ueb2303', 8, 14 }, { 'ai', 2, 'ueb2303', 30, 14 } }
        for r = 35, 300, 6 do for k = 0, 23 do
            local x, z = math.floor(home[1] + r * math.cos(k * 0.2618)), math.floor(home[3] + r * math.sin(k * 0.2618))
            local ok = not X and x > 60 and z > 60 and x < ScenarioInfo.size[1] - 60 and z < ScenarioInfo.size[2] - 60
            for _, one in plan do
                local px, pz = x + one[4] + 0.5, z + one[5] + 0.5
                ok = ok and b:CanBuildStructureAt(one[3], { px, GetTerrainHeight(px, pz), pz }) and
                    math.abs(GetTerrainHeight(px, pz) - GetTerrainHeight(px, pz + 7)) < 0.5 and GetSurfaceHeight(px, pz) == GetTerrainHeight(px, pz)
            end
            if ok then X, Z = x, z end
        end end
        if not X then LOG('TEST FAIL no flat ground') return end
        for _, one in plan do
            local name, army, id = one[1], one[2], one[3]
            local x, z = math.floor(X + one[4]) + 0.5, math.floor(Z + one[5]) + 0.5
            if one[6] then
                made[name] = CreateUnitHPR(id, army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            else
                local e = CreateUnitHPR('uel0309', army, x, GetTerrainHeight(x, z), z + 7, 0, 0, 0)
                IssueBuildMobile({ e }, Vector(x, GetTerrainHeight(x, z), z), id, {})
                for i = 1, 150 do WaitTicks(1) if not Dead(e.UnitBeingBuilt) then made[name] = e.UnitBeingBuilt break end end
                e:SetBuildRate(0.1)
                builders[name] = e
                if not made[name] then LOG('TEST FAIL not begun: ' .. name) end
            end
        end
        for name, u in made do
            local key = name
            for n = 1, u:GetWeaponCount() do
                local w = u:GetWeapon(n) local own = w.CreateProjectileAtMuzzle
                if own then w.CreateProjectileAtMuzzle = function(self, m) shots[key] = (shots[key] or 0) + 1 return own(self, m) end end
            end
        end
        -- the places to shoot at: towards the map's middle
        local cx, cz = ScenarioInfo.size[1] / 2, ScenarioInfo.size[2] / 2
        local d = VDist2(cx, cz, X, Z)
        local function At(r, side) local x, z = X + (cx - X) / d * r - (cz - Z) / d * side, Z + (cz - Z) / d * r + (cx - X) / d * side return { x, GetSurfaceHeight(x, z), z } end
        -- an enemy's building in the tier 2 gun's reach
        local e = At(75, 0)
        made.enemy = CreateUnitHPR('ueb1301', 2, e[1], GetTerrainHeight(e[1], e[3]), e[3], 0, 0, 0)
        made.enemy:SetMaxHealth(1000000) made.enemy:SetHealth(made.enemy, 1000000)
        CreateUnitHPR('uel0101', 1, e[1] + 8, GetTerrainHeight(e[1] + 8, e[3]), e[3], 0, 0, 0)
        WaitTicks(20)
        Sync.Aim304At = { A = At(200, 0), B = At(200, 25), C = At(90, 20), D = At(90, -20), middle = { X, GetTerrainHeight(X, Z), Z } }
        Look()
    end)
end
