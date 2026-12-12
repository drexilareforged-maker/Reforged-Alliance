-- [reforged-rules] (2026-12-11, builder bal) The Reforged load-time rules (clean-room balance.md rule 3.10, F-bal-040,
-- as the clean-room clarifications.md sections 1 to 4 settle them): values set on every unit of the game's own after
-- the balance rows. (The attack-move engagement distance, AI.GuardScanRadius, is a later rules file's alone:
-- 50-blueprint-rules.lua.)
--   - weapons (not dummy weapons): the target search interval (TargetCheckInterval), the tracking radius
--     (TrackingRadius) and whether a weapon looks again for a better target (AlwaysRecheckTarget), by the first of:
--       death weapons (DamageType DeathExplosion, Label DeathWeapon or DeathImpact): 6,000 s, no re-check, radius 0;
--       missile and torpedo defences (RangeCategory UWRC_Countermeasure or TargetType RULEWTT_Projectile): the
--         blueprint's interval or 0.4 s, no re-check, radius 1.0, never manual fire;
--       manual-fire weapons: 6,000 s, no re-check, radius 0;
--       every other weapon, where the blueprint leaves them unset: the smaller of 0.5 / rate of fire and range / 30,
--         at least 0.4 s (0.2 s on experimentals) and at most 3 s; radius 1.05 (a structure's 1.0, anti-air 1.15, every
--         weapon of a bomber 1.25); re-check for direct and indirect fire, range above 50 (not anti-navy), a
--         structure's anti-air, experimentals and bomb-drop weapons; the interval, the blueprint's own too, then
--         rounded down to tenths of a second;
--   - the smallest hit box, on every unit with a top speed (Air.MaxAirspeed, else Physics.MaxSpeed; 0 counts) that is
--     not a DUMMYUNIT: a collision sphere at least a tenth of the speed, else X and Z at least a tenth of the speed and
--     Y at least 0.5.
-- Not done here (the interface or the simulation would need them, see the builder's report): air formation spacing,
-- push weight, aircraft keeping or losing their intel while they crash.
ReforgedBlueprintStep('load-time rules', function(bps)
    local function CatSet(bp)
        local s = {}
        for _, c in ipairs(bp.Categories or {}) do s[c] = true end
        return s
    end
    local function Floor(x) return math.floor(x * 10 + 1e-6) / 10 end

    local ids = {}
    for id in pairs(bps.Unit) do table.insert(ids, id) end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local bp = bps.Unit[id]
        local c = CatSet(bp)
        local exp, structure, bomber = c.EXPERIMENTAL, c.STRUCTURE, c.BOMBER

        -- weapons
        for _, w in ipairs(bp.Weapon or {}) do
            local range = w.MaxRadius or 0
            local rc = w.RangeCategory
            local aa = rc == 'UWRC_AntiAir'
            local label = w.Label
            if w.DummyWeapon then
                -- (left as the blueprint has it)
            elseif w.DamageType == 'DeathExplosion' or label == 'DeathWeapon' or label == 'DeathImpact' then
                w.TargetCheckInterval = 6000
                w.AlwaysRecheckTarget = false
                w.TrackingRadius = 0
            elseif rc == 'UWRC_Countermeasure' or w.TargetType == 'RULEWTT_Projectile' then
                if w.TargetCheckInterval == nil then w.TargetCheckInterval = 0.4 end
                w.AlwaysRecheckTarget = false
                w.TrackingRadius = 1.0
                w.ManualFire = false
            elseif w.ManualFire then
                w.TargetCheckInterval = 6000
                w.AlwaysRecheckTarget = false
                w.TrackingRadius = 0
            else
                if w.TargetCheckInterval == nil then
                    local rof = w.RateOfFire or 1
                    local byRate = rof > 0 and 0.5 / rof or math.huge
                    local t = math.min(byRate, (w.MaxRadius or 10) / 30)
                    if not exp and t < 0.4 then t = 0.4 end
                    if t < 0.2 then t = 0.2 end
                    if t > 3 then t = 3 end
                    w.TargetCheckInterval = t
                end
                if w.TrackingRadius == nil then
                    local r = 1.05
                    if structure and not aa then r = 1.0 end
                    if aa then r = 1.15 end
                    if bomber then r = 1.25 end
                    w.TrackingRadius = r
                end
                if w.AlwaysRecheckTarget == nil then
                    w.AlwaysRecheckTarget = ((rc == 'UWRC_DirectFire' or rc == 'UWRC_IndirectFire')
                        or (range > 50 and rc ~= 'UWRC_AntiNavy') or (aa and structure) or exp
                        or w.NeedToComputeBombDrop) and true or false
                end
                if type(w.TargetCheckInterval) == 'number' then w.TargetCheckInterval = Floor(w.TargetCheckInterval) end
            end
        end

        -- the smallest hit box
        local speed = (bp.Air and bp.Air.MaxAirspeed) or (bp.Physics and bp.Physics.MaxSpeed)
        if type(speed) == 'number' and not c.DUMMYUNIT then
            local least = 0.1 * speed
            if bp.SizeSphere then
                if bp.SizeSphere < least then bp.SizeSphere = least end
            else
                if (bp.SizeX or 0) < least then bp.SizeX = least end
                if (bp.SizeZ or 0) < least then bp.SizeZ = least end
                if (bp.SizeY or 0) < 0.5 then bp.SizeY = 0.5 end
            end
        end
    end
end)

-- Props (clean-room balance.md rule 3.4, F-bal-048; clarifications.md section 4): every prop's health is the larger
-- of 50 and twice the mass it holds (none counts 0).
ReforgedBlueprintStep('prop health', function(bps)
    for _, bp in pairs(bps.Prop) do
        local mass = bp.Economy and bp.Economy.ReclaimMassMax
        if type(mass) ~= 'number' then mass = 0 end
        local h = math.max(50, 2 * mass)
        bp.Defense = bp.Defense or {}
        bp.Defense.MaxHealth = h
        bp.Defense.Health = h
    end
end)
