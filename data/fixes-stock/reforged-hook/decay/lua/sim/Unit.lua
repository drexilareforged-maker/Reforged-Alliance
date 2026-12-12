-- [supcom-fork] (2026-12-11, builder fact) Unfinished light defences decay quickly (the clean-room notes F-sim-308). A
-- Reforged hook (package "decay": joined to the end of /lua/sim/Unit.lua only in a Reforged game, after the packages
-- before it in name order). Unit becomes a class of its own made from the one it finds.
--   * A unit whose blueprint has Reforged.QuickDecay (rules/57-quick-decay.lua: the tech 1 point defences, anti-air
--     turrets and torpedo launchers) that stands unfinished below 15 / BuildTime done (one second of 15 build power),
--     with no build going on, loses 0.1 / 20 x (15 / BuildTime) of its max health each tick, on top of whatever the
--     engine does; at none left it dies. "No build going on": its fraction done did not grow since the tick before.
--   * When the build goes on again, the health this decay took is given back.
--   * Above the threshold it is left to the engine.
do
    local Before = Unit

    local function Gone(u) return u.Dead or u:BeenDestroyed() end

    local function QuickDecay(self)
        local time = self:GetBlueprint().Economy.BuildTime or 0
        if time <= 0 then return end
        local limit = 15 / time
        local step = 0.1 / 20 * limit
        local last = self:GetFractionComplete()
        local lost = 0
        while true do
            WaitTicks(1)
            if Gone(self) or not self:IsBeingBuilt() then return end
            local f = self:GetFractionComplete()
            if f > last then
                if lost > 0 then
                    self:AdjustHealth(self, lost)
                    lost = 0
                end
            elseif f < limit then
                local d = step * self:GetMaxHealth()
                if self:GetHealth() <= d then
                    self:Kill(nil, 'Normal', 0)
                    return
                end
                self:AdjustHealth(self, -d)
                lost = lost + d
            end
            last = f
        end
    end

    Unit = Class(Before) {
        OnStartBeingBuilt = function(self, builder, layer)
            local r = Before.OnStartBeingBuilt(self, builder, layer)
            local own = self:GetBlueprint().Reforged
            if own and own.QuickDecay and not self.ReforgedDecay then
                self.ReforgedDecay = self:ForkThread(QuickDecay)
            end
            return r
        end,
    }
end
