-- [supcom-fork] (2026-12-11, builder fact) HQ and support factories (Reforged mode: /moho64ui/reforged/factories_ui.lua).
-- This file is a hook: the program reads it after the game's /lua/ui/game/unitview.lua, in the same chunk. A support
-- factory of the player's that lacks the HQ its tech's units need says so after its name ("needs a Tech 2 Land HQ").
do
    local UpdateWindowBeforeHQ = UpdateWindow
    function UpdateWindow(info)
        UpdateWindowBeforeHQ(info)
        local ok, why = pcall(function()
            local bp = info and info.blueprintId and __blueprints[info.blueprintId]
            if not (bp and bp.ReforgedFactory and bp.ReforgedFactory.kind == 'support' and info.userUnit) then return end
            local missing = import('/moho64ui/reforged/factories_ui.lua').MissingHQ(info.userUnit)
            if not missing then return end
            controls.name:SetText(controls.name:GetText() .. ' - ' .. missing)
            if controls.name:GetStringAdvance(controls.name:GetText()) > controls.name.Width() then
                LayoutHelpers.AtTopIn(controls.name, controls.bg, 14)
                controls.name:SetFont(UIUtil.bodyFont, 10)
            end
        end)
        if not ok then WARN("Reforged factories: unit view: " .. tostring(why)) end
    end
end

-- [ui3] (2026-12-11, Q3-ui3, F-ui-071) The veterancy bar under the panel and the stars of the unit's level, in a Reforged
-- game (/moho64ui/reforged/vetbar.lua, told by the simulation's Sync.ReforgedVet: only the player's own units and their
-- allies').
do
    local UpdateWindowBeforeVet = UpdateWindow
    function UpdateWindow(info)
        UpdateWindowBeforeVet(info)
        local ok, why = pcall(function()
            local bp = info and info.blueprintId and __blueprints[info.blueprintId]
            import('/moho64ui/reforged/vetbar.lua').Update(controls, bp and info, bp)
        end)
        if not ok then WARN("Reforged veterancy bar: " .. tostring(why)) end
    end
end

-- [Q3-ui2] (2026-12-12, players' report PR-05) No range ring for a radar blip that is not identified: GetRolloverInfo, as
-- this module sees it, is told to /moho64ui/reforged/ringguard.lua each time the panel asks (both game modes). This
-- block comes before the single unit one below, so that it sees what the mouse is over, not the selected unit.
do
    local GetRolloverInfoBeforeRings = GetRolloverInfo
    function GetRolloverInfo()
        local info = GetRolloverInfoBeforeRings()
        pcall(function() import('/moho64ui/reforged/ringguard.lua').Update(info) end)
        return info
    end
end

-- [ui3] (2026-12-11, Q3-ui3, F-ui-072) The panel for the one unit selected, and the work bar (/moho64ui/reforged/singleinfo.lua; the
-- Options' Single Unit Selected Info, Reforged games only): GetRolloverInfo, as this module sees it, answers with the
-- selected unit when the mouse is over none.
do
    local GetRolloverInfoBeforeSingle = GetRolloverInfo
    function GetRolloverInfo()
        local info = GetRolloverInfoBeforeSingle()
        if info then return info end
        local ok, single = pcall(function() return import('/moho64ui/reforged/singleinfo.lua').Info() end)
        if ok then return single end
        return nil
    end

    local UpdateWindowBeforeSingle = UpdateWindow
    function UpdateWindow(info)
        UpdateWindowBeforeSingle(info)
        local ok, why = pcall(function() import('/moho64ui/reforged/singleinfo.lua').Update(controls, info) end)
        if not ok then WARN("Reforged single unit info: " .. tostring(why)) end
    end
end

-- [ui3] (2026-12-12, Q3-ui3, F-ui-073) The queue of the factory under the mouse, drawn over the unit panel
-- (/moho64ui/reforged/factoryqueue.lua; the Options' Show Factory Queue On Hover, Reforged games only).
do
    local UpdateWindowBeforeQueue = UpdateWindow
    function UpdateWindow(info)
        UpdateWindowBeforeQueue(info)
        local ok, why = pcall(function() import('/moho64ui/reforged/factoryqueue.lua').Update(controls, info) end)
        if not ok then WARN("Reforged factory queue: " .. tostring(why)) end
    end
end
