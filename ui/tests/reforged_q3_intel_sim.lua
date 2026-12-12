-- Intel switched off for reasons, with a recharge (builder fact, 2026-12-11; clean-room F-sim-331 and the intel half
-- of F-sim-332). TEST ONLY, appended after ui/tests/reforged_q3_kit_sim.lua (see there).
local Toggle = 'RULEUTC_IntelToggle'

-- ticks until f() holds, up to `seconds` (nil when it never did)
local function TicksUntil(f, seconds)
    for i = 0, seconds * 10 do
        if f() then return i end
        WaitTicks(1)
    end
    return nil
end

-- F-sim-331: a radar turned off and on comes back after its recharge, not at once
Q3Tests['intel 1 recharge'] = function(T)
    local radar = T.spawn('ueb3101', -30, -30)
    WaitTicks(2)
    local rt = __blueprints.ueb3101.Intel.ReactivateTime
    local on = function() return radar:IsIntelEnabled('Radar') end
    T.check('a new radar works at once', on(), true)
    radar:SetScriptBit(Toggle, true)
    T.check('turned off: off at once', on(), false)
    T.check('turned off: no upkeep', radar.MaintenanceConsumption and true or false, false)
    radar:SetScriptBit(Toggle, false)
    if not T.reforged then
        T.check('Vanilla: turned on, it works at once', on(), true)
        T.clear({ radar })
        return
    end
    rt = rt or 1
    T.check('turned on: not at once', on(), false)
    WaitTicks(3)
    T.check('the recharge shows as work progress', (radar:GetWorkProgress() or 0) > 0, true)
    local ticks = TicksUntil(on, rt + 2)
    T.near('it works after its recharge (' .. rt .. ' s), in ticks', ticks and ticks + 3, rt * 10, 3)
    T.check('the work progress is cleared after it', radar:GetWorkProgress() or 0, 0)
    -- a new reason during the recharge cancels it
    radar:SetScriptBit(Toggle, true)
    radar:SetScriptBit(Toggle, false)
    WaitSeconds(rt / 2)
    radar:SetScriptBit(Toggle, true)
    WaitSeconds(rt + 0.5)
    T.check('turned off during the recharge: it stays off', on(), false)
    -- a toggle is on or off, however often it is set
    radar:SetScriptBit(Toggle, true)
    radar:SetScriptBit(Toggle, false)
    T.check('set twice, cleared once: it comes back', T.waitFor(on, rt + 2), true)
    -- the scripts' own calls count, and a call to switch on with none to undo does nothing
    radar:DisableUnitIntel('Radar')
    radar:DisableUnitIntel('Radar')
    radar:EnableUnitIntel('Radar')
    WaitSeconds(rt + 0.5)
    T.check('two script calls off, one on: still off', on(), false)
    radar:EnableUnitIntel('Radar')
    T.check('the second on: it comes back', T.waitFor(on, rt + 2), true)
    radar:EnableUnitIntel('Radar')
    radar:DisableUnitIntel('Radar')
    T.check('an extra on is not kept: one off switches it off', on(), false)
    T.clear({ radar })
end

-- F-sim-332 (intel half) with F-sim-331: an empty energy store switches off intel that needs energy; it comes back
-- (after its recharge) at 10 % storage. Intel listed as always on stays on.
Q3Tests['intel 2 energy stall'] = function(T)
    if not T.reforged then
        T.note('Vanilla: each unit still watches its own upkeep (the original); no army watch')
        return
    end
    local brain = ArmyBrains[T.army]
    local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
    local radar = T.spawn('ueb3101', -30, -30)
    local mole = T.spawn('url0101', -38, -30)
    WaitTicks(2)
    local rt = __blueprints.ueb3101.Intel.ReactivateTime or 1
    local on = function() return radar:IsIntelEnabled('Radar') end
    T.check('the radar works', on(), true)
    T.check("the Cybran land scout's radar works (its cloak off)", mole:IsIntelEnabled('Radar'), true)
    local stored = brain:GetEconomyStored('ENERGY')
    local ratio = brain:GetEconomyStoredRatio('ENERGY')
    local max = ratio > 0 and stored / ratio or 5000
    local prod = cdr:GetProductionPerSecondEnergy()
    cdr:SetProductionPerSecondEnergy(0)
    brain:TakeResource('ENERGY', stored + 1)
    T.check('energy store empty: the radar goes off', T.waitFor(function() return not on() end, 2), true)
    T.check("the scout's radar (always on) stays on", mole:IsIntelEnabled('Radar'), true)
    WaitSeconds(1)
    T.check('and the radar stays off while the store is empty', on(), false)
    brain:GiveResource('ENERGY', max * 0.05)
    WaitSeconds(1)
    T.check('5 % stored: still off', on(), false)
    brain:GiveResource('ENERGY', max * 0.08)
    WaitTicks(6)
    T.check('10 % stored: not at once (it recharges)', on(), false)
    T.check('then it comes back', T.waitFor(on, rt + 2), true)
    cdr:SetProductionPerSecondEnergy(prod)
    T.clear({ radar, mole })
end
