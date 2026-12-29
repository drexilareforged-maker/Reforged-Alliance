-- [reforged-weapons] (2026-12-11, builder tgt) Who made a shell and at what, for the Reforged collision rules
-- (clean-room sim.md F-sim-355, 357), a Reforged hook (package "collide": joined to the end of /lua/sim/weapon.lua,
-- only in a Reforged game). Every shell a weapon makes through its CreateProjectile (the engine's, which every weapon
-- script calls, directly or through CreateProjectileForWeapon) gets two fields as soon as it is made (after its own
-- OnCreate, before its first tick):
--   proj.ReforgedWeapon  the weapon that made it;
--   proj.ReforgedTarget  that weapon's target then: the entity (a unit, or a shell for a missile defense), a radar
--                        blip given as the unit behind it; nil for a target on the ground or none.
-- A script that makes a shell another way (a redirected missile) sets them itself.
--
-- TODO 249 An interceptor fired at a strategic missile hits it on its first pass. The engine sweeps the interceptor's step
-- (9 long a tick) against the missile's sphere where that stood when the tick began, as the original does. The Aeon silo's
-- missile has a sphere of 5: a whole step fits inside it, and a step that starts and ends inside is no hit. The others have
-- a sphere of 2, up to 2.9 behind the missile the interceptor steers at (28.5 a second): crossing paths can miss that one. The same
-- silo, target and anti-nuke meet the same way each time, so a base can miss again and again.
-- So the missile gets a sphere a little under half the interceptor's step (4.2): over the 2.9, and no step fits inside.
-- A mod's interceptor: slower than 64 (a sphere under 3, the 2.9 again) leaves the missile as it is; a faster one gets no more
-- than the 4.2, which is enough for it (no step fits inside) and less than the Aeon missile has. Two kinds fired at one
-- missile: the smaller sphere stays, it serves both; but once a slow one is after it, the missile keeps its own shape for good
-- (ReforgedMeetRadius 0): a slow one's whole step fits inside the 4.2 (in the model 4 to 12 % missed at a speed of 50 to 60).
-- Of shells only an interceptor aimed at the missile can meet that sphere (F-sim-355); its own flight into shields and ground
-- does not use it, and the game's nukes take no damage from blasts (NOSPLASHDAMAGE).
-- Called for the target at launch and for the next one an interceptor turns to (Projectile.lua, Retarget).
do
    local WeaponBeforeCollide = Weapon

    Weapon = Class(WeaponBeforeCollide) {
        ReforgedEasyToMeet = function(self, shell, missile)  -- (TODO 249)
            if not IsProjectile(missile) or missile:BeenDestroyed() then return end
            if not EntityCategoryContains(categories.STRATEGIC, missile) or not EntityCategoryContains(categories.ANTIMISSILE, shell) then return end
            local radius = math.min(0.047 * (shell:GetBlueprint().Physics.MaxSpeed or 0), 4.23, missile.ReforgedMeetRadius or 4.23)
            if radius < 3 then
                if (missile.ReforgedMeetRadius or 0) > 0 then missile:RevertCollisionShape() end
                missile.ReforgedMeetRadius = 0
                return
            end
            if radius == missile.ReforgedMeetRadius then return end
            missile.ReforgedMeetRadius = radius
            missile:SetCollisionShape('Sphere', 0, 0, 0, radius)
        end,

        CreateProjectile = function(self, bone)
            local proj = WeaponBeforeCollide.CreateProjectile(self, bone)
            if proj then
                proj.ReforgedWeapon = self
                local t = self:GetCurrentTarget()
                if t and IsBlip(t) then t = t:GetSource() end
                proj.ReforgedTarget = t
                if t then self:ReforgedEasyToMeet(proj, t) end
            end
            return proj
        end,
    }
end
