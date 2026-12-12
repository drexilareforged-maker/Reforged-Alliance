-- Checks of group F's P3 entries, part 2d: movement and transports (builder bugs2, fifth shift, 2026-12-11; clean-room
-- sim.md group F). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as
-- -ThreeArmies (army 2 the ally, army 3 the enemy). The wanted answers are the fixed game's; a Vanilla run shows the
-- original's.
--   F-sim-581: a tank with a move queued after its load lands under its transport when dropped far away.
--   F-sim-582: a Fire Beetle carried in the air cannot be set off.
--   F-sim-583: the Seraphim quantum gateway's roll-off points (a note: asked of the reader).
--   F-sim-584: the gateway's blocked cells are 3841's.
--   F-sim-585: a frigate killed in shallow water never sinks below the ground.
--   F-sim-586: a Seraphim sniper bot in its long-range mode engages with its long-range gun on attack-move, from
--              farther away than in its other mode.
--   F-sim-587: a mobile shield guarding a tank that drives past enemies keeps up with it.
--   F-sim-588: a UEF tech 2 fighter-bomber on a move order over enemy tanks keeps its speed.
--   F-sim-589: a Tempest in shallow water fires at an enemy ship.
do
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function abs(T, dx, dz) return { math.floor(T.origin[1]) + dx, 0, math.floor(T.origin[3]) + dz } end
    local function topUp(T)
        for _, a in { T.army, 2, 3 } do
            ArmyBrains[a]:GiveResource('MASS', 1000000)
            ArmyBrains[a]:GiveResource('ENERGY', 10000000)
        end
    end
    local function dry(T, list, r)
        local ox, oz = math.floor(T.origin[1]), math.floor(T.origin[3])
        for _, c in list do
            local ok = true
            for x = c[1] - r, c[1] + r, 2 do
                for z = c[2] - r, c[2] + r, 2 do
                    if GetSurfaceHeight(ox + x, oz + z) > GetTerrainHeight(ox + x, oz + z) then ok = false end
                end
            end
            if ok then return c[1], c[2] end
        end
        return list[1][1], list[1][2]
    end
    local spots = { { 60, 0 }, { 0, 60 }, { -60, 0 }, { 0, -60 }, { 40, 40 }, { -40, 40 }, { 40, -40 }, { -40, -40 },
                    { 80, 80 }, { -80, 80 }, { 80, -80 }, { -80, -80 } }
    local function dist(a, b)
        local dx, dz = a[1] - b[1], a[3] - b[3]
        return math.sqrt(dx * dx + dz * dz)
    end
    local function copy(p) return { p[1], p[2], p[3] } end
    -- a straight dry run of `len` from (dx, dz) along +x or +z (offsets), or nil
    local function dryRun(T, len)
        local ox, oz = math.floor(T.origin[1]), math.floor(T.origin[3])
        for _, c in { { 20, 40, 1, 0 }, { 20, -40, 1, 0 }, { -20 - len, 40, 1, 0 }, { 40, 20, 0, 1 }, { -40, 20, 0, 1 },
                      { 40, -20 - len, 0, 1 }, { -20 - len, -40, 1, 0 }, { -40, -20 - len, 0, 1 } } do
            local ok = true
            for s = 0, len, 4 do
                for w = -6, 6, 3 do
                    local x = ox + c[1] + c[3] * s + c[4] * w
                    local z = oz + c[2] + c[4] * s + c[3] * w
                    if GetSurfaceHeight(x, z) > GetTerrainHeight(x, z) then ok = false end
                end
            end
            if ok then return c end
        end
    end

    FixTests['p4d1_drop'] = function(T)
        local cx, cz = dry(T, spots, 8)
        local tank = at(T, 'uel0201', cx, cz)
        local tr = at(T, 'uea0104', cx + 8, cz)
        WaitTicks(5)
        IssueTransportLoad({ tank }, tr)
        IssueMove({ tank }, abs(T, cx + 150, cz + 150))
        local aboard = T.waitFor(function() return tank:IsUnitState('Attached') end, 40)
        T.check('581: the set-up: the tank is aboard', aboard, true)
        if not aboard then
            T.clear({ tank, tr })
            return
        end
        local dx, dz = dry(T, { { -60, -60 }, { -60, 60 }, { 60, -60 }, { 0, -80 } }, 8)
        IssueTransportUnload({ tr }, abs(T, dx, dz))
        local trp, landed = nil, nil
        T.waitFor(function()
            if tank:IsUnitState('Attached') then
                trp = copy(tr:GetPosition())
                return false
            end
            landed = copy(tank:GetPosition())
            return true
        end, 60)
        if landed and trp then
            local d = dist(landed, trp)
            T.note(string.format('581: dropped %.1f from where the transport last held it', d))
            T.check('581: a dropped tank lands under its transport', d < 6, true)
        else
            T.check('581: the set-up: the tank is dropped', false, true)
        end
        T.clear({ tank, tr })
    end

    FixTests['p4d2_beetle'] = function(T)
        local cx, cz = dry(T, spots, 8)
        local beetle = at(T, 'xrl0302', cx, cz)
        local tr = at(T, 'ura0104', cx + 8, cz)
        WaitTicks(5)
        IssueTransportLoad({ beetle }, tr)
        local aboard = T.waitFor(function() return beetle:IsUnitState('Attached') end, 40)
        T.check('582: the set-up: the Fire Beetle is aboard', aboard, true)
        IssueMove({ tr }, abs(T, cx + 40, cz))
        WaitSeconds(3)
        T.note('582: carried, its layer is ' .. tostring(alive(beetle) and beetle:GetCurrentLayer()))
        beetle:SetScriptBit('RULEUTC_ProductionToggle', true)
        WaitTicks(5)
        T.check('582: a carried Fire Beetle cannot be set off', alive(beetle), true)
        T.check('582: its transport is unharmed', alive(tr) and tr:GetHealth() >= tr:GetMaxHealth() - 0.5, true)
        T.clear({ beetle, tr })
    end

    FixTests['p4d3_gateway'] = function(T)
        local bp = __blueprints['xsb0304']
        local n = table.getn(bp.Physics.RollOffPoints or {})
        -- (583: 3841's roll-off points are asked of the reader, reader-queue row 10; a note until then)
        T.note('583: the gateway has ' .. n .. ' roll-off point(s)')
        local want = { -3, 1.5, 1, 1, 2.5, 1.5, 1, 1, 0, -3.5, 1.5, 0.5, -0.25, -2.5, 0.5, 0.5 }
        local got = bp.Physics.OccupyRects or {}
        local same = table.getn(got) == table.getn(want)
        for i = 1, table.getn(want) do
            if not got[i] or math.abs(got[i] - want[i]) > 0.001 then same = false end
        end
        if T.reforged then T.check("584: the gateway's blocked cells are 3841's", same, true) end
    end

    FixTests['p4d4_sink'] = function(T)
        -- shallow water: 1.5 to 4 deep, beside land
        local o = T.origin
        local sx, sz = nil, nil
        for r = 16, 400, 4 do
            for k = 0, 47 do
                local a = k * math.pi / 24
                local x, z = o[1] + r * math.cos(a), o[3] + r * math.sin(a)
                local d = GetSurfaceHeight(x, z) - GetTerrainHeight(x, z)
                if d > 1.5 and d < 4 then
                    sx, sz = x, z
                    break
                end
            end
            if sx then break end
        end
        if not sx then
            T.note('585: no shallow water near the commander: not run')
            return
        end
        local ship = T.spawnAt('ues0103', sx, sz)
        WaitTicks(10)
        ship:Kill()
        local worst = 1000
        for i = 1, 400 do
            WaitTicks(1)
            if ship:BeenDestroyed() then break end
            local p = ship:GetPosition()
            local below = GetTerrainHeight(p[1], p[3]) - p[2]
            if -below < worst then worst = -below end
        end
        T.note(string.format('585: the frigate sank to %.2f above the ground at its lowest', worst))
        T.check('585: a ship killed in shallow water never sinks below the ground', worst > -0.5, true)
    end

    -- (the attack's goal in this engine is a square of the weapon's range about the target, as the original game's
    -- program sets it, so a unit on attack-move stops between half that range and 0.71 of it; what this checks is
    -- that the sniper bot in its long-range mode engages with the long-range gun, and from farther than in its other
    -- mode. It runs on flat ground: a rise between the bot and its foe blocks the shot whatever the mode, so the
    -- case uses a dry strip of SCMP_009 from (672, 320) heading +z whose ground keeps within 0.2 of the straight line
    -- between its ends over 140; on a map without it the case is not run)
    local function flatStrip(x, z, dx, dz, len)
        local y0, y1 = GetTerrainHeight(x, z), GetTerrainHeight(x + dx * len, z + dz * len)
        for s = 0, len, 2 do
            local f = s / len
            for w = -3, 3, 3 do
                local px, pz = x + dx * s + dz * w, z + dz * s + dx * w
                local t = GetTerrainHeight(px, pz)
                if GetSurfaceHeight(px, pz) > t + 0.01 or math.abs(t - (y0 + (y1 - y0) * f)) > 0.2 then return false end
            end
        end
        return true
    end
    -- the ground's highest point over the line from a (its height + 0.6) to b (its height + 0.5)
    local function rise(a, b)
        local ya, yb = GetTerrainHeight(a[1], a[3]) + 0.6, GetTerrainHeight(b[1], b[3]) + 0.5
        local worst = -99
        for k = 1, 49 do
            local f = k / 50
            local x, z = a[1] + (b[1] - a[1]) * f, a[3] + (b[3] - a[3]) * f
            local d = GetTerrainHeight(x, z) - (ya + (yb - ya) * f)
            if d > worst then worst = d end
        end
        return worst
    end
    FixTests['p4d5_attackmove'] = function(T)
        local c = { 672, 320, 0, 1 }
        if not flatStrip(c[1], c[2], c[3], c[4], 140) then
            T.note('586: the flat strip at 672, 320 is not on this map: not run')
            return
        end
        local function make(bp, x, z, who)
            return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        end
        local function run(long)
            local bot = make('xsl0305', c[1], c[2])
            local fx, fz = c[1] + c[3] * 120, c[2] + c[4] * 120
            local foe = make('xel0305', fx, fz, 3)
            foe:SetMaxHealth(1000000) foe:SetHealth(foe, 1000000)
            IssueStop({ foe })
            foe:SetFireState(1)
            foe:SetImmobile(true)
            -- (a scout of the player's beside the enemy, so the enemy is in sight from the start)
            local eye = make('uel0101', fx + c[3] * 8, fz + c[4] * 8)
            eye:SetCanTakeDamage(false)
            IssueStop({ eye })
            eye:SetFireState(1)
            WaitTicks(5)
            if long then bot:SetScriptBit('RULEUTC_WeaponToggle', true) end
            WaitSeconds(1)
            local gx, gz = fx + c[3] * 20, fz + c[4] * 20
            IssueAggressiveMove({ bot }, { gx, GetTerrainHeight(gx, gz), gz })
            local stopped, hit, over = nil, nil, nil
            local last = copy(bot:GetPosition())
            local h = foe:GetHealth()
            local still = 0
            for i = 1, 600 do
                WaitTicks(1)
                local nh = foe:GetHealth()
                if not hit and nh < h - 1 then hit = h - nh end
                h = nh
                local p = copy(bot:GetPosition())
                if dist(p, last) < 0.01 then still = still + 1 else still = 0 end
                last = p
                if still >= 20 and not stopped then
                    stopped = dist(p, foe:GetPosition())
                    over = rise(p, copy(foe:GetPosition()))
                end
                if stopped and hit then break end
            end
            T.note(string.format('586: %s: ground over the line of fire where it stopped %s', long and 'long-range mode' or
                'first mode', over and string.format('%.2f', over) or 'nil'))
            T.clear({ bot, foe, eye })
            WaitTicks(2)
            return stopped, hit
        end
        local range = {}
        for _, w in __blueprints['xsl0305'].Weapon or {} do range[w.Label or '?'] = w.MaxRadius or 0 end
        local d1, h1 = run(false)
        local d2, h2 = run(true)
        T.note(string.format('586: the sniper bot on attack-move: its first mode stopped %s from the enemy (first hit %s), ' ..
            'its long-range mode %s (first hit %s); ranges MainGun %s, SniperGun %s', tostring(d1), tostring(h1),
            tostring(d2), tostring(h2), tostring(range.MainGun), tostring(range.SniperGun)))
        local sniper = 0
        for _, w in __blueprints['xsl0305'].Weapon or {} do
            if w.Label == 'SniperGun' then sniper = w.Damage or 0 end
        end
        T.check('586: in its long-range mode the sniper bot engages on attack-move with its long-range gun',
            d2 ~= nil and h2 ~= nil and h2 >= sniper * 0.5, true)
        T.check('586: and stops farther away than in its other mode', d1 ~= nil and d2 ~= nil and d2 > d1, true)
    end

    FixTests['p4d6_guard'] = function(T)
        local c = dryRun(T, 120)
        if not c then
            T.note('587: no dry run of 120: not run')
            return
        end
        local tank = at(T, 'uel0201', c[1], c[2])
        local shield = at(T, 'uel0307', c[1] - c[3] * 6, c[2] - c[4] * 6)
        local foes = {}
        for s = 30, 90, 30 do
            local f = at(T, 'uel0201', c[1] + c[3] * s + c[4] * 18, c[2] + c[4] * s + c[3] * 18, 3)
            f:SetMaxHealth(1000000) f:SetHealth(f, 1000000)
            IssueStop({ f })
            f:SetFireState(1)
            table.insert(foes, f)
        end
        tank:SetCanTakeDamage(false)
        tank:SetFireState(1)
        WaitTicks(5)
        IssueGuard({ shield }, tank)
        WaitSeconds(1)
        IssueMove({ tank }, abs(T, c[1] + c[3] * 120, c[2] + c[4] * 120))
        local worst = 0
        for i = 1, 400 do
            WaitTicks(1)
            local d = dist(tank:GetPosition(), shield:GetPosition())
            if i > 30 and d > worst then worst = d end
            if dist(tank:GetPosition(), abs(T, c[1] + c[3] * 120, c[2] + c[4] * 120)) < 3 and i > 60 then break end
        end
        WaitSeconds(5)
        local final = dist(tank:GetPosition(), shield:GetPosition())
        T.note(string.format('587: the shield stayed within %.1f of the tank on the way, %.1f at the end', worst, final))
        T.check('587: a guarding mobile shield keeps up with its tank past enemies', final < 12 and worst < 25, true)
        T.clear({ tank, shield })
        T.clear(foes)
    end

    FixTests['p4d7_fighterbomber'] = function(T)
        local c = dryRun(T, 160)
        if not c then c = { 20, 40, 1, 0 } end
        local foes = {}
        for s = 50, 130, 16 do
            local f = at(T, 'uel0201', c[1] + c[3] * s, c[2] + c[4] * s, 3)
            f:SetMaxHealth(1000000) f:SetHealth(f, 1000000)
            IssueStop({ f })
            f:SetFireState(1)
            table.insert(foes, f)
        end
        local x, z = math.floor(T.origin[1]) + c[1], math.floor(T.origin[3]) + c[2]
        local fb = CreateUnitHPR('dea0202', T.army, x, GetTerrainHeight(x, z) + 20, z, 0, 0, 0)
        WaitTicks(5)
        local goal = abs(T, c[1] + c[3] * 200, c[2] + c[4] * 200)
        IssueMove({ fb }, goal)
        local top = __blueprints['dea0202'].Air.MaxAirspeed or 0
        local sum, n, slow = 0, 0, 1000
        local sumB, nB = 0, 0
        local last = copy(fb:GetPosition())
        for i = 1, 300 do
            WaitTicks(1)
            if not alive(fb) then break end
            local p = copy(fb:GetPosition())
            local along = (p[1] - x) * c[3] + (p[3] - z) * c[4]
            local sp = dist(p, last) * 10
            last = p
            if along > 15 and along < 40 then
                sumB = sumB + sp
                nB = nB + 1
            end
            if along > 60 and along < 130 then
                sum = sum + sp
                n = n + 1
                if sp < slow then slow = sp end
            end
            if along >= 190 then break end
        end
        local mean = n > 0 and sum / n or 0
        local cruise = nB > 0 and sumB / nB or 0
        T.note(string.format('588: before the enemy tanks %.1f; over them: mean speed %.1f, slowest %.1f (top speed %.1f), %d beats',
            cruise, mean, slow, top, n))
        T.check('588: a fighter-bomber on a move order keeps its speed over enemy tanks', n > 0 and cruise > 0 and slow >= cruise * 0.9, true)
        T.clear({ fb })
        T.clear(foes)
    end

    FixTests['p4d8_tempest'] = function(T)
        local o = T.origin
        local sx, sz = nil, nil
        for r = 16, 400, 4 do
            for k = 0, 47 do
                local a = k * math.pi / 24
                local x, z = o[1] + r * math.cos(a), o[3] + r * math.sin(a)
                local d = GetSurfaceHeight(x, z) - GetTerrainHeight(x, z)
                if d > 3 and d < 6 then
                    sx, sz = x, z
                    break
                end
            end
            if sx then break end
        end
        if not sx then
            T.note('589: no shallow water near the commander: not run')
            return
        end
        local tempest = T.spawnAt('uas0401', sx, sz)
        WaitTicks(10)
        local tp = tempest:GetPosition()
        -- an enemy ship within its main gun's range, on water
        local foe = nil
        for r = 20, 60, 5 do
            for k = 0, 15 do
                local a = k * math.pi / 8
                local x, z = tp[1] + r * math.cos(a), tp[3] + r * math.sin(a)
                if not foe and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > 2 then
                    foe = T.spawnAt('ues0103', x, z, 3)
                end
            end
            if foe then break end
        end
        if not foe then
            T.note('589: no water for the enemy ship: not run')
            T.clear({ tempest })
            return
        end
        foe:SetMaxHealth(1000000)
        foe:SetHealth(foe, 1000000)
        IssueStop({ foe })
        foe:SetFireState(1)
        WaitSeconds(30)
        local lost = 1000000 - (alive(foe) and foe:GetHealth() or 0)
        T.note(string.format('589: the Tempest in %.1f deep water (layer %s): the enemy ship lost %.0f in 30 s',
            GetSurfaceHeight(sx, sz) - GetTerrainHeight(sx, sz), tempest:GetCurrentLayer(), lost))
        T.check('589: a Tempest in shallow water fires at an enemy ship', lost > 0, true)
        T.clear({ tempest, foe })
    end
end
