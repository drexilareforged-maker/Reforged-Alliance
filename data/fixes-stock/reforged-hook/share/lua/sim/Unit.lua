-- [U3] (bugs1, 2026-12-11; F-sim-406) Reforged's share hook of /lua/sim/Unit.lua, Reforged games only: each army's
-- brain keeps which army last killed one of its units (ReforgedLastKiller = { army, tick }), for Share on defeat's
-- 'traitors' in a game won otherwise than by the commanders (our fixes' aibrain.lua, part 3; a commander's killer is
-- our commanders hook's ReforgedKilledBy). A unit destroyed by its own army, or by nothing, changes nothing. Only the
-- simulation's state: every player's game the same.
do
    local Before = Unit
    Unit = Class(Before) {
        OnKilled = function(self, instigator, type, overkillRatio)
            local victim = self:GetArmy()
            local killer = instigator and instigator.GetArmy and instigator:GetArmy()
            if killer and killer ~= victim then
                local brain = self:GetAIBrain()
                local last = brain and brain.ReforgedLastKiller
                if last then
                    last.army, last.tick = killer, GetGameTick()  -- (one table a brain, kept: no garbage a kill)
                elseif brain then
                    brain.ReforgedLastKiller = { army = killer, tick = GetGameTick() }
                end
            end
            return Before.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
end
