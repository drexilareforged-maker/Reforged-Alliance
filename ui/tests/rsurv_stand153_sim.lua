-- [rsstand] TODO 153 (2026-12-27): Reforged Survival, the enemies that stand still. TEST ONLY: appended to the scratch SimCallbacks.lua by the runner
-- (-SimTest). Options: Stand153Radius (the dome is held at this radius), Stand153 = 'census' (the wave's units on steep ground or cut off, right after
-- they are made, and how many stand still later), 'cliff' (all but two walkers are taken away, those two put side by side on a steep place),
-- 'fighters' (all but the wave's units that only hit aircraft are taken away). Lines "STAND153 ...".
do
    local o = ScenarioInfo.Options
    local how = o.Stand153
    local BeginSessionBefore = DoCallback
    local started = false
    function DoCallback(name, data, units)
        if name ~= 'TestStand153' or not CheatsEnabled() then return BeginSessionBefore(name, data, units) end
        if started then return end
        started = true
        local M = import('/moho64ui/reforged/rsurv_mode.lua')
        local Rs = import('/moho64ui/reforged/rsurv_sim.lua')
        local Units = import('/moho64ui/reforged/survival_units.lua')
        local brain = ArmyBrains[1]
        local function Steep(x, z)
            local h = GetTerrainHeight(x, z)
            return math.max(math.abs(GetTerrainHeight(x + 1.5, z) - h), math.abs(GetTerrainHeight(x - 1.5, z) - h),
                math.abs(GetTerrainHeight(x, z + 1.5) - h), math.abs(GetTerrainHeight(x, z - 1.5) - h)) / 1.5
        end
        local want = tonumber(o.Stand153Radius)
        ForkThread(function()
            while not IsGameOver() do
                WaitTicks(1)
                local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
                if cdr then cdr:SetCanTakeDamage(false) end
                if want and M.State and M.State.phase == 'build' then Rs.SetRadius(want) end
            end
        end)
        ForkThread(function()
            local last = 0
            while not IsGameOver() do
                WaitTicks(2)
                local S = M.State
                if S and S.phase == 'wave' and S.rsRound ~= last and not S.pending[1] and S.waveUnits > 0 then
                    last = S.rsRound
                    local t0 = GetGameTick()
                    local mine = {}
                    for _, u in S.units do if not u.Dead and u.ReforgedWave == last then table.insert(mine, u) end end
                    local land, steep, cut, far = 0, 0, 0, 0
                    local c = { Rs.Dome.x, GetTerrainHeight(Rs.Dome.x, Rs.Dome.z), Rs.Dome.z }
                    for _, u in mine do
                        if not EntityCategoryContains(categories.AIR, u) then
                            land = land + 1
                            local p = u:GetPosition()
                            if Steep(p[1], p[3]) > 0.75 then steep = steep + 1 end
                            if not u:CanPathTo(c) then cut = cut + 1 end
                            far = math.max(far, math.sqrt((p[1] - c[1]) * (p[1] - c[1]) + (p[3] - c[3]) * (p[3] - c[3])) - Rs.Dome.radius)
                        end
                    end
                    LOG(string.format("STAND153 round %d tick %d: dome %.0f, %d units, %d walkers: %d on steep ground, %d without a way in, the farthest %.0f beyond the edge; places full %s, moved %s",
                        last, t0, Rs.Dome.radius, table.getn(mine), land, steep, cut, far, tostring(S.rsFull), tostring(S.rsCutOff)))
                    if how == 'cutoff' then   -- (all but three units that landed without a way in are taken away)
                        local n = 0
                        for _, u in mine do
                            if n < 3 and not EntityCategoryContains(categories.AIR, u) and not u:CanPathTo(c) then n = n + 1 else u:Destroy() end
                        end
                        LOG("STAND153 cutoff: " .. n .. " units without a way in are left")
                    elseif how == 'cliff' then
                        local keep = {}
                        for _, u in mine do
                            if table.getn(keep) < 2 and EntityCategoryContains(categories.LAND * categories.DIRECTFIRE, u) and not EntityCategoryContains(categories.EXPERIMENTAL + categories.AIR, u) then table.insert(keep, u) else u:Destroy() end
                        end
                        local best, bs
                        for r = Rs.Dome.radius + 20, Rs.Dome.radius + 160, 8 do
                            for a = 0, 62 do
                                local x, z = c[1] + math.cos(a / 10) * r, c[3] + math.sin(a / 10) * r
                                if x > 20 and z > 20 and x < ScenarioInfo.size[1] - 20 and z < ScenarioInfo.size[2] - 20 then
                                    local s = math.min(Steep(x, z), Steep(x + 4, z), Steep(x, z + 4), Steep(x - 4, z), Steep(x, z - 4))
                                    if not bs or s > bs then best, bs = { x, z }, s end
                                end
                            end
                        end
                        for i, u in keep do
                            Warp(u, { best[1] + i * 2, GetTerrainHeight(best[1] + i * 2, best[2]), best[2] })
                            LOG(string.format("STAND153 cliff: %s put on a slope of %.2f at (%.0f, %.0f), a way in: %s", u:GetUnitId(), bs, best[1], best[2], tostring(u:CanPathTo(c))))
                        end
                    elseif how == 'fighters' then
                        local n = 0
                        for _, u in mine do
                            local caps = Units.Caps(u:GetUnitId())
                            if caps.aa and next(caps.ground) == nil and not caps.torpedo then n = n + 1 else u:Destroy() end
                        end
                        LOG("STAND153 fighters: " .. n .. " units that only hit aircraft are left")
                    end
                    local at = {}
                    ForkThread(function()
                        while not IsGameOver() and S.phase == 'wave' and S.rsRound == last do
                            WaitTicks(100)
                            local alive, still, lazy, where = 0, 0, 0, {}
                            for _, u in mine do
                                if not u.Dead and not u:BeenDestroyed() then
                                    alive = alive + 1
                                    local p = u:GetPosition()
                                    if how == 'cliff' or how == 'cutoff' then
                                        local w = u:GetWeapon(1)
                                        LOG(string.format("STAND153 cliff: at (%.1f, %.1f) slope %.2f, a way in %s, still %s, target %s, idle %s", p[1], p[3], Steep(p[1], p[3]), tostring(u:CanPathTo(c)),
                                            tostring(u.rsStill and GetGameTick() - u.rsStill), tostring(w and w:WeaponHasTarget() and w:GetCurrentTargetPos() and w:GetCurrentTargetPos()[1]), tostring(u:IsIdleState())))
                                    end
                                    local q = at[u]
                                    if q and (p[1] - q[1]) * (p[1] - q[1]) + (p[3] - q[2]) * (p[3] - q[2]) < 4 then
                                        still = still + 1
                                        local shoots = false
                                        for i = 1, u:GetWeaponCount() do
                                            local wep = u:GetWeapon(i)
                                            if wep and wep:WeaponHasTarget() then
                                                local t = wep:GetCurrentTargetPos()
                                                local r = (wep:GetBlueprint().MaxRadius or 0) + 6
                                                if t and (t[1] - p[1]) * (t[1] - p[1]) + (t[3] - p[3]) * (t[3] - p[3]) <= r * r then shoots = true end
                                            end
                                        end
                                        if not shoots then
                                            lazy = lazy + 1
                                            if table.getn(where) < 14 then
                                                table.insert(where, string.format("%s %s(%.0f,%.0f) s%.2f %s%s", u:GetUnitId(), tostring(u.SvRole), p[1], p[3], Steep(p[1], p[3]), u:IsIdleState() and 'idle' or 'order',
                                                    EntityCategoryContains(categories.AIR, u) and '' or (u:CanPathTo(c) and '' or ' NOWAY')))
                                            end
                                        end
                                    end
                                    at[u] = { p[1], p[3] }
                                end
                            end
                            LOG(string.format("STAND153 round %d +%ds: %d alive, %d still for 10 s, %d of them with nothing to shoot at: %s", last, (GetGameTick() - t0) / 10, alive, still, lazy, table.concat(where, '; ')))
                        end
                        LOG(string.format("STAND153 round %d over %d s after the wave (timer %s), refund %.0f", last, (GetGameTick() - t0) / 10, tostring(S.waveTimer), S.refund or 0))
                    end)
                end
            end
        end)
    end
end
