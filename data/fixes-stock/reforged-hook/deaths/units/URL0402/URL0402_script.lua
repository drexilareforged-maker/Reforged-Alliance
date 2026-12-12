-- [supcom-fork] (2026-12-11, builder fact; clean-room sim.md F-sim-379) Reforged games only (a Reforged hook, package
-- "deaths"). The Monkeylord's death blast: 4000 damage in radius 6, friendly, of type DeathExplosion, 3 ahead of its
-- centre along the way it faces, only by a Monkeylord at least 99 % built. It takes the place of the game's death
-- weapon blast (its blueprint's DeathWeapon, dealt at its centre 0.1 s after its death), at the same time; the trees in
-- its reach are knocked over as by any death weapon (the "falling" package's rule, when it is in).
do
    local Before = TypeClass
    local ahead, radius, damage, built = 3, 6, 4000, 0.99

    TypeClass = Class(Before) {
        DeathWeaponDamageThread = function(self, damageRadius, amount, damageType, damageFriendly)
            if self:GetFractionComplete() < built then return end
            WaitSeconds(0.1)
            if self:BeenDestroyed() then return end
            local p = self:GetPosition()
            local q = self:GetOrientation()
            local x, y, z, w = q[1], q[2], q[3], q[4]
            local fx, fz = 2 * (x * z + w * y), 1 - 2 * (x * x + y * y)
            local n = math.sqrt(fx * fx + fz * fz)
            local at = p
            if n > 0.0001 then at = Vector(p[1] + fx / n * ahead, p[2], p[3] + fz / n * ahead) end
            DamageArea(self, at, radius, damage, 'DeathExplosion', true)
            local knock = import('/lua/sim/Unit.lua').ReforgedKnockTrees
            if knock then knock(self, at, radius) end
        end,
    }
end
