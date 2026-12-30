-- [reforged-weapons] (2026-12-11, builder tgt) Falling, crashing and sinking, the blueprint half, Reforged games only
-- (clean-room sim.md F-sim-368 to 371, 373). The falling package (data/fixes-stock/reforged-hook/falling) does the rest.
--   * Two hidden shells of ours, with no model, made only by the package's scripts (their classes are in
--     /lua/sim/Projectile.lua):
--       /projectiles/reforgedcrashcollider01/reforgedcrashcollider01_proj.bp  follows a falling aircraft and meets
--           the bubble shield it falls onto (F-sim-370): bubble shields of every army stop it (CollideFriendlyShield),
--           units and shells let it through, terrain and water end it.
--       /projectiles/reforgedsinker01/reforgedsinker01_proj.bp  carries a unit killed on the water down to the sea
--           floor (F-sim-373): no gravity of its own (the script sets a slow one), through the water surface, stopped
--           by the ground only.
--   * F-sim-371: category REFORGEDKILLSAIR on the strategic missiles and the strategic missile interceptors (they kill
--     the aircraft they touch and fly on), REFORGEDSTRATEGICBOMB on the strategic bombs and REFORGEDAIRSUPERIORITY on
--     the four tech 3 air superiority fighters (the bombs pass through those).
--   A falling aircraft's crash damage is its DeathImpact weapon's; the weapon field Reforged.CrashShieldMult (1 when
--   missing; no unit of ours sets it) scales what a bubble shield takes of it. Display.ReforgedSinkBone names the bone a
--   ship's sinking watches (the root bone when missing); no unit of ours sets it.
--   * (TODO 217) Blueprint Intel.ReforgedFallingVision = true: every aircraft with sight keeps it while it falls, until it
--     meets the ground or the water.
--   * F-sim-373's wreck of a sunk ship needs a Wreckage section, which nearly no ship of the original has: every NAVAL
--     unit that is no STRUCTURE and has none gets the default one of sim.md F-sim-316 (the default wreck prop, mass
--     x 0.9, energy x 0, health x 0.9, reclaim time x 1, on every layer but Air).
ReforgedBlueprintStep('falling: crash collider, sinker, strategic missiles and bombs', function(bps)
    local P = bps.Projectile or {}
    local function Shell(name, class, physics)
        local id = '/projectiles/' .. name .. '/' .. name .. '_proj.bp'
        P[id] = {
            BlueprintId = id, Source = id,
            ScriptModule = '/lua/sim/Projectile.lua', ScriptClass = class,
            Categories = { 'PROJECTILE' },
            Physics = physics,
        }
    end
    Shell('reforgedcrashcollider01', 'ReforgedCrashCollider', {
        CollideEntity = true, CollideSurface = true, CollideFriendlyShield = true, DestroyOnWater = true,
        UseGravity = true, VelocityAlign = false, StayUpright = false, TrackTarget = false,
        InitialSpeed = 0, MaxSpeed = 200, Lifetime = 600,
        DirectionX = 0, DirectionXRange = 0, DirectionY = -1, DirectionZ = 0, DirectionZRange = 0,
        RotationalVelocity = 0, RotationalVelocityRange = 0,
    })
    Shell('reforgedsinker01', 'ReforgedSinker', {
        CollideEntity = false, CollideSurface = true, DestroyOnWater = false,
        UseGravity = false, VelocityAlign = false, StayUpright = false, TrackTarget = false,
        InitialSpeed = 0, MaxSpeed = 50, Lifetime = 3600,
        DirectionX = 0, DirectionXRange = 0, DirectionY = -1, DirectionZ = 0, DirectionZRange = 0,
        RotationalVelocity = 0, RotationalVelocityRange = 0,
    })

    local function Mark(bp, cat)
        if not bp then return end
        bp.Categories = bp.Categories or {}
        table.insert(bp.Categories, cat)
    end
    local function Shot(name) return P['/projectiles/' .. name .. '/' .. name .. '_proj.bp'] end
    for _, name in ipairs({ 'aifquantumwarhead01', 'aifquantumwarhead03', 'cifempfluxwarhead01', 'cifempfluxwarhead04',
                            'sifinainostrategicmissile01', 'sifinainostrategicmissile02',
                            'sifexperimentalstrategicmissile01', 'tifmissilenuke01', 'tifmissilenuke02',
                            'aimsaintantinuke01', 'caadissidentantinuke01', 'sifhuantinuke01',
                            'timmissileintercerptor01' }) do
        Mark(Shot(name), 'REFORGEDKILLSAIR')
    end
    for _, name in ipairs({ 'aifbombquark01', 'cifprotonbomb01', 'sbozhanaseebomb01', 'tifsmallyieldnuclearbomb01',
                            'sboohwallistrategicbomb01' }) do
        Mark(Shot(name), 'REFORGEDSTRATEGICBOMB')
    end
    for _, id in ipairs({ 'uaa0303', 'uea0303', 'ura0303', 'xsa0303' }) do
        Mark((bps.Unit or {})[id], 'REFORGEDAIRSUPERIORITY')
    end

    local function Is(bp, cat)
        for _, c in ipairs(bp.Categories or {}) do
            if c == cat then return true end
        end
        return false
    end
    for _, bp in pairs(bps.Unit or {}) do
        if (bp.Physics or {}).MotionType == 'RULEUMT_Air' and ((bp.Intel or {}).VisionRadius or 0) > 0 then
            bp.Intel.ReforgedFallingVision = true
        end
        if not bp.Wreckage and Is(bp, 'NAVAL') and not Is(bp, 'STRUCTURE') then
            bp.Wreckage = {
                Blueprint = '/props/DefaultWreckage/DefaultWreckage_prop.bp',
                EnergyMult = 0, HealthMult = 0.9, MassMult = 0.9, ReclaimTimeMultiplier = 1,
                WreckageLayers = { Air = false, Land = true, Seabed = true, Sub = true, Water = true },
            }
        end
    end
end)
