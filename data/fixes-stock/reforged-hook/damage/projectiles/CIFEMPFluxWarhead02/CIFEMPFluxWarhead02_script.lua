-- [reforged-weapons] (2026-12-11, builder tgt) A strategic missile's explosion entity stays a picture when the missile
-- applies its own rings (clean-room sim.md F-sim-348), a Reforged hook (package "damage": joined to the end of
-- /projectiles/CIFEMPFluxWarhead02/CIFEMPFluxWarhead02_script.lua, only in a Reforged game). The data the missile hands it says ReforgedRings = true (the package's
-- weapon.lua); then its own ring damage threads do nothing. Handed other data (a commander's death, another bomb),
-- it does as the original did.
do
    local Before = TypeClass
    TypeClass = Class(Before) {
        PassData = function(self, Data)
            if type(Data) == 'table' and Data.ReforgedRings then self.ReforgedQuiet = true end
            return Before.PassData(self, Data)
        end,
        InnerRingDamage = function(self)
            if not self.ReforgedQuiet then return Before.InnerRingDamage(self) end
        end,
        OuterRingDamage = function(self)
            if not self.ReforgedQuiet then return Before.OuterRingDamage(self) end
        end,
        ForceThread = function(self)
            if not self.ReforgedQuiet then return Before.ForceThread(self) end
        end,
    }
end
