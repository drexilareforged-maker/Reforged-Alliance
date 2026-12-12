-- The sim's half of ui/tests/reforged_factories.lua (HQ and support factories, builder fact 2026-12-11). TEST ONLY: the
-- test's runner adds this file to the end of a scratch copy of data/fixes-stock/hook/lua/SimCallbacks.lua (no build
-- has it). The callback TestFactories (cheats only) plays the checks in the sim and LOGs "TEST ok" / "TEST FAIL" /
-- "TEST note" lines; Sync.TestFactories names the phase reached, for the interface's checks.
--   Reforged game: the blueprints; no support factory without an HQ; T1 -> T2 HQ at the difference's cost (the
--   upgrading factory and an engineer assisting it), the Guard order off while upgrading into an HQ and back when
--   the upgrade stops; T1 -> support; what a support factory builds by the HQs (same layer, other layer, T3); a unit in
--   production when the HQ dies; T2 support -> T3 support; an HQ given away; the lobby's and a script's restrictions.
--   Vanilla game: none of it (no support factory, the original's upgrade cost).
do
    local DoCallbackBeforeFactories = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestFactories' or not CheatsEnabled() then
            return DoCallbackBeforeFactories(name, data, units)
        end
        ForkThread(function()
            local failed = 0
            local function check(what, got, want)
                if got == want then
                    LOG('TEST ok   ' .. what)
                else
                    failed = failed + 1
                    LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want))
                end
            end
            local function near(what, got, want, tol)
                if type(got) == 'number' and math.abs(got - want) <= tol then
                    LOG(string.format('TEST ok   %s: %.2f (want %.2f)', what, got, want))
                else
                    failed = failed + 1
                    LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want) .. ' +- ' .. tostring(tol))
                end
            end
            local function note(text) LOG('TEST note ' .. text) end
            local function phase(p)
                Sync.TestFactories = p
                LOG('TEST phase ' .. p)
            end

            local army = 1
            local brain = ArmyBrains[army]
            local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
            local cp = cdr:GetPosition()
            local function spawn(bp, dx, dz, who)
                local x, z = cp[1] + dx, cp[3] + dz
                return CreateUnitHPR(bp, who or army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            end
            local function find(bp, who)
                for _, u in ArmyBrains[who or army]:GetListOfUnits(categories[bp], false) or {} do
                    if not u.Dead and not u:BeenDestroyed() and u:GetFractionComplete() >= 1 then return u end
                end
                return nil
            end
            local function gone(u) return not u or u.Dead or u:BeenDestroyed() end
            -- waits up to `seconds` for f() to hold; true when it did
            local function waitFor(f, seconds)
                for i = 1, seconds * 10 do
                    if f() then return true end
                    WaitTicks(1)
                end
                return f() and true or false
            end
            -- The mass and energy `builders` draw (each beat's rate times the share received) until `done()` holds, in
            -- a thread of its own from now on: acc.mass, acc.energy, acc.beats, acc.done. More builders may be added
            -- to the list on the way.
            local function watch(builders, done)
                local acc = { mass = 0, energy = 0, beats = 0, done = false }
                ForkThread(function()
                    while not done() and acc.beats < 1200 do
                        for _, b in builders do
                            if not gone(b) then
                                local got = b:GetResourceConsumed() or 1
                                acc.mass = acc.mass + b:GetConsumptionPerSecondMass() * 0.1 * got
                                acc.energy = acc.energy + b:GetConsumptionPerSecondEnergy() * 0.1 * got
                            end
                        end
                        acc.beats = acc.beats + 1
                        WaitTicks(1)
                    end
                    acc.done = true
                end)
                return acc
            end

            WaitTicks(2)

            if not rawget(_G, '__reforged_rules') then
                -- a Vanilla game: the game's own factories, nothing of ours
                check('Vanilla: no support factory blueprint', __blueprints.ueb0211, nil)
                check('Vanilla: the tech 2 land factory is the original\'s (no HQ mark)', __blueprints.ueb0201.ReforgedFactory, nil)
                check('Vanilla: its cost is the original\'s', __blueprints.ueb0201.Economy.BuildCostMass, 800)
                check('Vanilla: the factories\' sim hooks are not joined', rawget(import('/lua/sim/Unit.lua'), 'ReforgedFactoriesInstall'), nil)
                local f = spawn('ueb0101', 20, 0)
                f:SetBuildRate(200)
                IssueUpgrade({ f }, 'ueb0201')
                check('Vanilla: the upgrade starts', waitFor(function() return f:IsUnitState('Upgrading') end, 5), true)
                WaitTicks(3)
                near('Vanilla: the upgrade draws the full cost (mass a second)', f:GetConsumptionPerSecondMass(), 800 * 200 / 1600, 0.5)
                check('Vanilla: the upgrading factory keeps its Guard order (not taken)', f.ReforgedGuardTaken, nil)
                phase('done')
                LOG('TEST sim done: ' .. failed .. ' failed')
                return
            end

            -- 1. the blueprints
            local supports = 0
            for _, fac in { 'ueb', 'uab', 'urb', 'xsb' } do
                for _, n in { '0211', '0212', '0213', '0311', '0312', '0313' } do
                    if __blueprints[fac .. n] then supports = supports + 1 end
                end
            end
            check('24 support factories', supports, 24)
            local s2, s3, hq2 = __blueprints.ueb0211, __blueprints.ueb0311, __blueprints.ueb0201
            check('the T2 land support factory\'s name', s2 and s2.Description, 'Support Land Factory')
            check('it upgrades from the T1 land factory', s2 and s2.General.UpgradesFrom, 'ueb0101')
            check('and to the T3 land support factory', s2 and s2.General.UpgradesTo, 'ueb0311')
            check('the T3 one upgrades from the T2 one', s3 and s3.General.UpgradesFrom, 'ueb0211')
            check('the T2 land support factory\'s mass and build time', s2 and (s2.Economy.BuildCostMass .. ' ' .. s2.Economy.BuildTime), '580 1200')
            check('the T2 land HQ\'s mass, energy and build time', hq2.Economy.BuildCostMass .. ' ' .. hq2.Economy.BuildCostEnergy .. ' ' .. hq2.Economy.BuildTime, '1410 11200 2300')
            check('the Seraphim T3 naval support factory\'s health', __blueprints.xsb0313 and __blueprints.xsb0313.Defense.MaxHealth, 14000)
            check('the HQ is marked an HQ', hq2.ReforgedFactory and hq2.ReforgedFactory.kind, 'hq')
            check('the Cybran shield upgrade costs the difference', __blueprints.urb4205.Economy.ReforgedUpgradeDifference, true)
            check('the support factory wears the HQ\'s model', s2 and s2.Display.MeshBlueprint, '/units/ueb0201/ueb0201_mesh')

            -- 2. a fresh army: no support factory
            local f1 = spawn('ueb0101', 20, 0)
            local e2 = spawn('uel0208', -12, 0)
            WaitTicks(2)
            check('no HQ: the T1 land factory may upgrade to the HQ', f1:CanBuild('ueb0201'), true)
            check('no HQ: not to the support factory', f1:CanBuild('ueb0211'), false)
            check('no HQ: a T2 engineer may not build the support factory', e2:CanBuild('ueb0211'), false)

            -- 3. T1 land -> T2 land HQ: the difference, the factory and an engineer assisting it
            f1:SetBuildRate(200)
            local builders = { f1 }
            local acc = watch(builders, function() return gone(f1) end)
            IssueUpgrade({ f1 }, 'ueb0201')
            check('the upgrade to the HQ starts', waitFor(function() return f1:IsUnitState('Upgrading') end, 5), true)
            check('the upgrading factory has no Guard order', f1.ReforgedGuardTaken, true)
            WaitTicks(2)
            near('the upgrade draws the difference (mass a second)', f1:GetConsumptionPerSecondMass(), (1410 - 240) * 200 / 2300, 0.5)
            near('the upgrade draws the difference (energy a second)', f1:GetConsumptionPerSecondEnergy(), (11200 - 2100) * 200 / 2300, 3)
            local e1 = spawn('uel0105', 26, 6)
            table.insert(builders, e1)
            IssueGuard({ e1 }, f1)
            local helped = waitFor(function() return e1:GetFocusUnit() ~= nil and e1:GetConsumptionPerSecondMass() > 0 end, 6)
            check('an engineer assists the upgrade', helped, true)
            if helped then
                near('the engineer draws the difference too (mass a second)', e1:GetConsumptionPerSecondMass(), (1410 - 240) * e1:GetBuildRate() / 2300, 0.05)
            end
            waitFor(function() return acc.done end, 60)
            local hq = find('ueb0201')
            check('the HQ is finished and the T1 factory gone', hq ~= nil and gone(f1), true)
            near('mass drawn by the whole upgrade (the difference: 1170)', acc.mass, 1170, 25)
            near('energy drawn by the whole upgrade (the difference: 9100)', acc.energy, 9100, 200)
            note("the upgrade to the HQ took " .. acc.beats .. " beats (the HQ's full build time, 2300, over the rates: 200 and the engineer's)")
            if not hq then
                LOG('TEST sim done: ' .. failed .. ' failed')
                return
            end
            IssueClearCommands({ e1 })

            -- the Guard order comes back when an upgrade into an HQ stops
            local fa = spawn('ueb0102', 20, 30)
            WaitTicks(2)
            IssueUpgrade({ fa }, 'ueb0202')
            waitFor(function() return fa:IsUnitState('Upgrading') end, 5)
            check('an air factory upgrading into its HQ has no Guard order', fa.ReforgedGuardTaken, true)
            IssueClearCommands({ fa })
            WaitTicks(5)
            check('its Guard order is back when the upgrade is called off', fa.ReforgedGuardTaken, nil)

            -- 4. with the land HQ: the land support factory (not the air one)
            local f2 = spawn('ueb0101', 20, -30)
            WaitTicks(2)
            check('with a land HQ: the T1 land factory may upgrade to the support factory', f2:CanBuild('ueb0211'), true)
            check('with a land HQ: a T1 air factory may not upgrade to the air support factory', fa:CanBuild('ueb0212'), false)
            check('with a land HQ: a T2 engineer may build the land support factory', e2:CanBuild('ueb0211'), true)
            check('with a T2 land HQ: no T3 land support factory', e2:CanBuild('ueb0311'), false)
            phase('hq')
            WaitSeconds(3)
            f2:SetBuildRate(200)
            IssueUpgrade({ f2 }, 'ueb0211')
            check('the upgrade to the support factory starts as an upgrade', waitFor(function() return f2:IsUnitState('Upgrading') end, 5), true)
            WaitTicks(2)
            near('it draws the difference (mass a second)', f2:GetConsumptionPerSecondMass(), (580 - 240) * 200 / 1200, 0.5)
            waitFor(function() return gone(f2) end, 30)
            local sup = find('ueb0211')
            check('the support factory is finished and the T1 factory gone', sup ~= nil and gone(f2), true)
            if not sup then
                LOG('TEST sim done: ' .. failed .. ' failed')
                return
            end
            check('the support factory\'s health', sup:GetMaxHealth(), 4000)
            check('the support factory builds T2 tanks with a T2 land HQ', sup:CanBuild('uel0202'), true)
            check('and T2 engineers', sup:CanBuild('uel0208'), true)
            phase('support')
            WaitSeconds(3)

            -- 5. the HQ dies while the support factory builds (F-sim-002's open question)
            sup:SetBuildRate(4)
            IssueBuildFactory({ sup }, 'uel0202', 3)
            waitFor(function() local u = sup:GetFocusUnit() return u and u:GetFractionComplete() > 0.02 end, 20)
            local tank = sup:GetFocusUnit()
            local before = tank and tank:GetFractionComplete() or 0
            hq:Kill(hq, 'Normal', 0)
            WaitTicks(3)
            check('HQ dead: the support factory builds no T2 tank', sup:CanBuild('uel0202'), false)
            check('HQ dead: nor T2 engineers', sup:CanBuild('uel0208'), false)
            check('HQ dead: it still builds T1 tanks', sup:CanBuild('uel0201'), true)
            check('HQ dead: a T2 engineer may not build the support factory', e2:CanBuild('ueb0211'), false)
            phase('nohq')
            local still = tank and not gone(tank) and sup:GetFocusUnit() == tank
            WaitTicks(10)
            local after = tank and not gone(tank) and tank:GetFractionComplete() or -1
            note('F-sim-002: the T2 tank in production when the HQ died: ' .. (tank and (still and 'still the factory\'s work' or 'not the factory\'s work') or 'none seen') ..
                string.format(', %.3f -> %.3f a second later', before, after))
            check('the tank in production goes on being built', after > before, true)
            sup:SetBuildRate(400)
            local finished = waitFor(function() return gone(tank) or tank:GetFractionComplete() >= 1 end, 20)
            check('the tank in production is finished', finished and tank and not gone(tank) and tank:GetFractionComplete() >= 1, true)
            WaitSeconds(3)
            local work = sup:GetFocusUnit()
            local queue = sup:GetCommandQueue() or {}
            note('F-sim-002: then the support factory\'s work: ' .. tostring(work and not gone(work) and work:GetBlueprint().BlueprintId) ..
                ', its queue ' .. table.getn(queue) .. ' order(s)')
            check('the queued T2 tanks are dropped (no new T2 tank started)', work == nil or gone(work) or work == tank or work:GetBlueprint().BlueprintId ~= 'uel0202', true)
            sup:SetBuildRate(40)
            IssueClearCommands({ sup })

            -- 6. an HQ of the same faction in another layer: T2 engineers only
            local airHQ = spawn('ueb0202', -40, 30)
            WaitTicks(3)
            check('a T2 air HQ: the land support factory builds T2 engineers', sup:CanBuild('uel0208'), true)
            check('a T2 air HQ: but no T2 tanks', sup:CanBuild('uel0202'), false)
            check('a T2 air HQ: the air factory may upgrade to the air support factory', fa:CanBuild('ueb0212'), true)
            local f5 = spawn('ueb0101', 50, 0)
            WaitTicks(2)
            check('a T2 air HQ: the land support factory still needs a land HQ', f5:CanBuild('ueb0211'), false)

            -- 7. a T3 land HQ: T2 support -> T3 support at the difference; T3 units; then the T3 HQ dies
            local hq3 = spawn('ueb0301', -40, -30)
            WaitTicks(3)
            check('a T3 land HQ: the support factory builds T2 tanks again', sup:CanBuild('uel0202'), true)
            check('a T3 land HQ: the T2 support factory may upgrade to the T3 one', sup:CanBuild('ueb0311'), true)
            check('a T3 land HQ: an HQ never offers the T3 support factory', hq3:CanBuild('ueb0311'), false)
            sup:SetBuildRate(200)
            IssueUpgrade({ sup }, 'ueb0311')
            check('the support factory upgrades to T3', waitFor(function() return sup:IsUnitState('Upgrading') end, 5), true)
            WaitTicks(2)
            near('it draws the difference (mass a second)', sup:GetConsumptionPerSecondMass(), (1440 - 580) * 200 / 3200, 0.5)
            check('upgrading into a support factory keeps the Guard order', sup.ReforgedGuardTaken, nil)
            waitFor(function() return gone(sup) end, 30)
            local sup3 = find('ueb0311')
            check('the T3 support factory is finished', sup3 ~= nil, true)
            if sup3 then
                check('the T3 support factory builds T3 land units', sup3:CanBuild('uel0303'), true)
                hq3:Kill(hq3, 'Normal', 0)
                WaitTicks(3)
                check('T3 HQ dead: no T3 land units', sup3:CanBuild('uel0303'), false)
                check('T3 HQ dead: no T2 tanks either (no land HQ)', sup3:CanBuild('uel0202'), false)
                check('T3 HQ dead: T2 engineers (the T2 air HQ)', sup3:CanBuild('uel0208'), true)
                check('T3 HQ dead: no T3 engineers', sup3:CanBuild('uel0309'), false)

                -- 8. an HQ given away
                local hq2b = spawn('ueb0201', -40, -30)
                WaitTicks(3)
                check('a new T2 land HQ: the T3 support factory builds T2 tanks', sup3:CanBuild('uel0202'), true)
                local other = 3
                local fo = spawn('ueb0101', 0, 0, other)
                WaitTicks(2)
                check('the other army has no UEF land HQ', fo:CanBuild('ueb0211'), false)
                local given = ChangeUnitArmy(hq2b, other)
                WaitTicks(3)
                check('the HQ given away: our support factory builds no T2 tank', sup3:CanBuild('uel0202'), false)
                check('the HQ given away: the other army may build the support factory', fo:CanBuild('ueb0211'), true)
                local have = import('/lua/sim/Unit.lua').ReforgedFactoriesHQs(other)
                check('the other army counts a T2 UEF land HQ', have.UEFLAND, 2)
                if given and not gone(given) then given:Kill(given, 'Normal', 0) end
                WaitTicks(3)
                check('the given HQ killed: the other army may not build the support factory', fo:CanBuild('ueb0211'), false)
            end

            -- 9. the lobby's and the scripts' restrictions
            AddBuildRestriction(army, categories.ueb0212)
            WaitTicks(1)
            check('a restriction on the air support factory holds with an air HQ', fa:CanBuild('ueb0212'), false)
            RemoveBuildRestriction(army, categories.uel0201)
            WaitTicks(1)
            check('another restriction lifted: it still holds', fa:CanBuild('ueb0212'), false)
            local fn = spawn('ueb0103', 60, 60)
            WaitTicks(2)
            RemoveBuildRestriction(army, categories.ALLUNITS)
            WaitTicks(1)
            check('every restriction lifted by a script: the air support factory (the air HQ)', fa:CanBuild('ueb0212'), true)
            check('every restriction lifted by a script: still no naval support factory (no naval HQ)', fn:CanBuild('ueb0213'), false)
            check('every restriction lifted by a script: still no land support factory (no land HQ)', f5:CanBuild('ueb0211'), false)

            phase('done')
            LOG('TEST sim done: ' .. failed .. ' failed')
        end)
    end
end
