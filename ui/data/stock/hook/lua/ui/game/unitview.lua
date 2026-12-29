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

-- [ui8cmd] (2026-12-19, the players' 15.12 point 6) The kills of an enemy's unit in the panel, with the Options' "Show Enemy Kills"
-- (/moho64ui/reforged/enemykills.lua; Reforged games only): on, the panel as the game draws it; off, an enemy's kills left out.
do
    local UpdateWindowBeforeKills = UpdateWindow
    function UpdateWindow(info)
        UpdateWindowBeforeKills(info)
        local ok, why = pcall(function() import('/moho64ui/reforged/enemykills.lua').Update(controls, info) end)
        if not ok then WARN("Reforged enemy kills: " .. tostring(why)) end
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

-- [looks3] (2026-12-19, PR-121, 123, 124, 125) The unit panel's picture wears the unit's word where Reforged's own units
-- share another unit's icon ("SUP", a preset's kind, "T3 AA"), and an HQ factory's name ends in "HQ"
-- (/moho64ui/reforged/iconbadge.lua; Reforged games only).
do
    local UpdateWindowBeforeBadge = UpdateWindow
    function UpdateWindow(info)
        UpdateWindowBeforeBadge(info)
        local ok, why = pcall(function()
            local B = import('/moho64ui/reforged/iconbadge.lua')
            local id = info and info.blueprintId
            B.Mark(controls.icon, controls.icon, id, 12)
            local suffix = B.DescriptionSuffix(id)
            if suffix ~= '' then controls.name:SetText(controls.name:GetText() .. suffix) end
        end)
        if not ok then WARN("Reforged icon badge: unit view: " .. tostring(why)) end
    end
end

-- [looks3] (2026-12-19, PR-128) A shield's strength in the health line of the unit panel, in a Reforged game
-- (/moho64ui/reforged/shieldinfo.lua): "400 / 400    Shield 3200 / 4000", the font made smaller as the line needs.
do
    local UpdateWindowBeforeShield = UpdateWindow
    function UpdateWindow(info)
        UpdateWindowBeforeShield(info)
        local ok, why = pcall(function()
            if not info or not info.blueprintId or import('/moho64ui/reforged/mode.lua').Vanilla() then return end
            local text = import('/moho64ui/reforged/shieldinfo.lua').Text(info, __blueprints[info.blueprintId])
            local size = 14
            if not text then
                if controls.healthFontReforged then controls.health:SetFont(UIUtil.bodyFont, 14) controls.healthFontReforged = nil end
                return
            end
            controls.healthFontReforged = true
            controls.health:SetFont(UIUtil.bodyFont, size)
            controls.health:SetText(text)
            while size > 8 and controls.health:GetStringAdvance(text) > controls.healthBar.Width() - 6 do
                size = size - 1
                controls.health:SetFont(UIUtil.bodyFont, size)
            end
        end)
        if not ok then WARN("Reforged shield strength: " .. tostring(why)) end
    end
end

-- (ours, 2026-12-26; TODO 113, a player: "the mass bar jumps although the fabricator shows as working") In a Reforged game mass
-- fabricators switch themselves off while energy is short; the panel of one that waits says so in its status line. The simulation's
-- half: the economy package's defaultunits.lua (Sync.ReforgedFabWaiting).
do
    local UpdateWindowBeforeFab = UpdateWindow
    function UpdateWindow(info)
        UpdateWindowBeforeFab(info)
        local ok, why = pcall(function()
            if not info or not info.userUnit or not info.entityId then return end
            local data = UnitData[info.entityId]
            if not data or not data.ReforgedFabWaiting then return end
            controls.actionIcon:SetTexture(UIUtil.UIFile('/game/unit_view_icons/idle.dds'))
            controls.actionText:SetFont(UIUtil.bodyFont, 10)
            controls.actionText:SetText(LOC('Low power'))
            controls.actionIcon:Show()
            controls.actionText:Show()
        end)
        if not ok then WARN("Reforged fabricator status: " .. tostring(why)) end
    end
end

-- (ours, 2026-12-29; TODO 127, a player: "T3 omni radar doesnt work", then "a few minutes later it started working") In a Reforged
-- game radar, sonar, omni, stealth and cloak go dark while energy is short and for their recharge after it; the panel of such a unit
-- says so where it would say Idle. The simulation's half: the intel package's Unit.lua (Sync.ReforgedIntelWaiting).
do
    local UpdateWindowBeforeIntel = UpdateWindow
    function UpdateWindow(info)
        UpdateWindowBeforeIntel(info)
        local ok, why = pcall(function()
            if not info or not info.userUnit or not info.entityId or info.focus or info.focusUpgrade then return end
            local data = UnitData[info.entityId]
            if not data or not data.ReforgedIntelWaiting or not info.userUnit:IsIdle() then return end
            controls.actionIcon:SetTexture(UIUtil.UIFile('/game/unit_view_icons/idle.dds'))
            controls.actionText:SetFont(UIUtil.bodyFont, 10)
            controls.actionText:SetText(LOC('Low power'))
            controls.actionIcon:Show()
            controls.actionText:Show()
        end)
        if not ok then WARN("Reforged intel status: " .. tostring(why)) end
    end
end

-- [enemystate] (ours, 2026-12-27, TODO 169) What an enemy's unit is doing (its upgrade's per cent, income, missiles, order) stays out
-- of the panel (/moho64ui/reforged/enemystate.lua; Reforged games only).
do
    local GetRolloverInfoBeforeTheirs = GetRolloverInfo
    function GetRolloverInfo()
        local info = GetRolloverInfoBeforeTheirs()
        if not info then return info end
        local ok, shown = pcall(function() return import('/moho64ui/reforged/enemystate.lua').Shown(info) end)
        if ok then return shown end
        WARN("Reforged unit panel: an enemy's unit: " .. tostring(shown))
        return info
    end

    local UpdateWindowBeforeTheirs = UpdateWindow
    function UpdateWindow(info)
        UpdateWindowBeforeTheirs(info)
        local ok, why = pcall(function() import('/moho64ui/reforged/enemystate.lua').Update(controls, info) end)
        if not ok then WARN("Reforged unit panel: an enemy's order: " .. tostring(why)) end
    end
end

-- (ours, 2026-12-29; TODO 250) The owner's name in the panel of another army's unit, as "Show Player Names" has it: with Allies Only an
-- enemy is "Player <n>" (/moho64ui/reforged/chat.lua ShownName; a Vanilla game has no such option).
do
    local UpdateWindowBeforeOwner = UpdateWindow
    function UpdateWindow(info)
        UpdateWindowBeforeOwner(info)
        local ok, why = pcall(function()
            if not info or not info.armyIndex or info.blueprintId == 'unknown' or import('/moho64ui/reforged/mode.lua').Vanilla() then return end
            local army = GetArmiesTable().armiesTable[info.armyIndex + 1]
            local owner = controls.statGroups[1].value
            if not army or owner:GetText() ~= army.nickname then return end  -- (its mass is there, or nothing)
            local shown = import('/moho64ui/reforged/chat.lua').ShownName(info.armyIndex + 1, army.nickname)
            if shown ~= army.nickname then owner:SetText(shown) end
        end)
        if not ok then WARN("Reforged unit panel: the owner's name: " .. tostring(why)) end
    end
end
