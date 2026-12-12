-- The sim's half of ui/tests/reforged_guidance.lua (the missile guidance helper: the clean-room balance table's
-- "weapon added" rows, F-bal-023, with sim.md's note that some transports got a weapon so their cargo can focus a
-- target; builder bal 2026-12-11). TEST ONLY: the test's runner adds this file to the end of a scratch copy of
-- data/fixes-stock/hook/lua/SimCallbacks.lua (no build has it). The callback TestGuidance (cheats only) plays the
-- checks in the sim and LOGs "TEST ok" / "TEST FAIL" / "TEST note" lines; Sync.TestGuidance = 'done' at the end.
--   Reforged game: the Aeon tech 2 transport (uaa0104) and the four tech 1 transports (uaa0107, uea0107, ura0107,
--   xsa0107) have the weapon GuidanceHelper (the table's values: range 22, no damage, no shot, no turret) at the end of
--   their list; the other tech 2 transports have none. A tech 1 transport told to attack an enemy tank keeps the
--   order, its helper takes the tank as its target, and the tank takes no damage; it still loads a bot.
--   Vanilla game: no GuidanceHelper anywhere; the attack order is not taken; the transport loads a bot.
do
    local DoCallbackBeforeGuidance = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestGuidance' or not CheatsEnabled() then
            return DoCallbackBeforeGuidance(name, data, units)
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
            local function clear(list)
                for _, u in list do
                    if not gone(u) then u:Destroy() end
                end
            end
            local function land(x, z)
                return x > 20 and z > 20 and x < mx - 20 and z < mz - 20 and GetTerrainHeight(x, z) >= GetSurfaceHeight(x, z) - 0.01
            end
            -- a land spot 60 to 200 from the player's commander with land 12 beyond it, away from the commander
            local function Spot()
                for r = 60, 200, 10 do
                    for k = 0, 23 do
                        local a = k * math.pi / 12
                        local x, z = cp[1] + r * math.cos(a), cp[3] + r * math.sin(a)
                        local ex, ez = cp[1] + (r + 12) * math.cos(a), cp[3] + (r + 12) * math.sin(a)
                        if land(x, z) and land(ex, ez) then return x, z, ex, ez end
                    end
                end
            end
            local function weaponBp(id, label)
                for _, w in (__blueprints[id] and __blueprints[id].Weapon) or {} do
                    if w.Label == label then return w end
                end
            end
            local function queued(u)
                return table.getn(u:GetCommandQueue() or {})
            end

            -- the blueprints
            local Helped = { 'uaa0104', 'uaa0107', 'uea0107', 'ura0107', 'xsa0107' }
            for _, id in Helped do
                local w = weaponBp(id, 'GuidanceHelper')
                check(V .. id .. ' has the weapon GuidanceHelper: ' .. tostring(reforged), w ~= nil, reforged)
                if reforged and w then
                    check(id .. "'s helper range", w.MaxRadius, 22)
                    check(id .. "'s helper does no damage", w.Damage, 0)
                    check(id .. "'s helper fires no shot", w.MuzzleSalvoSize, 0)
                    check(id .. "'s helper has no turret", w.Turreted == true, false)
                    local list = __blueprints[id].Weapon
                    check(id .. "'s helper is its last weapon", list[table.getn(list)].Label, 'GuidanceHelper')
                end
            end
            for _, id in { 'uea0104', 'ura0104', 'xsa0104' } do
                check(V .. id .. ' has no GuidanceHelper', weaponBp(id, 'GuidanceHelper'), nil)
            end

            local x, z, ex, ez = Spot()
            if not x then
                check('a land spot for the transports', false, true)
            else
                -- each tech 1 transport beside an enemy tank (its weapons off), told to attack it
                for _, id in { 'uaa0107', 'uea0107', 'ura0107', 'xsa0107' } do
                    local t = at(id, x, z, army)
                    local e = at('uel0201', ex, ez, enemy)
                    WaitTicks(5)
                    e:SetMaxHealth(5000)
                    e:SetHealth(e, 5000)
                    for i = 1, e:GetWeaponCount() do e:GetWeapon(i):SetWeaponEnabled(false) end
                    IssueStop({ e })
                    e:SetImmobile(true)
                    WaitSeconds(2)
                    IssueClearCommands({ t })
                    IssueAttack({ t }, e)
                    local hp = e:GetHealth()
                    local helper = t:GetWeaponByLabel('GuidanceHelper')
                    local aimed, held = false, 0
                    for i = 1, 150 do
                        if helper and helper:GetCurrentTarget() == e then aimed = true end
                        if queued(t) > 0 then held = held + 1 end
                        WaitTicks(1)
                    end
                    if reforged then
                        check('the ' .. id .. ' keeps the order to attack an enemy tank', held > 140, true)
                        check("the " .. id .. "'s helper takes the tank as its target", aimed, true)
                        check('the tank takes no damage from the ' .. id, e:GetHealth(), hp)
                    else
                        check('Vanilla: the ' .. id .. ' takes no order to attack', held, 0)
                        check('Vanilla: the ' .. id .. ' has no GuidanceHelper in play', helper, nil)
                    end
                    clear({ t, e })
                    WaitSeconds(1)
                end

                -- a tech 1 transport still loads a bot
                local t = at('uea0107', x, z, army)
                local b = at('uel0106', x + 6, z, army)
                WaitSeconds(2)
                IssueTransportLoad({ b }, t)
                local loaded = false
                for i = 1, 300 do
                    if b:IsUnitState('Attached') then loaded = true break end
                    WaitTicks(1)
                end
                check(V .. 'a tech 1 transport loads a bot', loaded, true)
                clear({ t, b })
            end

            Sync.TestGuidance = 'done'
            LOG('TEST phase done')
        end)
    end
end
