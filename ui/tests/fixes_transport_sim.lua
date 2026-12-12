-- Checks of the transport fixes (builder bugs2, 2026-12-11; clean-room sim.md group F, "Movement and transports").
-- TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as -ThreeArmies. Each check
-- logs what the game did; the wanted answers are the fixed game's (a Vanilla run shows the original's).
--   F-sim-579: a loaded transport killed in the air takes all its cargo with it (an air transport's, a Czar's hold).
--   F-sim-580: tanks carried by a transport or by the UEF tech 2 gunship do not fire; once dropped on dry land beside
--              the enemy they fire again (the control). The enemy is three power generators in a row that cannot be
--              hurt (they neither move nor shoot), on dry land 80 from the commander; the carriers wait and unload on
--              clear ground 14 from the nearest of them (a Striker reaches 18); a transport may set them down short
--              of that point, so once on the ground they are sent at the enemy before their shots are counted.
FixTests['transport'] = function(T)
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function loadInto(cargo, carrier, n, seconds)
        IssueTransportLoad(cargo, carrier)
        T.waitFor(function() return table.getn(carrier:GetCargo() or {}) >= n end, seconds or 60)
        return table.getn(carrier:GetCargo() or {})
    end
    -- shots of a unit's weapons, counted where their projectiles are made
    local function countShots(u)
        local c = { n = 0 }
        for i = 1, u:GetWeaponCount() do
            local w = u:GetWeapon(i)
            local before = w.CreateProjectileAtMuzzle
            if before then
                w.CreateProjectileAtMuzzle = function(self, muzzle)
                    c.n = c.n + 1
                    return before(self, muzzle)
                end
            end
        end
        return c
    end

    -- F-sim-579 (a): a tech 2 transport with six tanks, killed in the air
    local lift = T.spawn('uea0104', 0, 40)
    local tanks = {}
    for i = 1, 6 do table.insert(tanks, T.spawn('uel0201', -12 + i * 4, 30)) end
    WaitTicks(5)
    local n = loadInto(tanks, lift, 6)
    T.note('579: the transport carries ' .. n .. ' tanks')
    IssueMove({ lift }, { T.origin[1] + 40, 0, T.origin[3] + 60 })
    WaitSeconds(4)
    lift:Kill()
    T.waitFor(function()
        for _, t in tanks do if alive(t) then return false end end
        return true
    end, 20)
    local left = 0
    for _, t in tanks do if alive(t) then left = left + 1 end end
    T.check('579: every tank dies with its transport', left, 0)
    T.clear(tanks)
    -- (b) a Czar with three interceptors in its hold
    local czar = T.spawn('uaa0310', -40, 80)
    local held = { T.spawn('uaa0102', -30, 70), T.spawn('uaa0102', -34, 70), T.spawn('uaa0102', -38, 70) }
    WaitTicks(5)
    n = loadInto(held, czar, 3)
    T.note("579: the Czar's hold has " .. n .. ' aircraft')
    czar:Kill()
    T.waitFor(function()
        for _, t in held do if alive(t) then return false end end
        return true
    end, 30)
    left = 0
    for _, t in held do if alive(t) then left = left + 1 end end
    T.check("579: the Czar's aircraft die with it", left, 0)
    T.clear(held)

    -- F-sim-580: dry land 80 from the commander (none within 25 of it under water)
    local o = T.origin
    local qx, qz
    for k = 0, 15 do
        local a = k * math.pi / 8
        local x, z = o[1] + 80 * math.cos(a), o[3] + 80 * math.sin(a)
        local dry = true
        for r = 0, 25, 5 do
            for j = 0, 7 do
                local b = j * math.pi / 4
                local xx, zz = x + r * math.cos(b), z + r * math.sin(b)
                if GetSurfaceHeight(xx, zz) > GetTerrainHeight(xx, zz) then dry = false end
            end
        end
        if dry then qx, qz = x, z break end
    end
    if not qx then
        T.check('580: dry land for the enemy', false, true)
        return
    end
    local function place(bp, x, z, who) return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0) end
    local foes = { place('ueb1101', qx, qz, 3), place('ueb1101', qx + 6, qz, 3), place('ueb1101', qx + 12, qz, 3) }
    local drop = { qx - 14, GetTerrainHeight(qx - 14, qz), qz }
    for _, f in foes do f:SetCanTakeDamage(false) end
    local function carried(carrierId, label)
        local carrier = T.spawn(carrierId, 10, 60)
        local riders = { T.spawn('uel0201', 14, 50) }
        if carrierId == 'uea0104' then table.insert(riders, T.spawn('uel0201', 18, 50)) end
        WaitTicks(5)
        local got = loadInto(riders, carrier, table.getn(riders))
        local shots = {}
        for i, r in riders do shots[i] = countShots(r) end
        carrier:SetCanTakeDamage(false)
        IssueMove({ carrier }, drop)
        WaitSeconds(15)
        local fired = 0
        for _, s in shots do fired = fired + s.n end
        T.note(string.format('580: %s carrying %d over the enemy: %d shots from inside', label, got, fired))
        T.check('580: units carried by ' .. label .. ' do not fire', fired, 0)
        IssueClearCommands({ carrier })
        IssueTransportUnload({ carrier }, drop)
        T.waitFor(function() return table.getn(carrier:GetCargo() or {}) == 0 end, 40)
        local cp = carrier:GetPosition()
        T.note(string.format('580: %s told to unload at (%.0f, %.0f): it is at (%.0f, %.0f), %d cargo left', label,
            drop[1], drop[3], cp[1], cp[3], table.getn(carrier:GetCargo() or {})))
        WaitSeconds(2)
        local ground = {}
        for _, r in riders do
            if alive(r) then
                if not r:IsUnitState('Attached') then table.insert(ground, r) end
                local p, near = r:GetPosition(), 1e9
                for _, f in foes do
                    local q = f:GetPosition()
                    local ddx, ddz = p[1] - q[1], p[3] - q[3]
                    near = math.min(near, math.sqrt(ddx * ddx + ddz * ddz))
                end
                local off = 0
                for i = 1, r:GetWeaponCount() do
                    if r:GetWeapon(i).WeaponDisabledOnTransport then off = off + 1 end
                end
                T.note(string.format('580: a rider dropped from %s: %s, %.1f from the nearest enemy, layer %s, ' ..
                    '%d weapon(s) still off for the transport', label, r:IsUnitState('Attached') and 'still attached'
                    or 'on the ground', near, r:GetCurrentLayer(), off))
            end
        end
        -- a transport may set its riders down short of the point; send them at the enemy, then count
        if table.getn(ground) > 0 then IssueAttack(ground, foes[1]) end
        WaitSeconds(20)
        local after = 0
        for _, s in shots do after = after + s.n end
        T.note(string.format('580: %s: %d cargo left, %d shots after the drop', label,
            table.getn(carrier:GetCargo() or {}), after - fired))
        T.check('580: and fire once dropped from ' .. label, after > fired, true)
        T.clear(riders)
        T.clear({ carrier })
    end
    carried('uea0104', 'a tech 2 transport')
    carried('uea0203', 'the UEF tech 2 gunship')
    T.clear(foes)
end
