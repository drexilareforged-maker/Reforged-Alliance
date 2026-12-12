-- [reforged-weapons] (2026-12-11, builder tgt) A strategic missile carries its own damage rings (clean-room sim.md
-- F-sim-348), a Reforged hook (package "damage": joined to the end of /lua/sim/weapon.lua, only in a Reforged game).
-- When a weapon with all eight NukeInnerRing* / NukeOuterRing* fields makes its shell through CreateProjectileForWeapon
-- (every strategic missile launcher's way), the shell gets
--   proj.ReforgedRings = { Type = <the weapon's DamageType, 'Normal' when none>,
--                          [1] = the inner ring, [2] = the outer ring: { Damage, Radius, Ticks, Time } }
-- each ring's damage being the blueprint's plus the weapon's damage modifier (DamageMod) and its radius the blueprint's
-- plus the weapon's radius modifier (DamageRadiusMod), so enhancements and buffs reach them; and the data it hands to
-- its explosion entity says ReforgedRings = true, so that entity stays a picture (the package's effect hooks). The
-- shell's own impact applies the rings (the package's Projectile.lua). The UEF commander's tactical nuke
-- (TIFMissileNukeCDR) keeps the original's way.
do
    local WeaponBeforeDamage = Weapon

    local FIELDS = { 'NukeInnerRingDamage', 'NukeInnerRingRadius', 'NukeInnerRingTicks', 'NukeInnerRingTotalTime',
                     'NukeOuterRingDamage', 'NukeOuterRingRadius', 'NukeOuterRingTicks', 'NukeOuterRingTotalTime' }

    local function HasRings(bp)
        for _, k in FIELDS do
            if not bp[k] then return false end
        end
        return true
    end

    Weapon = Class(WeaponBeforeDamage) {
        CreateProjectileForWeapon = function(self, bone)
            local proj = WeaponBeforeDamage.CreateProjectileForWeapon(self, bone)
            if proj and not proj:BeenDestroyed() then
                local bp = self:GetBlueprint()
                local id = string.lower(proj:GetBlueprint().BlueprintId or '')
                if HasRings(bp) and not string.find(id, 'tifmissilenukecdr', 1, true) then
                    local dm, rm = self.DamageMod or 0, self.DamageRadiusMod or 0
                    proj.ReforgedRings = {
                        Type = bp.DamageType or 'Normal',
                        { Damage = bp.NukeInnerRingDamage + dm, Radius = bp.NukeInnerRingRadius + rm,
                          Ticks = bp.NukeInnerRingTicks, Time = bp.NukeInnerRingTotalTime },
                        { Damage = bp.NukeOuterRingDamage + dm, Radius = bp.NukeOuterRingRadius + rm,
                          Ticks = bp.NukeOuterRingTicks, Time = bp.NukeOuterRingTotalTime },
                    }
                    if type(proj.Data) == 'table' then proj.Data.ReforgedRings = true end
                end
            end
            return proj
        end,
    }
end
