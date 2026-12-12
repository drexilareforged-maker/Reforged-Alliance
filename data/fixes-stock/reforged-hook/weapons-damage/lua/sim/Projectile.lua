-- [reforged-weapons] (2026-12-11, builder tgt) Area shells knock trees down (clean-room sim.md F-sim-349), a Reforged
-- hook (package "weapons-damage": joined to the end of /lua/sim/Projectile.lua after the packages before it in name
-- order; only in a Reforged game).
--
-- Every shell impact with a splash (DamageRadius > 0) also knocks down the trees within 0.75 x that radius of the
-- impact (the "falling" package's ReforgedKnockTrees: tree groups break up, the trees fall away from the blast; no unit,
-- wreck or shield is touched). The centre is where the splash goes: on a unit or a shield it hit, moved on by one
-- tick of that unit's (the shield owner's) velocity, as the "fixes" package's splash. To save work it is done only
-- when a random draw is below 0.1, or when the squared distance on the ground from the last impact that did it (one
-- place for the whole game) is more than the radius. (Death weapons that do not fire knock trees down in the
-- "falling" package.)
do
    local Before = Projectile
    local UnitHits = { Unit = true, UnitAir = true, UnitUnderwater = true, Shield = true }
    local Knock = nil
    local lastX, lastZ = nil, nil

    local function Centre(self, targetType, targetEntity)
        local p = self:GetPosition()
        local x, y, z = p[1], p[2], p[3]
        if UnitHits[targetType] and targetEntity then
            local mover = targetEntity
            if targetType == 'Shield' then mover = targetEntity.Owner end
            if mover and IsUnit(mover) and not mover:BeenDestroyed() then
                local vx, vy, vz = mover:GetVelocity()
                x, y, z = x + vx, y + vy, z + vz
            end
        end
        return x, y, z
    end

    Projectile = Class(Before) {
        OnImpact = function(self, targetType, targetEntity)
            local r = self.DamageData and self.DamageData.DamageRadius or 0
            if r <= 0 then return Before.OnImpact(self, targetType, targetEntity) end
            local x, y, z = Centre(self, targetType, targetEntity)
            local go = Random() < 0.1
            if not go then
                if lastX then
                    local dx, dz = x - lastX, z - lastZ
                    go = dx * dx + dz * dz > r
                else
                    go = true
                end
            end
            local by = self:GetLauncher() or self
            local result = Before.OnImpact(self, targetType, targetEntity)
            if go then
                lastX, lastZ = x, z
                if Knock == nil then Knock = import('/lua/sim/Unit.lua').ReforgedKnockTrees or false end
                if Knock then Knock(by, { x, y, z }, 0.75 * r) end
            end
            return result
        end,
    }
end
