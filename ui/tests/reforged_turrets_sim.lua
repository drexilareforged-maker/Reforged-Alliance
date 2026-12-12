-- The sim's half of ui/tests/reforged_turrets.lua (turrets need bones, rules/12-turret-bones.lua; builder bal
-- 2026-12-11). TEST ONLY: the test's runner adds this file to the end of a scratch copy of
-- data/fixes-stock/hook/lua/SimCallbacks.lua (no build has it). The callback TestTurrets (cheats only) plays the checks
-- in the sim and LOGs "TEST ok" / "TEST FAIL" / "TEST note" lines; Sync.TestTurrets = 'done' at the end.
--   Both games: no unit weapon is turreted without its yaw, pitch and muzzle bones; the Atlantis's (ues0401) four
--   missile racks are unturreted, each finishes its set-up when an Atlantis is made (DamageMod set, the base weapon's
--   last step), and its racks fire at an enemy aircraft.
do
    local DoCallbackBeforeTurrets = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestTurrets' or not CheatsEnabled() then
            return DoCallbackBeforeTurrets(name, data, units)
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

            -- the blueprints
            local bad = {}
            for id, bp in __blueprints do
                if type(id) == 'string' and bp.Weapon and bp.BlueprintId == id then
                    for _, w in bp.Weapon do
                        if w.Turreted == true and not (w.TurretBoneYaw and w.TurretBonePitch and w.TurretBoneMuzzle) then
                            table.insert(bad, id .. ' ' .. tostring(w.Label))
                        end
                    end
                end
            end
            check(V .. 'no unit weapon is turreted without turret bones', table.concat(bad, ', '), '')
            local racks = 0
            for _, w in __blueprints.ues0401.Weapon do
                if string.find(w.Label or '', '^MissileRack') then
                    racks = racks + 1
                    check(V .. 'the Atlantis rack ' .. racks .. ' (' .. w.Label .. ') is unturreted', w.Turreted == true, false)
                end
            end
            check(V .. 'the Atlantis has four missile racks', racks, 4)

            -- an Atlantis at sea, an enemy aircraft over it
            local sx, sz
            for r = 40, 400, 15 do
                for k = 0, 23 do
                    local a = k * math.pi / 12
                    local x, z = cp[1] + r * math.cos(a), cp[3] + r * math.sin(a)
                    if x > 30 and z > 30 and x < mx - 30 and z < mz - 30 and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > 6 then
                        sx, sz = x, z
                        break
                    end
                end
                if sx then break end
            end
            if not sx then
                check('a sea spot for the Atlantis', false, true)
            else
                local u = CreateUnitHPR('ues0401', army, sx, GetSurfaceHeight(sx, sz), sz, 0, 0, 0)
                local e = CreateUnitHPR('uea0102', enemy, sx + 30, GetSurfaceHeight(sx, sz) + 20, sz, 0, 0, 0)
                WaitTicks(5)
                e:SetMaxHealth(50000)
                e:SetHealth(e, 50000)
                local shots = { n = 0 }
                local k = 0
                for i = 1, u:GetWeaponCount() do
                    local w = u:GetWeapon(i)
                    local label = w:GetBlueprint().Label or ''
                    if string.find(label, '^MissileRack') then
                        k = k + 1
                        check(V .. 'the Atlantis rack ' .. k .. ' (' .. label .. ') finished its set-up', w.DamageMod, 0)
                        local made = w.CreateProjectileAtMuzzle
                        w.CreateProjectileAtMuzzle = function(self, muzzle)
                            shots.n = shots.n + 1
                            return made(self, muzzle)
                        end
                    end
                end
                IssueAttack({ u }, e)
                for i = 1, 300 do
                    if shots.n > 0 then break end
                    WaitTicks(1)
                end
                note('the racks fired ' .. shots.n .. ' missile(s)')
                check(V .. "the Atlantis's racks fire at an enemy aircraft", shots.n > 0, true)
                for _, x in { u, e } do
                    if not gone(x) then x:Destroy() end
                end
            end

            Sync.TestTurrets = 'done'
            LOG('TEST phase done')
        end)
    end
end
