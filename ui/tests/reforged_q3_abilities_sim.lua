-- Unit abilities (builder fact, 2026-12-11; clean-room F-sim-385, 386, 389, 390). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua (see there).
local function HasIntel(id, field)
    local bp = __blueprints[id]
    return bp and bp.Intel and bp.Intel[field] and true or false
end

-- F-sim-389: intel buttons start off for a human player, on for an AI
Q3Tests['abilities 1 intel buttons'] = function(T)
    local list = {
        { 'url0101', 'RULEUTC_CloakToggle', 'Cloak' },
        { 'ura0303', 'RULEUTC_StealthToggle', 'RadarStealth' },
        { 'ura0304', 'RULEUTC_StealthToggle', 'RadarStealth' },
        { 'ura0401', 'RULEUTC_StealthToggle', 'RadarStealth' },
        { 'uea0304', 'RULEUTC_JammingToggle', 'Jammer' },
    }
    local made = {}
    for i, e in list do
        local id, toggle, intel = e[1], e[2], e[3]
        local mine = T.spawn(id, -20 + 8 * i, -25)
        local ai = T.spawn(id, -20 + 8 * i, -35, T.ally)
        table.insert(made, mine)
        table.insert(made, ai)
        WaitTicks(2)
        local button = mine:TestToggleCaps(toggle)
        if not T.reforged then
            if id == 'url0101' or id == 'ura0303' or id == 'ura0304' then
                T.check('Vanilla: ' .. id .. ' has its button', button, true)
                T.check("Vanilla: a human's " .. id .. ' starts off', mine:GetScriptBit(toggle), true)
                T.check("Vanilla: an AI's " .. id .. ' starts off too', ai:GetScriptBit(toggle), true)
            else
                T.check('Vanilla: ' .. id .. ' has no such button', button, false)
            end
        else
            -- (the Soul Ripper's stealth and the UEF bomber's jamming come with the balance layer, their buttons with it)
            -- (the sim's blueprints fill a missing JamRadius with { Min = 0, Max = 0 })
            local has
            if intel == 'Jammer' then
                local j = __blueprints[id].Intel and __blueprints[id].Intel.JamRadius
                has = type(j) == 'table' and (j.Max or 0) > 0 or false
            else
                has = HasIntel(id, intel)
            end
            T.check(id .. ' has the button exactly when it has the intel', button, has)
            if button then
                T.check("a human's " .. id .. ': ' .. toggle .. ' starts off (the bit set)', mine:GetScriptBit(toggle), true)
                T.check("a human's " .. id .. ': ' .. intel .. ' off', mine:IsIntelEnabled(intel), false)
                T.check("a human's " .. id .. ': no upkeep', mine.MaintenanceConsumption and true or false, false)
                T.check("an AI's " .. id .. ': ' .. toggle .. ' starts on (the bit clear)', ai:GetScriptBit(toggle), false)
                -- (after its recharge, F-sim-331, when its own script had turned it off first)
                T.check("an AI's " .. id .. ': ' .. intel .. ' on', T.waitFor(function() return ai:IsIntelEnabled(intel) end, 3), true)
                T.check("an AI's " .. id .. ': upkeep on', ai.MaintenanceConsumption and true or false, true)
                -- the button still works both ways for the human
                mine:SetScriptBit(toggle, false)
                T.check("a human's " .. id .. ': turned on, ' .. intel .. ' on', T.waitFor(function() return mine:IsIntelEnabled(intel) end, 3), true)
                mine:SetScriptBit(toggle, true)
                T.check("a human's " .. id .. ': turned off again, ' .. intel .. ' off', mine:IsIntelEnabled(intel), false)
            else
                T.note(id .. ': no ' .. intel .. ' in this game (no balance layer), so no button')
            end
        end
    end
    T.clear(made)
end

-- F-sim-386: the Selen's auto-cloak
Q3Tests['abilities 2 selen'] = function(T)
    local selen = T.spawn('xsl0101', 45, -20)
    WaitTicks(2)
    local wait = (__blueprints.xsl0101.Intel.StealthWaitTime or 1)
    if not T.reforged then
        T.check('Vanilla: the Selen has no cloak button', selen:TestToggleCaps('RULEUTC_CloakToggle'), false)
        T.check('Vanilla: a still Selen cloaks by itself', T.waitFor(function() return selen:IsIntelEnabled('Cloak') end, wait + 2), true)
        T.clear({ selen })
        return
    end
    local vision = selen:GetIntelRadius('Vision')
    T.check('the Selen has the cloak button', selen:TestToggleCaps('RULEUTC_CloakToggle'), true)
    T.check('auto-cloak starts off (the bit set)', selen:GetScriptBit('RULEUTC_CloakToggle'), true)
    WaitSeconds(wait + 1)
    T.check('a fresh Selen standing still stays visible', selen:IsIntelEnabled('Cloak'), false)
    T.check('and keeps its radar stealth off', selen:IsIntelEnabled('RadarStealth'), false)
    -- auto-cloak on
    selen:SetScriptBit('RULEUTC_CloakToggle', false)
    T.check('auto-cloak on: not at once', selen.Cloaked and true or false, false)
    T.check('auto-cloak on: it cloaks after the wait', T.waitFor(function() return selen.Cloaked end, wait + 1), true)
    -- (the intel after its recharge, F-sim-331)
    T.check('cloaked: cloak on', T.waitFor(function() return selen:IsIntelEnabled('Cloak') end, 3), true)
    T.check('cloaked: radar stealth on', selen:IsIntelEnabled('RadarStealth'), true)
    T.check('cloaked: upkeep on', selen.MaintenanceConsumption and true or false, true)
    T.check('cloaked: vision x 0.8', selen:GetIntelRadius('Vision'), math.floor(vision * 0.8))
    -- moving shows it
    IssueMove({ selen }, T.pos(45, -5))
    T.check('moving shows it', T.waitFor(function() return not selen.Cloaked end, 2), true)
    T.check('shown: cloak off', selen:IsIntelEnabled('Cloak'), false)
    T.check('shown: vision back', selen:GetIntelRadius('Vision'), vision)
    T.check('shown: no upkeep', selen.MaintenanceConsumption and true or false, false)
    T.check('stopped again: it cloaks again', T.waitFor(function() return selen.Cloaked end, wait + 8), true)
    -- an attack order shows it, and it fires (its shots counted; whether they land, on this slope, is the weapons'
    -- own business, so a miss is only noted)
    -- (the enemy's engineer held in place: its AI would walk it off to build)
    local target = T.spawn('uel0105', 45, 2, T.enemy)
    WaitTicks(2)
    target:SetImmobile(true)
    local hp = target:GetHealth()
    local gun = selen:GetWeaponByLabel('LaserTurret')
    local shots = 0
    local onFired = gun.OnWeaponFired
    gun.OnWeaponFired = function(self, a1, a2)
        shots = shots + 1
        return onFired(self, a1, a2)
    end
    T.check('a cloaked Selen does not fire at an enemy beside it',
        T.waitFor(function() return shots > 0 or target:GetHealth() < hp end, 2), false)
    IssueAttack({ selen }, target)
    T.check('an attack order shows it', T.waitFor(function() return not selen.Cloaked end, 2), true)
    T.check('and it fires', T.waitFor(function() return shots > 0 end, 4), true)
    if not T.waitFor(function() return T.gone(target) or target:GetHealth() < hp end, 4) then
        T.note(string.format('the Selen fired %d shot(s) and none hit its target', shots))
    end
    gun.OnWeaponFired = nil
    -- auto-cloak off
    IssueClearCommands({ selen })
    selen:SetScriptBit('RULEUTC_CloakToggle', true)
    WaitSeconds(wait + 2)
    T.check('auto-cloak off: it stays visible', selen.Cloaked and true or false, false)
    T.clear({ selen, target })
end

-- (a control for the Selen: one whose auto-cloak was never on fires on an attack order like any unit)
Q3Tests['abilities 2a selen control'] = function(T)
    if not T.reforged then return end
    local selen = T.spawn('xsl0101', -45, -20)
    local target = T.spawn('uel0105', -45, -13, T.enemy)
    WaitTicks(2)
    target:SetImmobile(true)
    local hp = target:GetHealth()
    IssueAttack({ selen }, target)
    T.check('auto-cloak never on: it fires on an attack order',
        T.waitFor(function() return T.gone(target) or target:GetHealth() < hp end, 6), true)
    T.clear({ selen, target })
end

-- F-sim-390: the Cybran dual-purpose units' anti-air takes the turret by itself
Q3Tests['abilities 3 shared turret'] = function(T)
    local function caps(id)
        -- (the sim's blueprints hold the caps as the name of the one cap set, or as the mask)
        local c = __blueprints[id].General.ToggleCaps
        if type(c) == 'table' then return c.RULEUTC_WeaponToggle and true or false end
        if type(c) == 'string' and string.find(string.lower(c), 'weapontoggle', 1, true) then return true end
        local n = tonumber(c)
        return n and math.mod(math.floor(n / 2), 2) == 1 or false
    end
    local aa = T.spawn('url0104', -25, 20)
    WaitTicks(2)
    if not T.reforged then
        T.check('Vanilla: the Cybran mobile anti-air keeps its weapon button', aa:TestToggleCaps('RULEUTC_WeaponToggle'), true)
        T.check('Vanilla: the cruiser keeps it too', caps('urs0202'), true)
        T.check('Vanilla: no shared turret code', aa.ReforgedSharedTurret == nil, true)
        T.clear({ aa })
        return
    end
    T.check('the Cybran mobile anti-air has no weapon button', aa:TestToggleCaps('RULEUTC_WeaponToggle'), false)
    T.check('the cruiser neither', caps('urs0202'), false)
    T.check('the ground gun has the turret at first', aa.ReforgedAirFirst, false)
    local ground = T.spawn('uel0105', -25, 32, T.enemy)
    WaitTicks(2)
    local hp = ground:GetHealth()
    T.check('with no air about, its ground gun fires', T.waitFor(function() return T.gone(ground) or ground:GetHealth() < hp end, 8), true)
    local plane = T.spawn('uea0101', -25, 26, T.enemy)
    WaitTicks(2)
    local php = plane:GetHealth()
    T.check('an aircraft: the anti-air gun takes the turret', T.waitFor(function() return aa.ReforgedAirFirst end, 6), true)
    T.check('and it hits the aircraft', T.waitFor(function() return T.gone(plane) or plane:GetHealth() < php end, 8), true)
    if not T.gone(plane) then plane:Destroy() end
    T.check('the aircraft gone: the ground gun has it back', T.waitFor(function() return aa.ReforgedAirFirst == false end, 6), true)
    T.clear({ aa, ground, plane })
end

-- (a unit made harmless: all its weapons off)
local function NoWeapons(u)
    for i = 1, u:GetWeaponCount() do
        local label = u:GetWeapon(i):GetBlueprint().Label
        if label then u:SetWeaponEnabledByLabel(label, false) end
    end
end

-- F-sim-385: the Fire Beetle
Q3Tests['abilities 4 fire beetle'] = function(T)
    local beetle = T.spawn('xrl0302', 0, 45)
    if not T.reforged then
        WaitTicks(2)
        T.check('Vanilla: the Fire Beetle has no Detonate button', beetle:TestToggleCaps('RULEUTC_ProductionToggle'), false)
        T.clear({ beetle })
        return
    end
    -- (sturdy units with no shield of their own, so the blast reaches their health; the enemy's engineers held in
    --  place, since their AI would walk them off)
    local foe = T.spawn('xrl0305', 3, 45, T.enemy)
    local friend = T.spawn('xrl0305', -3, 45, T.ally)
    local own = T.spawn('xrl0305', 0, 49)
    local eng = T.spawn('uel0105', 0, 42, T.enemy)
    WaitTicks(2)
    eng:SetImmobile(true)
    for _, u in { foe, friend, own } do NoWeapons(u) end
    T.check('the Fire Beetle has the Detonate button', beetle:TestToggleCaps('RULEUTC_ProductionToggle'), true)
    local hp = { foe = foe:GetHealth(), friend = friend:GetHealth(), own = own:GetHealth() }
    WaitSeconds(2)
    T.check('standing beside enemies with no order, it does not go off', T.gone(beetle), false)
    beetle:SetScriptBit('RULEUTC_ProductionToggle', true)
    T.check('Detonate: it goes off at once', T.waitFor(function() return T.gone(beetle) end, 0.3), true)
    WaitTicks(1)
    T.check('the blast hurts an enemy', foe:GetHealth() < hp.foe, true)
    T.check('and stuns it', foe:IsStunned() and true or false, true)
    T.check('it kills an enemy engineer beside it', T.waitFor(function() return T.gone(eng) end, 1), true)
    T.check('an ally is not hurt', friend:GetHealth(), hp.friend)
    T.check('nor stunned', friend:IsStunned() and true or false, false)
    T.check('its own side is not hurt', own:GetHealth(), hp.own)
    T.check('nor stunned', own:IsStunned() and true or false, false)
    T.clear({ foe, friend, own, eng })
    -- (armed, the suicide weapon looks for targets every 0.3 s with the balance layer's TargetCheckInterval; the
    --  original's 999999 never looks, so without the balance layer the two checks below are skipped)
    local look
    for _, w in __blueprints.xrl0302.Weapon or {} do
        if w.Label == 'Suicide' then look = w.TargetCheckInterval end
    end
    if not look or look > 10 then
        T.note('xrl0302: its suicide weapon never looks for targets in this game (no balance layer), so no reclaim or patrol checks')
        return
    end
    -- an enemy engineer reclaiming it sets it off
    local b2 = T.spawn('xrl0302', 25, 45)
    -- (within the suicide weapon's reach, 3 in the original's blueprint and 5 in the balance layer's)
    local eng2 = T.spawn('uel0105', 25, 47, T.enemy)
    WaitTicks(2)
    eng2:SetImmobile(true)
    local ehp = eng2:GetHealth()
    IssueReclaim({ eng2 }, b2)
    T.check('an enemy engineer reclaiming it sets it off', T.waitFor(function() return T.gone(b2) end, 8), true)
    T.check('and the engineer is hit', T.gone(eng2) or eng2:GetHealth() < ehp, true)
    T.clear({ b2, eng2 })
    -- on patrol it is armed
    local b3 = T.spawn('xrl0302', -25, 45)
    local eng3 = T.spawn('uel0105', -25, 52, T.enemy)
    WaitTicks(2)
    eng3:SetImmobile(true)
    IssuePatrol({ b3 }, T.pos(-25, 58))
    T.check('on patrol it goes off at an enemy', T.waitFor(function() return T.gone(b3) end, 10), true)
    T.check('and the enemy is hit', T.waitFor(function() return T.gone(eng3) end, 1), true)
    T.clear({ b3, eng3 })
end

-- F-sim-385: the Loyalist's stun on death
Q3Tests['abilities 5 loyalist'] = function(T)
    if not T.reforged then
        T.note('Vanilla: the Loyalist keeps its original death')
        return
    end
    local loyalist = T.spawn('url0303', 0, -45)
    local foe = T.spawn('uel0303', 4, -45, T.enemy)
    local friend = T.spawn('uel0303', -4, -45, T.ally)
    local own = T.spawn('uel0303', 0, -41)
    WaitTicks(2)
    for _, u in { loyalist, foe, friend, own } do NoWeapons(u) end
    loyalist:Kill()
    WaitTicks(2)
    T.check('killed: an enemy beside it is stunned', foe:IsStunned() and true or false, true)
    T.check('an ally is not', friend:IsStunned() and true or false, false)
    T.check('its own side is not', own:IsStunned() and true or false, false)
    T.check('the stun ends after 1.5 s', T.waitFor(function() return not foe:IsStunned() end, 2.5), true)
    T.clear({ loyalist, foe, friend, own })
end

-- F-sim-385: the Mercy is armed only on an order
Q3Tests['abilities 6 mercy'] = function(T)
    if not T.reforged then
        T.note('Vanilla: the Mercy keeps its original weapon')
        return
    end
    local mercy = T.spawn('daa0206', 25, -45)
    local eng = T.spawn('uel0105', 25, -38, T.enemy)
    WaitTicks(2)
    eng:SetImmobile(true)
    local hp = eng:GetHealth()
    WaitSeconds(4)
    T.check('with no order it does not dive at an enemy', T.gone(mercy), false)
    T.check('its suicide weapon is off', mercy.ReforgedArmed, false)
    T.check('and the enemy is not hit', eng:GetHealth(), hp)
    -- (the patrol order is the balance layer's: the original Mercy has none)
    if not mercy:TestCommandCaps('RULEUCC_Patrol') then
        T.note('daa0206: no patrol order in this game (no balance layer), so no patrol check')
        T.clear({ mercy, eng })
        return
    end
    -- (armed is this patch's part; whether its dive lands is the flight's and the balance's, so it is only noted)
    IssuePatrol({ mercy }, T.pos(25, -30))
    T.check('on patrol its suicide weapon is on', T.waitFor(function() return mercy.ReforgedArmed end, 3), true)
    if not T.waitFor(function() return T.gone(mercy) end, 15) then
        T.note('daa0206: armed on patrol, it did not dive within 15 s')
    elseif not T.waitFor(function() return T.gone(eng) or eng:GetHealth() < hp end, 4) then
        T.note('daa0206: it dived and missed')
    end
    if not T.gone(mercy) then
        IssueClearCommands({ mercy })
        T.check('its orders cleared: off again', T.waitFor(function() return not mercy.ReforgedArmed end, 3), true)
    end
    T.clear({ mercy, eng })
end
