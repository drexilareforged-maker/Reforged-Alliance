
-- [cmd] Reforged's enhancement task (ours, 2026-12-11; task AQ item 2, built from the plain-words description in
-- the clean-room notes sim-p1.md F-sim-010). Joined to the end of the original game's /lua/sim/tasks/EnhanceTask.lua
-- with the engine's script fixes, in the same chunk (it sees that file's ScriptTask, TASKSTATUS and AIRESULT). The
-- engine makes the task of a UNITCOMMAND_Script order by its TaskName from this module's global of that name, so the
-- class below, made from the game's, is the one every enhancement order runs. In a Vanilla game it does exactly what the
-- game's does. In a Reforged game, where the interface queues several enhancements in a row (/moho64ui/reforged/
-- enhance.lua: Shift, and the steps before the chosen one added by themselves):
--   - the start check: when the unit has stopped, the enhancement must exist, not be restricted (an operation's list),
--     and its slot must hold exactly its prerequisite (or be empty when it has none); otherwise the task ends at once
--     as failed: the unit's fail sound, nothing spent, and the next order runs (the game's own raised a script error
--     there and went on working anyway);
--   - started while the unit is paused, it draws no resources until unpaused (the game's switched the drain on and
--     only held the progress);
--   - the mass cost of the work is the enhancement's mass cost (the game's took its energy cost, which an assisting
--     engineer copies);
--   - finished on a paused unit, the unit is unpaused; finished, the work's progress is back to 0, so assisting units
--     and the interface see no old progress.
-- The progress itself is the game's (what the unit received this tick over the enhancement's build time at the unit's
-- build rate, with the events at 25, 50 and 75 %). Everything here depends only on the simulation's state.
do
    local EnhanceTaskBeforeReforged = EnhanceTask
    local Stopping, Enhancing = EnhanceTaskBeforeReforged.Stopping, EnhanceTaskBeforeReforged.Enhancing

    local function Vanilla()
        return (ScenarioInfo and ScenarioInfo.Options or {}).ReforgedMode == 'vanilla'
    end

    -- why the enhancement cannot start on the unit now, or nil
    function ReforgedEnhanceProblem(unit, id)
        local list = unit:GetBlueprint().Enhancements
        local e = type(id) == 'string' and list and list[id]
        if type(e) ~= 'table' then return 'no such enhancement' end
        local ok, restricted = pcall(function() return import('/lua/sim/simuistate.lua').ReforgedEnhancementRestriction() end)
        for _, r in (ok and type(restricted) == 'table' and restricted) or {} do
            if r == id then return 'restricted' end
        end
        local have = import('/lua/enhancementcommon.lua').GetEnhancements(unit:GetEntityId()) or {}
        local slot = e.Slot or ''
        if e.Prerequisite then
            if have[slot] ~= e.Prerequisite then return 'its prerequisite is not fitted' end
        elseif have[slot] then
            return 'its slot is taken'
        end
        return nil
    end

    EnhanceTask = Class(EnhanceTaskBeforeReforged) {
        Stopping = State(Stopping) {
            TaskTick = function(self)
                if Vanilla() then return Stopping.TaskTick(self) end
                local unit = self:GetUnit()
                if unit:IsMobile() and unit:IsMoving() then
                    unit:GetNavigator():AbortMove()
                    return TASKSTATUS.Wait
                end
                local id = self.CommandData.Enhancement
                local why = ReforgedEnhanceProblem(unit, id)
                if why then
                    -- (OnDestroy, the task not a success, plays the fail sound through OnWorkFail and gives the
                    --  command queue its next order)
                    self.ReforgedFailed = why
                    return TASKSTATUS.Done
                end
                unit:OnWorkBegin(id)
                local e = unit:GetBlueprint().Enhancements[id]
                unit.WorkItemBuildCostMass = e.BuildCostMass
                if unit:IsPaused() then unit:SetActiveConsumptionInactive() end
                ChangeState(self, self.Enhancing)
                return TASKSTATUS.Repeat
            end,
        },

        Enhancing = State(Enhancing) {
            TaskTick = function(self)
                if Vanilla() then return Enhancing.TaskTick(self) end
                local unit = self:GetUnit()
                if unit:IsPaused() then
                    return TASKSTATUS.Wait
                end
                local current = unit.WorkProgress or 0
                local obtained = unit:GetResourceConsumed()
                if obtained > 0 then
                    current = current + (1 / (unit.WorkItemBuildTime / unit:GetBuildRate())) * obtained * SecondsPerTick()
                    unit.WorkProgress = current
                end
                if (self.LastProgress < 0.25 and current >= 0.25) or (self.LastProgress < 0.50 and current >= 0.50)
                    or (self.LastProgress < 0.75 and current >= 0.75) then
                    unit:OnBuildProgress(self.LastProgress, current)
                end
                self.LastProgress = current
                unit:SetWorkProgress(current)
                if current < 1.0 then
                    return TASKSTATUS.Wait
                end
                unit:OnWorkEnd(self.CommandData.Enhancement)
                self.Success = true
                if unit:IsPaused() then unit:SetPaused(false) end
                unit.WorkProgress = 0
                unit:SetWorkProgress(0.0)
                return TASKSTATUS.Done
            end,
        },
    }
end

-- [loudai2] (2026-12-20) The LOUD AI's commander enhances while it fights, and may be destroyed in the middle of it: the
-- game's OnDestroy of the task then set the destroyed unit's state ("SetUnitState" on a destroyed unit: a script error in the
-- log). With the LOUD AI in the game (ScenarioInfo.LoudBrains) a task whose unit is gone ends as failed and touches nothing.
-- Every other game: the class above, as before.
do
    local EnhanceTaskBeforeLoud = EnhanceTask
    EnhanceTask = Class(EnhanceTaskBeforeLoud) {
        OnDestroy = function(self)
            if ScenarioInfo.LoudBrains then
                local unit = self:GetUnit()
                if not unit or unit:BeenDestroyed() then
                    self:SetAIResult(AIRESULT.Fail)
                    self.Success = nil
                    return
                end
            end
            return EnhanceTaskBeforeLoud.OnDestroy(self)
        end,
    }
end
