-- [supcom-fork] (2026-12-11, builder fact; clean-room sim.md F-sim-379) Reforged games only (a Reforged hook, package
-- "deaths"; the "fixes" package after it holds the blast back below 50 % built and spawns the energy being). The
-- Ythotha's death blast comes after its wreck is made, at its centre: its death thread looks DamageArea up in this
-- script's own module, so the module gets its own DamageArea, which holds the dying Ythotha's own blast back, and its
-- CreateWreckage deals the held blast right after the wreck is made. Every other DamageArea passes on as before.
do
    local DamageAreaBeforeDeaths = DamageArea

    DamageArea = function(instigator, position, radius, damage, kind, friendly)
        if type(instigator) == 'table' and instigator.Dead and instigator.BeenDestroyed and not instigator:BeenDestroyed()
            and instigator.ReforgedHeldBlast == nil and type(position) == 'table' then
            local p = instigator:GetPosition()
            if math.abs(position[1] - p[1]) < 0.01 and math.abs(position[3] - p[3]) < 0.01 then
                instigator.ReforgedHeldBlast = { radius, damage, kind, friendly }
                return
            end
        end
        return DamageAreaBeforeDeaths(instigator, position, radius, damage, kind, friendly)
    end

    local Before = TypeClass
    TypeClass = Class(Before) {
        CreateWreckage = function(self, overkillRatio)
            local r = Before.CreateWreckage(self, overkillRatio)
            local b = self.ReforgedHeldBlast
            if b then
                self.ReforgedHeldBlast = false
                DamageAreaBeforeDeaths(self, self:GetPosition(), b[1], b[2], b[3], b[4])
            end
            return r
        end,
    }
end
