-- [cmd] Reforged Fatboy (ours, 2026-12-11; task Q3-sim area "Weapons", from the plain-words description in the
-- clean-room notes sim.md F-sim-137). A Reforged hook (package "units"), joined to the end of the game's own
-- /units/UEL0401/UEL0401_script.lua in a Reforged game only. The Fatboy crushes what it drives over: while it moves on
-- land or the sea bed (not in the air, not on the water's surface, not carried), every half second (5 beats, the
-- first as it starts to move) each of its four wheels deals 400 damage within 1.2 of the wheel, of the kind
-- ExperimentalFootfall (experimentals take none of it), to no unit of its own side. The wheels are the game's own
-- skeleton's (the simulation poses it for every player, whatever model a player chose to see).
do
    local Before = UEL0401
    local Wheels = { 'Wheel_Left01', 'Wheel_Left02', 'Wheel_Right01', 'Wheel_Right02' }
    local DAMAGE, RADIUS, BEATS = 400, 1.2, 5
    local Grounds = { Land = true, Seabed = true }

    local function CrushThread(self)
        while not self.Dead do
            if Grounds[self:GetCurrentLayer()] and not self:IsUnitState('Attached') then
                for _, bone in Wheels do
                    if self:IsValidBone(bone) then
                        DamageArea(self, self:GetPosition(bone), RADIUS, DAMAGE, 'ExperimentalFootfall', false)
                    end
                end
            end
            WaitTicks(BEATS)
        end
    end

    UEL0401 = Class(Before) {
        OnMotionHorzEventChange = function(self, new, old)
            Before.OnMotionHorzEventChange(self, new, old)
            if self.Dead or self:IsBeingBuilt() then return end
            if new == 'Stopped' then
                if self.ReforgedCrushThread then
                    KillThread(self.ReforgedCrushThread)
                    self.ReforgedCrushThread = nil
                end
            elseif not self.ReforgedCrushThread then
                self.ReforgedCrushThread = self:ForkThread(CrushThread)
            end
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            if self.ReforgedCrushThread then
                KillThread(self.ReforgedCrushThread)
                self.ReforgedCrushThread = nil
            end
            return Before.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
    TypeClass = UEL0401
end
