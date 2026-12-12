-- The sim's half of ui/tests/reforged_autooc.lua (automatic overcharge, clean-room F-sim-214; builder bal
-- 2026-12-11). TEST ONLY: the test's runner adds this file to the end of a scratch copy of
-- data/fixes-stock/hook/lua/SimCallbacks.lua (no build has it). The callback TestAutoOC plays the checks in the sim
-- and LOGs "TEST ok" / "TEST FAIL" lines; Sync.TestAutoOC names the phase reached:
--   'off'   the weapon is there and fires nothing while off: the interface now turns it on with the real callback;
--   'on'    it fired on its own, 5 s apart, never while building: the interface turns it off;
--   'done'  nothing fired while off again.
-- The game runs WITHOUT cheats (-Options 'CheatsEnabled=false'): in a cheat game the engine lets a sender command
-- every army (OkayToMessWithArmy, as the original's), so the permission checks below need a game without them. No
-- cheat test guards this callback for that reason: the file is only ever in a scratch copy.
-- Permission checks (Reforged): run in the callback itself, while the sender's (army 1's) orders are the ones being
-- carried out, the real callback ReforgedAutoOvercharge is given other armies' commanders (the ally's, army 2; the
-- enemy's, army 3), alone and mixed with the sender's own, and a dead unit: only the sender's own living commander
-- changes. What the interface hears: the ally's and the enemy's are switched on and off from the sim itself; the
-- interface must hear of the ally's alone (Sync.TestAutoOCIds names the three commanders to it; test only).
-- Vanilla game: no automatic weapon, no switch.
do
    local DoCallbackBeforeAutoOCTest = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestAutoOC' then
            return DoCallbackBeforeAutoOCTest(name, data, units)
        end
        local function check(what, got, want)
            if got == want then
                LOG('TEST ok   ' .. what)
            else
                LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want))
            end
        end
        local function phase(p)
            Sync.TestAutoOC = p
            LOG('TEST phase ' .. p)
        end
        local function commanderOf(army)
            return ArmyBrains[army]:GetListOfUnits(categories.COMMAND, false)[1]
        end
        local function onOff(u) return u.ReforgedAutoOC or false end
        local army, ally, enemy = 1, 2, 3
        local brain = ArmyBrains[army]
        local cdr, allyCdr, foeCdr = commanderOf(army), commanderOf(ally), commanderOf(enemy)
        local reforged = rawget(_G, '__reforged_rules') ~= nil
        check('a game without cheats', ScenarioInfo.Options.CheatsEnabled ~= 'true', true)
        if not reforged then
            check('Vanilla: no automatic overcharge weapon', cdr:GetWeaponByLabel('AutoOverCharge'), nil)
            check('Vanilla: no switch on the unit', cdr.ReforgedSetAutoOvercharge, nil)
            phase('done')
            return
        end

        -- who may switch it: here, in the callback, the sender is army 1
        check('each commander has the automatic weapon',
              cdr:GetWeaponByLabel('AutoOverCharge') ~= nil and allyCdr:GetWeaponByLabel('AutoOverCharge') ~= nil
              and foeCdr:GetWeaponByLabel('AutoOverCharge') ~= nil, true)
        DoCallback('ReforgedAutoOvercharge', { On = true }, { foeCdr })
        check("the enemy's commander sent alone: no change", onOff(foeCdr), false)
        check("the enemy's commander sent alone: no watch started", foeCdr.ReforgedAutoOCThread, nil)
        DoCallback('ReforgedAutoOvercharge', { On = true }, { allyCdr })
        check("the ally's commander sent alone: no change", onOff(allyCdr), false)
        DoCallback('ReforgedAutoOvercharge', { On = true }, { foeCdr, 'not a unit', cdr, 12, allyCdr })
        check("a mixed list: the sender's own commander turned on", onOff(cdr), true)
        check("a mixed list: the enemy's unchanged", onOff(foeCdr), false)
        check("a mixed list: the ally's unchanged", onOff(allyCdr), false)
        foeCdr:ReforgedSetAutoOvercharge(true)   -- (from the sim itself, not a sender)
        DoCallback('ReforgedAutoOvercharge', { On = false }, { foeCdr })
        check("the enemy's commander cannot be switched off by the sender either", onOff(foeCdr), true)
        foeCdr:ReforgedSetAutoOvercharge(false)
        local wasDead = cdr.Dead
        cdr.Dead = true   -- (for this one call: the callback must leave a dead unit alone)
        DoCallback('ReforgedAutoOvercharge', { On = false }, { cdr })
        cdr.Dead = wasDead
        check("a dead unit, even the sender's own, is ignored", onOff(cdr), true)
        DoCallback('ReforgedAutoOvercharge', { On = false }, { cdr })
        check("the sender's own commander turned off again", onOff(cdr), false)

        ForkThread(function()
            local cp = cdr:GetPosition()
            -- what the interface hears of: the ally's and the enemy's switched on and off from the sim
            allyCdr:ReforgedSetAutoOvercharge(true)
            foeCdr:ReforgedSetAutoOvercharge(true)
            WaitTicks(2)
            allyCdr:ReforgedSetAutoOvercharge(false)
            foeCdr:ReforgedSetAutoOvercharge(false)
            Sync.TestAutoOCIds = { own = cdr:GetEntityId(), ally = allyCdr:GetEntityId(), foe = foeCdr:GetEntityId() }

            local auto = cdr:GetWeaponByLabel('AutoOverCharge')
            local abp = auto:GetBlueprint()
            check('its range', abp.MaxRadius, 22)
            check('its rate of fire', abp.RateOfFire, 0.2)
            check('it picks its own targets', abp.ManualFire, false)
            check('the manual overcharge is still the first overcharge weapon',
                  cdr:GetWeaponByLabel('OverCharge'):GetBlueprint().Label, 'OverCharge')

            -- energy to spare, and enemies in reach that neither move nor shoot nor die
            brain:GiveStorage('ENERGY', 100000)
            brain:GiveResource('ENERGY', 100000)
            local targets = {}
            for i = 1, 3 do
                local x, z = cp[1] + 6 + 3 * i, cp[3] + 10
                local u = CreateUnitHPR('uel0201', enemy, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                for w = 1, u:GetWeaponCount() do u:GetWeapon(w):SetWeaponEnabled(false) end
                u:SetImmobile(true)
                u:SetMaxHealth(200000)
                u:SetHealth(u, 200000)
                table.insert(targets, u)
            end
            local function shots() return auto.ReforgedShots or 0 end
            WaitSeconds(6)
            check('off by default: no automatic shot in 6 s', shots(), 0)
            check('off by default: the state', onOff(cdr), false)

            phase('off')
            local waited = 0
            while not cdr.ReforgedAutoOC and waited < 100 do WaitTicks(1) waited = waited + 1 end
            check("the interface's callback turned it on", cdr.ReforgedAutoOC, true)
            local t0 = GetGameTick()
            local times = {}
            local last = shots()
            while GetGameTick() - t0 < 160 do
                brain:GiveResource('ENERGY', 100000)
                if shots() > last then
                    last = shots()
                    table.insert(times, GetGameTick())
                end
                WaitTicks(1)
            end
            check('it fired on its own (2 to 4 shots in 16 s)', table.getn(times) >= 2 and table.getn(times) <= 4, true)
            local gap = 1000
            for i = 2, table.getn(times) do gap = math.min(gap, times[i] - times[i - 1]) end
            check('at least 5 s between its shots', table.getn(times) < 2 or gap >= 50, true)

            -- building: never armed while the commander builds
            local bx, bz = cp[1] - 8, cp[3] - 8
            IssueClearCommands({ cdr })
            IssueBuildMobile({ cdr }, { bx, GetTerrainHeight(bx, bz), bz }, 'ueb1101', {})
            local built, armedWhileBuilding = 0, false
            for i = 1, 150 do
                brain:GiveResource('ENERGY', 100000)
                if cdr:IsUnitState('Building') then
                    built = built + 1
                    if auto.ReforgedArmed then armedWhileBuilding = true end
                end
                WaitTicks(1)
            end
            check('the commander built', built > 0, true)
            check('never armed while building', armedWhileBuilding, false)
            phase('on')

            waited = 0
            while cdr.ReforgedAutoOC and waited < 100 do WaitTicks(1) waited = waited + 1 end
            check("the interface's callback turned it off", cdr.ReforgedAutoOC, false)
            WaitSeconds(5.5)   -- (a pause running from a last shot ends)
            local before = shots()
            for i = 1, 80 do
                brain:GiveResource('ENERGY', 100000)
                WaitTicks(1)
            end
            check('no automatic shot while off', shots(), before)
            check('the main gun is on again', cdr:GetWeapon(1).ReforgedOn ~= false, true)
            for _, u in targets do if not u:BeenDestroyed() then u:Destroy() end end
            phase('done')
        end)
    end
end
