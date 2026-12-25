-- [supcom-fork] (2026-12-12, builder fact) An upgrading mass extractor's output follows energy, not the mass it spends
-- (the clean-room notes F-sim-329). A Reforged hook (package "extractors": joined to the end of /lua/defaultunits.lua
-- only in a Reforged game, after the packages before it in name order; the "fixes" package's adjacency rule for
-- extractors (F-sim-548) wraps on top of it, other functions). MassCollectionUnit is made anew on top of what it is, so
-- the factions' extractor classes made from it afterwards have it.
--   While it upgrades, the extractor sets its own mass output every tick (the original: every 0.2 s), from its output
--   when the upgrade began (blueprint x adjacency bonus x the mass marker's amount, as the original):
--     * the energy fraction: min(1, the army's energy income / energy requested) while its stored energy is below what
--       it requests in a tick, otherwise 1;
--     * paused, it spends no mass on the upgrade;
--     * its output is that start output x the energy fraction. The engine gives a unit's production scaled by the
--       share of its whole request it was granted (mass and energy, the upgrade's included), so the output set is
--       divided by that share (last tick's): a mass shortfall no longer cuts the extractor's own output.
--   The Stop order during an upgrade is the original's.
do
    local CollectorBeforeExtractors = MassCollectionUnit

    local function EnergyFraction(brain)
        local need = brain:GetEconomyRequested('ENERGY') or 0
        if need <= 0 or brain:GetEconomyStored('ENERGY') >= need then return 1 end
        return math.min(1, (brain:GetEconomyIncome('ENERGY') or 0) / need)
    end

    -- The engine's own form of the loop below, from its second turn on (src/sim/script_natives.cpp): only while WaitTicks
    -- is the engine's own; at every turn it looks first whether each function these lines call (the unit's methods, the
    -- brain's getters, math.min, WaitTicks) still is the engine's own, and hands the turn back to these lines if not.
    local WaitUpgradeConsumption = (rawget(_G, 'Remastered') or {}).WaitUpgradeConsumption

    MassCollectionUnit = Class(CollectorBeforeExtractors) {
        WatchUpgradeConsumption = function(self, massConsumption, massProduction)
            while not self.Dead and not self:BeenDestroyed() do
                local brain = self:GetAIBrain()
                local ef = brain and EnergyFraction(brain) or 1
                self.ReforgedUpgradeEnergy = ef
                if self:IsPaused() then
                    self:SetConsumptionPerSecondMass(0)
                else
                    self:SetConsumptionPerSecondMass(massConsumption)
                end
                local granted = self:GetResourceConsumed()
                local out = massProduction * ef
                if granted and granted > 0.01 and granted < 1 then out = out / granted end
                self:SetProductionPerSecondMass(out)
                local wait = WaitTicks
                if WaitUpgradeConsumption and WaitUpgradeConsumption(wait) then WaitUpgradeConsumption(self, massConsumption, massProduction) else wait(1) end
            end
        end,
    }
end
