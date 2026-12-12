-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-502) Reforged games only (a Reforged hook, package
-- "fixes"). This nuclear blast deals its rings through lua/shield.lua's ReforgedNukeRings when it is a strategic or a
-- death blast (the same calls, order and timing as the original's own ring functions, with the blast's kind known to
-- the shields and units it hits); any other blast runs as before. When its missile applies its own rings (the
-- "damage" package's F-sim-348: the data says ReforgedRings), it stays as it is (a picture). It wraps the class it
-- finds (TypeClass, after the packages before it in name order); nothing of it is assigned.
do
    local Shields = import('/lua/shield.lua')
    local Base = TypeClass
    local opts = { hurtsLauncher = true }

    TypeClass = Class(Base) {
        PassData = function(self, Data)
            if not (type(Data) == 'table' and Data.ReforgedRings) then
                self.ReforgedBlast = Shields.ReforgedNukeKind(self, Data)
            end
            return Base.PassData(self, Data)
        end,

        InnerRingDamage = function(self)
            if not self.ReforgedBlast then return Base.InnerRingDamage(self) end
            Shields.ReforgedNukeRings(self, 'Inner', opts)
        end,

        OuterRingDamage = function(self)
            if not self.ReforgedBlast then return Base.OuterRingDamage(self) end
            Shields.ReforgedNukeRings(self, 'Outer', opts)
        end,
    }
end
