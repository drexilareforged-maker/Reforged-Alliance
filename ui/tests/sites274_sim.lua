-- (ours, 2026-12-30; TODO 114, 274) test callback Sites274: building sites near the commander, own and an enemy's; their places and ids go to
-- the interface (Sync.Sites274). 'look': what the simulation holds of them now.
local made = {}
local function Tell(name, u)
    local p = u and not u:IsDead() and u:GetPosition()
    return { name = name, id = u and not u:IsDead() and u:GetEntityId() or 'dead', x = p and p[1], y = p and p[2], z = p and p[3],
        fraction = u and not u:IsDead() and u:GetFractionComplete() or -1, army = u and not u:IsDead() and u:GetArmy() or -1,
        paused = u and not u:IsDead() and u:IsPaused() or false, bit = u and not u:IsDead() and u:GetScriptBit('RULEUTC_ShieldToggle') or false }
end
Callbacks.Sites274 = function(data)
    if data.what == 'look' then
        local out = {}
        for name, u in made do table.insert(out, Tell(name, u)) end
        Sync.Sites274 = out
        return
    end
    ForkThread(function()
        local home = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        ForkThread(function() while true do for a = 1, 2 do GetArmyBrain(a):GiveResource('ENERGY', 100000) GetArmyBrain(a):GiveResource('MASS', 10000) end WaitTicks(1) end end)
        -- a middle where all of them may stand, on flat ground
        local plan = { { 'ueb2302', -30, -22 }, { 'ueb2302', -10, -22 }, { 'ueb2302', 30, -22 }, { 'ueb0101', -30, 18 }, { 'ueb4202', 10, 14 }, { 'ueb1101', 10, -22 } }
        local X, Z
        for r = 35, 300, 6 do for k = 0, 23 do
            local x, z = math.floor(home[1] + r * math.cos(k * 0.2618)), math.floor(home[3] + r * math.sin(k * 0.2618))
            local ok = not X and x > 60 and z > 60 and x < ScenarioInfo.size[1] - 60 and z < ScenarioInfo.size[2] - 60
            for _, one in plan do
                local px, pz = x + one[2] + 0.5, z + one[3] + 0.5
                ok = ok and GetArmyBrain(1):CanBuildStructureAt(one[1], { px, GetTerrainHeight(px, pz), pz }) and
                    math.abs(GetTerrainHeight(px, pz) - GetTerrainHeight(px, pz + 7)) < 0.5 and GetSurfaceHeight(px, pz) == GetTerrainHeight(px, pz)
            end
            if ok then X, Z = x, z end
        end end
        if not X then LOG('TEST FAIL no flat ground') return end
        data.x, data.z = X, Z
        local function site(name, army, eng, id, dx, dz)
            local x, z = math.floor(data.x + dx) + 0.5, math.floor(data.z + dz) + 0.5
            local e = CreateUnitHPR(eng, army, x, GetTerrainHeight(x, z), z + 7, 0, 0, 0)
            if id then IssueBuildMobile({ e }, Vector(x, GetTerrainHeight(x, z), z), id, {}) end
            for i = 1, 150 do
                WaitTicks(1)
                local f = e.UnitBeingBuilt
                if not id then break end
                if f and not f:IsDead() then made[name] = f break end
            end
            made[name .. ' builder'] = e
            if id and not made[name] then LOG('TEST FAIL not begun: ' .. name) end
        end
        site('gun', 1, 'uel0309', 'ueb2302', -30, -22)
        site('gun2', 1, 'uel0309', 'ueb2302', -10, -22)
        site('enemy gun', 2, 'uel0309', 'ueb2302', 30, -22)
        site('factory', 1, 'uel0105', 'ueb0101', -30, 18)
        site('shield', 1, 'uel0208', 'ueb4202', 10, 14)
        local x, z = math.floor(data.x + 10) + 0.5, math.floor(data.z - 22) + 0.5
        made.power = CreateUnitHPR('ueb1101', 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        -- (an own scout beside the enemy's site, so that it is seen; a radar that upgrades)
        CreateUnitHPR('uel0101', 1, data.x + 24, GetTerrainHeight(data.x + 24, data.z - 12), data.z - 12, 0, 0, 0)
        x, z = data.x - 9.5, data.z + 14.5
        made.radar = CreateUnitHPR('ueb3101', 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        IssueUpgrade({ made.radar }, 'ueb3201')
        WaitTicks(20)
        local out = {}
        for name, u in made do table.insert(out, Tell(name, u)) end
        table.insert(out, { name = 'middle', x = X, y = GetTerrainHeight(X, Z), z = Z })
        Sync.Sites274 = out
    end)
end
