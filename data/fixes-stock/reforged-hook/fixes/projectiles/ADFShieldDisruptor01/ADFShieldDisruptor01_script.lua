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

-- [fixes] (2026-12-11, builder bugs2, seventh shift; clean-room sim.md F-sim-712) Reforged games only. A shot that
-- struck a bubble shield dealt its normal damage first and then its shield damage as a second hit of at most what the
-- shield had left; when the first hit had brought the shield down, that second hit still struck the down shield,
-- which sent it back to the start of its recharge. Here the shield damage comes first, and only to a shield that is
-- up (at most what it holds; none of it spills onto the unit under it). Then the shot's normal impact: on the shield
-- while it is still up; once it is down, on the unit under it (the shield's own unit), so a down, recharging or
-- switched-off shield takes nothing from the shot and comes back on its normal time. (A unit struck that way goes
-- through the F-sim-506 block above as any struck unit does.)
do
    local Before = TypeClass
    local Parent = import('/lua/aeonprojectiles.lua').AShieldDisruptorProjectile

    local function Up(shield)
        return shield and not shield:BeenDestroyed() and (not shield.IsOn or shield:IsOn()) and shield:GetHealth() > 0
    end

    TypeClass = Class(Before) {
        OnImpact = function(self, targetType, targetEntity)
            if targetType ~= 'Shield' then return Before.OnImpact(self, targetType, targetEntity) end
            local amount = self.Data
            if type(amount) == 'number' and amount > 0 and Up(targetEntity) then
                Damage(self, { 0, 0, 0 }, targetEntity, math.min(amount, targetEntity:GetHealth()), 'Normal')
            end
            if Up(targetEntity) then return Parent.OnImpact(self, targetType, targetEntity) end
            local owner = targetEntity and not targetEntity:BeenDestroyed() and targetEntity.Owner
            if owner and not owner.Dead and not owner:BeenDestroyed() then
                return Before.OnImpact(self, 'Unit', owner)
            end
            return Before.OnImpact(self, 'Terrain', nil)
        end,
    }
end
