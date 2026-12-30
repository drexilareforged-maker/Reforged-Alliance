-- [supcom-fork] (TODO 266, 2026-12-29) The original's script waits for a builder's opening animation and then switches its
-- arm on; a builder that was destroyed meanwhile has no arm left ("Game object has been destroyed", defaultunits.lua
-- 1621). The same function with that one question asked, in both modes. Joined to the end of /lua/defaultunits.lua: the
-- factions' construction units are made from this class afterwards.
do
    local Before = ConstructionUnit
    ConstructionUnit = Class(Before) {
        WaitForBuildAnimation = function(self, enable)
            if self.BuildArmManipulator then
                WaitFor(self.BuildingOpenAnimManip)
                if enable and not self:BeenDestroyed() then
                    self.BuildArmManipulator:Enable()
                end
            end
        end,
    }
end
