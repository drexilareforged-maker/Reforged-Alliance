-- [supcom-fork] (2026-12-12, builder fact) A Cybran build drone does not capture or reclaim (the clean-room notes
-- F-sim-312). A Reforged hook (package "buildbots"), joined to the end of the game's own
-- /units/URA0001/URA0001_script.lua in a Reforged game only: a drone that starts capturing or reclaiming has its
-- orders cleared, out of the engine's callback.
do
    local Before = URA0001
    local function Stop(self)
        ForkThread(function()
            if not self.Dead and not self:BeenDestroyed() then IssueClearCommands({ self }) end
        end)
    end
    URA0001 = Class(Before) {
        OnStartCapture = function(self, target)
            local r = Before.OnStartCapture(self, target)
            Stop(self)
            return r
        end,
        OnStartReclaim = function(self, target)
            local r = Before.OnStartReclaim(self, target)
            Stop(self)
            return r
        end,
    }
    TypeClass = URA0001
end
