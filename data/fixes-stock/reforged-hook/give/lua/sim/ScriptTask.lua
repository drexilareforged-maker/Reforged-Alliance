-- [U5] (bugs1, 2026-12-11; built from the clean-room notes sim.md F-sim-101 and ui.md F-ui-152) A queued gift of units.
-- A Reforged hook (package "give"): the engine joins it to the end of /lua/sim/ScriptTask.lua only in a Reforged game;
-- a Vanilla game never reads this file.
-- The Diplomacy panel's Give Units with Shift held on Yes (/moho64ui/reforged/gift.lua) puts a script order
-- { TaskName = 'ReforgedGive', ReforgedGiveTo = army } at the end of each selected unit's queue. There is no
-- /lua/sim/tasks/ReforgedGive.lua, so the engine makes the order a task of this file's own class. When the unit reaches
-- it, the unit is handed to the give guard (/lua/SimCallbacks.lua ReforgedQueuedGift: a tick later, together with every
-- unit of the same giver and receiver that reached its order in the same tick, through the same checks as a gift made
-- at once); the order ends a tick after that, whatever came of it (a refused gift leaves the unit with its giver).
-- The sender's check is the engine's own: a player can give an order only to units of an army it may command. Every
-- other script order is the game's own.
do
    local TaskTickBeforeGift = ScriptTask.TaskTick
    ScriptTask.TaskTick = function(self)
        local data = self.CommandData
        if type(data) ~= 'table' or data.TaskName ~= 'ReforgedGive' then return TaskTickBeforeGift(self) end
        if self.ReforgedCollected then return TASKSTATUS.Done end
        self.ReforgedCollected = true
        import('/lua/SimCallbacks.lua').ReforgedQueuedGift(self:GetUnit(), data.ReforgedGiveTo)
        return TASKSTATUS.Wait + 1
    end
end
