-- [supcom-fork] Game fix (ours, 2026-12-04; step 7 task T): the UEF T3 naval factory's pause. Joined to the end of the original
-- game's /units/UEB0303/UEB0303_script.lua when the engine's script fixes are on (data/fixes-stock).
--
-- The original's StopArmsMoving (run by OnPaused, OnStopBuild and OnFailedToBuild) sets the goal of each arm slider
-- without asking whether it is there. The sliders are made by StartArmsMoving, which OnStartBuild runs for every
-- order but an upgrade: a factory paused while it upgrades, or before it ever built, has none, and the pause's handler
-- stops on the error half way (our AI pauses upgrading factories when power runs short; logged in 12 ladder games,
-- "attempt to call method `SetGoal' (a nil value)"; Advanced against Rush on SCMP_007, seed 777, three times by
-- 18:00, none with this fix and the game otherwise identical). The T1 air factory's script already asks
-- (`if not self.ArmSlider then return end`); the same question is asked here of every slider. A slider found
-- destroyed is forgotten, so the next StartArmsMoving makes a new one, and logged once a game (never seen so far).
-- The arms move as before; nothing of the simulation's state changes but the animation's sliders.
do
    local Parent = import('/lua/terranunits.lua').TSeaFactoryUnit
    local Names = { 'ArmSlider1', 'ArmSlider2', 'ArmSlider3' }
    local Told = false

    -- the slider in that field if it can still be moved; a destroyed one is forgotten
    local function Live(self, name)
        local s = self[name]
        if s and not s.SetGoal then
            if not Told then
                Told = true
                LOG(string.format('fixes-stock: ueb0303 %s found destroyed (built %.2f, paused %s, upgrading %s, dead %s)', name,
                    self:GetFractionComplete(), tostring(self:IsPaused()), tostring(self:IsUnitState('Upgrading')),
                    tostring(self.Dead)))
            end
            self[name] = nil
            return nil
        end
        return s
    end

    local Original = UEB0303
    UEB0303 = Class(Original) {
        StartArmsMoving = function(self)
            for _, name in Names do Live(self, name) end
            Original.StartArmsMoving(self)
        end,

        StopArmsMoving = function(self)
            Parent.StopArmsMoving(self)
            for _, name in Names do
                local s = Live(self, name)
                if s then
                    s:SetGoal(0, 0, 0)
                    s:SetSpeed(40)
                end
            end
        end,
    }
    TypeClass = UEB0303
end
