-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-506) Reforged games only (a Reforged hook, package
-- "fixes": joined to the end of /projectiles/ADFShieldDisruptor01/ADFShieldDisruptor01_script.lua). The Absolver's
-- shot carries its weapon's shield damage (DamageToShields) and dealt it only when it struck a shield's collision.
-- A personal shield has no collision of its own in a Reforged game (F-sim-500), so the shot strikes the unit and the
-- shield damage was lost. Here a shot that strikes a unit whose personal shield is up deals the shield damage to that
-- shield first, at most what the shield holds (it never reaches the unit's health), and then its normal damage as
-- before, which the emptied shield may let through.
do
    local Before = TypeClass

    TypeClass = Class(Before) {
        OnImpact = function(self, targetType, targetEntity)
            local amount = self.Data
            if targetType == 'Unit' and type(amount) == 'number' and amount > 0 and targetEntity
                and not targetEntity:BeenDestroyed() and not targetEntity.Dead then
                local s = targetEntity.MyShield
                if s and s.ReforgedPersonal and s:IsOn() and s:GetHealth() > 0
                    and not targetEntity:IsUnitState('Attached') then
                    local pass = s.PassOverkillDamage
                    s.PassOverkillDamage = false
                    s:OnDamage(self, math.min(amount, s:GetHealth()), Vector(0, 0, 0), 'Normal')
                    s.PassOverkillDamage = pass
                end
            end
            return Before.OnImpact(self, targetType, targetEntity)
        end,
    }
end
