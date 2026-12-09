-- [supcom-fork] Reclaim labels (ours, 2026-12-01): a prop partly reclaimed tells the interface what it holds now, when
-- the reclaimer stops (the engine moves a prop's fraction as it is reclaimed and calls no script of the prop's; the
-- reclaimer's OnStopReclaim comes with the prop as its target). Joined to the end of /lua/sim/Unit.lua with the engine's
-- script fixes. Unit becomes a class of its own made from the game's, as /lua/sim/Prop.lua's hook explains: only so
-- do the unit classes made from this module's Unit afterwards (defaultunits.lua and the rest) have it. The rest is
-- /lua/sim/Prop.lua's hook.
do
    local UnitBeforeLabels = Unit
    Unit = Class(UnitBeforeLabels) {
        OnStopReclaim = function(self, target)
            if target and IsProp(target) and not target:BeenDestroyed() then
                local note = import('/lua/sim/Prop.lua').ReforgedNoteReclaim
                if note then note(target) end
            end
            return UnitBeforeLabels.OnStopReclaim(self, target)
        end,
    }
end

-- [supcom-fork] Notify (ours, 2026-12-01; the QoL list's "Notify": allies see a message when a commander's upgrade
-- starts or ends). A commander's enhancement work tells the interface: Sync.ReforgedNotify, a list of { army, unit (its
-- blueprint), work (the enhancement's name), what = 'start' | 'done' | 'stopped' }. The interface shows it to the
-- army's allies and to observers (our hook of /lua/UserSync.lua, /moho64ui/reforged/hud.lua), as the player's
-- Options allow. Nothing of the simulation changes. A class of its own made from the game's Unit, as the reclaim
-- labels' above.
do
    local UnitBeforeNotify = Unit

    local function Note(self, work, what)
        if type(work) ~= 'string' or not EntityCategoryContains(categories.COMMAND, self) then return end
        local bp = self:GetBlueprint()
        if not (bp.Enhancements and bp.Enhancements[work]) or string.find(work, 'Remove$') then return end
        if not Sync.ReforgedNotify then Sync.ReforgedNotify = {} end
        table.insert(Sync.ReforgedNotify, { army = self:GetArmy(), unit = bp.BlueprintId, work = work, what = what })
    end

    Unit = Class(UnitBeforeNotify) {
        OnWorkBegin = function(self, work)
            local result = UnitBeforeNotify.OnWorkBegin(self, work)
            Note(self, work, 'start')
            return result
        end,
        OnWorkEnd = function(self, work)
            local result = UnitBeforeNotify.OnWorkEnd(self, work)
            Note(self, work, 'done')
            return result
        end,
        OnWorkFail = function(self, work)
            local result = UnitBeforeNotify.OnWorkFail(self, work)
            Note(self, work, 'stopped')
            return result
        end,
    }
end

-- [r17-2a] (round 17 step 2a, item 2) The game's own fault, which bites the
-- Reforged AI: ConstructionUnit.OnUnpaused (defaultunits.lua 1580-1583) starts the build effects again on
-- self:GetUnitBeingBuilt() whatever became of that unit. An engineer paused on a structure that is destroyed meanwhile
-- (an unfinished structure nobody works on decays away) and then unpaused forks CreateBuildEffects on the destroyed
-- unit, and the Cybran build bots' IssueGuard (effectutilities.lua 445, "Invalid target set in IssueGuard") and the UEF
-- beams (effectutilities.lua 165, "Game object has been destroyed") raise. The Reforged AI's stall manager
-- (eco/stall.lua) pauses engineers and lets them go when their build is lost, so its Cybran and UEF games had them: 17
-- of the 29 script errors of the matrix r17-perf. Now no build effects start on a unit already destroyed (or none);
-- nothing else changes.
do
    local UnitBeforeEffects = Unit
    Unit = Class(UnitBeforeEffects) {
        StartBuildingEffects = function(self, unitBeingBuilt, order)
            if not unitBeingBuilt or unitBeingBuilt:BeenDestroyed() then return end
            return UnitBeforeEffects.StartBuildingEffects(self, unitBeingBuilt, order)
        end,
    }
end
