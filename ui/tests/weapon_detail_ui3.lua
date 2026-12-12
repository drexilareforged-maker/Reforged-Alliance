-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-074) The weapon and armour detail over the build menu's tooltip (/moho64ui/reforged/weapondetail.lua and
-- our hook of /lua/ui/game/unitviewDetail.lua). Run by work/ui3/checks/run_ui3_test.sh (Seton's Clutch, three armies): the
-- tooltip is shown for blueprints as the build menu does (unitviewDetail.Show): the UEF tank (armour and one weapon with
-- damage, range and DPS, no total), the commander (armour taking overcharge in per cent, weapons, death weapon), a destroyer
-- (several weapons: the total by class), a nuke launcher (inner and outer damage), a building with no weapons (armour only);
-- the option off and the tooltip's limited setting add nothing; the equal weapons are counted. Vanilla: nothing is added.
-- The damage a second by the tooltip's rules (beams, damage over time, initial damage, fragments, cycle, no DPS for manual fire / kamikaze / defence / nukes / death weapons) and the class sums are checked on weapons shaped like blueprints.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end
local function Has(lines, text)
    for _, l in lines or {} do
        if string.find(l, text, 1, true) then return true end
    end
    return false
end
local function HasPattern(lines, pattern)
    for _, l in lines or {} do
        if string.find(l, pattern) then return true end
    end
    return false
end

ForkThread(function()
    WaitSeconds(5)
    local Prefs = import('/lua/user/prefs.lua')
    local detail = import('/lua/ui/game/unitviewDetail.lua')
    local wd = import('/moho64ui/reforged/weapondetail.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    if not cdr or not detail.View then
        check("a commander and the tooltip's view", false, true)
        done()
        return
    end
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local function Show(id)
        detail.Show(__blueprints[id], cdr, id)
        WaitSeconds(0.3)
        return wd.State
    end
    if vanilla then
        local s = Show('uel0201')
        check("Vanilla: nothing is added", s.shown, false)
        done()
        return
    end
    check("the option's default is on", Prefs.GetOption('reforged_weapon_detail') == nil or Prefs.GetOption('reforged_weapon_detail') == 1, true)
    -- the tank
    local s = Show('uel0201')
    for _, l in s.lines do LOG("TEST note: tank | " .. l) end
    check("the tank: the box is shown", s.shown, true)
    check("  its armour", Has(s.lines, 'Armour: '), true)
    check("  one weapons block", Has(s.lines, 'Weapons:'), true)
    check("  a weapon line with damage, range and DPS", HasPattern(s.lines, 'damage .*range .*DPS '), true)
    check("  no total line (one weapon)", Has(s.lines, 'Total DPS'), false)
    check("  the box is on screen (the control is not hidden)", detail.View ~= nil and not IsDestroyed(detail.View), true)
    -- the commander
    s = Show('uel0001')
    for _, l in s.lines do LOG("TEST note: acu | " .. l) end
    check("the commander: armour takes overcharge in per cent", HasPattern(s.lines, 'Armour: Commander .*Overcharge 3%.3%%'), true)
    check("  orders: build, repair, reclaim, capture", Has(s.lines, 'Orders: build, repair, reclaim, capture'), true)
    check("  a death weapon block", Has(s.lines, 'On death:'), true)
    -- a ship with several weapons
    s = Show('ues0201')
    for _, l in s.lines do LOG("TEST note: destroyer | " .. l) end
    check("the destroyer: several weapons give a total", Has(s.lines, 'Total DPS: '), true)
    -- a nuke launcher
    s = Show('ueb2305')
    for _, l in s.lines do LOG("TEST note: nuke | " .. l) end
    check("the nuke launcher: inner and outer damage", HasPattern(s.lines, 'inner %(radius .*outer %(radius'), true)
    -- a building with no weapon
    s = Show('ueb1101')
    check("a power generator: armour, no weapons", Has(s.lines, 'Armour: ') and not Has(s.lines, 'Weapons:'), true)
    -- the same weapons counted: a blueprint with two equal weapons
    local bp = table.deepcopy(__blueprints['uel0201'])
    bp.Weapon = { bp.Weapon[1], bp.Weapon[1] }
    wd.Show(detail.View, bp, 'full')
    check("equal weapons are counted (x2)", Has(wd.State.lines, 'x2 '), true)
    -- the damage a second by the tooltip's rules, on weapons shaped like blueprints
    local function Dps(w)
        w.RateOfFire = w.RateOfFire or 1
        if w.RackBones == nil then w.RackBones = { { MuzzleBones = { 'm' } } } end
        return wd.Dps(w)
    end
    check("DPS: damage 100, once a second", Dps({ Damage = 100 }), 100)
    check("DPS: damage to shields is added", Dps({ Damage = 100, DamageToShields = 50 }), 150)
    check("DPS: a beam hits 1 + whole(10 ticks / (1 + 1)) = 6 times, no DoT, initial or fragments",
        Dps({ Damage = 10, BeamLifetime = 1, BeamCollisionDelay = 0.1, DoTPulses = 5, InitialDamage = 99 }), 60)
    check("DPS: damage over time counts its pulses, plus the blueprint's initial damage", Dps({ Damage = 10, DoTPulses = 5, InitialDamage = 5 }), 55)
    check("DPS: the balance's initial damage field wins", Dps({ Damage = 10, DoTPulses = 5, InitialDamage = 5, ReforgedInitialDamage = 7 }), 57)
    check("DPS: a delayed first pulse gives the same total", Dps({ Damage = 10, DoTPulses = 5, ReforgedInitialDamage = 7, ReforgedDelayFirstPulse = true }), 57)
    __blueprints['/projectiles/m11test/a_proj.bp'] = { Physics = { Fragments = 3, FragmentId = '/projectiles/m11test/b_proj.bp' } }
    __blueprints['/projectiles/m11test/b_proj.bp'] = { Physics = { Fragments = 2 } }
    check("DPS: fragments down the chain (3 x 2)", Dps({ Damage = 10, ProjectileId = '/projectiles/m11test/a_proj.bp' }), 60)
    check("DPS: fragments multiply damage over time and initial damage too", Dps({ Damage = 10, DoTPulses = 2, InitialDamage = 5, ProjectileId = '/projectiles/m11test/a_proj.bp' }), 150)
    check("DPS: a rate of 0.5 is a 2 s cycle", Dps({ Damage = 100, RateOfFire = 0.5 }), 50)
    check("DPS: the cycle is at least 0.1 s", Dps({ Damage = 1, RateOfFire = 40 }), 10)
    check("DPS: the cycle rounds to tenths (1/3 s is 0.3 s)", Dps({ Damage = 3, RateOfFire = 3 }), 10)
    -- the cycle as the tooltip folds it (the reader's examples): a stage takes the longer of the cooldown and its own length,
    -- a tenth more when the own length reaches the cooldown; the reload only in the last stage
    check("DPS cycle: 3 muzzles, delay 0.3, rate 0.5: own 0.9 < cooldown 2.0, T 2.0, 3 shots", Dps({ Damage = 10, MuzzleSalvoSize = 3, MuzzleSalvoDelay = 0.3, RateOfFire = 0.5 }), 15)
    check("DPS cycle: 4 muzzles, delay 0.5, rate 1: own 2.0 reaches 1.0, T 2.1, 4 shots", Dps({ Damage = 10, MuzzleSalvoSize = 4, MuzzleSalvoDelay = 0.5 }), 19)
    check("DPS cycle: the muzzle charge delay is added to every muzzle's delay (3 x (0.5 + 0.5) + 0.1)", Dps({ Damage = 10, MuzzleSalvoSize = 3, MuzzleSalvoDelay = 0.5, MuzzleChargeDelay = 0.5 }), 10)
    check("DPS cycle: two racks that fire in turn, one muzzle each: two stages, T 2.0, 2 shots",
        Dps({ Damage = 10, RackBones = { { MuzzleBones = { 'a' } }, { MuzzleBones = { 'b' } } } }), 10)
    check("DPS cycle: two racks that fire together: one stage, T 1.0, 2 shots",
        Dps({ Damage = 10, RackFireTogether = true, RackBones = { { MuzzleBones = { 'a' } }, { MuzzleBones = { 'b' } } } }), 20)
    check("DPS cycle: with no muzzle delay the muzzle bones of the rack count (3 bones, 3 shots)",
        Dps({ Damage = 10, RackBones = { { MuzzleBones = { 'a', 'b', 'c' } } } }), 30)
    check("DPS cycle: a reload of 2 s reaches the cooldown: T 2.0 + 0.1 = 2.1 s", Dps({ Damage = 21, RackSalvoReloadTime = 2 }), 10)
    check("DPS cycle: reload counts in the last stage only (1.0 + 2.1 = 3.1 s, 2 shots)",
        Dps({ Damage = 31, RackSalvoReloadTime = 2, RackBones = { { MuzzleBones = { 'a' } }, { MuzzleBones = { 'b' } } } }), 20)
    check("DPS cycle: a charge time of 0.5 s is below the 1 s cooldown: T 1.0", Dps({ Damage = 10, RackSalvoChargeTime = 0.5 }), 10)
    check("DPS cycle: a charge time of 1 s reaches it: T 1.1", Dps({ Damage = 11, RackSalvoChargeTime = 1 }), 10)
    local noRacks = { Damage = 10, RateOfFire = 1 }
    check("DPS cycle: no rack list: no DPS", wd.Dps(noRacks), 0)
    check("DPS: manual fire shows none", Dps({ Damage = 100, ManualFire = true }), 0)
    check("DPS: kamikaze shows none", Dps({ Damage = 100, WeaponCategory = 'Kamikaze' }), 0)
    check("DPS: defence weapons show none", Dps({ Damage = 100, WeaponCategory = 'Defense' }), 0)
    check("DPS: death weapons show none", Dps({ Damage = 100, WeaponCategory = 'Death' }), 0)
    check("DPS: a nuke shows none", Dps({ Damage = 0, NukeInnerRingDamage = 1000, NukeOuterRingDamage = 500 }), 0)
    -- the class sums: only for more than one weapon, one name counted by its number, defence weapons count as weapons
    local function W(name, category, damage, extra)
        local w = { Label = name, DisplayName = name, WeaponCategory = category, Damage = damage, RateOfFire = 1, MaxRadius = 20,
                    RackBones = { { MuzzleBones = { 'm' } } } }
        for k, v in extra or {} do w[k] = v end
        return w
    end
    local function Texts(bp) local t = {} for _, l in wd.Lines(bp) do table.insert(t, l.text) end return t end
    local function Count(lines, pattern) local n = 0 for _, l in lines do if string.find(l, pattern) then n = n + 1 end end return n end
    local inTurn = Texts({ Weapon = { W('Twin', 'Direct Fire', 10, { RackBones = { { MuzzleBones = { 'a' } }, { MuzzleBones = { 'b' } } } }) } })
    check("steady rate: two racks of one muzzle show one shell every 1 s, DPS 10",
        HasPattern(inTurn, 'damage 10, ') and not HasPattern(inTurn, 'damage 10 x') and HasPattern(inTurn, 'every 1s') and HasPattern(inTurn, 'DPS 10'), true)
    local salvo = Texts({ Weapon = { W('Salvo', 'Direct Fire', 10, { MuzzleSalvoSize = 3, MuzzleSalvoDelay = 0.3, RateOfFire = 0.5 }) } })
    check("a salvo shows its shells and the cycle: x3 every 2 s, DPS 15", HasPattern(salvo, 'damage 10 x3') and HasPattern(salvo, 'every 2s') and HasPattern(salvo, 'DPS 15'), true)
    check("one weapon: no class sums", Has(Texts({ Weapon = { W("Gun", "Direct Fire", 100) } }), "Total DPS"), false)
    local many = Texts({ Weapon = { W('Gun', 'Direct Fire', 100), W('Gun', 'Direct Fire', 100), W('Flak', 'Anti Air', 50), W('Boat', 'Anti Navy', 30), W('Rocket', 'Missile', 20) } })
    for _, l in many do LOG("TEST note: sums | " .. l) end
    check("several weapons: sums by class, equal names counted", Has(many, 'Total DPS: Direct fire 200, Indirect fire 20, Anti-navy 30, Anti-air 50'), true)
    check("  the two equal guns are one line, x2", Has(many, 'x2 Gun'), true)
    local withDefense = Texts({ Weapon = { W('Gun', 'Direct Fire', 100), W('Shield buster', 'Defense', 5) } })
    check("a defence weapon counts as a second weapon, adds no DPS", Has(withDefense, 'Total DPS: Direct fire 100') and Count(withDefense, 'DPS %d') == 1, true)
    local manual = Texts({ Weapon = { W('Gun', 'Direct Fire', 100), W('Big', 'Direct Fire', 900, { ManualFire = true }) } })
    check("a manual-fire weapon: marked, no DPS, not in the sums", Has(manual, 'manual fire') and Has(manual, 'Total DPS: Direct fire 100'), true)
    local nuke = Texts({ Weapon = { W('Nuke', 'Missile', 0, { NukeInnerRingDamage = 6000, NukeInnerRingRadius = 30, NukeOuterRingDamage = 100, NukeOuterRingRadius = 45 }) } })
    check("a nuke: inner and outer damage, no DPS", HasPattern(nuke, 'damage 6000 inner %(radius 30%), 100 outer %(radius 45%)') and not HasPattern(nuke, 'DPS'), true)
    local ignore = Texts({ Weapon = { W('Gun', 'Direct Fire', 100), W('Spare', 'Direct Fire', 70, { IgnoreIfDisabled = true }) } })
    check("a direct-fire weapon that is ignored when disabled is not in the direct sum", Has(ignore, 'Total DPS: Direct fire 100'), true)
    local death = Texts({ Weapon = { W('Gun', 'Direct Fire', 100), W('Boom', 'Death', 500, { Label = 'DeathWeapon', DamageRadius = 5 }) } })
    check("a death weapon: listed apart, damage and splash, no DPS", Has(death, 'On death:') and HasPattern(death, 'damage 500, splash 5') , true)
    -- the options
    wd.Show(detail.View, __blueprints['uel0201'], 'limited')
    check("the tooltip's limited setting: nothing", wd.State.shown, false)
    Prefs.SetOption('reforged_weapon_detail', 0)
    s = Show('uel0201')
    check("option off: nothing", s.shown, false)
    Prefs.SetOption('reforged_weapon_detail', 1)
    s = Show('uel0201')
    check("option on: back", s.shown, true)
    local enh = __blueprints['uel0001'].Enhancements and __blueprints['uel0001'].Enhancements.AdvancedEngineering
    if enh then
        local ok = pcall(detail.ShowEnhancement, enh, 'uel0001', 'AdvancedEngineering', '/game/orders/overcharge', cdr)
        check("an enhancement's tooltip is shown by the game", ok, true)
    end
    check("an enhancement's tooltip: none", wd.State.shown, false)
    done()
end)
