-- Checks of group F's P3 entries, seventh shift part c: units, buffs, intel and blueprints (builder bugs2,
-- 2026-12-11; clean-room sim.md group F). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1
-- -SimTest). Armies as -ThreeArmies (army 2 the ally, army 3 the enemy). The wanted answers are the fixed game's; a
-- Vanilla run shows the original's.
--   F-sim-632: the Aeon tech 2 transport carries three tech 3 units.
--   F-sim-634: a Salem given away on land walks.
--   F-sim-635: an aircraft killed while landed on the water sinks; its wreck lies on the seabed.
--   F-sim-717: a lower maximum health pulls health down with it; a raised one keeps the missing amount; rounded.
--   F-sim-728: a transport that landed and took off again has its full water vision.
--   Blueprint facts (Reforged): F-sim-613 the Solace is a bomber, break-off 44; F-sim-631 the ships' guard return
--   radius; F-sim-708 the Salem's torpedoes NotExclusive; F-sim-709 the Aeon sniper bot's pitch 50; F-sim-713 the
--   Volcano's reach 24 and its box; F-sim-729 the Ythotha's water vision 48; F-sim-730 the UEF spy plane no SONAR;
--   F-sim-732 the Seraphim transports' footprints and hover heights.
do
    local function gone(u) return not u or u.Dead or u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function abs(T, dx, dz)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return { x, GetTerrainHeight(x, z), z }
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
    local spots = { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 }, { -60, -60 }, { 60, 60 } }

    FixTests['p7c01_data'] = function(T)
        local function cat(id, c)
            for _, v in (__blueprints[id] or {}).Categories or {} do
                if v == c then return true end
            end
            return false
        end
        local function wep(id, label)
            for _, w in (__blueprints[id] or {}).Weapon or {} do
                if w.Label == label then return w end
            end
            return {}
        end
        local rows = {}
        local function row(what, got, want)
            local ok = got == want
            table.insert(rows, { what, got, want, ok })
        end
        row('613 xaa0306 BOMBER', cat('xaa0306', 'BOMBER'), true)
        row('613 xaa0306 BreakOffDistance', (__blueprints['xaa0306'].Air or {}).BreakOffDistance, 44)
        local guard = { uas0201 = 30, uas0202 = 30, ues0201 = 30, ues0202 = 30, ues0203 = 30, urs0201 = 30, urs0202 = 30,
                        xas0204 = 30, xrs0204 = 30, xss0201 = 30, xss0202 = 30, uas0203 = 40, urs0203 = 40, xss0203 = 40,
                        uas0302 = 15, ues0302 = 15, urs0302 = 15, xas0306 = 15, xes0307 = 15, xss0302 = 15, xss0304 = 15 }
        local wrong = {}
        for id, r in guard do
            local bp = __blueprints[id]
            if bp and (bp.AI or {}).GuardReturnRadius ~= r then
                table.insert(wrong, id .. '=' .. tostring((bp.AI or {}).GuardReturnRadius))
            end
        end
        table.sort(wrong)
        row('631 guard return radius (wrong ones)', table.concat(wrong, ' '), '')
        row('708 urs0201 TorpedoL NotExclusive', wep('urs0201', 'TorpedoL').NotExclusive, true)
        row('709 xal0305 MainGun TurretPitchSpeed', wep('xal0305', 'MainGun').TurretPitchSpeed, 50)
        row('713 uab4201 AntiMissile MaxRadius', wep('uab4201', 'AntiMissile').MaxRadius, 24)
        row('713 uab4201 SizeY', __blueprints['uab4201'].SizeY, 1)
        row('713 uab4201 CollisionOffsetY', __blueprints['uab4201'].CollisionOffsetY, -0.4)
        row('729 xsl0401 WaterVisionRadius', (__blueprints['xsl0401'].Intel or {}).WaterVisionRadius, 48)
        row('730 uea0302 SONAR', cat('uea0302', 'SONAR'), false)
        local fp1 = __blueprints['xsa0107'].Footprint or {}
        local fp2 = __blueprints['xsa0104'].Footprint or {}
        row('732 xsa0107 footprint', tostring(fp1.SizeX) .. 'x' .. tostring(fp1.SizeZ), '1x3')
        row('732 xsa0107 TransportHoverHeight', (__blueprints['xsa0107'].Air or {}).TransportHoverHeight, 4)
        row('732 xsa0104 footprint', tostring(fp2.SizeX) .. 'x' .. tostring(fp2.SizeZ), '3x3')
        row('732 xsa0104 TransportHoverHeight', (__blueprints['xsa0104'].Air or {}).TransportHoverHeight, 4)
        for _, r in rows do
            T.note(string.format('data: %s = %s (want %s)', r[1], tostring(r[2]), tostring(r[3])))
            if T.reforged then T.check('data: ' .. r[1], r[2], r[3]) end
        end
    end

    FixTests['p7c02_maxhealth'] = function(T)
        local cx, cz = dry(T, spots, 8)
        local u = at(T, 'uel0201', cx, cz)
        WaitTicks(2)
        local max0 = u:GetMaxHealth()
        local n = 0
        local function buff(add, mult, nofill)
            n = n + 1
            local name = 'FixesTestMaxHealth' .. n
            BuffBlueprint {
                Name = name, DisplayName = name, BuffType = 'FIXESTESTMAXHEALTH' .. n, Stacks = 'ALWAYS', Duration = -1,
                Affects = { MaxHealth = { Add = add, Mult = mult, DoNoFill = nofill } },
            }
            return name
        end
        local B = import('/lua/sim/Buff.lua')
        -- a damaged unit, a raised maximum then taken back: the missing amount is kept
        u:SetHealth(u, max0 - 100)
        local b1 = buff(500, 1, false)
        B.ApplyBuff(u, b1)
        local up = u:GetHealth()
        B.RemoveBuff(u, b1)
        local back = u:GetHealth()
        -- a "do not fill" raise, health raised to the new maximum, then taken back: health comes down with it
        local b2 = buff(500, 1, true)
        u:SetHealth(u, max0)
        B.ApplyBuff(u, b2)
        u:SetHealth(u, u:GetMaxHealth())
        B.RemoveBuff(u, b2)
        local clamp = u:GetHealth()
        -- rounding: x 1.0004 of the maximum
        local b3 = buff(0, 1.0004, true)
        B.ApplyBuff(u, b3)
        local rmax = u:GetMaxHealth()
        B.RemoveBuff(u, b3)
        T.note(string.format('717: max %s; damaged by 100, +500: health %s, back %s; "do not fill" +500 filled, taken back: %s (max %s); x 1.0004: max %s',
            tostring(max0), tostring(up), tostring(back), tostring(clamp), tostring(u:GetMaxHealth()), tostring(rmax)))
        T.check('717: a raised maximum keeps the missing amount', up, max0 + 400)
        T.check('717: taken back, it still keeps it', back, max0 - 100)
        T.check('717: a lowered maximum pulls health down with it ("do not fill")', clamp <= u:GetMaxHealth(), true)
        T.check('717: the new maximum is rounded to a whole number', rmax, math.floor(max0 * 1.0004 + 0.5))
        T.clear({ u })
    end

    FixTests['p7c03_landed'] = function(T)
        local id = nil
        for _, c in { 'uea0104', 'uaa0104', 'ura0104', 'xsa0104', 'uea0107', 'uaa0107', 'ura0107', 'xsa0107' } do
            local i = (__blueprints[c] or {}).Intel or {}
            if not id and (i.WaterVisionRadius or 0) > 0 then id = c end
        end
        if not id then
            T.note('728: no transport with water vision: not run')
            return
        end
        local want = __blueprints[id].Intel.WaterVisionRadius
        local cx, cz = dry(T, spots, 16)
        local tr = at(T, id, cx, cz)
        local tank = at(T, 'uel0106', cx + 6, cz)
        WaitTicks(5)
        IssueTransportLoad({ tank }, tr)
        T.waitFor(function() return tank:IsUnitState('Attached') end, 40)
        IssueTransportUnload({ tr }, abs(T, cx + 30, cz + 30))
        local landed = T.waitFor(function() return not tank:IsUnitState('Attached') end, 60)
        local onGround = tr:GetIntelRadius('WaterVision')
        IssueMove({ tr }, abs(T, cx - 20, cz - 20))
        WaitSeconds(6)
        local after = tr:GetIntelRadius('WaterVision')
        T.note(string.format('728: %s (water vision %s): %s; while landed %s, flying again %s', id, tostring(want),
            landed and 'it landed and dropped its cargo' or 'it did not drop its cargo', tostring(onGround), tostring(after)))
        T.check('728: the set-up: it landed', landed, true)
        T.check('728: a transport flying again has its full water vision', after, want)
        T.clear({ tr, tank })
    end

    FixTests['p7c04_salem'] = function(T)
        local SU = import('/lua/SimUtils.lua')
        local wx, wz, lx, lz = T.water(4)
        if not lx then
            T.note('634: no shore near the commander: not run')
            return
        end
        -- on land 15 past the shore, toward the commander
        local o = T.origin
        local dx, dz = o[1] - lx, o[3] - lz
        local d = math.sqrt(dx * dx + dz * dz)
        local x, z = lx + dx / d * 15, lz + dz / d * 15
        local s = CreateUnitHPR('urs0201', T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        WaitSeconds(3)
        local new = SU.TransferUnitsOwnership({ s }, 2)
        local n = new and new[1]
        if not n or gone(n) then
            T.check('634: the set-up: the Salem was given', false, true)
            return
        end
        WaitSeconds(3)
        local p0 = n:GetPosition()
        p0 = { p0[1], p0[2], p0[3] }
        IssueMove({ n }, { x + dx / d * 20, 0, z + dz / d * 20 })
        WaitSeconds(10)
        local p1 = n:GetPosition()
        local mx, mz = p1[1] - p0[1], p1[3] - p0[3]
        local moved = math.sqrt(mx * mx + mz * mz)
        T.note(string.format('634: a Salem given on land (layer %s) moved %.1f in 10 s', tostring(n:GetCurrentLayer()), moved))
        T.check('634: a Salem given on land walks', moved > 5, true)
        T.clear({ n })
    end

    FixTests['p7c05_aeontransport'] = function(T)
        local cx, cz = dry(T, spots, 20)
        local tr = at(T, 'uaa0104', cx, cz)
        local bots = {}
        for i = 1, 3 do table.insert(bots, at(T, 'ual0303', cx + 10, cz - 10 + i * 6)) end
        WaitTicks(5)
        IssueTransportLoad(bots, tr)
        T.waitFor(function()
            for _, b in bots do
                if not b:IsUnitState('Attached') then return false end
            end
            return true
        end, 40)
        local n = 0
        for _, b in bots do if b:IsUnitState('Attached') then n = n + 1 end end
        T.note('632: the Aeon tech 2 transport took ' .. n .. ' of 3 tech 3 bots (capacity: ' ..
            tostring((__blueprints['uaa0104'].Transport or {}).Class3AttachSize) .. ' / ' ..
            tostring((__blueprints['uaa0104'].Transport or {}).TransportClass) .. ')')
        T.check('632: the Aeon tech 2 transport carries three tech 3 units', n, 3)
        T.clear(bots)
        T.clear({ tr })
    end

    FixTests['p7c06_waterlanded'] = function(T)
        local wx, wz = T.water(8)
        if not wx then
            T.note('635: no deep water near the commander: not run')
            return
        end
        -- made at the water's surface and left idle, it sits there landed
        local tr = T.spawnAt('uea0107', wx, wz)
        WaitSeconds(3)
        local p = tr:GetPosition()
        local surface, bed = GetSurfaceHeight(p[1], p[3]), GetTerrainHeight(p[1], p[3])
        local layer = tr:GetCurrentLayer()
        local over = p[2] - surface
        T.note(string.format('635: a UEF tech 1 transport made on the water: layer %s, %.1f over the surface (seabed %.1f below)',
            tostring(layer), over, surface - bed))
        if over > 1.5 then
            T.note('635: it does not sit on the water here: not run')
            T.clear({ tr })
            return
        end
        tr:Kill()
        local low = p[2]
        for i = 1, 100 do
            WaitTicks(1)
            if T.gone(tr) then break end
            local q = tr:GetPosition()
            if q[2] < low then low = q[2] end
        end
        WaitSeconds(2)
        local wreck = nil
        for _, e in GetReclaimablesInRect(p[1] - 8, p[3] - 8, p[1] + 8, p[3] + 8) or {} do
            if IsProp(e) and not e:BeenDestroyed() and e:GetBlueprint() and e:GetBlueprint().BlueprintId and
                string.find(string.lower(e:GetBlueprint().BlueprintId), 'uea0107') then
                wreck = e
            end
        end
        local wy = wreck and wreck:GetPosition()[2]
        T.note(string.format('635: killed: it went down to %.1f under the surface; its wreck %s',
            surface - low, wy and string.format('%.1f under the surface (seabed %.1f)', surface - wy, surface - bed) or 'not found'))
        T.check('635: an aircraft killed while landed on the water sinks', surface - low > 1, true)
        T.check('635: its wreck lies on the seabed', wy ~= nil and wy - bed < 1, true)
        if wreck then wreck:Destroy() end
    end
end
