-- [fixes] (2026-12-11, builder bugs2, seventh shift; clean-room sim.md F-sim-719) Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /units/XAB1401/XAB1401_script.lua). The Paragon worked out its output every
-- 0.5 s, so a sudden need (an overcharge shot, a big build starting) stalled the army until its next look. Here it
-- works it out every tick, by the same rule: 20 mass and 1000 energy a second, plus what the army asks for beyond its
-- income (its income without what the Paragon gave the last time), at most the blueprint's MaxMass and MaxEnergy.
do
    local Before = TypeClass

    TypeClass = Class(Before) {
        ResourceOn = State {
            Main = function(self)
                local brain = self:GetAIBrain()
                local eco = self:GetBlueprint().Economy or {}
                local mass, energy = 0, 0
                while true do
                    local massNeed = brain:GetEconomyRequested('MASS') * 10
                    local energyNeed = brain:GetEconomyRequested('ENERGY') * 10
                    local massIncome = brain:GetEconomyIncome('MASS') * 10 - mass
                    local energyIncome = brain:GetEconomyIncome('ENERGY') * 10 - energy
                    mass = 20 + math.max(0, massNeed - massIncome)
                    if eco.MaxMass and mass > eco.MaxMass then mass = eco.MaxMass end
                    self:SetProductionPerSecondMass(mass)
                    energy = 1000 + math.max(0, energyNeed - energyIncome)
                    if eco.MaxEnergy and energy > eco.MaxEnergy then energy = eco.MaxEnergy end
                    self:SetProductionPerSecondEnergy(energy)
                    WaitTicks(1)
                end
            end,
        },
    }
end
