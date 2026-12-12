-- [reforged-weapons] (2026-12-11, builder tgt) A tactical missile launched at a unit homes on it (clean-room sim.md
-- F-sim-359 with F-sim-135), a Reforged hook (package "flight": joined to the end of /lua/sim/weapon.lua, only in a
-- Reforged game). A launch order on a unit sets the weapon's target to the unit, yet its missile is made with only the
-- unit's place then, so it would fly to where the unit stood. When a weapon makes a tactical missile that has the
-- package's flight and no unit to home on, while the weapon's target is a unit (or a radar blip), the missile takes that
-- unit (or blip) as its target: its flight reads the target point as it flies, so the hit follows the unit and the
-- unit's own height counts. A launch on the ground stays a fixed point.
do
    local WeaponBeforeFlight = Weapon

    Weapon = Class(WeaponBeforeFlight) {
        CreateProjectile = function(self, bone)
            local proj = WeaponBeforeFlight.CreateProjectile(self, bone)
            if proj and proj.ReforgedFlightKind and not proj:BeenDestroyed() and not proj:GetTrackingTarget() then
                local t = self:GetCurrentTarget()
                if t and not t:BeenDestroyed() and ((IsUnit(t) and not t.Dead) or IsBlip(t)) then
                    proj:SetNewTarget(t)
                    proj:TrackTarget(true)
                end
            end
            return proj
        end,
    }
end
