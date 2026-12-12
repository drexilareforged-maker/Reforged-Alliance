-- Reforged commanders' enhancements (task Q3-sim area "Commanders", 2026-12-11; F-sim-207 to F-sim-211): the Cybran
-- Back chain (stealth, nano-repair, cloak; switches, health, removal of the whole chain), the Aeon reach (both range
-- upgrades for gun, overcharge and Chrono Dampener; the dampener's health), the Seraphim auras (allies' units of the
-- listed kinds, per-kind ceiling, health factor, the commander's own buff), the UEF nano-repair buff, and the new
-- rows as the interface's blueprints have them. Commanders of each faction are made for the player (army 1), an
-- allied tank for army 2, an enemy one for army 3. In a Vanilla game the game's own (no new rows, the original
-- chain). Run as tools/reforged_tests.ps1's game (cheats on) with builder cmd's own test callbacks
-- (work/cmd/tools/test_callbacks_cmd.lua, run_test_cmd.ps1 -MoreCallbacks) and the balance package, once as it is
-- and once with ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is
-- "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function near(a, b, tol) return a ~= nil and b ~= nil and math.abs(a - b) <= (tol or 0.5) end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local captured, spawned = {}, {}
    local onSync = OnSync
    OnSync = function()
        if Sync and Sync.ReforgedTestFacts then
            for k, v in Sync.ReforgedTestFacts do captured[k] = v end
        end
        if Sync and Sync.ReforgedTestSpawned then
            for k, v in Sync.ReforgedTestSpawned do spawned[k] = v end
        end
        return onSync()
    end
    local asked = 0
    local function facts(id, fields, bits)
        asked = asked + 1
        local tag = 'f' .. asked
        SimCallback({ Func = 'TestUnitFacts', Args = { id = id, tag = tag, fields = fields or {}, bits = bits or {} } })
        local waited = 0
        while not captured[tag] and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return captured[tag] or {}
    end
    -- (every unit made holds its fire: the enemy's tank and ours stand side by side)
    local function make(army, bp, x, z)
        asked = asked + 1
        local tag = 's' .. asked
        SimCallback({ Func = 'TestSpawnIds', Args = { army = army, bp = bp, x = x, z = z, tag = tag, hold = true } })
        local waited = 0
        while spawned[tag] == nil and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return spawned[tag] or nil
    end
    local function enhance(id, enh)
        SimCallback({ Func = 'TestEnhance', Args = { id = id, enh = enh } })
        WaitSeconds(0.5)
    end
    local function settable(id, bit)
        -- (the switch is there when its bit can be set: the engine refuses it without the switch)
        SimCallback({ Func = 'TestScriptBit', Args = { id = id, bit = bit, on = true } })
        WaitSeconds(0.3)
        local on = (facts(id, {}, { bit }).bits or {})[bit]
        SimCallback({ Func = 'TestScriptBit', Args = { id = id, bit = bit, on = false } })
        WaitSeconds(0.3)
        return on
    end
    local function hasBuff(f, name)
        for _, b in f.buffs or {} do
            if b == name then return true end
        end
        return false
    end
    local function buffLike(f, prefix)
        for _, b in f.buffs or {} do
            if string.sub(b, 1, string.len(prefix)) == prefix then return b end
        end
        return nil
    end
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    SimCallback({ Func = 'TestRich', Args = { army = 1 } })
    SimCallback({ Func = 'TestHoldFire', Args = { id = cdr:GetEntityId() } })
    local BP = __blueprints

    -- 0. the rows, as the interface's blueprints have them
    local cy = BP.url0001.Enhancements
    if vanilla then
        check("Vanilla: no nano-repair step", cy.NanoRepairSystem, nil)
        check("Vanilla: the cloak needs the stealth generator", cy.CloakingGenerator.Prerequisite, 'StealthGenerator')
        check("Vanilla: no second range upgrade", BP.ual0001.Enhancements.CrysalisBeamAdvanced, nil)
    else
        check("rows: nano-repair mass", cy.NanoRepairSystem and cy.NanoRepairSystem.BuildCostMass, 1500)
        check("rows: nano-repair needs stealth", cy.NanoRepairSystem and cy.NanoRepairSystem.Prerequisite, 'StealthGenerator')
        check("rows: the cloak needs the nano-repair", cy.CloakingGenerator.Prerequisite, 'NanoRepairSystem')
        check("rows: the cloak's removal takes all three", table.getn(cy.CloakingGeneratorRemove.RemoveEnhancements), 4)
        check("rows: the nano-repair's removal takes stealth too", cy.NanoRepairSystemRemove and cy.NanoRepairSystemRemove.RemoveEnhancements[1], 'StealthGenerator')
        check("rows: torpedo sonar", cy.NaniteTorpedoTube.NewSonarRadius, 60)
        local ae = BP.ual0001.Enhancements
        check("rows: second range upgrade range", ae.CrysalisBeamAdvanced and ae.CrysalisBeamAdvanced.NewMaxRadius, 35)
        check("rows: second range upgrade needs the first", ae.CrysalisBeamAdvanced and ae.CrysalisBeamAdvanced.Prerequisite, 'CrysalisBeam')
        check("rows: its removal takes both", ae.CrysalisBeamAdvancedRemove and table.getn(ae.CrysalisBeamAdvancedRemove.RemoveEnhancements), 3)
        local se = BP.xsl0001.Enhancements
        check("rows: aura ceiling T1", se.RegenAura.ReforgedRegenCaps and se.RegenAura.ReforgedRegenCaps.TECH1, 10)
        check("rows: advanced aura ceiling experimental", se.AdvancedRegenAura.ReforgedRegenCaps and se.AdvancedRegenAura.ReforgedRegenCaps.EXPERIMENTAL, 240)
        check("rows: aura owner health", se.AdvancedRegenAura.ReforgedOwnerHealth, 1500)
    end

    -- 1. Cybran commander's Back chain
    local cyb = make(1, 'url0001', home[1] + 25, home[3])
    check("a Cybran commander made", cyb ~= nil, true)
    if cyb then
        WaitSeconds(1)
        local h0 = facts(cyb).maxHealth
        local stealthHealth = cy.StealthGenerator.NewHealth or 0
        enhance(cyb, 'StealthGenerator')
        local f = facts(cyb)
        if vanilla then
            check("Vanilla: stealth gives the cloak switch", settable(cyb, 'RULEUTC_CloakToggle'), true)
            check("Vanilla: stealth gives no health", f.maxHealth, h0)
        else
            check("stealth: its health", near(f.maxHealth, h0 + stealthHealth), true)
            check("stealth: the stealth switch", settable(cyb, 'RULEUTC_StealthToggle'), true)
            check("stealth: no cloak switch", settable(cyb, 'RULEUTC_CloakToggle'), false)
            enhance(cyb, 'NanoRepairSystem')
            f = facts(cyb)
            check("nano-repair: in the slot", f.enh and f.enh.Back, 'NanoRepairSystem')
            check("nano-repair: health adds up", near(f.maxHealth, h0 + stealthHealth + 1500), true)
            check("nano-repair: its buff", hasBuff(f, 'ReforgedCybranNanoRepair'), true)
            check("nano-repair: the stealth switch kept", settable(cyb, 'RULEUTC_StealthToggle'), true)
            enhance(cyb, 'CloakingGenerator')
            f = facts(cyb)
            check("cloak: health adds up", near(f.maxHealth, h0 + stealthHealth + 1500 + (cy.CloakingGenerator.NewHealth or 0)), true)
            check("cloak: the cloak switch", settable(cyb, 'RULEUTC_CloakToggle'), true)
            check("cloak: no stealth switch", settable(cyb, 'RULEUTC_StealthToggle'), false)
            enhance(cyb, 'CloakingGeneratorRemove')
            f = facts(cyb)
            check("cloak off: the slot empty", f.enh and f.enh.Back, nil)
            check("cloak off: health back", near(f.maxHealth, h0), true)
            check("cloak off: no nano-repair buff", hasBuff(f, 'ReforgedCybranNanoRepair'), false)
            check("cloak off: no switches", (settable(cyb, 'RULEUTC_CloakToggle') or settable(cyb, 'RULEUTC_StealthToggle')) and true or false, false)
            enhance(cyb, 'StealthGenerator')
            enhance(cyb, 'NanoRepairSystem')
            enhance(cyb, 'NanoRepairSystemRemove')
            f = facts(cyb)
            check("nano-repair off: the slot empty (stealth gone too)", f.enh and f.enh.Back, nil)
            check("nano-repair off: health back", near(f.maxHealth, h0), true)
        end
    end

    -- 2. Aeon commander's reach
    local aeon = make(1, 'ual0001', home[1] + 25, home[3] + 12)
    check("an Aeon commander made", aeon ~= nil, true)
    if aeon and not vanilla then
        WaitSeconds(1)
        local gun = 22
        for _, w in BP.ual0001.Weapon do
            if w.Label == 'RightDisruptor' then gun = w.MaxRadius end
        end
        local f = facts(aeon)
        check("made: the dampener's reach is the gun's", f.ranges and f.ranges.ChronoDampener, gun)
        local first = BP.ual0001.Enhancements.CrysalisBeam.NewMaxRadius
        enhance(aeon, 'CrysalisBeam')
        f = facts(aeon)
        check("first range upgrade: gun", f.ranges.RightDisruptor, first)
        check("first range upgrade: overcharge", f.ranges.OverCharge, first)
        check("first range upgrade: dampener", f.ranges.ChronoDampener, first)
        enhance(aeon, 'CrysalisBeamAdvanced')
        f = facts(aeon)
        check("second range upgrade: in the slot", f.enh and f.enh.LCH, 'CrysalisBeamAdvanced')
        check("second range upgrade: gun 35", f.ranges.RightDisruptor, 35)
        check("second range upgrade: overcharge 35", f.ranges.OverCharge, 35)
        check("second range upgrade: dampener 35", f.ranges.ChronoDampener, 35)
        enhance(aeon, 'CrysalisBeamAdvancedRemove')
        f = facts(aeon)
        check("second range upgrade off: the slot empty", f.enh and f.enh.LCH, nil)
        check("second range upgrade off: gun back", f.ranges.RightDisruptor, gun)
        check("second range upgrade off: dampener back", f.ranges.ChronoDampener, gun)
        local h0 = f.maxHealth
        enhance(aeon, 'ChronoDampener')
        f = facts(aeon)
        check("dampener: its health", near(f.maxHealth, h0 + (BP.ual0001.Enhancements.ChronoDampener.NewHealth or 0)), true)
        enhance(aeon, 'ChronoDampenerRemove')
        f = facts(aeon)
        check("dampener off: health back", near(f.maxHealth, h0), true)
    end

    -- 3. Seraphim commander's auras
    local sera = make(1, 'xsl0001', home[1] + 40, home[3] + 30)
    local ally = make(2, 'xsl0303', home[1] + 46, home[3] + 30)
    local own = make(1, 'uel0201', home[1] + 40, home[3] + 36)
    local enemy = make(3, 'xsl0303', home[1] + 34, home[3] + 30)
    check("the aura's units made", (sera and ally and own and enemy) and true or false, true)
    if sera and ally and own and enemy and not vanilla then
        WaitSeconds(1)
        local h0 = facts(sera).maxHealth
        local allyBase = BP.xsl0303.Defense.MaxHealth
        local ownBase = BP.uel0201.Defense.MaxHealth
        local aura = BP.xsl0001.Enhancements.RegenAura
        enhance(sera, 'RegenAura')
        local f = facts(sera)
        check("aura: the commander's own health", near(f.maxHealth, h0 + 500), true)
        check("aura: the commander's own buff", hasBuff(f, 'ReforgedSeraphimAuraOwner'), true)
        WaitSeconds(6)
        local fa, fo, fe = facts(ally), facts(own), facts(enemy)
        local allyAmount = math.floor(math.min(allyBase * aura.RegenPerSecond, aura.ReforgedRegenCaps.TECH3) + 0.5)
        local ownAmount = math.floor(math.min(ownBase * aura.RegenPerSecond, aura.ReforgedRegenCaps.TECH1) + 0.5)
        check("aura: the ally's T3 tank, its share (capped)", buffLike(fa, 'ReforgedSeraphimRegenAura_'), 'ReforgedSeraphimRegenAura_' .. allyAmount)
        check("aura: the ally's T3 tank, more max health", near(fa.maxHealth, allyBase * aura.MaxHealthFactor, 1), true)
        check("aura: the own T1 tank, its share", buffLike(fo, 'ReforgedSeraphimRegenAura_'), 'ReforgedSeraphimRegenAura_' .. ownAmount)
        check("aura: the enemy's tank, nothing", buffLike(fe, 'ReforgedSeraphim'), nil)
        enhance(sera, 'AdvancedRegenAura')
        f = facts(sera)
        check("advanced aura: the commander's own health", near(f.maxHealth, h0 + 1500), true)
        check("advanced aura: the basic owner buff gone", hasBuff(f, 'ReforgedSeraphimAuraOwner'), false)
        WaitSeconds(6)
        fa = facts(ally)
        local adv = BP.xsl0001.Enhancements.AdvancedRegenAura
        local advAmount = math.floor(math.min(allyBase * adv.RegenPerSecond, adv.ReforgedRegenCaps.TECH3) + 0.5)
        check("advanced aura: the ally's share", buffLike(fa, 'ReforgedSeraphimAdvancedRegenAura_'), 'ReforgedSeraphimAdvancedRegenAura_' .. advAmount)
        enhance(sera, 'AdvancedRegenAuraRemove')
        f = facts(sera)
        check("aura off: health back", near(f.maxHealth, h0), true)
        WaitSeconds(6)
        fa = facts(ally)
        check("aura off: the ally's buff ran out", buffLike(fa, 'ReforgedSeraphim'), nil)
    end

    -- 4. UEF commander's nano-repair (the balance's key)
    if not vanilla then
        local key = BP.uel0001.Enhancements.DamageStabilization and 'DamageStabilization' or 'DamageStablization'
        local nano = BP.uel0001.Enhancements[key]
        local cid = cdr:GetEntityId()
        local h0 = facts(cid).maxHealth
        enhance(cid, key)
        local f = facts(cid)
        check("UEF nano-repair: health", near(f.maxHealth, h0 + (nano.NewHealth or 0)), true)
        check("UEF nano-repair: its buff", hasBuff(f, 'ReforgedUEFNanoRepair_' .. key), true)
        enhance(cid, key .. 'Remove')
        f = facts(cid)
        check("UEF nano-repair off: health back", near(f.maxHealth, h0), true)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
