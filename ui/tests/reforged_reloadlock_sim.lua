-- The sim's half of ui/tests/reforged_reloadlock.lua (the missile and torpedo defences' reload lock, clean-room sim.md
-- F-sim-608 rule 4; the Atlantis's fourth missile rack, F-sim-529/603/702's hit-box rows and the Galactic Colossus's claw
-- rows as table data; builder bal 2026-12-11). TEST ONLY: the test's runner adds this file to the end of a scratch copy
-- of data/fixes-stock/hook/lua/SimCallbacks.lua (no build has it). The callback TestReloadLock (cheats only) plays the
-- checks in the sim and LOGs "TEST ok" / "TEST FAIL" / "TEST note" lines; Sync.TestReloadLock = 'done' at the end.
--   Blueprints: 45 weapons (40 in the balance table's rows, 5 of the added weapons) carry ReforgedOffWhileReloading (Reforged game; none in Vanilla), the claws of the Galactic
--   Colossus the table's damage and interval, the Atlantis's fourth rack (the second MissileRack03) the table's values,
--   the hit-box rows of F-sim-702 (a sample of ships, sonars and engineers).
--   Behaviour (Reforged): a Buzzkill (ueb4201) shot at by an enemy missile launcher goes off after each shot for its
--   reload interval less one tick and fires again; one weapon called by hand: off exactly that long, a switch-on
--   asked meanwhile waits for the end, a switch-off stands; a Summit's phalanx (milder variant) is not switched off
--   and drops its target 5 ticks after the shot. Vanilla: no lock anywhere.
do
    local DoCallbackBeforeLock = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestReloadLock' or not CheatsEnabled() then
            return DoCallbackBeforeLock(name, data, units)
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
            local function at(bp, x, z, who)
                return CreateUnitHPR(bp, who, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
            end
            local function land(x, z)
                return x > 20 and z > 20 and x < mx - 20 and z < mz - 20 and GetTerrainHeight(x, z) >= GetSurfaceHeight(x, z) - 0.01
            end
            local function FindPair(dist)
                for r = 40, 400, 15 do
                    for k = 0, 23 do
                        local a = k * math.pi / 12
                        local x, z = cp[1] + r * math.cos(a), cp[3] + r * math.sin(a)
                        if land(x, z) then
                            for j = 0, 15 do
                                local b = j * math.pi / 8
                                local lx, lz = x + dist * math.cos(b), z + dist * math.sin(b)
                                if land(lx, lz) and VDist2(lx, lz, cp[1], cp[3]) > 30 then return x, z, lx, lz end
                            end
                        end
                    end
                end
            end
            local function weaponBp(id, label, n)
                local k = 0
                for _, w in (__blueprints[id] and __blueprints[id].Weapon) or {} do
                    if w.Label == label then
                        k = k + 1
                        if k == (n or 1) then return w end
                    end
                end
            end
            local function expectedOff(w) return math.floor(10 / w.RateOfFire + 0.0001) - 1 end

            -- the blueprints
            local marked = 0
            for id, bp in __blueprints do
                if type(id) == 'string' and bp.Weapon and bp.BlueprintId == id then
                    for _, w in bp.Weapon do
                        if w.ReforgedOffWhileReloading then marked = marked + 1 end
                    end
                end
            end
            check(V .. 'weapons marked off while reloading: ' .. (reforged and '45' or 'none'), marked, reforged and 45 or 0)
            for _, e in { { 'ueb4201', 'Turret01' }, { 'urb4201', 'Turret01' }, { 'xsb4201', 'AntiMissile' },
                          { 'uab4201', 'AntiMissile' }, { 'url0303', 'MissileRedirect' }, { 'urs0202', 'MissileRedirect' },
                          { 'urs0303', 'MissileRedirect' }, { 'urs0302', 'LeftZapper' }, { 'xss0302', 'AntiMissileLeft' },
                          { 'xrl0403', 'AntiTorpedo' } } do
                local w = weaponBp(e[1], e[2])
                check(V .. e[1] .. ' ' .. e[2] .. ' is off while reloading: ' .. tostring(reforged),
                    w and w.ReforgedOffWhileReloading, reforged and true or nil)
            end
            for _, e in { { 'ual0401', 'RightArmTractor' }, { 'ual0401', 'LeftArmTractor' } } do
                local w = weaponBp(e[1], e[2])
                check(V .. e[2] .. ' claw damage', w and w.ReforgedClawDamage, reforged and 240 or nil)
                check(V .. e[2] .. ' claw damage interval', w and w.ReforgedClawInterval, reforged and 10 or nil)
            end

            -- the Atlantis's fourth missile rack: the second weapon labelled MissileRack03
            local r4 = weaponBp('ues0401', 'MissileRack03', 2)
            check(V .. 'the Atlantis has a second MissileRack03', r4 ~= nil, true)
            if r4 then
                check(V .. "the fourth rack's range", r4.MaxRadius, reforged and 100 or 60)
                check(V .. "the fourth rack's salvo", r4.MuzzleSalvoSize, reforged and 6 or 1)
                check(V .. "the fourth rack's rate", r4.RateOfFire, reforged and 0.5 or 1)
                check(V .. "the fourth rack's damage radius", r4.DamageRadius or 0, reforged and 1.5 or 0)
                check(V .. "the fourth rack's salvo reload time", r4.RackSalvoReloadTime or 'none', reforged and 'none' or 0.5)
                check(V .. "the fourth rack's pitch range", r4.TurretPitchRange or 'none', reforged and 50 or 'none')
                check(V .. 'the fourth rack matches the first on its range', r4.MaxRadius, weaponBp('ues0401', 'MissileRack01').MaxRadius)
            end

            -- hit boxes (F-sim-702: a sample), the table's values
            if reforged then
                local want = { uas0305 = -0.4, ues0201 = -0.4, urs0201 = -0.4, uas0401 = -0.7, xrb2308 = -0.375,
                               ueb3102 = -0.4, uel0105 = -0.4, url0105 = -0.375, xsb2104 = -0.4, xes0102 = -0.4 }
                for id, off in want do
                    check(id .. ' collision offset Y (F-sim-702)', __blueprints[id].CollisionOffsetY, off)
                end
                local function near(a, b) return math.abs((a or 0) - b) < 0.001 end
                local sh, co = __blueprints.uas0102, __blueprints.ual0401
                check('Shard box (F-sim-702)', near(sh.SizeX, 0.8) and near(sh.SizeY, 0.85) and near(sh.SizeZ, 1.75), true)
                check('Colossus box (F-sim-603)', near(co.SizeX, 3) and near(co.SizeZ, 1.9), true)
            end

            -- a Buzzkill and an enemy missile launcher 40 away
            local x, z, lx, lz = FindPair(40)
            if not x then
                check('a land spot for the Buzzkill', false, true)
            else
                local d = at('ueb4201', x, z, army)
                local l = at('uel0111', lx, lz, enemy)
                WaitTicks(5)
                d:SetMaxHealth(50000)
                d:SetHealth(d, 50000)
                l:SetMaxHealth(5000)
                l:SetHealth(l, 5000)
                local w = d:GetWeaponByLabel('Turret01')
                local bp = w:GetBlueprint()
                local shots = {}
                local made = w.CreateProjectileAtMuzzle
                w.CreateProjectileAtMuzzle = function(self, muzzle)
                    table.insert(shots, GetGameTick())
                    return made(self, muzzle)
                end
                IssueClearCommands({ l })
                IssueAttack({ l }, d:GetPosition())
                local locks, since = {}, nil
                for i = 1, 600 do
                    if w.ReforgedLocked and not since then since = GetGameTick() end
                    if not w.ReforgedLocked and since then
                        table.insert(locks, GetGameTick() - since)
                        since = nil
                    end
                    if table.getn(locks) >= 3 and table.getn(shots) >= 3 then break end
                    WaitTicks(1)
                end
                local lockText = ''
                for _, n in locks do lockText = lockText .. tostring(n) .. ' ' end
                note(string.format('the Buzzkill fired %d time(s), switched off %d time(s), for %s tick(s)', table.getn(shots),
                    table.getn(locks), lockText))
                if reforged then
                    check('the Buzzkill fires at an enemy missile', table.getn(shots) >= 2, true)
                    check('the Buzzkill is switched off after a shot', table.getn(locks) >= 1, true)
                    local ok = table.getn(locks) > 0
                    for _, n in locks do
                        if math.abs(n - expectedOff(bp)) > 1 then ok = false end
                    end
                    check('each switch-off lasts ' .. expectedOff(bp) .. ' ticks (reload interval less one)', ok, true)
                    local gaps = true
                    for i = 2, table.getn(shots) do
                        if shots[i] - shots[i - 1] < expectedOff(bp) then gaps = false end
                    end
                    check('shots are at least a reload apart', gaps, true)
                else
                    check('Vanilla: the Buzzkill is never switched off', w.ReforgedLocked, nil)
                    check('Vanilla: the Buzzkill fires at an enemy missile', table.getn(shots) >= 1, true)
                end
                for _, u in { d, l } do
                    if not gone(u) then u:Destroy() end
                end
                WaitSeconds(2)
            end

            -- one weapon called by hand (Reforged)
            if reforged then
                local x2, z2 = FindPair(10)
                local d = at('ueb4201', x2, z2, army)
                WaitTicks(5)
                local w = d:GetWeaponByLabel('Turret01')
                local off = expectedOff(w:GetBlueprint())
                w:DoOnFireBuffs()
                check('called by hand the Buzzkill weapon is off', w.ReforgedLocked, true)
                w:SetEnabled(true)
                check('a switch-on asked meanwhile waits', w.ReforgedLocked, true)
                local n = 0
                while w.ReforgedLocked and n < 200 do
                    n = n + 1
                    WaitTicks(1)
                end
                check('the hand-made lock lasts ' .. off .. ' ticks', math.abs(n - off) <= 1, true)
                w:DoOnFireBuffs()
                w:SetEnabled(false)
                while w.ReforgedLocked do WaitTicks(1) end
                WaitTicks(2)
                check('a switch-off asked meanwhile stands', w.ReforgedWantOn, false)
                w:SetEnabled(true)
                if not gone(d) then d:Destroy() end

                -- the milder variant: the Summit's phalanx drops its target 5 ticks after the shot, is not switched off
                local x3, z3 = FindPair(10)
                local s = at('ues0302', x3, z3, army)
                WaitTicks(5)
                local pw = s:GetWeaponByLabel('RightPhalanxGun01')
                local resets = {}
                local before = pw.ResetTarget
                pw.ResetTarget = function(self)
                    table.insert(resets, GetGameTick())
                    return before(self)
                end
                -- (a thread of our own waits 5 ticks from the same moment: the tick the drop must come on)
                local ref
                ForkThread(function()
                    WaitTicks(5)
                    ref = GetGameTick()
                end)
                pw:DoOnFireBuffs()
                check('the Summit phalanx (milder variant) is not switched off', pw.ReforgedLocked, nil)
                WaitTicks(12)
                check('the Summit phalanx drops its target once', table.getn(resets), 1)
                if resets[1] then check('it drops it 5 ticks after the shot', resets[1], ref) end
                if not gone(s) then s:Destroy() end
            end

            Sync.TestReloadLock = 'done'
            LOG('TEST phase done')
        end)
    end
end
