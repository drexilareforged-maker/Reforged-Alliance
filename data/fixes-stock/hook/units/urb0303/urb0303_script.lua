-- [m28] (2026-12-29) The Cybran T3 naval factory paused before it ever built (M28 pauses factories; read in the log of an M28 game:
-- "attempt to call method `SetGoal' (a nil value)"). The original's StopArmsMoving, run by the pause, asks for arm sliders that only the
-- first build makes. The UEF's twins have had this repair since 2026-12-04 (ueb0103); here only in a game with the built-in M28, so
-- that every other game stays as it is.
for _, m in __active_mods or {} do
    if m.uid == '7b0d2c54-1f7e-4c1b-9a35-m28reforged332' then
        local Parent = import('/lua/cybranunits.lua').CSeaFactoryUnit
        local Original = URB0303
        URB0303 = Class(Original) {
            StopArmsMoving = function(self)
                if self.ArmSlider1 and self.ArmSlider2 and self.ArmSlider3 then return Original.StopArmsMoving(self) end
                return Parent.StopArmsMoving(self)
            end,
        }
        TypeClass = URB0303
        break
    end
end
