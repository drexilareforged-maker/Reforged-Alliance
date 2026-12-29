-- (ours, 2026-12-29; TODO 249) callback Anti249: for each faction's anti-nuke, nukes of every faction from two directions and two
-- distances, aimed at it or past it. A miss = the nuke still flies 3 ticks after the interceptor was nearest to it. Prints the nearest
-- distance (at the ticks' ends), the tick and the height of the nuke's end; judges that every first pass hits.
Callbacks.Anti249 = function(data)
    ForkThread(function()
        local missed, cases, unhit = 0, 0, 0
        local home = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local W, H = GetMapSize()
        local toMid = math.atan2(H / 2 - home[3], W / 2 - home[1])
        local sx, sz = home[1] + 60 * math.cos(toMid), home[3] + 60 * math.sin(toMid)
        local function Land(dist, ang)  -- a dry place at that distance, turned from the wanted angle as little as needed
            for k = 0, 40 do for _, s in { 1, -1 } do
                local a = ang + s * k * 0.05
                local x, z = sx + dist * math.cos(a), sz + dist * math.sin(a)
                if x > 20 and z > 20 and x < W - 20 and z < H - 20 and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) < 0.01 then return x, z, a end
            end end
        end
        local nukes = { 'ueb2305', 'uab2305', 'urb2305', 'xsb2305' }
        for i, bp in { 'ueb4302', 'uab4302', 'urb4302', 'xsb4302' } do
            for c = 0, 15 do
                local dist, side = (c > 7) and 420 or 220, (math.mod(c + i, 2) == 0) and 0.5 or -0.5
                local x, z, ang = Land(dist, toMid + side)
                local across = ({ 0, 15, 30, 45, 60, 70, 75, 80 })[math.mod(c, 8) + 1]  -- how far aside of the anti-nuke the nuke is aimed
                local y = GetTerrainHeight(sx, sz)
                local anti = CreateUnitHPR(bp, 1, sx, y, sz, 0, 0, 0)
                local silo = x and CreateUnitHPR(nukes[math.mod(i + c + math.floor(c / 4), 4) + 1], 2, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                if anti and silo then
                    WaitTicks(5)
                    silo:GiveNukeSiloAmmo(1)
                    local aim = { sx - across * math.sin(ang), 0, sz + across * math.cos(ang) }
                    aim[2] = GetSurfaceHeight(aim[1], aim[3])
                    local nuke, shot
                    local own = silo:GetWeapon(1).CreateProjectile
                    silo:GetWeapon(1).CreateProjectile = function(self, m) local p = own(self, m) nuke = p return p end
                    local own2 = anti:GetWeapon(1).CreateProjectile
                    anti:GetWeapon(1).CreateProjectile = function(self, m) local p = own2(self, m) shot = p return p end
                    IssueNuke({ silo }, aim)
                    -- (the anti-nuke's missile is ready early, or only when the nuke is that near: the place of the meeting within a tick
                    -- decides, and with a ready missile it is nearly the same at one height of the ground)
                    local ready = (math.mod(c, 8) > 1 or c < 8) and 999 or 60 - 3 * c - i
                    local t, armed = 0, false
                    while not shot and t < 900 and not (nuke and nuke:BeenDestroyed()) do
                        if not armed and (ready == 999 or (nuke and t > 100 and VDist2(nuke:GetPosition()[1], nuke:GetPosition()[3], sx, sz) < ready)) then
                            armed = true anti:GiveTacticalSiloAmmo(1)
                        end
                        WaitTicks(1) t = t + 1
                    end
                    local name = string.format('%s against %s, %d away, aimed %d aside, ready %d', bp, silo:GetBlueprint().BlueprintId, dist, across, ready)
                    if not shot then LOG('TEST note: ' .. name .. ': no launch')
                    else
                        cases = cases + 1
                        local n = nuke:GetPosition()
                        local far, near, at, k, nh, grow, miss = VDist2(n[1], n[3], sx, sz), 1e9, 0, 0, 0, 0, nil
                        while not nuke:BeenDestroyed() and k < 400 do
                            n = nuke:GetPosition()
                            nh = n[2] - GetSurfaceHeight(n[1], n[3])
                            if not shot:BeenDestroyed() then
                                local d = VDist3(n, shot:GetPosition())
                                if d < near and not miss then near, at, grow = d, k, 0 else grow = grow + 1 end
                                if grow == 3 and not miss then miss = near end
                            end
                            WaitTicks(1) k = k + 1
                        end
                        if miss then missed = missed + 1 end
                        if not nuke:BeenDestroyed() or nh < 5 then unhit = unhit + 1 end
                        LOG(string.format('TEST %s %s: launched at %.0f, nearest %.1f at tick %d, nuke gone at tick %d, height %.0f', miss and 'FAIL ' or 'ok   ',
                            name, far, near, at, k, nh))
                    end
                    if nuke and not nuke:BeenDestroyed() then nuke:Destroy() end
                    if shot and not shot:BeenDestroyed() then shot:Destroy() end
                end
                if anti and not anti:BeenDestroyed() then anti:Destroy() end
                if silo and not silo:BeenDestroyed() then silo:Destroy() end
                WaitTicks(5)
            end
        end
        LOG('TEST done: ' .. missed .. ' failed (first passes missed, of ' .. cases .. '; nukes that came down: ' .. unhit .. ')')
        Sync.Anti249Done = true
    end)
end
