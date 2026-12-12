-- The sim's half of ui/tests/reforged_loyalist.lua (the Loyalist, url0303: clean-room clarifications.md section 6;
-- builder bal 2026-12-11). TEST ONLY: the test's runner adds this file to the end of a scratch copy of
-- data/fixes-stock/hook/lua/SimCallbacks.lua (no build has it). The callback TestLoyalist (cheats only) plays the
-- checks in the sim and LOGs "TEST ok" / "TEST FAIL" lines; Sync.TestLoyalist = 'done' at the end.
--   Reforged game: the Heavy Electron Bolter's second, turn-only yaw on the Torso (its blueprint values and its aim
--   controller); the main gun's stun on a tech 1 unit it hits, and none on a tech 3 unit.
--   Vanilla game: none of it (no second yaw, no stun buff on the main gun).
do
    local DoCallbackBeforeLoyalist = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestLoyalist' or not CheatsEnabled() then
            return DoCallbackBeforeLoyalist(name, data, units)
        end
        ForkThread(function()
            local function check(what, got, want)
                if got == want then
                    LOG('TEST ok   ' .. what)
                else
                    LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want))
                end
            end
            local army, enemy = 1, 3
            local cdr = ArmyBrains[army]:GetListOfUnits(categories.COMMAND, false)[1]
            local cp = cdr:GetPosition()
            local function spawn(bp, dx, dz, who)
                local x, z = cp[1] + dx, cp[3] + dz
                return CreateUnitHPR(bp, who or army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            end
            -- a target that does not shoot back, does not move and lasts
            local function dummy(u)
                for i = 1, u:GetWeaponCount() do u:GetWeapon(i):SetWeaponEnabled(false) end
                u:SetImmobile(true)
                u:SetMaxHealth(20000)
                u:SetHealth(u, 20000)
            end
            -- attacks `target` for up to `seconds`; true when the target was stunned at some beat
            local function stunnedBy(loyalist, target, seconds)
                IssueClearCommands({ loyalist })
                IssueAttack({ loyalist }, target)
                local seen = false
                for i = 1, seconds * 10 do
                    if target.Dead or target:BeenDestroyed() then break end
                    if target:IsStunned() then seen = true break end
                    WaitTicks(1)
                end
                IssueClearCommands({ loyalist })
                return seen
            end
            local reforged = rawget(_G, '__reforged_rules') ~= nil

            local loyalist = spawn('url0303', 40, 0)
            WaitTicks(5)
            local bolter = loyalist:GetWeaponByLabel('HeavyBolter')
            local main = loyalist:GetWeaponByLabel('Disintigrator')
            local bbp = bolter:GetBlueprint()
            local mbp = main:GetBlueprint()
            if reforged then
                check('the bolter\'s second yaw bone', bbp.TurretBoneDualYaw, 'Torso')
                check('its range', bbp.TurretDualYawRange, 180)
                check('its speed', bbp.TurretDualYawSpeed, 120)
                check('its aim controller is made', bolter.ReforgedDualYaw ~= nil, true)
                check('the main gun has no second yaw controller', main.ReforgedDualYaw, nil)
                local b = mbp.Buffs and mbp.Buffs[1]
                check('the main gun\'s stun buff', b and b.BuffType, 'STUN')
                check('its duration', b and b.Duration, 0.4)
            else
                check('Vanilla: no second yaw bone', bbp.TurretBoneDualYaw, nil)
                check('Vanilla: no second yaw controller', bolter.ReforgedDualYaw, nil)
                check('Vanilla: no stun buff on the main gun', mbp.Buffs, nil)
            end

            -- a tech 1 tank, unarmed, in front: the main gun's hits stun it (Reforged), never (Vanilla)
            local t1 = spawn('uel0201', 40, 14, enemy)
            dummy(t1)
            local t1Stunned = stunnedBy(loyalist, t1, 20)
            check(reforged and 'a tech 1 tank hit by the main gun is stunned' or 'Vanilla: a tech 1 tank hit by the main gun is not stunned',
                  t1Stunned, reforged)
            if not t1.Dead and not t1:BeenDestroyed() then t1:Destroy() end
            WaitTicks(20)

            -- a tech 3 bot, unarmed: never stunned
            local t3 = spawn('uel0303', 40, 14, enemy)
            dummy(t3)
            local hp = t3:GetHealth()
            local t3Stunned = stunnedBy(loyalist, t3, 15)
            check('the tech 3 bot was hit', t3:BeenDestroyed() or t3.Dead or t3:GetHealth() < hp, true)
            check('a tech 3 bot hit by the main gun is not stunned', t3Stunned, false)
            if not t3.Dead and not t3:BeenDestroyed() then t3:Destroy() end

            loyalist:Destroy()
            Sync.TestLoyalist = 'done'
            LOG('TEST phase done')
        end)
    end
end
