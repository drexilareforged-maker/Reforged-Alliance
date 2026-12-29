-- (ours, 2026-12-29; TODO 249) callback Slow249: which sphere a nuke has when anti-nukes of two speeds are after it (a mod's slow
-- one beside the game's own), in every order. No flight is judged here (antinuke249, antimany249 do that).
Callbacks.Slow249 = function(data)
    ForkThread(function()
        local home = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local W, H = GetMapSize()
        local mid = math.atan2(H / 2 - home[3], W / 2 - home[1])
        local x, z = home[1] + 60 * math.cos(mid), home[3] + 60 * math.sin(mid)
        LOG('TEST note: home ', home[1], ' ', home[3], ' map ', W, ' ', H)
        local bad = 0
        local anti = CreateUnitHPR('ueb4302', 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        local silo = CreateUnitHPR('uab2305', 1, x + 30, GetTerrainHeight(x + 30, z), z, 0, 0, 0)
        WaitTicks(5)
        local w, nw = anti:GetWeapon(1), silo:GetWeapon(1)
        local bp = w:GetBlueprint().ProjectileId
        local function Shell(speed)  -- an interceptor that says it is that fast
            local p = anti:CreateProjectile(bp, 0, 5, 0, 0, 1, 0)
            local own = p:GetBlueprint()
            local b = {} for k, v in own do b[k] = v end
            b.Physics = {} for k, v in own.Physics do b.Physics[k] = v end
            b.Physics.MaxSpeed = speed
            p.GetBlueprint = function() return b end
            return p
        end
        silo:GiveNukeSiloAmmo(1)
        local nuke, own = nil, nw.CreateProjectile
        nw.CreateProjectile = function(self, m) local p = own(self, m) nuke = p return p end
        IssueNuke({ silo }, { W / 2, GetSurfaceHeight(W / 2, H / 2), H / 2 })
        local n = 0
        while not nuke and n < 600 do WaitTicks(1) n = n + 1 end
        LOG('TEST note: nuke after ', n, ' ticks; silo gone ', tostring(silo:BeenDestroyed()))
        if not nuke then LOG('TEST done: 1 failed') Sync.Slow249 = true return end
        WaitTicks(20)
        for _, c in { { 'fast', { 90 }, 4.23 }, { 'slow', { 50 }, 0 }, { 'fast then slow', { 90, 50 }, 0 }, { 'slow then fast', { 50, 90 }, 0 },
                      { 'fast, slow, fast', { 90, 60, 90 }, 0 }, { 'fast then 70', { 90, 70 }, 3.29 }, { '70 then fast', { 70, 90 }, 3.29 } } do
            nuke.ReforgedMeetRadius = nil
            local reverts, set = 0, nil
            local r, st = nuke.RevertCollisionShape, nuke.SetCollisionShape
            nuke.RevertCollisionShape = function(self) reverts = reverts + 1 set = nil return r(self) end
            nuke.SetCollisionShape = function(self, kind, a, b, d, rad) set = rad return st(self, kind, a, b, d, rad) end
            for _, s in c[2] do local p = Shell(s) w:ReforgedEasyToMeet(p, nuke) p:Destroy() end
            local ok = math.abs((nuke.ReforgedMeetRadius or -1) - c[3]) < 0.01 and ((c[3] == 0 and not set) or (c[3] > 0 and set and math.abs(set - c[3]) < 0.01))
            if not ok then bad = bad + 1 end
            LOG(string.format('TEST %s %s: kept %s, sphere set %s, given back %d times', ok and 'ok  ' or 'FAIL', c[1], tostring(nuke.ReforgedMeetRadius), tostring(set), reverts))
            nuke.RevertCollisionShape, nuke.SetCollisionShape = r, st
            nuke:RevertCollisionShape()
        end
        nuke:Destroy()
        LOG('TEST done: ' .. bad .. ' failed')
        Sync.Slow249 = true
    end)
end
