-- (ours, 2026-12-26; TODO 72) The lobby's ReforgedMapWrecks for wrecks made from units in the map's list (see /lua/sim/Prop.lua
-- beside this file): the ones made as the game begins, in its first second; a unit that dies later leaves its usual wreck.
do
    local UnitBeforeMapSettings = Unit
    Unit = Class(UnitBeforeMapSettings) {
        CreateWreckageProp = function(self, overkillRatio)
            local prop = UnitBeforeMapSettings.CreateWreckageProp(self, overkillRatio)
            if not prop or GetGameTick() >= 10 then return prop end
            local P = import('/lua/sim/Prop.lua')
            local share = P.ReforgedMapShare('ReforgedMapWrecks')
            if share == 1 or prop:BeenDestroyed() then return prop end
            if share == 0 then prop:Destroy() return nil end
            P.ReforgedScaleReclaim(prop, share)
            return prop
        end,
    }
end
