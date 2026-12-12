-- [reforged-rules] (2026-12-11, builder fact) F-sim-390 (clean-room sim.md group D), package "unit-abilities": joined to
-- the end of this unit's script in a Reforged game only. On the Cybran tech 1 mobile anti-air, AAGun and GroundGun turn one turret: the
-- ground gun has it until the anti-air gun gets an air target, then the anti-air gun takes it, and gives it back when
-- the target is lost (/lua/sim/Unit.lua ReforgedSharedTurret*). It has no manual weapon button any more
-- (rules/51-unit-abilities.lua); the original's OnCreate (the ground gun off) and its button code are not used.
do
    local Base = TypeClass
    local Parent = import('/lua/cybranunits.lua').CLandUnit
    local UnitModule = import('/lua/sim/Unit.lua')
    local Weapons = {}
    for label, class in Base.Weapons do Weapons[label] = class end
    Weapons.AAGun = UnitModule.ReforgedSharedTurretAA(Base.Weapons.AAGun)

    TypeClass = Class(Base) {
        Weapons = Weapons,

        OnCreate = function(self)
            Parent.OnCreate(self)
            UnitModule.ReforgedSharedTurretStart(self, 'AAGun', 'GroundGun')
        end,

        OnScriptBitSet = function(self, bit)
            Parent.OnScriptBitSet(self, bit)
        end,

        OnScriptBitClear = function(self, bit)
            Parent.OnScriptBitClear(self, bit)
        end,
    }
end
