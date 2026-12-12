-- The sim's half of ui/tests/reforged_addedweapons.lua (the five added weapons: a second anti-torpedo launcher on the
-- Exodus uas0201, the Tempest uas0401 and the Vesper xas0204; the tactical missile defence on the Aeon carrier uas0303
-- and the Seraphim carrier xss0303; builder bal 2026-12-12). TEST ONLY: the test's runner adds this file to the end of
-- a scratch copy of data/fixes-stock/hook/lua/SimCallbacks.lua (no build has it). The callback TestAddedWeapons
-- (cheats only) LOGs "TEST ok" / "TEST FAIL" / "TEST note" lines; Sync.TestAddedWeapons = 'done' at the end.
--   Reforged: each unit's blueprint has the weapon last in its list; made, the unit's script gives it its class (no Lua
--   error); behaviour: the unit's other anti-torpedo launchers off, only the new one on, three enemy destroyers 25 away
--   firing torpedoes: the new launcher fires, at the enemy torpedoes. A carrier (its other guns off) with only the
--   new missile defence on and an enemy mobile missile launcher on land firing at it: the defence fires at the missile;
--   then the Seraphim carrier with its two anti-air guns on too, an enemy aircraft circling over it and a missile
--   coming: the guns and the missile defence both fire (the defence shares the left gun's bones). Vanilla: none of the
--   five labels is on those units.
do
    local DoCallbackBeforeAdded = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestAddedWeapons' or not CheatsEnabled() then
            return DoCallbackBeforeAdded(name, data, units)
        end
        ForkThread(function()
            local function check(what, got, want)
                if got == want then
                    LOG('TEST ok   ' .. what)
                else
                    LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want))
                end
            end
            local function note(t) LOG('TEST note ' .. t) end
            local army, enemy = 1, 3
            local reforged = rawget(_G, '__reforged_rules') ~= nil
            local V = reforged and '' or 'Vanilla: '
            local cdr = ArmyBrains[army]:GetListOfUnits(categories.COMMAND, false)[1]
            local cp = cdr:GetPosition()
            local mx, mz = GetMapSize()
            local function gone(u) return not u or u.Dead or u:BeenDestroyed() end
            local function wet(x, z, depth) return x > 20 and z > 20 and x < mx - 20 and z < mz - 20 and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) >= depth end
            local function dry(x, z) return x > 20 and z > 20 and x < mx - 20 and z < mz - 20 and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) < 0.01 end

            local added = { uas0201 = 'AntiTorpedo2', uas0401 = 'AntiTorpedo02', xas0204 = 'AntiTorpedo02',
                            uas0303 = 'AntiMissile', xss0303 = 'AntiMissile' }
            local count = { uas0201 = 4, uas0401 = 3, xas0204 = 2, uas0303 = 2, xss0303 = 3 }

            -- the blueprints
            for id, label in added do
                local ws = __blueprints[id].Weapon
                local n = table.getn(ws)
                if reforged then
                    check(id .. ' has ' .. (count[id] + 1) .. ' weapons', n, count[id] + 1)
                    check(id .. ' ends with ' .. label, ws[n].Label, label)
                else
                    check(V .. id .. ' keeps its ' .. count[id] .. ' weapons', n, count[id])
                    local has = false
                    for _, w in ws do if w.Label == label then has = true end end
                    check(V .. id .. ' has no weapon ' .. label .. ' added', has, false)
                end
            end

            -- a sea line of the given length and depth, starting near the commander: x, z, dx, dz
            local function SeaLine(len, depth)
                for r = 20, 400, 10 do
                    for k = 0, 23 do
                        local a = k * math.pi / 12
                        local x, z = cp[1] + r * math.cos(a), cp[3] + r * math.sin(a)
                        for j = 0, 7 do
                            local b = j * math.pi / 4
                            local dx, dz = math.cos(b), math.sin(b)
                            local ok = true
                            for t = -10, len, 5 do
                                if not wet(x + dx * t, z + dz * t, depth) then ok = false break end
                            end
                            if ok then return x, z, dx, dz end
                        end
                    end
                end
            end
            local function Sturdy(u, hp)
                u:SetMaxHealth(hp or 1000000)
                u:SetHealth(u, hp or 1000000)
                for i = 1, u:GetWeaponCount() do u:GetWeapon(i):SetWeaponEnabled(false) end
                return u
            end
            -- every projectile the weapon makes goes to fn(projectile, aim)
            local function OnShot(w, fn)
                local made = w.CreateProjectileAtMuzzle
                w.CreateProjectileAtMuzzle = function(self, muzzle)
                    local aim = self:GetCurrentTarget()
                    if aim and IsBlip(aim) then aim = aim:GetSource() end
                    local p = made(self, muzzle)
                    fn(p, aim)
                    return p
                end
            end
            local function Kill(list)
                for _, x in list do
                    if not gone(x) then x:Destroy() end
                end
            end

            if reforged then
                -- the torpedo defences
                for _, id in { 'uas0201', 'uas0401', 'xas0204' } do
                    local label = added[id]
                    local sx, sz, dx, dz = SeaLine(40, 8)
                    if not sx then
                        check(id .. ': a sea line 40 long and 8 deep', false, true)
                    else
                        local ship = CreateUnitHPR(id, army, sx, GetSurfaceHeight(sx, sz), sz, 0, 0, 0)
                        local foes = {}
                        local torps = {}
                        for i = -1, 1 do
                            local fx, fz = sx + dx * 25 - dz * 8 * i, sz + dz * 25 + dx * 8 * i
                            local f = CreateUnitHPR('ues0201', enemy, fx, GetSurfaceHeight(fx, fz), fz, 0, 0, 0)
                            table.insert(foes, f)
                        end
                        WaitTicks(5)
                        Sturdy(ship)
                        for _, f in foes do
                            Sturdy(f)
                            f:SetWeaponEnabledByLabel('Torpedo01', true)
                            f:SetImmobile(true)
                            OnShot(f:GetWeaponByLabel('Torpedo01'), function(p) table.insert(torps, p) end)
                        end
                        local w = ship:GetWeaponByLabel(label)
                        check(id .. ' made: the unit has a weapon ' .. label, w ~= nil, true)
                        if w then
                            w:SetWeaponEnabled(true)
                            local shots, aimed, atUnit, noAim = 0, 0, 0, 0
                            OnShot(w, function(p, aim)
                                shots = shots + 1
                                if not aim then noAim = noAim + 1 end
                                if aim and aim.GetUnitId then atUnit = atUnit + 1 end
                                for _, t in torps do if t == aim then aimed = aimed + 1 break end end
                            end)
                            IssueAttack(foes, ship)
                            for i = 1, 900 do
                                if aimed >= 2 then break end
                                WaitTicks(1)
                            end
                            local hit = 0
                            for _, t in torps do if gone(t) then hit = hit + 1 end end
                            note(string.format('%s: %d enemy torpedoes fired, the new launcher fired %d, %d at a torpedo, %d torpedoes gone, %d at a unit, %d with no target then, health %.0f',
                                id, table.getn(torps), shots, aimed, hit, atUnit, noAim, ship:GetHealth()))
                            check(id .. ' ' .. label .. ' fires', shots > 0, true)
                            check(id .. ' ' .. label .. ' fires at enemy torpedoes', aimed > 0, true)
                            check(id .. ' ' .. label .. ' never fires at a unit', atUnit, 0)
                        end
                        Kill({ ship })
                        Kill(foes)
                        for _, t in torps do if not gone(t) then t:Destroy() end end
                    end
                end

                -- the missile defences
                for _, id in { 'uas0303', 'xss0303' } do
                    local sx, sz = SeaLine(10, 6)
                    local lx, lz
                    if sx then
                        for r = 45, 90, 15 do
                            for k = 0, 23 do
                                local a = k * math.pi / 12
                                local x, z = sx + r * math.cos(a), sz + r * math.sin(a)
                                if dry(x, z) and dry(x + 3, z) and dry(x, z + 3) then lx, lz = x, z break end
                            end
                            if lx then break end
                        end
                    end
                    if not lx then
                        check(id .. ': a sea spot with dry land 45-90 away', false, true)
                    else
                        local ship = CreateUnitHPR(id, army, sx, GetSurfaceHeight(sx, sz), sz, 0, 0, 0)
                        local l = CreateUnitHPR('uel0111', enemy, lx, GetTerrainHeight(lx, lz), lz, 0, 0, 0)
                        WaitTicks(5)
                        Sturdy(ship)
                        Sturdy(l, 5000)
                        l:GetWeapon(1):SetWeaponEnabled(true)
                        local w = ship:GetWeaponByLabel('AntiMissile')
                        check(id .. ' made: the unit has a weapon AntiMissile', w ~= nil, true)
                        local missiles = {}
                        for i = 1, l:GetWeaponCount() do
                            local lw = l:GetWeapon(i)
                            if lw:GetBlueprint().Label ~= 'MissileRack' or true then
                                OnShot(lw, function(p) table.insert(missiles, p) end)
                            end
                        end
                        local shots, aimed = 0, 0
                        w:SetWeaponEnabled(true)
                        OnShot(w, function(p, aim)
                            shots = shots + 1
                            for _, m in missiles do if m == aim then aimed = aimed + 1 break end end
                        end)
                        local spot = ship:GetPosition()
                        IssueClearCommands({ l })
                        IssueAttack({ l }, spot)
                        for i = 1, 1200 do
                            if aimed >= 2 then break end
                            WaitTicks(1)
                        end
                        note(string.format('%s: %d enemy missiles fired, the missile defence fired %d, %d at a missile, health %.0f',
                            id, table.getn(missiles), shots, aimed, ship:GetHealth()))
                        check(id .. ' AntiMissile fires', shots > 0, true)
                        check(id .. ' AntiMissile fires at enemy missiles', aimed > 0, true)

                        if id == 'xss0303' then
                            -- the anti-air guns share the defence's turret bones: both on, an aircraft over the ship
                            ship:SetWeaponEnabledByLabel('AntiAirLeft', true)
                            ship:SetWeaponEnabledByLabel('AntiAirRight', true)
                            local gl, gr = ship:GetWeaponByLabel('AntiAirLeft'), ship:GetWeaponByLabel('AntiAirRight')
                            local aa = 0
                            OnShot(gl, function() aa = aa + 1 end)
                            OnShot(gr, function() aa = aa + 1 end)
                            local e = CreateUnitHPR('uea0102', enemy, sx + 15, GetSurfaceHeight(sx, sz) + 20, sz, 0, 0, 0)
                            WaitTicks(5)
                            Sturdy(e, 50000)
                            IssuePatrol({ e }, { sx + 20, GetSurfaceHeight(sx, sz) + 20, sz })
                            IssuePatrol({ e }, { sx - 20, GetSurfaceHeight(sx, sz) + 20, sz })
                            local before, before2, beforeM = shots, aimed, table.getn(missiles)
                            IssueClearCommands({ l })
                            IssueAttack({ l }, spot)
                            for i = 1, 1200 do
                                if aa >= 3 and aimed >= before2 + 1 then break end
                                WaitTicks(1)
                            end
                            note(string.format('%s with the guns on: %d anti-air shots, %d more missiles fired, the defence fired %d more (%d at a missile)',
                                id, aa, table.getn(missiles) - beforeM, shots - before, aimed - before2))
                            check(id .. ' the anti-air guns fire with the defence on their bones', aa > 0, true)
                            check(id .. ' the missile defence still fires at a missile with the guns on', aimed > before2, true)
                            Kill({ e })
                        end
                        Kill({ ship, l })
                        for _, m in missiles do if not gone(m) then m:Destroy() end end
                    end
                end
            end

            Sync.TestAddedWeapons = 'done'
            LOG('TEST phase done')
        end)
    end
end
