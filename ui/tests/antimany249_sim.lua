-- (ours, 2026-12-29; TODO 249, review) callback AntiMany249: two anti-nukes against two and three nukes at once, one anti-nuke with
-- three missiles against three. An interceptor whose nuke is gone turns to the next one: that nuke must have the easier sphere too, and
-- (The game's own never do: one unit at a time may aim at a nuke, DesiredShooterCap, and an anti-nuke is Busy, takes no target, for 2 s
-- after a launch, while its shell without a target dies after 0.5 s. So in half of the rounds the test takes the nuke away from
-- its interceptor, as if another had struck it, and ends the Busy, as a mod's quicker anti-nuke would.)
-- no interceptor may pass the nuke it steers at (nearer than 15, then 3 ticks of growing distance = a miss).
-- After a turn a pass wider than 5.5 is only counted, no fault of the sphere: the next nuke stands inside the interceptor's turning circle
-- (29 at 90 a second and 180 degrees a second). It comes round again.
Callbacks.AntiMany249 = function(data)
    ForkThread(function()
        local home = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local W, H = GetMapSize()
        local toMid = math.atan2(H / 2 - home[3], W / 2 - home[1])
        local sx, sz = home[1] + 60 * math.cos(toMid), home[3] + 60 * math.sin(toMid)
        local function Land(dist, ang)
            for k = 0, 40 do for _, s in { 1, -1 } do
                local a = ang + s * k * 0.05
                local x, z = sx + dist * math.cos(a), sz + dist * math.sin(a)
                if x > 20 and z > 20 and x < W - 20 and z < H - 20 and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) < 0.01 then return x, z end
            end end
        end
        local function Sphere(nuke) local e = nuke:GetCollisionExtents() return e and (e.Max[1] - e.Min[1]) / 2 or 0 end
        local all = { shots = 0, missed = 0, turned = 0, small = 0, turnmiss = 0, wide = 0, down = 0, nukes = 0 }
        local kinds = { 'ueb2305', 'uab2305', 'urb2305', 'xsb2305' }
        for round = 0, 11 do for i, bp in { 'ueb4302', 'uab4302', 'urb4302', 'xsb4302' } do
            local force = round > 5
            local setup = ({ { force and 1 or 2, 2, 2 }, { 2, 3, 2 }, { 1, 3, 3 } })[math.mod(round, 3) + 1]  -- anti-nukes, nukes, missiles in each anti-nuke
            local antis, silos, nukes, shots = {}, {}, {}, {}
            for a = 1, setup[1] do
                local x, z = sx + 16 * (a - 1), sz + 6 * (a - 1)
                local u = CreateUnitHPR(bp, 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                table.insert(antis, u)
                local own = u:GetWeapon(1).CreateProjectile
                u:GetWeapon(1).CreateProjectile = function(self, m)
                    local p = own(self, m)
                    if p then table.insert(shots, { p = p, near = 1e9, grow = 0, turns = 0 }) end
                    return p
                end
            end
            for n = 1, setup[2] do
                local x, z = Land(220 + (force and 2 or 12) * n, toMid + (math.mod(round, 2) == 0 and 0.5 or -0.5) + 0.12 * n * (force and 1 or 1 + math.mod(round, 4)))
                local u = x and CreateUnitHPR(kinds[math.mod(i + (force and 0 or n) + round, 4) + 1], 2, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                if u then
                    table.insert(silos, u)
                    local own = u:GetWeapon(1).CreateProjectile
                    u:GetWeapon(1).CreateProjectile = function(self, m) local p = own(self, m) if p then table.insert(nukes, { p = p }) end return p end
                end
            end
            WaitTicks(5)
            for _, u in antis do u:GiveTacticalSiloAmmo(setup[3]) end
            for n, u in silos do
                u:GiveNukeSiloAmmo(1)
                local x, z = sx + (force and 4 or 12) * math.mod(n * round, 5), sz - (force and 4 or 10) * math.mod(n + round, 4)
                IssueNuke({ u }, { x, GetSurfaceHeight(x, z), z })
            end
            local t, live = 0, true
            local out = { missed = 0, turned = 0, small = 0, turnmiss = 0, wide = 0, down = 0 }
            while t < 900 and (live or t < 150) do
                -- (the nuke of the round's first two interceptors goes when they are 30 from it)
                if force then for k = 1, 2 do
                    local s = shots[k]
                    local m = s and not s.p:BeenDestroyed() and s.turns == 0 and s.p.ReforgedTarget
                    if m and not m:BeenDestroyed() and VDist3(m:GetPosition(), s.p:GetPosition()) < 30 then
                        m:Destroy()
                        s.p.ReforgedWeapon.unit:SetBusy(false)
                    end
                end end
                WaitTicks(1) t = t + 1
                live = false
                for _, n in nukes do
                    if not n.p:BeenDestroyed() then
                        live = true
                        local q = n.p:GetPosition()
                        n.h = q[2] - GetSurfaceHeight(q[1], q[3])
                    elseif not n.gone then
                        n.gone = true
                        if n.h < 5 then out.down = out.down + 1 end
                    end
                end
                for _, s in shots do if not s.p:BeenDestroyed() then
                    local m = s.p.ReforgedTarget
                    if m and not m:BeenDestroyed() then
                        if s.at ~= m then
                            if s.at then
                                s.turns = s.turns + 1 out.turned = out.turned + 1
                                if Sphere(m) < 3 or Sphere(m) > 4.4 then out.small = out.small + 1 end
                            end
                            s.at, s.near, s.grow, s.miss = m, 1e9, 0, nil
                        end
                        local d = VDist3(m:GetPosition(), s.p:GetPosition())
                        if d < s.near then s.near, s.grow = d, 0 else s.grow = s.grow + 1 end
                        if s.grow == 3 and s.near < 15 and not s.miss then
                            s.miss = true
                            if s.turns > 0 and s.near > 5.5 then out.wide = out.wide + 1 else
                                out.missed = out.missed + 1
                                if s.turns > 0 then out.turnmiss = out.turnmiss + 1 end
                            end
                            LOG(string.format('TEST note: passed %s at %.1f, sphere %.1f, turns %d', m:GetBlueprint().BlueprintId, s.near, Sphere(m), s.turns))
                        end
                    end
                end end
            end
            for k, v in out do all[k] = all[k] + v end
            all.shots, all.nukes = all.shots + table.getn(shots), all.nukes + table.getn(nukes)
            LOG(string.format('TEST %s %s%s: %d anti-nukes, %d nukes: %d interceptors, %d turned to another nuke (%d of those with the old sphere), %d passed a nuke, %d turned too wide, %d nukes came down',
                (out.missed + out.small + out.down == 0) and 'ok   ' or 'FAIL ', bp, force and ' nuke taken away' or '', setup[1], table.getn(nukes), table.getn(shots), out.turned, out.small, out.missed, out.wide, out.down))
            for _, list in { nukes, shots } do for _, e in list do if not e.p:BeenDestroyed() then e.p:Destroy() end end end
            for _, list in { antis, silos } do for _, u in list do if not u:BeenDestroyed() then u:Destroy() end end end
            WaitTicks(5)
        end end
        LOG(string.format('TEST done: %d failed (%d interceptors at %d nukes; turned %d, old sphere %d, passes missed %d, of them after a turn %d; turned too wide %d; nukes down %d)',
            all.missed + all.small + all.down, all.shots, all.nukes, all.turned, all.small, all.missed, all.turnmiss, all.wide, all.down))
        Sync.AntiMany249Done = true
    end)
end
