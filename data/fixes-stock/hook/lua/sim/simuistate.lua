
-- [cmd] (2026-12-11, task AQ item 2) The enhancements an operation has restricted (ScenarioFramework's
-- RestrictEnhancements keeps them in this file's local), for the start check of Reforged's enhancement task
-- (/lua/sim/tasks/EnhanceTask.lua's hook). Joined to the end of the original game's file; nothing else changes.
function ReforgedEnhancementRestriction()
    return enhanceRestriction
end
