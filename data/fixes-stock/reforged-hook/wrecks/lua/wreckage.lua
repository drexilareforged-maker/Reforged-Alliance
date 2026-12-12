-- [supcom-fork] (2026-12-11, builder fact) A wreck's value follows its health (the clean-room notes F-sim-319). A
-- Reforged hook (package "wrecks": joined to the end of /lua/wreckage.lua only in a Reforged game). Wreckage becomes
-- a class of its own made from the game's; the engine makes every wreck prop from this module's Wreckage.
--   * A wreck that takes damage loses health; what a reclaim of it gives is the value it was made with (after the
--     overkill and build cuts: /lua/sim/Unit.lua's hook of this package) x health / max health, its reclaim time
--     following that value. At no health it is gone. (The original went back to the value of a whole, unharmed wreck
--     x the health share, so a wreck of an overkilled unit gained value when it was shot.) A wreck made by other
--     scripts, which this package did not value, keeps the game's rule.
--   * Shells never strike props in the engine (the original's too: its line test asks units, shells and shields), so
--     wrecks never stop a shot.
do
    local WreckageBefore = Wreckage

    Wreckage = Class(WreckageBefore) {
        DoTakeDamage = function(self, instigator, amount, vector, damageType)
            if not self.ReforgedWreckMass then
                return WreckageBefore.DoTakeDamage(self, instigator, amount, vector, damageType)
            end
            self:AdjustHealth(instigator, -amount)
            local health, max = self:GetHealth(), self:GetMaxHealth()
            if health <= 0 or max <= 0 then
                self:Destroy()
                return
            end
            local share = math.min(1, health / max)
            local time = self.ReforgedWreckTime or self.ReclaimTimeMassMult
            self:SetReclaimValues(time, time, self.ReforgedWreckMass * share, self.ReforgedWreckEnergy * share)
        end,
    }
end
