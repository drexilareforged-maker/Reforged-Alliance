-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-502) Reforged games only (a Reforged hook, package
-- "fixes": joined to the end of /lua/sim/weapon.lua after the packages before it in name order). It wraps what it
-- finds; nothing of the base class is assigned.
--
-- A strategic nuke weapon's missile is marked as it is made: the nuclear blast data the weapon passes to it (which the
-- missile passes on to its blast) gets ReforgedBlast = 'strategic', so the blast passes through bubble shields
-- (lua/shield.lua of this package), whether its blast script deals the rings or the missile does at its impact
-- (lua/sim/Projectile.lua of this package). Strategic: a nuke weapon (the blueprint's NukeWeapon) of a unit that is
-- not a commander; the UEF commander's tactical nuke respects shields.
do
    local WeaponBeforeFixes = Weapon

    Weapon = Class(WeaponBeforeFixes) {
        CreateProjectileForWeapon = function(self, bone)
            local proj = WeaponBeforeFixes.CreateProjectileForWeapon(self, bone)
            if proj and type(proj.Data) == 'table' and self:GetBlueprint().NukeWeapon
                and not EntityCategoryContains(categories.COMMAND, self.unit) then
                proj.Data.ReforgedBlast = 'strategic'
            end
            return proj
        end,

        -- (F-sim-515) the weapon whose fire buffs are being dealt, for the unit's radius stun (lua/sim/Unit.lua of
        -- this package): the Chrono Dampener's protection lasts until the end of that weapon's reload.
        DoOnFireBuffs = function(self)
            local u = self.unit
            local was = u and u.ReforgedStunWeapon
            if u then u.ReforgedStunWeapon = self end
            WeaponBeforeFixes.DoOnFireBuffs(self)
            if u and not u:BeenDestroyed() then u.ReforgedStunWeapon = was end
        end,
    }
end
