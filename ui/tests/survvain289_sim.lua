-- (ours, 2026-12-30; TODO 289) TEST ONLY. A base whose buildings hardly fall (1e6 health) round the first army's start; every 10 s each unit of the waves is
-- looked at: it has a target, stands (less than 2 from where it was) and the target's health and shields round it have not gone down: "in vain".
-- Options: VainLimit seconds; VainLife seconds a wave unit may live after its first target (240); VainShield 'on': two shields over the base
Callbacks.Vain289 = function()
    local o = ScenarioInfo.Options
    local Sv = import('/moho64ui/reforged/survival_sim.lua')
    local function Alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    ForkThread(function()
        while GetGameTick() < 150 do WaitTicks(1) end
        local S = Sv.State
        local b = ArmyBrains[1]
        local c = b:GetListOfUnits(categories.COMMAND, false)[1]
        c:SetCanTakeDamage(false)
        local p = c:GetPosition(); p = { p[1], p[2], p[3] }
        local list = { 'ueb0101', 'ueb0102', 'ueb1103', 'ueb1103', 'ueb1103', 'ueb1103', 'ueb1101', 'ueb1101', 'ueb1101', 'ueb1101', 'ueb1105', 'ueb1105', 'ueb1104', 'ueb1104', 'ueb2101', 'ueb2101', 'ueb2101', 'ueb2101', 'ueb2104', 'ueb2104', 'ueb3101' }
        if o.VainShield == 'on' then table.insert(list, 'ueb4202') table.insert(list, 'ueb4202') table.insert(list, 'ueb1301') end
        for i, id in list do
            local r, an = 10 + 5 * math.sqrt(i), i * 2.39996
            local x, z = S.clamp(p[1] + r * math.cos(an), p[3] + r * math.sin(an))
            local ok, u = pcall(CreateUnitHPR, id, b.Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            if ok and u then u:SetMaxHealth(1000000) u:SetHealth(u, 1000000) u:SetRegenRate(0) end
        end
        local limit, life = (tonumber(o.VainLimit) or 900) * 10, (tonumber(o.VainLife) or 240) * 10
        local looked, vain, long, seen, worst = 0, 0, {}, {}, {}
        local function ShieldSum()
            local n = 0
            for _, u in b:GetListOfUnits(categories.STRUCTURE * categories.SHIELD, false) do if u.MyShield then n = n + u.MyShield:GetHealth() end end
            return n
        end
        local sh = ShieldSum()
        while GetGameTick() < limit and not IsGameOver() do
            WaitTicks(100)
            local s2 = ShieldSum()
            for _, u in S.units do
                if Alive(u) and u.ReforgedWave and not EntityCategoryContains(categories.AIR, u) then
                    local aim
                    for i = 1, u:GetWeaponCount() do
                        local t = u:GetWeapon(i):GetCurrentTarget()
                        if t and t.GetHealth and t.GetPosition and Alive(t) then aim = t break end
                    end
                    local q = u:GetPosition()
                    if aim then
                        u.VFirst = u.VFirst or GetGameTick()
                        local hp = aim:GetHealth()
                        looked = looked + 1
                        if aim == u.VAim and aim ~= c and hp >= u.VHp and s2 >= sh and VDist2(q[1], q[3], u.VX, u.VZ) < 2 then
                            u.VN = (u.VN or 0) + 1
                            vain = vain + 1
                            if u.VN == 3 then
                                local a = aim:GetPosition()
                                local k = u:GetUnitId() .. '>' .. aim:GetUnitId()
                                long[k] = (long[k] or 0) + 1
                                table.insert(worst, string.format('%s at (%d,%d) h %.1f on %s of army %d %d away, h %.1f, layer %s, tick %d', u:GetUnitId(), q[1], q[3], q[2], aim:GetUnitId(), aim:GetArmy(), VDist2(q[1], q[3], a[1], a[3]), a[2], u:GetCurrentLayer(), GetGameTick()))
                            end
                        else u.VN = 0 end
                        u.VAim, u.VHp, u.VX, u.VZ = aim, hp, q[1], q[3]
                    else u.VAim, u.VN = nil, 0 end
                    seen[u:GetEntityId()] = true
                    if u.VFirst and GetGameTick() - u.VFirst > life then u:Kill() end
                end
            end
            sh = s2
        end
        local n, m = 0, 0
        for _ in seen do n = n + 1 end
        for k, v in long do m = m + v LOG('TEST note: 30 s in vain: ' .. k .. ' x ' .. v) end
        for i = 1, math.min(14, table.getn(worst)) do LOG('TEST note: ' .. worst[i]) end
        LOG(string.format('TEST done at tick %d, wave %d: %d units seen, %d looks at a unit with a target, %d in vain, %d units 30 s in vain', GetGameTick(), S.wave, n, looked, vain, m))
    end)
end
