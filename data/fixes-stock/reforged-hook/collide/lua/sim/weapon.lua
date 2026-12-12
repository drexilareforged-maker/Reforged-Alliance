-- [reforged-weapons] (2026-12-11, builder tgt) Who made a shell and at what, for the Reforged collision rules
-- (clean-room sim.md F-sim-355, 357), a Reforged hook (package "collide": joined to the end of /lua/sim/weapon.lua,
-- only in a Reforged game). Every shell a weapon makes through its CreateProjectile (the engine's, which every weapon
-- script calls, directly or through CreateProjectileForWeapon) gets two fields as soon as it is made (after its own
-- OnCreate, before its first tick):
--   proj.ReforgedWeapon  the weapon that made it;
--   proj.ReforgedTarget  that weapon's target then: the entity (a unit, or a shell for a missile defense), a radar
--                        blip given as the unit behind it; nil for a target on the ground or none.
-- A script that makes a shell another way (a redirected missile) sets them itself.
do
    local WeaponBeforeCollide = Weapon

    Weapon = Class(WeaponBeforeCollide) {
        CreateProjectile = function(self, bone)
            local proj = WeaponBeforeCollide.CreateProjectile(self, bone)
            if proj then
                proj.ReforgedWeapon = self
                local t = self:GetCurrentTarget()
                if t and IsBlip(t) then t = t:GetSource() end
                proj.ReforgedTarget = t
            end
            return proj
        end,
    }
end
