-- [supcom-fork] (2026-12-12, builder fact) How many build drones a Cybran engineer or engineering station shows (the
-- clean-room notes F-sim-312; the drones themselves: this package's /lua/EffectUtilities.lua). A Reforged hook (package
-- "buildbots": joined to the end of /lua/cybranunits.lua only in a Reforged game). The count is the blueprint's own
-- (Reforged.BuildBots, which no stock unit sets) or else min(ceil((10 + its blueprint's build rate) / 15), 10); the
-- original made one for each build bone.
do
    local Bots = import('/lua/EffectUtilities.lua')

    local function Count(self)
        local bp = self:GetBlueprint()
        local own = bp.Reforged and bp.Reforged.BuildBots
        if type(own) == 'number' and own >= 0 then return own end
        local rate = (bp.Economy and bp.Economy.BuildRate) or 0
        return math.min(math.ceil((10 + rate) / 15), 10)
    end

    local function BuildEffects(self, unitBeingBuilt, order)
        local bones = self:GetBlueprint().General.BuildBones.BuildEffectBones
        local bots = Bots.SpawnBuildBots(self, unitBeingBuilt, Count(self), self.BuildEffectsBag)
        Bots.CreateCybranEngineerBuildEffects(self, bones, bots, self.BuildEffectsBag)
    end

    CConstructionUnit = Class(CConstructionUnit) { CreateBuildEffects = BuildEffects }
    CConstructionStructureUnit = Class(CConstructionStructureUnit) { CreateBuildEffects = BuildEffects }
end
