-- [r17-2a] (round 17 step 2a, item 2) Joined to the end of
-- /lua/effectutilities.lua with the engine's script fixes. The game's own fault, which bites the Reforged AI: the Aeon
-- and Seraphim factory build effects (CreateAeonFactoryBuildingEffects, CreateSeraphimFactoryBuildingEffects) run as a
-- thread the factory puts in the trash of the unit it builds, while the slider and the effect they make go into the
-- factory's own BuildEffectsBag. When the factory's effects stop while that unit still stands (the factory paused, its
-- build stopped), the bag destroys the slider but the thread lives on; at 80% it moves the slider ("Game object has
-- been destroyed" in SetSpeed: the Aeon one at its line 590 checks nothing, the Seraphim one at 665 checks
-- slider:BeenDestroyed(), which this engine answers false for every manipulator). Matrix r17-2a1 and its smoke games:
-- one of each. Here the thread goes into the factory's bag as well, so the bag that destroys the slider ends the
-- thread with it. Nothing else changes: the effect's own steps are the game's, and they run as before to their end
-- wherever the bag is not destroyed first.
do
    local function BoundToBag(raw)
        return function(builder, unitBeingBuilt, BuildEffectBones, BuildBone, EffectsBag)
            local me = CurrentThread and CurrentThread()
            if me and EffectsBag then EffectsBag:Add(me) end
            return raw(builder, unitBeingBuilt, BuildEffectBones, BuildBone, EffectsBag)
        end
    end
    CreateAeonFactoryBuildingEffects = BoundToBag(CreateAeonFactoryBuildingEffects)
    CreateSeraphimFactoryBuildingEffects = BoundToBag(CreateSeraphimFactoryBuildingEffects)
end
