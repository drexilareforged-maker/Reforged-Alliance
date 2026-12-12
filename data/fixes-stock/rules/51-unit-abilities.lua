-- [reforged-rules] (2026-12-11, builder fact) Unit abilities, the blueprint half (clean-room sim.md group D: F-sim-386,
-- 389, 390). Run by the Reforged blueprint layer in a Reforged game only. The behaviour is in the Reforged hook package
-- "unit-abilities" (data/fixes-stock/reforged-hook/unit-abilities: the units' own scripts and /lua/sim/Unit.lua).
--
--   * F-sim-389: the Soul Ripper's radar stealth and the UEF strategic bomber's jamming get their buttons
--     (RULEUTC_StealthToggle, RULEUTC_JammingToggle), when the unit has that intel (the balance gives it). Like the
--     Cybran scout's cloak and the Cybran fighter's and bomber's stealth, they start off for a human player and on for
--     an AI (the units' scripts).
--   * F-sim-386: the Selen's auto-cloak button (RULEUTC_CloakToggle).
--   * F-sim-390: the Cybran tech 1 mobile anti-air and the Cybran cruiser lose their manual weapon button
--     (RULEUTC_WeaponToggle): their anti-air weapon takes the shared turret by itself when it has an air target.
--   * F-sim-385: the Fire Beetle's death weapon, Detonate button and no wreck (its script does the rest; the Mercy's
--     and the Loyalist's parts are script only).
ReforgedBlueprintStep('unit abilities', function(bps)
    local U = bps.Unit
    local function Caps(bp)
        bp.General = bp.General or {}
        bp.General.ToggleCaps = bp.General.ToggleCaps or {}
        return bp.General.ToggleCaps
    end
    local bp = U.ura0401
    if bp and bp.Intel and bp.Intel.RadarStealth then Caps(bp).RULEUTC_StealthToggle = true end
    bp = U.uea0304
    if bp and bp.Intel and bp.Intel.JamRadius then Caps(bp).RULEUTC_JammingToggle = true end
    bp = U.xsl0101
    if bp then Caps(bp).RULEUTC_CloakToggle = true end
    for _, id in { 'url0104', 'urs0202' } do
        bp = U[id]
        if bp and bp.General then
            if bp.General.ToggleCaps then bp.General.ToggleCaps.RULEUTC_WeaponToggle = nil end
            if bp.General.OrderOverrides then bp.General.OrderOverrides.RULEUTC_WeaponToggle = nil end
        end
    end
    -- F-sim-385: the Fire Beetle's one blast is its death weapon (the balance table's new DeathWeapon: 1100 EMP damage
    -- in radius 6.5, not friendly, its range its radius); a Detonate button in the production toggle's place; no wreck
    bp = U.xrl0302
    if bp then
        local has = false
        for _, w in bp.Weapon or {} do
            if w.Label == 'DeathWeapon' then has = true end
        end
        if not has then
            bp.Weapon = bp.Weapon or {}
            table.insert(bp.Weapon, {
                AboveWaterTargetsOnly = true,
                BallisticArc = 'RULEUBA_None',
                CollideFriendly = false,
                Damage = 1100,
                DamageFriendly = false,
                DamageRadius = 6.5,
                DamageType = 'EMP',
                DisplayName = 'Death Weapon',
                FireOnDeath = true,
                FireTargetLayerCapsTable = {
                    Air = 'Air|Land|Seabed|Water',
                    Land = 'Air|Land|Seabed|Water',
                    Water = 'Air|Land|Water',
                },
                FiringTolerance = 2,
                IgnoreIfDisabled = true,
                Label = 'DeathWeapon',
                ManualFire = false,
                MaxRadius = 6.5,
                MuzzleVelocity = 0,
                ProjectileId = '/projectiles/CIFEMP01/CIFEMP01_proj.bp',
                ProjectileLifetimeUsesMultiplier = 1.15,
                RangeCategory = 'UWRC_IndirectFire',
                RateOfFire = 0.5,
                SalvoSize = 1,
                SlavedToBody = true,
                TargetRestrictDisallow = 'UNTARGETABLE, AIR',
                Turreted = false,
                WeaponCategory = 'Direct Fire',
            })
        end
        Caps(bp).RULEUTC_ProductionToggle = true
        bp.General.OrderOverrides = bp.General.OrderOverrides or {}
        bp.General.OrderOverrides.RULEUTC_ProductionToggle = { bitmapId = 'activate-weapon', helpText = 'reforged_detonate' }
        bp.Wreckage = nil
    end
end)
