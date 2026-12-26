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
            -- [nukedrift] (2026-12-26, TODO 112, a player: "the mushroom cloud drifts away from the place of the blast")
            -- The missile makes this blast without a direction and its blueprint names none and no speed, so it slid off
            -- at 1 a second along a random slant, its cloud with it. It stands still, as the UEF's blast and the Seraphim
            -- experimental's do (their blueprints say InitialSpeed = 0); the cloud climbs by itself.
            self:SetVelocity(0, 0, 0)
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
