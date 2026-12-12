-- [reforged-weapons] (2026-12-11, builder tgt) How units take damage and stuns (clean-room sim.md F-sim-350, 352), a
-- Reforged hook (package "weapons-damage": joined to the end of /lua/sim/Unit.lua after the packages before it in
-- name order; only in a Reforged game). Each change wraps what it finds.
--
--   F-sim-350 A unit dies when a hit leaves its health below 1 (the original only at 0 or below: a fractional hit could
--             leave it alive on 0.5); the overkill ratio is the original's (none, as the hit did not exceed the
--             health). A unit a hit kills is made unreclaimable at once, unless it is VOLATILE, so it cannot be
--             reclaimed in its death. Reclaim damage still removes a unit without a kill.
--   F-sim-352 A unit on the air layer is never stunned by a stun buff, whether the buff stuns one unit or an area (the
--             area stun's own rules, true enemies inside a sphere, are the "fixes" package's).
do
    local Before = Unit
    local Has = EntityCategoryContains
    local stunning = 0

    Unit = Class(Before) {
        DoTakeDamage = function(self, instigator, amount, vector, damageType)
            Before.DoTakeDamage(self, instigator, amount, vector, damageType)
            if damageType == 'Reclaimed' or self:BeenDestroyed() then return end
            if not self.Dead then
                local h = self:GetHealth()
                if h > 0 and h < 1 then self:Kill(instigator, damageType, 0) end
            end
            -- (no blueprint has VOLATILE today, so the category is nil and every killed unit counts)
            local volatile = categories.VOLATILE
            if self.Dead and not self.ReforgedNoReclaim and not (volatile and Has(volatile, self)) then
                self.ReforgedNoReclaim = true
                self:SetReclaimable(false)
            end
        end,

        AddBuff = function(self, buffTable, PosEntity)
            if type(buffTable) ~= 'table' or buffTable.BuffType ~= 'STUN' then
                return Before.AddBuff(self, buffTable, PosEntity)
            end
            stunning = stunning + 1
            local ok, err = pcall(Before.AddBuff, self, buffTable, PosEntity)
            stunning = stunning - 1
            if not ok then error(err, 0) end
        end,

        SetStunned = function(self, time, instigator)
            if stunning > 0 and self:GetCurrentLayer() == 'Air' then return end
            return Before.SetStunned(self, time, instigator)
        end,
    }
end
