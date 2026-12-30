-- (ours, 2026-12-29; TODO 270) test callback Harm270. Of round 1's wave one tank is left, put beside a building of the player's that can't die:
--   Harm270 = 'dud'    its shells do no damage: it has to go into the next wave after Tuning.Stand.gone seconds and end the round;
--             'siege'  they do: it has to stay until the wave's timer ends (it is a threat);
--             'shield' as siege, but all it hits is a bubble shield;
--             'normal' nothing is touched: the round's course (for comparing two versions of the scripts).
local function Check(what, ok, got) LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
Callbacks.Harm270 = function()
    local how = ScenarioInfo.Options.Harm270
    local M, Rs = import('/moho64ui/reforged/rsurv_mode.lua'), import('/moho64ui/reforged/rsurv_sim.lua')
    local cdr = ArmyBrains[1]:GetListOfUnits(categories.COMMAND, false)[1]
    cdr:SetCanTakeDamage(false)
    ForkThread(function()
        while not (M.State and M.State.phase == 'wave' and not M.State.pending[1] and M.State.waveUnits > 0) do WaitTicks(2) end
        local S = M.State
        local w, t0, mine = S.rsRound, GetGameTick(), {}
        for _, u in S.units do if not u.Dead and u.ReforgedWave == w then table.insert(mine, u) end end
        if how == 'normal' then
            while S.phase == 'wave' and S.rsRound == w do
                WaitTicks(50)
                local n, hp, x = 0, 0, 0
                for _, u in mine do if not u.Dead and not u:BeenDestroyed() then n = n + 1 hp = hp + u:GetHealth() x = x + u:GetPosition()[1] + u:GetPosition()[3] end end
                LOG(string.format('TEST course %d: %d alive, health %.2f, places %.3f, commander %.1f', GetGameTick() - t0, n, hp, x, cdr:GetHealth()))
            end
            Sync.Harm270 = true
            return
        end
        local tank
        for _, u in mine do
            if not tank and EntityCategoryContains(categories.LAND * categories.DIRECTFIRE - categories.SCOUT, u) then tank = u else u:Destroy() end
        end
        if not tank then LOG('TEST FAIL no tank in the wave') Sync.Harm270 = true return end
        local range = tank:GetWeapon(1):GetBlueprint().MaxRadius
        -- the place: the pair with the flattest line between
        local far, best, bh = range * 0.85, nil, nil
        for r = Rs.Dome.radius + 15, Rs.Dome.radius + 200, 6 do
            for a = 0, 62 do
                local x, z = Rs.Dome.x + math.cos(a / 10) * r, Rs.Dome.z + math.sin(a / 10) * r
                if S.goodGround(x, z) then
                    for b = 0, 15 do
                        local X, Z = x + math.cos(b * 0.3927) * far, z + math.sin(b * 0.3927) * far
                        if S.goodGround(X, Z) then
                            local h = -100
                            for i = 1, 9 do h = math.max(h, GetTerrainHeight(x + (X - x) * i / 10, z + (Z - z) * i / 10) - GetTerrainHeight(x, z) - (GetTerrainHeight(X, Z) - GetTerrainHeight(x, z)) * i / 10) end
                            h = -math.abs(h)
                            if not bh or h > bh then best, bh = { x, z, X, Z }, h end
                        end
                    end
                end
            end
        end
        local id = how == 'shield' and 'ueb4202' or 'ueb1201'
        local house = CreateUnitHPR(id, 1, best[3], GetTerrainHeight(best[3], best[4]), best[4], 0, 0, 0)
        house:SetMaxHealth(1000000) house:SetHealth(house, 1000000)
        ForkThread(function() while not house:BeenDestroyed() do ArmyBrains[1]:GiveResource('ENERGY', 100000) if house.MyShield then house.MyShield:SetHealth(house, house.MyShield:GetMaxHealth()) end WaitTicks(5) end end)
        local hits = 0
        if how == 'shield' then
            WaitTicks(2) local own = house.MyShield.OnDamage
            house.MyShield.OnDamage = function(self, ...) hits = hits + 1 return own(self, unpack(arg)) end
        end
        Warp(tank, { best[1], GetTerrainHeight(best[1], best[2]), best[2] })
        tank:SetMaxHealth(1000000) tank:SetHealth(tank, 1000000)
        local shots = 0
        for i = 1, tank:GetWeaponCount() do
            local gun = tank:GetWeapon(i) local own = gun.CreateProjectileAtMuzzle
            if how == 'dud' then gun:AddDamageMod(-gun:GetBlueprint().Damage) end
            if own then gun.CreateProjectileAtMuzzle = function(self, m) shots = shots + 1 return own(self, m) end end
        end
        LOG(string.format('TEST note: %s: %s, range %d, highest ground between %.1f, timer %s', how, tank:GetUnitId(), range, bh, tostring(S.waveTimer)))
        local since, aim = 0, false
        while S.phase == 'wave' and S.rsRound == w do
            WaitTicks(5)
            if not tank:BeenDestroyed() and not tank.Dead then
                aim = tank:GetWeapon(1):WeaponHasTarget()
                if math.mod(GetGameTick() - t0, 100) < 5 then
                    local p = tank:GetPosition()
                    LOG(string.format('TEST note: +%d s at (%.0f, %.0f), target %s, %d shots, harm %s, house lost %.0f', (GetGameTick() - t0) / 10, p[1], p[3], tostring(aim), shots, tostring(tank.rsHarm and tank.rsHarm - t0), 1000000 - house:GetHealth()))
                end
            end
        end
        local took = (GetGameTick() - t0) / 10
        local gone = S.rsStood or 0
        if how == 'dud' then Check('a last enemy whose shots do no harm goes into the next wave', gone == 1 and shots > 5 and took < 80 and S.refund > 0, string.format('%d taken, the round took %.0f s, %d shots, %d mass kept', gone, took, shots, S.refund))
        else Check('a last enemy that does harm stays a threat', gone == 0 and (how ~= 'shield' or hits > 20) and took >= S.waveTimer - 2, string.format('%d taken, the round took %.0f s of %s, %d shots, %d on the shield', gone, took, tostring(S.waveTimer), shots, hits)) end
        -- (how long the guns of all units that move need between two shots: the rule's time must be longer)
        for bid, bp in __blueprints do
            if type(bid) == 'string' and string.len(bid) == 7 and bp.Weapon and bp.Physics and (bp.Physics.MaxSpeed or 0) > 0 then
                for _, g in bp.Weapon do if (g.RateOfFire or 1) < 0.08 and g.RateOfFire > 0 then LOG(string.format('TEST gun %s %s: a shot in %.0f s, manual %s', bid, tostring(g.Label), 1 / g.RateOfFire, tostring(g.ManualFire))) end end
            end
        end
        Sync.Harm270 = true
    end)
end
