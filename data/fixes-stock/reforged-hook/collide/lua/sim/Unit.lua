-- [reforged-weapons] (2026-12-11, builder tgt) Allied shots pass through friendly units (clean-room sim.md F-sim-354), a
-- Reforged hook (package "collide": joined to the end of /lua/sim/Unit.lua, only in a Reforged game).
--   - A shell of the unit's own army or of an allied army passes through it, unless the shell is marked to hit friends
--     (proj.ReforgedCollideFriendly = true, which only a redirected missile gets); a shell of any other army hits it.
--   - A beam of the unit's own or an allied army passes through it unless the beam weapon's blueprint says
--     CollideFriendly = true.
--   - A unit with DisallowCollisions (a dying unit: the damage package sets it at death) meets nothing.
--   - The blueprints' DoNotCollideList is no longer asked for units.
-- The original let only the unit's own army's shells pass (when their weapon was not CollideFriendly), so allied fire
-- struck allied units in between, and a beam without CollideFriendly = false struck even its own army's units.
do
    local UnitBeforeCollide = Unit
    local PROJECTILE = categories.PROJECTILE

    local function Friends(a, b) return a == b or IsAlly(a, b) end

    Unit = Class(UnitBeforeCollide) {
        OnCollisionCheck = function(self, other, firingWeapon)
            if self.DisallowCollisions then return false end
            if EntityCategoryContains(PROJECTILE, other) and Friends(self:GetArmy(), other:GetArmy()) then
                return other.ReforgedCollideFriendly == true
            end
            return true
        end,

        OnCollisionCheckWeapon = function(self, firingWeapon)
            if self.DisallowCollisions then return false end
            local shooter = firingWeapon.unit
            if shooter and not firingWeapon:GetBlueprint().CollideFriendly and Friends(self:GetArmy(), shooter:GetArmy()) then
                return false
            end
            return true
        end,
    }
end
