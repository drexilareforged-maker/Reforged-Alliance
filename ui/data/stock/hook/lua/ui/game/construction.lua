-- [supcom-fork] Commander upgrades on one bar (ours, 2026-12-01; the QoL list's "Commander upgrades on one bar"). This
-- file is a hook: the program reads it after the game's /lua/ui/game/construction.lua, which stays as it is, in the
-- same chunk (so it sees that file's sortedOptions). The game shows a commander's upgrades one slot at a time, each
-- slot a tab of its own (Back, the left arm, the right arm). With the Options' "Commander Upgrades on One Bar" on, the
-- upgrades of every slot show together, whichever of the slot tabs is chosen: the left arm's, then the back's, then
-- the right arm's, each line of upgrades as the game lays it out (one leading to the next).
-- (2026-12-09, fix 39: a long-time player's report, "the ACU upgrade menu is broken: all upgrades are now located in
-- one place". It was this, on for everyone since 2026-12-01 (ui-36). Now off unless the player turns it on, so each slot
-- tab lists only its own slot's upgrades, as in the original game. Under a key of its own, reforged_upgrades_all_slots,
-- default Off: the old key's On (reforged_upgrades_one_bar) is in every player's profile already, since the options'
-- first reading stores each default there (the original's optionsLogic.GetCurrent), so a new default on the old key
-- would have changed nobody's panel.)
do
    local Slots = { 'LCH', 'Back', 'RCH' }

    local function On()
        local v = import('/lua/user/prefs.lua').GetOption('reforged_upgrades_all_slots')
        return v == 1 or v == true
    end

    local FormatDataBeforeOneBar = FormatData
    function FormatData(unitData, type)
        if (type == 'LCH' or type == 'Back' or type == 'RCH') and On() and not import('/moho64ui/reforged/mode.lua').Vanilla() then  -- (not in a Vanilla game)
            local all = {}
            for _, slot in Slots do
                for _, e in sortedOptions[slot] or {} do table.insert(all, e) end
            end
            if all[1] then unitData = all end
        end
        return FormatDataBeforeOneBar(unitData, type)
    end
end

-- (for the tests) a slot tab's upgrades: how many the slot holds (not counting the removals, which never show), and how
-- many show on its bar now
function ReforgedOneBar(slot)
    local own = 0
    for _, e in sortedOptions[slot] or {} do
        if not string.find(e.ID or '', 'Remove') then own = own + 1 end
    end
    local shown = 0
    for _, item in FormatData(sortedOptions[slot] or {}, slot) or {} do
        if item.type == 'enhancement' then shown = shown + 1 end
    end
    return own, shown
end

-- [supcom-fork] Keys on the build icons (ours, 2026-12-02; the QoL list's "Hotkey labels" for building): each build icon
-- shows its hotbuild family's key (/moho64ui/reforged/hotbuild.lua) in its top right corner, as the order buttons show
-- theirs; the Options' "Hotkey Labels" turns both off. The game's Build Mode letters (B) keep the icon's own count.
do
    local function On()
        local v = import('/lua/user/prefs.lua').GetOption('reforged_hotkey_labels')
        return v == nil or v == 1 or v == true
    end

    local function Label(control, text)
        if not control.ReforgedKey then
            if not text then return end
            local t = UIUtil.CreateText(control.Icon, '', 10, UIUtil.bodyFont)
            t:SetColor('ffb8e0ff')
            t:SetDropShadow(true)
            t:DisableHitTest()
            LayoutHelpers.AtTopIn(t, control, 3)
            LayoutHelpers.AtRightIn(t, control, 4)
            t.Depth:Set(function() return control.Icon.Depth() + 2 end)
            control.ReforgedKey = t
        end
        control.ReforgedKey:SetText(text or '')
    end

    local CommonLogicBeforeKeys = CommonLogic
    function CommonLogic()
        CommonLogicBeforeKeys()
        local SetBefore = controls.choices and controls.choices.SetControlToType
        if not SetBefore or import('/moho64ui/reforged/mode.lua').Vanilla() then return end
        controls.choices.SetControlToType = function(control, type)
            SetBefore(control, type)
            local ok, why = pcall(function()
                local text = nil
                if type == 'item' and On() and control.Data and control.Data.id then
                    text = import('/moho64ui/reforged/hotbuild.lua').KeyFor(control.Data.id)
                end
                Label(control, text)
            end)
            if not ok then WARN("Reforged build icon keys: " .. tostring(why)) end
        end
    end

    -- (2026-12-09) the engine's key map made for this game when its interface is made: a Vanilla game gets the game's
    -- own keys (none of the hotkey presets' or the player's hotbuild keys), a Reforged game the preset's
    -- (/moho64ui/reforged/hotkeys.lua; the key map is otherwise made once, at the program's start)
    local SetupConstructionControlBeforeKeys = SetupConstructionControl
    function SetupConstructionControl(parent, inMFDControl, inOrdersControl)
        local group = SetupConstructionControlBeforeKeys(parent, inMFDControl, inOrdersControl)
        local ok, why = pcall(function() import('/moho64ui/reforged/hotkeys.lua').Changed() end)
        if not ok then WARN("Reforged hotkeys: this game's keys: " .. tostring(why)) end
        return group
    end

    -- (for the tests) the keys the build icons show now: { [blueprint] = text }
    function ReforgedBuildKeys()
        local out = {}
        for _, item in (controls.choices and controls.choices.Items) or {} do
            if item.ReforgedKey and item.Data and item.Data.id and item.ReforgedKey:GetText() ~= '' then
                out[item.Data.id] = item.ReforgedKey:GetText()
            end
        end
        return out
    end
end

-- [supcom-fork] Orders for a factory's queued units (ours, 2026-12-03; requested: a factory's queued item
-- can be selected and given orders of its own, different from the factory's). Alt and a left
-- click on an item of the build queue chooses it (/moho64ui/reforged/queueorders.lua): its units get the orders given
-- next instead of the factory's. A click without Alt does what the game's does (left adds to the item, right takes
-- away). The queue is the panel's own (currentCommandQueue, a local of the game's file, which this hook sees).
do
    local OnClickHandlerBeforeQueueOrders = OnClickHandler
    function OnClickHandler(button, modifiers)
        local item = button and button.Data
        if item and item.type == 'queuestack' and modifiers and modifiers.Alt and (modifiers.Left or modifiers.Right) and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            local ok, why = pcall(function()
                local sel = sortedOptions and sortedOptions.selection
                local factory = sel and table.getn(sel) == 1 and sel[1]
                if factory and EntityCategoryContains(categories.FACTORY, factory) then
                    PlaySound(Sound({ Cue = "UI_MFD_Click", Bank = "Interface" }))
                    local Q = import('/moho64ui/reforged/queueorders.lua')
                    if modifiers.Right then
                        -- (Alt and a right click: one more of it at the queue's end, an entry of its own)
                        Q.Append(factory, item.id)
                    else
                        Q.Choose(factory, currentCommandQueue, item.position, item.reforgedOffset, item.reforgedCount, item.id)
                    end
                end
            end)
            if not ok then WARN("Reforged queue orders: " .. tostring(why)) end
            return
        end
        return OnClickHandlerBeforeQueueOrders(button, modifiers)
    end
end

-- (for the tests) the screen middle of the build queue's item at a place in the queue, while it shows
function ReforgedQueueItemAt(position)
    local grid = controls and controls.secondaryChoices
    if not grid or not grid.Items then return nil end
    for _, c in grid.Items do
        if c.Data and c.Data.type == 'queuestack' and c.Data.position == position and not c:IsHidden() then
            return c.Left() + c.Width() / 2, c.Top() + c.Height() / 2
        end
    end
    return nil
end

-- [supcom-fork] (2026-12-03) the build queue with the entries Alt and a right click keeps apart
-- (/moho64ui/reforged/queueorders.lua Entries): while one of a single selected factory's entries is kept apart, the
-- panel shows the queue by its orders, otherwise exactly as the game's own; each entry keeps the engine's place for the
-- game's own clicks (more on the right, less on the left of it) and its own offset for Alt and a left click.
do
    local SetSecondaryDisplayBeforeQueue = SetSecondaryDisplay
    function SetSecondaryDisplay(type)
        if type == 'buildQueue' and GetQueueOrders and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            local done = false
            local ok, why = pcall(function()
                local sel = sortedOptions and sortedOptions.selection
                local f = sel and table.getn(sel) == 1 and sel[1]
                if not f or IsDestroyed(f) then return end
                local entries = import('/moho64ui/reforged/queueorders.lua').Entries(f)
                if not entries.split then return end
                local data = {}
                for i = 1, table.getn(entries) do
                    local e = entries[i]
                    table.insert(data, { type = 'queuestack', id = e.id, count = e.count, position = e.position, reforgedOffset = e.offset, reforgedCount = e.count })
                end
                if table.getn(data) > 0 then
                    controls.secondaryProgress:SetNeedsFrameUpdate(true)
                else
                    controls.secondaryProgress:SetNeedsFrameUpdate(false)
                    controls.secondaryProgress:SetAlpha(0, true)
                end
                controls.secondaryChoices:Refresh(data)
                done = true
            end)
            if not ok then WARN("Reforged queue entries: " .. tostring(why)) end
            if done then return end
        end
        return SetSecondaryDisplayBeforeQueue(type)
    end

    -- (queueorders.lua, once a mark is set) the queue shown again
    function ReforgedQueueRefresh()
        if controls and controls.selectionTab and not controls.selectionTab:IsChecked() then SetSecondaryDisplay('buildQueue') end
    end

    -- (for the tests) the queue's entries as the panel shows them: "count x id" each
    function ReforgedQueueShown()
        local out = {}
        for _, c in (controls and controls.secondaryChoices and controls.secondaryChoices.Items or {}) do
            if c.Data and c.Data.type == 'queuestack' and not c:IsHidden() then table.insert(out, { p = c.Data.reforgedOffset or 0, s = (c.Data.count or 1) .. 'x' .. c.Data.id }) end
        end
        table.sort(out, function(a, b) return a.p < b.p end)
        local s = {}
        for _, e in out do table.insert(s, e.s) end
        return table.concat(s, ' ')
    end
end

-- (for the tests) the screen middle of the k-th entry of the build queue as the panel shows it, first to last
function ReforgedQueueEntryAt(k)
    local list = {}
    for _, c in (controls and controls.secondaryChoices and controls.secondaryChoices.Items or {}) do
        if c.Data and c.Data.type == 'queuestack' and not c:IsHidden() then
            table.insert(list, { c = c, key = c.Data.reforgedOffset or (c.Data.position * 100000) })
        end
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    local e = list[k]
    if not e then return nil end
    return e.c.Left() + e.c.Width() / 2, e.c.Top() + e.c.Height() / 2
end

-- [cmd] Queued upgrades (2026-12-11, task AQ item 2): in a Reforged game a click on an upgrade in the upgrade tab goes
-- to /moho64ui/reforged/enhance.lua (Shift queues it behind the unit's orders, the steps before it come by themselves,
-- each unit of the selection its own list); the tab shows a line's later steps as choosable, an upgrade a queued one
-- rules out as not, and each queued upgrade's place in the queue on its icon. A Vanilla game keeps the game's own.
do
    local function Reforged() return not import('/moho64ui/reforged/mode.lua').Vanilla() end

    -- the upgrade tab shown again (its slot tab as chosen), once orders are given
    function ReforgedEnhanceRefresh()
        if not (controls and controls.choices and controls.enhancementTab and controls.enhancementTab:IsChecked()) then return end
        if not activeTab or not activeTab.ID or not sortedOptions[activeTab.ID] then return end
        controls.choices:Refresh(FormatData(sortedOptions[activeTab.ID], nestedTabKey[activeTab.ID] or activeTab.ID))
    end

    local OnClickHandlerBeforeEnhance = OnClickHandler
    function OnClickHandler(button, modifiers)
        local item = button and button.Data
        if item and item.type == 'enhancement' and Reforged() then
            local taken = false
            local ok, why = pcall(function()
                PlaySound(Sound({ Cue = "UI_MFD_Click", Bank = "Interface" }))
                taken = import('/moho64ui/reforged/enhance.lua').Click(item, modifiers, sortedOptions.selection, function()
                    local ok2, why2 = pcall(ReforgedEnhanceRefresh)
                    if not ok2 then WARN("Reforged upgrades: the tab: " .. tostring(why2)) end
                end)
            end)
            if not ok then WARN("Reforged upgrades: " .. tostring(why)) end
            if taken then return end
        end
        return OnClickHandlerBeforeEnhance(button, modifiers)
    end

    local FormatDataBeforeEnhance = FormatData
    function FormatData(unitData, type)
        local items = FormatDataBeforeEnhance(unitData, type)
        if Reforged() and items and sortedOptions and sortedOptions.selection and sortedOptions.selection[1] then
            local any = false
            for _, item in items do
                if item.type == 'enhancement' then any = true break end
            end
            if any then
                local ok, why = pcall(function() import('/moho64ui/reforged/enhance.lua').Adjust(items, sortedOptions.selection[1], sortedOptions.selection) end)
                if not ok then WARN("Reforged upgrades: the tab's items: " .. tostring(why)) end
            end
        end
        return items
    end

    -- the queued upgrade's place in the queue, at the icon's bottom left
    local CommonLogicBeforeEnhance = CommonLogic
    function CommonLogic()
        CommonLogicBeforeEnhance()
        local SetBefore = controls.choices and controls.choices.SetControlToType
        if not SetBefore or not Reforged() then return end
        controls.choices.SetControlToType = function(control, type)
            SetBefore(control, type)
            local ok, why = pcall(function()
                local text = (type == 'enhancement' and control.Data and control.Data.ReforgedQueued) and tostring(control.Data.ReforgedQueued) or ''
                if not control.ReforgedQueuedText then
                    if text == '' then return end
                    local t = UIUtil.CreateText(control.Icon, '', 12, UIUtil.bodyFont)
                    t:SetColor('ffffd060')
                    t:SetDropShadow(true)
                    t:DisableHitTest()
                    LayoutHelpers.AtBottomIn(t, control, 4)
                    LayoutHelpers.AtLeftIn(t, control, 5)
                    t.Depth:Set(function() return control.Icon.Depth() + 2 end)
                    control.ReforgedQueuedText = t
                end
                control.ReforgedQueuedText:SetText(text)
            end)
            if not ok then WARN("Reforged upgrades: the queue mark: " .. tostring(why)) end
        end
    end
end

-- [cmd] (2026-12-11, task AQ item 2) The build-queue strip with the queued upgrades: with one unit selected that has
-- upgrades queued from our upgrade tab, the strip under the build menu shows them among its build orders in their
-- real order, each with its upgrade's icon (the one under way under the strip's progress bar, as a build is), from
-- /moho64ui/reforged/enhance.lua Strip; shown again when the unit's orders change. Other units keep the game's strip.
do
    local function Reforged() return not import('/moho64ui/reforged/mode.lua').Vanilla() end
    local shown = nil

    local function Orders(u)
        local s = {}
        for _, c in u:GetCommandQueue() or {} do table.insert(s, tostring(c.ID)) end
        return table.concat(s, ',')
    end

    -- (for the tests) the strip's items as last shown with our upgrades in it, or false
    ReforgedStripData = false

    local SetSecondaryDisplayBeforeStrip = SetSecondaryDisplay
    function SetSecondaryDisplay(type)
        shown = nil
        ReforgedStripData = false
        if type == 'buildQueue' and Reforged() then
            local done = false
            local ok, why = pcall(function()
                local sel = sortedOptions and sortedOptions.selection
                local u = sel and table.getn(sel) == 1 and sel[1]
                if not u or u:IsDead() then return end
                local data = import('/moho64ui/reforged/enhance.lua').Strip(u, currentCommandQueue or {})
                if not data or not data[1] then return end
                controls.secondaryProgress:SetNeedsFrameUpdate(true)
                controls.secondaryChoices:Refresh(data)
                shown = Orders(u)
                ReforgedStripData = data
                done = true
            end)
            if not ok then WARN("Reforged upgrades: the queue strip: " .. tostring(why)) end
            if done then return end
        end
        return SetSecondaryDisplayBeforeStrip(type)
    end

    -- the strip again once upgrades are ordered from the tab
    local ReforgedEnhanceRefreshBeforeStrip = ReforgedEnhanceRefresh
    function ReforgedEnhanceRefresh()
        ReforgedEnhanceRefreshBeforeStrip()
        if controls and controls.selectionTab and not controls.selectionTab:IsChecked() then SetSecondaryDisplay('buildQueue') end
    end

    -- (TODO 256) a right click on a queued upgrade takes it out of the queue, as it takes a queued building out
    local OnClickHandlerBeforeStrip = OnClickHandler
    function OnClickHandler(button, modifiers)
        local item = button and button.Data
        if item and item.type == 'reforgedenh' and Reforged() then
            if not modifiers.Right then return end
            local ok, why = pcall(function()
                PlaySound(Sound({ Cue = "UI_MFD_Click", Bank = "Interface" }))
                if import('/moho64ui/reforged/enhance.lua').Cancel(sortedOptions.selection[1], item.cmd) then ReforgedEnhanceRefresh() end
            end)
            if not ok then WARN("Reforged upgrades: taking one back: " .. tostring(why)) end
            return
        end
        return OnClickHandlerBeforeStrip(button, modifiers)
    end

    -- the upgrade's own details on the mouse over it
    local OnRolloverHandlerBeforeStrip = OnRolloverHandler
    function OnRolloverHandler(button, state)
        local item = button and button.Data
        if item and item.type == 'reforgedenh' and state == 'enter' then
            local ok, why = pcall(function()
                button.Glow:SetNeedsFrameUpdate(true)
                UnitViewDetail.ShowEnhancement(item.enhTable, item.unitID, item.icon, GetEnhancementPrefix(item.unitID, item.icon), sortedOptions.selection[1], true)
            end)
            if not ok then WARN("Reforged upgrades: the queue strip's details: " .. tostring(why)) end
            return
        end
        return OnRolloverHandlerBeforeStrip(button, state)
    end

    local CommonLogicBeforeStrip = CommonLogic
    function CommonLogic()
        CommonLogicBeforeStrip()
        if not Reforged() or not controls.secondaryChoices or not controls.secondaryProgress then return end
        -- our items in the strip: the upgrade's button picture, its name as the tooltip
        local SetBefore = controls.secondaryChoices.SetControlToType
        controls.secondaryChoices.SetControlToType = function(control, type)
            if type ~= 'reforgedenh' then return SetBefore(control, type) end
            local ok, why = pcall(function()
                local d = control.Data
                control.Icon:SetSolidColor('00000000')
                control:SetNewTextures(GetEnhancementTextures(d.unitID, d.icon))
                local _, _, _, _, sel = GetEnhancementTextures(d.unitID, d.icon)
                control:SetUpAltButtons(sel, sel, sel, sel)
                control.tooltipID = LOC(d.enhTable.Name) or 'no description'
                control.mAltToggledFlag = false
                control.Height:Set(48)
                control.Width:Set(48)
                control.Icon.Height:Set(48)
                control.Icon.Width:Set(48)
                control.Count:SetText('')
                control.StratIcon:SetSolidColor('00000000')
                control.BuildKey = nil
                control:Enable()
            end)
            if not ok then WARN("Reforged upgrades: the queue strip's item: " .. tostring(why)) end
        end
        -- shown again when the unit's orders change (an upgrade done, stopped or added), checked four times a second
        local OnFrameBefore = controls.secondaryProgress.OnFrame
        local since = 0
        controls.secondaryProgress.OnFrame = function(self, delta)
            if OnFrameBefore then OnFrameBefore(self, delta) end
            if not shown then return end
            since = since + (delta or 0)
            if since < 0.25 then return end
            since = 0
            local ok, why = pcall(function()
                local sel = sortedOptions and sortedOptions.selection
                local u = sel and table.getn(sel) == 1 and sel[1]
                if u and not u:IsDead() and Orders(u) == shown then return end
                if controls.selectionTab and controls.selectionTab:IsChecked() then return end
                SetSecondaryDisplay('buildQueue')
            end)
            if not ok then WARN("Reforged upgrades: the queue strip again: " .. tostring(why)) end
        end
    end
end

-- [cmd] (2026-12-11, task AQ item 4) The build-menu button under the mouse, for the context templates' key
-- (/moho64ui/reforged/contexttemplates.lua: the structure of the button under the mouse is what its list is for).
do
    local OnRolloverHandlerBeforeTemplates = OnRolloverHandler
    function OnRolloverHandler(button, state)
        local item = button and button.Data
        pcall(function()
            local T = import('/moho64ui/reforged/contexttemplates.lua')
            if state == 'enter' and item and item.type == 'item' then T.Hover(item.id) else T.Hover(nil) end
        end)
        return OnRolloverHandlerBeforeTemplates(button, state)
    end
end

-- [supcom-fork] (2026-12-11, builder fact) HQ and support factories (Reforged mode: /moho64ui/reforged/factories_ui.lua):
-- an HQ factory's build icon says "HQ" in its bottom left corner (a support factory wears its HQ's picture).
-- [looks3] (2026-12-19, PR-121, 123, 124, 125) The same for every icon of Reforged's own units that shows another
-- unit's picture (/moho64ui/reforged/iconbadge.lua): "SUP" on a support factory, the preset's kind on a support
-- commander preset, "T3 AA" on the new tier 3 anti-air units and their egg; in the build grid, the queue under it
-- and the selection list. An HQ's tooltip says "HQ" after the game's words ("Land Factory HQ").
do
    local Hooked = {}
    local function Badges(grid)
        local SetBefore = grid and grid.SetControlToType
        if not SetBefore or Hooked[SetBefore] then return end
        local Hook
        Hook = function(control, kind)
            SetBefore(control, kind)
            if kind == 'item' or kind == 'unitstack' or kind == 'queuestack' or kind == 'attachedunit' then
                local id = control.Data and control.Data.id
                local ok, why = pcall(function()
                    local B = import('/moho64ui/reforged/iconbadge.lua')
                    B.Mark(control, control.Icon, id, 10)
                    local suffix = B.DescriptionSuffix(id)
                    if suffix ~= '' and type(control.tooltipID) == 'string' then control.tooltipID = control.tooltipID .. suffix end
                end)
                if not ok then WARN("Reforged icon badge: build icon: " .. tostring(why)) end
            end
        end
        Hooked[Hook] = true
        grid.SetControlToType = Hook
    end
    local CommonLogicBeforeBadges = CommonLogic
    function CommonLogic()
        CommonLogicBeforeBadges()
        Badges(controls.choices)
        Badges(controls.secondaryChoices)
    end
end

-- [Q3-ui2] (2026-12-11) Factory queue templates (ui.md F-ui-077; /moho64ui/reforged/queuetemplates.lua, Reforged games
-- only, the option "Factory build queue templates" on). With nothing but factories selected the Templates tab lists the
-- saved queues the factories can build in full (the game's own tab, otherwise for mobile builders and structure
-- templates); a left click on one gives the whole queue to every selected factory, a right click opens the game's template
-- menu, whose Templates calls go to the queue templates when the number is theirs (queuetemplates.Base and above). A
-- button beside the pause button, and the key action reforged_factory_queue_template (ReforgedSaveFactoryQueue below),
-- save the first selected factory's queue as a new template.
do
    local function QT() return import('/moho64ui/reforged/queuetemplates.lua') end
    local function Vanilla() return import('/moho64ui/reforged/mode.lua').Vanilla() end
    local function On()
        local ok, on = pcall(function() return QT().Enabled() end)
        return ok and on
    end

    -- the tab's contents
    local CreateTabsBeforeQueueTemplates = CreateTabs
    function CreateTabs(type)
        if type == 'construction' and sortedOptions and On() then
            pcall(function()
                if QT().AllFactories(sortedOptions.selection) then
                    local buildable = {}
                    for _, tier in { 't1', 't2', 't3', 't4' } do
                        for _, id in sortedOptions[tier] or {} do table.insert(buildable, id) end
                    end
                    local list = QT().ForBuildable(buildable)
                    sortedOptions.templates = list[1] and list or nil
                end
            end)
        end
        return CreateTabsBeforeQueueTemplates(type)
    end

    -- a left click on one of ours
    local OnClickHandlerBeforeQueueTemplates = OnClickHandler
    function OnClickHandler(button, modifiers)
        local item = button and button.Data
        if item and item.type == 'templates' and item.template and item.template.reforgedQueue and not (modifiers and modifiers.Right) then
            PlaySound(Sound({ Cue = "UI_MFD_Click", Bank = "Interface" }))
            ClearBuildTemplates()
            local ok, why = pcall(function() QT().Apply(item.template, sortedOptions.selection) end)
            if not ok then WARN("Reforged factory queue templates: " .. tostring(why)) end
            return
        end
        return OnClickHandlerBeforeQueueTemplates(button, modifiers)
    end

    -- the template menu's calls: the numbers from queuetemplates.Base up are ours
    local Own = Templates
    local Proxy = {}
    for k, v in Own do Proxy[k] = v end
    local function Mine(id) return type(id) == 'number' and id >= QT().Base end
    local function Number(id) return id - QT().Base end
    Proxy.RemoveTemplate = function(id) if Mine(id) then QT().Remove(Number(id)) else Own.RemoveTemplate(id) end end
    Proxy.RenameTemplate = function(id, name) if Mine(id) then QT().Rename(Number(id), name) else Own.RenameTemplate(id, name) end end
    Proxy.SetTemplateIcon = function(id, icon) if Mine(id) then QT().SetIcon(Number(id), icon) else Own.SetTemplateIcon(id, icon) end end
    Proxy.SetTemplateKey = function(id, key) if Mine(id) then return QT().SetKey(Number(id), key) end return Own.SetTemplateKey(id, key) end
    Proxy.ClearTemplateKey = function(id) if Mine(id) then QT().ClearKey(Number(id)) else Own.ClearTemplateKey(id) end end
    Proxy.SendTemplate = function(id, army) if not Mine(id) then Own.SendTemplate(id, army) end end
    Templates = Proxy

    -- the save: the first selected factory's queue
    function ReforgedSaveFactoryQueue()
        if Vanilla() or not On() then return false end
        local sel = sortedOptions and sortedOptions.selection
        if not QT().AllFactories(sel) then return false end
        local queue = SetCurrentFactoryForQueueDisplay(sel[1])
        if table.getn(sel) > 1 then ClearCurrentFactoryForQueueDisplay() end
        local number = QT().Add(queue)
        local text = number and ("Factory queue saved as " .. (QT().All()[number].name)) or "That factory has nothing queued"
        pcall(function()
            import('/lua/ui/game/textdisplay.lua').PrintToScreen({ text = text, size = 16, color = 'ffffd200', duration = 2, location = 'center' })
        end)
        if number then pcall(RefreshUI) end
        return number and true or false
    end

    -- the button: at the left end of the strip with the tier tabs, so only where that strip is. (TODO 342: it lay over the arrows that
    -- turn the page of the queue.)
    local saveButton = nil
    local shownControls = nil
    local function UpdateSaveButton()
        pcall(function()
            local show = (not Vanilla()) and On() and (shownControls == 'construction' or shownControls == 'templates') and QT().AllFactories(sortedOptions and sortedOptions.selection)
            if show and not saveButton then
                local b = Checkbox(controls.minBG)
                b.icon = Bitmap(b)
                b.icon.OnTexture = UIUtil.UIFile('/game/construct-sm_btn/template_on.dds')
                b.icon.OffTexture = UIUtil.UIFile('/game/construct-sm_btn/template_off.dds')
                b.icon:SetTexture(b.icon.OnTexture)
                LayoutHelpers.AtCenterIn(b.icon, b)
                b.icon:DisableHitTest()
                b:SetNewTextures(UIUtil.UIFile('/game/construct-sm_horiz_btn/que_btn_up.dds'),
                    UIUtil.UIFile('/game/construct-sm_horiz_btn/que_btn_selected.dds'),
                    UIUtil.UIFile('/game/construct-sm_horiz_btn/que_btn_over.dds'),
                    UIUtil.UIFile('/game/construct-sm_horiz_btn/que_btn_over.dds'),
                    UIUtil.UIFile('/game/construct-sm_horiz_btn/que_btn_dis.dds'),
                    UIUtil.UIFile('/game/construct-sm_horiz_btn/que_btn_dis.dds'))
                b:UseAlphaHitTest(true)
                b.OnClick = function(self, modifiers) ReforgedSaveFactoryQueue() end
                Tooltip.AddControlTooltipManual(b, "Save queue as a template",
                    "Keeps the first selected factory's build queue in the Templates tab, to give to any factory later.", 0)
                saveButton = b
                controls.reforgedSaveQueue = b
            end
            if saveButton then
                LayoutHelpers.AtLeftTopIn(saveButton, controls.minBG, 20, 4)
                if show then saveButton:Show() else saveButton:Hide() end
            end
        end)
    end
    local CreateExtraControlsBeforeQueueTemplates = CreateExtraControls
    function CreateExtraControls(controlType)
        CreateExtraControlsBeforeQueueTemplates(controlType)
        shownControls = controlType
        UpdateSaveButton()
    end
    -- (and with each new selection: the tabs' own refresh is not always called)
    local OnSelectionBeforeQueueTemplates = OnSelection
    function OnSelection(buildableCategories, selection, isOldSelection)
        OnSelectionBeforeQueueTemplates(buildableCategories, selection, isOldSelection)
        UpdateSaveButton()
    end
end

-- [Q3-ui2] (2026-12-11) Build templates beyond the game's own (ui.md F-ui-078; /moho64ui/reforged/buildtemplates.lua, Reforged
-- games only): with "All faction templates" on, the Templates tab of mobile builders also lists the saved templates of other
-- factions, converted to the builders' faction; with "Visible template names" on, each template's icon has its name under
-- it (seven characters, the first few left out as "Template name cutoff" says); and the template menu of a factory queue
-- template has no Send item (a queue is not a structure template, and is not sent).
do
    local function BT() return import('/moho64ui/reforged/buildtemplates.lua') end
    local function Vanilla() return import('/moho64ui/reforged/mode.lua').Vanilla() end

    -- the tab's contents: engineers and the like
    local CreateTabsBeforeOtherFactions = CreateTabs
    function CreateTabs(type)
        if type == 'construction' and sortedOptions and sortedOptions.selection and sortedOptions.selection[1] and not Vanilla() then
            local ok, why = pcall(function()
                if not BT().AllFaction() then return end
                for _, u in sortedOptions.selection do
                    if IsDestroyed(u) or u:IsDead() or not u:IsInCategory('MOBILE') then return end
                end
                local buildable = {}
                for _, tier in { 't1', 't2', 't3', 't4' } do
                    for _, id in sortedOptions[tier] or {} do table.insert(buildable, id) end
                end
                local list = BT().ForBuilders(sortedOptions.selection, buildable)
                if list[1] then sortedOptions.templates = list end
            end)
            if not ok then WARN("Reforged build templates: " .. tostring(why)) end
        end
        return CreateTabsBeforeOtherFactions(type)
    end

    -- the names under the icons
    local function Name(control, text)
        if not control.ReforgedName then
            if not text or text == '' then return end
            local t = UIUtil.CreateText(control.Icon, '', 10, UIUtil.bodyFont)
            t:SetColor('ffffd200')
            t:SetDropShadow(true)
            t:DisableHitTest()
            LayoutHelpers.AtBottomIn(t, control, 2)
            LayoutHelpers.AtHorizontalCenterIn(t, control)
            t.Depth:Set(function() return control.Icon.Depth() + 2 end)
            control.ReforgedName = t
        end
        control.ReforgedName:SetText(text or '')
    end

    local CommonLogicBeforeNames = CommonLogic
    function CommonLogic()
        CommonLogicBeforeNames()
        local SetBefore = controls.choices and controls.choices.SetControlToType
        if not SetBefore or Vanilla() then return end
        controls.choices.SetControlToType = function(control, type)
            SetBefore(control, type)
            local ok, why = pcall(function()
                local text = nil
                if type == 'templates' and BT().Names() and control.Data and control.Data.template then
                    text = BT().ShownName(control.Data.template.name)
                end
                Name(control, text)
            end)
            if not ok then WARN("Reforged build templates: names: " .. tostring(why)) end
        end
    end

    -- (for the tests) the names the template icons show now: { [template number] = text }
    function ReforgedTemplateNames()
        local out = {}
        for _, item in (controls.choices and controls.choices.Items) or {} do
            if item.ReforgedName and item.Data and item.Data.template and item.ReforgedName:GetText() ~= '' then
                out[item.Data.template.templateID or item.Data.template.name] = item.ReforgedName:GetText()
            end
        end
        return out
    end

    -- the menu of a factory queue template: no Send. The items are made one by one as bitmaps with a label (the game's
    -- CreateTemplateOptionsMenu); the Send item is found by its text as it is made and taken out of the column.
    local CreateTemplateOptionsMenuBefore = CreateTemplateOptionsMenu
    function CreateTemplateOptionsMenu(button)
        if Vanilla() or not (button and button.Data and button.Data.template and button.Data.template.reforgedQueue) then
            return CreateTemplateOptionsMenuBefore(button)
        end
        local made = {}
        local CreateTextBefore = UIUtil.CreateText
        UIUtil.CreateText = function(parent, text, a, b, c)
            local t = CreateTextBefore(parent, text, a, b, c)
            table.insert(made, { bg = parent, text = text })
            return t
        end
        local ok, group = pcall(CreateTemplateOptionsMenuBefore, button)
        UIUtil.CreateText = CreateTextBefore
        if not ok then
            WARN("Reforged build templates: the template menu: " .. tostring(group))
            return CreateTemplateOptionsMenuBefore(button)
        end
        pcall(function()
            local send = LOC('<LOC _Send_to>Send to')
            local rows = {}
            for _, m in made do
                if m.bg ~= group and m.text ~= nil and not table.find(rows, m.bg) and m.bg.label ~= nil then table.insert(rows, m.bg) end
            end
            for i, bg in rows do
                if bg.label:GetText() == send then
                    local height = bg.Height()
                    bg:Hide()
                    if rows[i + 1] then
                        if rows[i - 1] then LayoutHelpers.Below(rows[i + 1], rows[i - 1]) end
                    end
                    group.Height:Set(group.Height() - height)
                    group.ReforgedNoSend = true
                end
            end
        end)
        return group
    end
end

-- [fix-ui] (ours, 2026-12-21; sheet No. 114, "T2 and T1 air units selected: the panel counts only the T1 ones") The selection
-- tab (both modes). The game's own FormatData for the tab drops every button of the fuelled kinds when the number of kinds
-- that are fuelled equals the number of kinds that are low on fuel (its test `lowFuelUnits[id] and not table.equal(...)` is
-- never true for a kind that has no low-fuel units): one kind of interceptors low on fuel and one kind of gunships fuelled
-- gave the interceptors' button alone, and the gunships were selected but not on the tab. Here the missing buttons of fuelled
-- kinds are put back (before the low-fuel buttons, where the game puts them); nothing else of the tab changes.
do
    local FormatDataBeforeFuelFix = FormatData
    function FormatData(unitData, type)
        local items = FormatDataBeforeFuelFix(unitData, type)
        if type ~= 'selection' or not items or not unitData then return items end
        local ok, fixed = pcall(function()
            local shown, order, found = {}, {}, {}
            for _, e in items do
                if e.type == 'unitstack' and not e.lowFuel then shown[e.id] = true end
            end
            for _, unit in unitData do
                local id = unit:GetBlueprint().BlueprintId
                local fuel = unit:GetFuelRatio()
                local low = unit:IsInCategory('AIR') and fuel < .2 and fuel > -1
                if not low and not shown[id] then
                    if not found[id] then
                        found[id] = {}
                        table.insert(order, id)
                    end
                    table.insert(found[id], unit)
                end
            end
            if not order[1] then return nil end
            local out = {}
            for _, id in order do table.insert(out, { type = 'unitstack', id = id, units = found[id] }) end
            for _, e in items do table.insert(out, e) end
            return out
        end)
        if ok and fixed then return fixed end
        if not ok then WARN("selection tab (fuel): " .. tostring(fixed)) end
        return items
    end
end

-- [ui3] (ours, 2026-12-11; ui.md F-ui-067) The selection tab, in a Reforged game (/moho64ui/reforged/selecttab.lua): the
-- kinds of unit in groups (none of the others, land, air, naval, structures, builders) with a gap between, each group
-- from tech 1 up to experimental, then the aircraft low on fuel, then (the Options' "Separate Idle Builders") the
-- builders with nothing to do, their buttons marked "idle"; and (the Options' "Improved Unit Deselection") a right
-- click on a kind's button takes out of the selection 1 unit of it with Shift, 5 with Ctrl, 10 with both.
do
    local FormatDataBeforeSelectTab = FormatData
    function FormatData(unitData, type)
        local items = FormatDataBeforeSelectTab(unitData, type)
        if type == 'selection' and items then
            local ok, arranged = pcall(function()
                local tab = import('/moho64ui/reforged/selecttab.lua')
                if tab.Reforged() then return tab.Arrange(items) end
            end)
            if ok and arranged then return arranged end
            if not ok then WARN("Reforged selection tab: " .. tostring(arranged)) end
        end
        return items
    end

    local OnClickHandlerBeforeSelectTab = OnClickHandler
    function OnClickHandler(button, modifiers)
        local item = button and button.Data
        if item and item.type == 'unitstack' and modifiers and modifiers.Right then
            local took = false
            local ok, why = pcall(function()
                took = import('/moho64ui/reforged/selecttab.lua').RightClick(item, modifiers, sortedOptions.selection)
            end)
            if not ok then WARN("Reforged selection tab: " .. tostring(why)) end
            if took then
                PlaySound(Sound({ Cue = "UI_MFD_Click", Bank = "Interface" }))
                return
            end
        end
        return OnClickHandlerBeforeSelectTab(button, modifiers)
    end

    -- the idle builders' buttons marked "idle" (once for the buttons: a flag on them, as other wrappers of the same
    -- call may stand over ours)
    local CommonLogicBeforeSelectTab = CommonLogic
    function CommonLogic()
        CommonLogicBeforeSelectTab()
        local choices = controls.choices
        -- (the game's CommonLogic sets a new function each time it runs: ours wraps the one standing, once)
        if not choices or not choices.SetControlToType or choices.SetControlToType == choices.ReforgedIdleWrapper then return end
        local SetBefore = choices.SetControlToType
        choices.ReforgedIdleWrapper = function(control, type)
            SetBefore(control, type)
            local ok, why = pcall(function()
                local text = (type == 'unitstack' and control.Data and control.Data.idle) and 'idle' or ''
                if not control.ReforgedIdle then
                    if text == '' then return end
                    local t = UIUtil.CreateText(control.Icon, '', 10, UIUtil.bodyFont)
                    t:SetColor('ff8fe388')
                    t:SetDropShadow(true)
                    t:DisableHitTest()
                    LayoutHelpers.AtBottomIn(t, control, 4)
                    LayoutHelpers.AtLeftIn(t, control, 5)
                    t.Depth:Set(function() return control.Icon.Depth() + 2 end)
                    control.ReforgedIdle = t
                end
                control.ReforgedIdle:SetText(text)
            end)
            if not ok then WARN("Reforged selection tab: the idle mark: " .. tostring(why)) end
        end
        choices.SetControlToType = choices.ReforgedIdleWrapper
    end
end

-- [ui3] (ours, 2026-12-11 night; Q3-ui3, ui.md F-ui-080) The whole upgrade chain in the build menu (Reforged games only). For a
-- selected structure that is not a factory (a radar, an extractor, a shield), the menu offers every later stage along the
-- blueprints' UpgradesTo links (the T1 radar: the T2 and the T3 radar), except the stages already in the structure's own
-- orders. A click on a stage that is more than one step away queues one upgrade order for each step in turn, and leaves out
-- the steps the structure has queued already. Factories keep the menu the game gives (one step).
do
    local function Reforged()
        local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
        return ok and not vanilla
    end

    local function Plain(id)
        return id and id ~= '' and id ~= 'none' and string.lower(id) or nil
    end

    -- a structure the chain applies to: not a factory
    local function Eligible(u)
        return u and not IsDestroyed(u) and not u:IsDead() and u:IsInCategory('STRUCTURE') and not u:IsInCategory('FACTORY')
    end

    -- how many upgrade orders the unit has (the interface's order list names the kind of each order, not its blueprint; the
    -- stages go one after the other, so these are the first stages of its chain)
    local function QueuedUpgrades(u)
        local n = 0
        local ok, q = pcall(function() return u:GetCommandQueue() end)
        if ok and q then
            for _, c in q do
                if c.type == 'Upgrade' then n = n + 1 end
            end
        end
        return n
    end

    -- the later stages of a structure, nearest first, those in its orders left out
    function ReforgedUpgradeStages(u)
        local out, seen = {}, {}
        if not Eligible(u) then return out end
        local queued = QueuedUpgrades(u)
        local bp = u:GetBlueprint()
        local id = Plain(bp.General and bp.General.UpgradesTo)
        local place = 0
        while id and not seen[id] and place < 8 do
            seen[id] = true
            local nextBp = __blueprints[id]
            if not nextBp then break end
            place = place + 1
            if place > queued then table.insert(out, id) end
            id = Plain(nextBp.General and nextBp.General.UpgradesTo)
        end
        return out
    end

    local baseCategories, wideCategories   -- (the game's list of the last selection and the list with the stages added)

    local OnSelectionBeforeChain = OnSelection
    function OnSelection(buildableCategories, selection, isOldSelection)
        if wideCategories ~= nil and buildableCategories == wideCategories then buildableCategories = baseCategories end
        baseCategories, wideCategories = nil, nil
        if selection and selection[1] and buildableCategories and Reforged() then
            local ok, why = pcall(function()
                local wide, any, added = buildableCategories, false, {}
                for _, u in selection do
                    for _, id in ReforgedUpgradeStages(u) do
                        if not added[id] then
                            added[id] = true
                            wide = wide + ParseEntityCategory(string.upper(id))
                            any = true
                        end
                    end
                end
                if any then baseCategories, wideCategories = buildableCategories, wide end
            end)
            if not ok then WARN("Reforged build menu: the upgrade chain: " .. tostring(why)) end
        end
        OnSelectionBeforeChain(wideCategories or buildableCategories, selection, isOldSelection)
    end

    -- [chainorder] (ours, 2026-12-27; a player's wish of 2026-12-22, sheet No. 121: "arrows for the order of the Cybran shield
    -- upgrades") The five Cybran shields are all tech 2 with one sort number, so their stages stood side by side in no order a
    -- player could read. Two or more later stages on one tab now stand in the order they are built, the game's own arrow (of
    -- the commander's upgrades) between them. What is not a stage of the first selected structure follows after them.
    local FormatDataBeforeChainOrder = FormatData
    function FormatData(unitData, type)
        local items = FormatDataBeforeChainOrder(unitData, type)
        if type ~= 'construction' or wideCategories == nil or not Reforged() then return items end
        local ok, ordered = pcall(function()
            local first = sortedOptions and sortedOptions.selection and sortedOptions.selection[1]
            local place = {}
            for i, id in ReforgedUpgradeStages(first) do place[id] = i end
            local stages, others = {}, {}
            for _, item in items do
                if item.type == 'item' and item.id and place[string.lower(item.id)] then
                    table.insert(stages, item)
                else
                    table.insert(others, item)
                end
            end
            if table.getn(stages) < 2 then return items end
            table.sort(stages, function(a, b) return place[string.lower(a.id)] < place[string.lower(b.id)] end)
            local out = {}
            for i, item in stages do
                if i > 1 then table.insert(out, { type = 'arrow' }) end
                table.insert(out, item)
            end
            for _, item in others do table.insert(out, item) end
            return out
        end)
        if ok then return ordered end
        WARN("Reforged build menu: the order of the upgrades: " .. tostring(ordered))
        return items
    end

    -- the steps a click on `id` takes from the structure `u`: nil when it is not a later stage of u's own chain
    function ReforgedUpgradeSteps(u, id)
        if not Eligible(u) then return nil end
        local own = Plain(u:GetBlueprint().BlueprintId)
        local steps, cur = {}, Plain(id)
        while cur and table.getn(steps) < 8 do
            local bp = __blueprints[cur]
            if not bp then return nil end
            table.insert(steps, 1, cur)
            local from = Plain(bp.General and bp.General.UpgradesFrom)
            if from == own then
                local queued = QueuedUpgrades(u)
                local out = {}
                for place, s in steps do
                    if place > queued then table.insert(out, s) end
                end
                return out, table.getn(steps)
            end
            cur = from
        end
        return nil
    end

    ReforgedLastUpgradeSteps = nil   -- (for the tests: the steps the last click queued)

    -- [upg] (ours, 2026-12-12; players' report PR-35 "When upgrading, a T1 extractor goes straight to T3") The game opens a new
    -- selection on its highest tier's tab (defaultTabOrder t3, t2, t1). A structure's menu used to have the next tier only, so
    -- that was the upgrade; with the chain above a T1 extractor's menu has the T2 and the T3 tab, the game opened the T3 one, and
    -- its single icon, clicked as "the upgrade", queued T2 and T3. A new selection whose menu was widened now opens on the lowest
    -- tier's tab (the next upgrade); the T3 icon is one tab over, as a deliberate choice. A refresh keeps the player's own tab.
    local CreateTabsBeforeLowest = CreateTabs
    function CreateTabs(type)
        local fresh = (activeTab == nil)
        CreateTabsBeforeLowest(type)
        if type == 'construction' and fresh and wideCategories ~= nil and Reforged() then
            local ok, why = pcall(function()
                local lowest = nil
                for _, id in { 't1', 't2', 't3', 't4' } do
                    for _, tab in controls.tabs do
                        if tab.ID == id and not tab:IsDisabled() then lowest = tab break end
                    end
                    if lowest then break end
                end
                if lowest and not lowest:IsChecked() then lowest:SetCheck(true) end
            end)
            if not ok then WARN("Reforged build menu: the upgrade chain's first tab: " .. tostring(why)) end
        end
    end

    -- (for the tests) the tab the build menu shows now and the blueprints listed on it
    function ReforgedShownTab()
        local id = activeTab and activeTab.ID
        local list = {}
        for _, bp in (id and sortedOptions and sortedOptions[id]) or {} do table.insert(list, bp) end
        return id, list
    end

    -- (for the tests) the units the build menu lists now, as one set { [id] = true }
    function ReforgedBuildMenuIds()
        local out = {}
        for _, tier in { 't1', 't2', 't3', 't4' } do
            for _, id in (sortedOptions and sortedOptions[tier]) or {} do out[string.lower(id)] = true end
        end
        return out
    end

    -- [supportchain] (ours, 2026-12-27, TODO 168; a player: "When you order a support factory to go straight from T1 to T3, it
    -- offers to build a new T3 factory instead of upgrading the existing one") While a factory upgrades, the menu has what it
    -- will build then, its next stage too. The game takes a click on that for an upgrade when the stage follows on the unit's
    -- own UpgradesTo; a tech 1 factory's is the HQ, so the stage after the SUPPORT factory became a new building to place.
    -- What follows on the stage the factory is upgrading to now is its upgrade as well.
    local function NextAfterRunning(id)
        local bp = __blueprints[id]
        local from = Plain(bp and bp.General and bp.General.UpgradesFrom)
        if not from or not bp.ReforgedFactory then return false end
        for _, u in (sortedOptions and sortedOptions.selection) or {} do
            if u and not IsDestroyed(u) and not u:IsDead() and u:IsInCategory('FACTORY') and u:IsInCategory('STRUCTURE') then
                local focus = u:GetFocus()
                if focus and not IsDestroyed(focus) and Plain(focus:GetBlueprint().BlueprintId) == from then return true end
            end
        end
        return false
    end

    local OnClickHandlerBeforeChain = OnClickHandler
    function OnClickHandler(button, modifiers)
        local item = button and button.Data
        if item and item.type == 'item' and item.id and modifiers and modifiers.Left and Reforged() then
            local ok, runs = pcall(NextAfterRunning, string.lower(item.id))
            if not ok then WARN("Reforged build menu: the support factory's next stage: " .. tostring(runs)) end
            if ok and runs then
                PlaySound(Sound({ Cue = "UI_MFD_Click", Bank = "Interface" }))
                ClearBuildTemplates()
                IssueBlueprintCommand("UNITCOMMAND_Upgrade", item.id, 1, false)
                return
            end
        end
        if item and item.type == 'item' and modifiers and modifiers.Left and Reforged() then
            local done = false
            local ok, why = pcall(function()
                local first = sortedOptions and sortedOptions.selection and sortedOptions.selection[1]
                local steps, total = ReforgedUpgradeSteps(first, item.id)
                if steps and total > 1 and steps[1] then
                    PlaySound(Sound({ Cue = "UI_MFD_Click", Bank = "Interface" }))
                    ClearBuildTemplates()
                    for _, s in steps do IssueBlueprintCommand("UNITCOMMAND_Upgrade", s, 1, false) end
                    ReforgedLastUpgradeSteps = steps
                    done = true
                    -- (the menu again once the orders are in: the stages queued now leave it)
                    ForkThread(function()
                        WaitSeconds(0.3)
                        pcall(RefreshUI)
                    end)
                end
            end)
            if not ok then WARN("Reforged build menu: the upgrade chain click: " .. tostring(why)) end
            if done then return end
        end
        return OnClickHandlerBeforeChain(button, modifiers)
    end
end

-- [ui3] Draggable build queue (ours, 2026-12-12; Q3-ui3, ui.md F-ui-075, /moho64ui/reforged/queuedrag.lua). Reforged games only.
-- With the Options' "Draggable Build Queue" on, the left button pressed on an entry of the queue row and moved onto another
-- entry moves the entry there; a press let go without moving is the game's click (one more; Shift or Ctrl five). Alt and a
-- left click on a build icon first clears the first selected factory's queue but the unit under way. A right click does not
-- take a tech 3 support factory upgrade out of the queue. The repeat build button is on only when every selected factory
-- repeats (the game's: when any does).
do
    local function Reforged() return not import('/moho64ui/reforged/mode.lua').Vanilla() end
    local function QD() return import('/moho64ui/reforged/queuedrag.lua') end

    local function Press(button, event)
        local sel = sortedOptions and sortedOptions.selection
        local factory = sel and sel[1]
        if not factory or IsDestroyed(factory) or not EntityCategoryContains(categories.FACTORY, factory) then return false end
        local m = event.Modifiers or {}
        return QD().Begin({
            factory = factory,
            button = button,
            items = controls.secondaryChoices.Items or {},
            modifiers = { Left = true, Shift = m.Shift and true or false, Ctrl = m.Ctrl and true or false },
            click = function(mods) OnClickHandler(button, mods) end,
        })
    end

    -- the queue icons: a press on one is ours while the option is on (the game's grid sets its type of icon again and again;
    -- the controls are wrapped once)
    local CommonLogicBeforeDrag = CommonLogic
    function CommonLogic()
        CommonLogicBeforeDrag()
        local grid = controls.secondaryChoices
        if not grid or not grid.SetControlToType or grid.SetControlToType == grid.ReforgedDragWrapper then return end
        local Before = grid.SetControlToType
        grid.SetControlToType = function(control, type)
            Before(control, type)
            if control.ReforgedDragHooked then return end
            control.ReforgedDragHooked = true
            local HandleEventBefore = control.HandleEvent
            control.HandleEvent = function(self, event)
                if event.Type == 'ButtonPress' and event.Modifiers and event.Modifiers.Left and not event.Modifiers.Alt
                    and self.Data and self.Data.type == 'queuestack' and Reforged() then
                    local ok, took = pcall(Press, self, event)
                    if not ok then WARN("Reforged queue drag: " .. tostring(took)) end
                    if ok and took then return true end
                end
                return HandleEventBefore(self, event)
            end
        end
        grid.ReforgedDragWrapper = grid.SetControlToType
    end

    local OnClickHandlerBeforeDrag = OnClickHandler
    function OnClickHandler(button, modifiers)
        local item = button and button.Data
        if item and modifiers and Reforged() then
            local ok, refuse = pcall(function()
                -- a tech 3 support factory upgrade stays in the queue (right click on its queue entry or its build icon)
                if (item.type == 'queuestack' or item.type == 'item') and modifiers.Right and not modifiers.Left and QD().KeepEntry(item.id) then
                    return true
                end
                -- Alt and a left click on a build icon: the queue away but the unit under way, then the click as the game has it
                if item.type == 'item' and modifiers.Left and modifiers.Alt and QD().Enabled() then
                    local sel = sortedOptions and sortedOptions.selection
                    if sel and sel[1] and EntityCategoryContains(categories.FACTORY, sel[1]) then QD().ClearButFirst(sel[1]) end
                end
                return false
            end)
            if not ok then WARN("Reforged build queue: " .. tostring(refuse)) end
            if ok and refuse then return end
        end
        return OnClickHandlerBeforeDrag(button, modifiers)
    end

    local CreateExtraControlsBeforeDrag = CreateExtraControls
    function CreateExtraControls(controlType)
        CreateExtraControlsBeforeDrag(controlType)
        if (controlType == 'construction' or controlType == 'templates') and Reforged() then
            local ok, why = pcall(function()
                local all, any = true, false
                for _, u in sortedOptions.selection do
                    if not u:IsInCategory('FACTORY') then return end
                    if u:IsRepeatQueue() then any = true else all = false end
                end
                if any and controls.extraBtn1 then controls.extraBtn1:SetCheck(all, true) end
            end)
            if not ok then WARN("Reforged repeat button: " .. tostring(why)) end
        end
    end
end

-- (TODO 346, ours, 2027-01-01; a player with a large interface and unit mods: "scroll through icons in the construction menu using
-- the mouse wheel") The wheel over the build icons or the queue moves through them while not all of them fit: a third of what shows
-- a notch, towards you = on. Everything fits, the option is off or a Vanilla game: the wheel zooms the map there, as in the original.
do
    local function On()
        if import('/moho64ui/reforged/mode.lua').Vanilla() then return false end
        local v = import('/lua/user/prefs.lua').GetOption('reforged_wheel_build_bar')
        return v == nil or v == 1 or v == true
    end

    local function Inside(c, x, y)
        return c and not c:IsHidden() and x >= c.Left() and x <= c.Right() and y >= c.Top() and y <= c.Bottom()
    end

    -- the row under the pointer: its icons, or the arrows at its ends
    local function GridAt(x, y)
        for _, g in { controls.choices, controls.secondaryChoices } do
            if g and not g:IsHidden() then
                if Inside(g, x, y) then return g end
                for _, c in { g._scrollMin, g._scrollMax, g._pageMin, g._pageMax } do
                    if Inside(c, x, y) then return g end
                end
            end
        end
    end

    -- true: the wheel was this row's (also at its end, so that the map does not jump when the last icon is reached)
    local function Wheel(event)
        local g = GridAt(event.MouseX, event.MouseY)
        if not g or not g.DisplayData or not g.Items then return false end
        local shown = 0
        for _, item in g.Items do if not item:IsHidden() then shown = shown + 1 end end
        if shown == 0 or (g.top <= 1 and table.getn(g.DisplayData) <= shown) then return false end
        local under
        for _, item in g.Items do if Inside(item, event.MouseX, event.MouseY) then under = item end end
        local was = under and under.Data
        local step = math.max(1, math.floor(shown / 3))
        if (g.ReforgedRows or 1) > 1 then step = import('/moho64ui/reforged/buildrows.lua').Row(g) end
        g:ScrollLines(event.WheelRotation > 0 and -step or step)
        -- another unit lies under the pointer now: its panel in place of the last one's
        if under and was and was.type == 'item' and not under:IsHidden() and under.Data ~= was then
            OnRolloverHandler(under, 'exit')
            OnRolloverHandler(under, 'enter')
        end
        return true
    end

    local CommonLogicBeforeWheel = CommonLogic
    function CommonLogic()
        CommonLogicBeforeWheel()
        local group = controls.constructionGroup
        if not group or group.ReforgedWheel then return end
        group.ReforgedWheel = true
        local Before = group.HandleEvent
        group.HandleEvent = function(self, event)
            if event.Type == 'WheelRotation' and On() then
                local ok, took = pcall(Wheel, event)
                if not ok then WARN("Reforged build bar wheel: " .. tostring(took)) end
                if ok and took then return true end
            end
            return Before and Before(self, event) or false
        end
    end
end

-- (TODO 348, ours, 2027-01-01) the build icons in up to three rows (/moho64ui/reforged/buildrows.lua)
do
    local Rows = import('/moho64ui/reforged/buildrows.lua')
    local CommonLogicBeforeRows = CommonLogic
    function CommonLogic()
        CommonLogicBeforeRows()
        local grid = controls.choices
        if not grid or grid.ReforgedRowsCalc then return end
        local Before = grid.CalcVisible
        grid.ReforgedRowsCalc = function(self)
            local ok, why = pcall(Rows.Calc, self, controls, Before)
            if not ok then
                WARN("Reforged build rows: " .. tostring(why))
                Before(self)
            end
        end
        grid.CalcVisible = grid.ReforgedRowsCalc
        local ScrollBefore = grid.ScrollLines
        grid.ScrollLines = function(self, lines)   -- (the arrows: a row in place of an icon)
            if (self.ReforgedRows or 1) > 1 and math.abs(lines) == 1 then lines = lines * Rows.Row(self) end
            return ScrollBefore(self, lines)
        end
    end

    local SetLayoutBeforeRows = SetLayout
    function SetLayout(layout)
        pcall(Rows.Drop, controls)
        SetLayoutBeforeRows(layout)
    end

    local CreateTabsBeforeRows = CreateTabs
    function CreateTabs(type)
        CreateTabsBeforeRows(type)
        pcall(Rows.Place, controls)
    end

    function ReforgedRowsAgain()
        if controls and controls.choices and controls.choices.DisplayData and not controls.constructionGroup:IsHidden() then
            controls.choices.top = 1
            controls.choices:CalcVisible()
        end
    end
end

-- (for the tests) the screen middle of the build icon of a unit, while the build menu shows it
function ReforgedBuildIconAt(id)
    for _, c in (controls and controls.choices and controls.choices.Items or {}) do
        if c.Data and c.Data.type == 'item' and c.Data.id == id and not c:IsHidden() then
            return c.Left() + c.Width() / 2, c.Top() + c.Height() / 2
        end
    end
    return nil
end

-- (for the tests) is the repeat build box on the panel checked now
function ReforgedRepeatChecked()
    return controls and controls.extraBtn1 and controls.extraBtn1:IsChecked() and true or false
end

-- [PR-56] (uifix, 2026-12-13) Reforged: the game puts a building that upgrades from another on the tab of the building it upgrades
-- from, so the tech 2 support factories (upgrades of the tech 1 factories) stood on the tech 1 tab and the tech 3 ones (upgrades of
-- the tech 2 support factories) on the tech 2 tab. Each goes to the tab of its own tech level before the tabs are made.
do
    local CreateTabsBeforeSupportTiers = CreateTabs
    function ReforgedSupportTiers()
        if import('/moho64ui/reforged/mode.lua').Vanilla() or not sortedOptions then return end
        local want = { t1 = {}, t2 = {}, t3 = {} }
        local moved = false
        for _, tier in { 't1', 't2', 't3' } do
            local keep = {}
            for _, id in sortedOptions[tier] or {} do
                local right
                if EntityCategoryContains(categories.REFORGEDSUPPORT, id) then
                    if EntityCategoryContains(categories.TECH3, id) then right = 't3'
                    elseif EntityCategoryContains(categories.TECH2, id) then right = 't2'
                    else right = 't1' end
                end
                if right and right ~= tier then
                    table.insert(want[right], id)
                    moved = true
                else
                    table.insert(keep, id)
                end
            end
            sortedOptions[tier] = keep
        end
        if moved then
            for _, tier in { 't1', 't2', 't3' } do
                for _, id in want[tier] do table.insert(sortedOptions[tier], id) end
            end
        end
    end
    function CreateTabs(type)
        if type == 'construction' and sortedOptions then pcall(ReforgedSupportTiers) end
        return CreateTabsBeforeSupportTiers(type)
    end
end

-- (for the tests) the ids on the tech tabs of the build menu now: { 't1: id id ...', ... }
function ReforgedDumpTabs()
    local out = {}
    for _, k in { 't1', 't2', 't3', 't4' } do
        local l = {}
        for _, id in sortedOptions and sortedOptions[k] or {} do table.insert(l, id) end
        table.insert(out, k .. ': ' .. table.concat(l, ' '))
    end
    return out
end

-- [units2] (2026-12-19, PR-93, Discord 12-16 "Satellite") A builder whose whole list is experimental units (the Novax centre: its
-- satellite) has no default tab: the game names one among T3, T2 and T1 only, so no tab was checked and the grid kept the
-- last selection's list (a commander's tier 1 buildings), which the centre cancelled at its next tick. In a Reforged game the
-- T4 tab is checked when it is the only one with units.
do
    local CreateTabsBeforeOnlyT4 = CreateTabs
    function CreateTabs(type)
        local r = CreateTabsBeforeOnlyT4(type)
        if type == 'construction' and sortedOptions and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            pcall(function()
                if table.getn(sortedOptions.t4 or {}) > 0 and table.getn(sortedOptions.t3 or {}) == 0
                    and table.getn(sortedOptions.t2 or {}) == 0 and table.getn(sortedOptions.t1 or {}) == 0 then
                    for _, tab in controls.tabs do
                        if tab.ID == 't4' and not tab:IsDisabled() then
                            tab:SetCheck(true)
                            break
                        end
                    end
                end
            end)
        end
        return r
    end
end

-- [looks3] (2026-12-19, PR-127 "Novax is on the list of T3 units") In the original game the Novax centre is an experimental
-- structure, so it sits under the T4 tab. The Reforged balance gives it the category CONSTRUCTIONSORTDOWN, which the game's
-- own sorting turns into the T3 tab. In a Reforged game the build list puts such an experimental unit (no TECH3 category)
-- back under T4, as in the original; nothing in the simulation changes.
do
    local CreateTabsBeforeExpT4 = CreateTabs
    function CreateTabs(type)
        if type == 'construction' and sortedOptions and sortedOptions.t3 and not import('/moho64ui/reforged/mode.lua').Vanilla() then
            pcall(function()
                local keep, moved = {}, {}
                for _, id in sortedOptions.t3 do
                    local bp = __blueprints[id]
                    local exp, t3 = false, false
                    for _, c in bp and bp.Categories or {} do
                        if c == 'EXPERIMENTAL' then exp = true elseif c == 'TECH3' then t3 = true end
                    end
                    if exp and not t3 then table.insert(moved, id) else table.insert(keep, id) end
                end
                if moved[1] then
                    sortedOptions.t3 = keep
                    sortedOptions.t4 = sortedOptions.t4 or {}
                    for _, id in moved do table.insert(sortedOptions.t4, id) end
                end
            end)
        end
        return CreateTabsBeforeExpT4(type)
    end
end

-- [ui5] (2026-12-19, PR-131 "the factory upgrade button comes before the T1 units, which makes building T1 units at a T1 factory
-- awkward when a T2 factory exists") The original game does the same in its grid: a factory's upgrade (a factory structure, sorted
-- in with the engineers' group, SORTCONSTRUCTION) is listed before the units, and the menu opens on the highest tab that has
-- anything. Reforged puts a support factory on the tab of its own tech level (ReforgedSupportTiers, PR-56), so a T1 factory with a
-- T2 factory present has a T2 tab that holds nothing but upgrade buttons, and that tab opened first. In a Reforged game, for
-- a selection of factories only (the interface only; Vanilla keeps the original's): (1) a new selection opens on the highest tab
-- that holds a unit to build, not on one with upgrade buttons only; (2) the upgrade buttons stand after the units in the grid
-- (after a gap), not before them. A tab the player chose is kept as before.
do
    local function Reforged()
        local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
        return ok and not vanilla
    end

    -- the selection is factory structures only (a factory's menu: units and the factory upgrades)
    local function FactorySelection()
        local sel = sortedOptions and sortedOptions.selection
        if not sel or not sel[1] then return false end
        for _, u in sel do
            if IsDestroyed(u) or not (u:IsInCategory('FACTORY') and u:IsInCategory('STRUCTURE')) then return false end
        end
        return true
    end

    -- a build icon that is a factory structure (an upgrade of the selected factory, or a support factory)
    local function IsFactoryUpgrade(id)
        return id and EntityCategoryContains(categories.FACTORY * categories.STRUCTURE, id) and true or false
    end

    -- (1) the tab that opens
    local CreateTabsBeforeFactoryTab = CreateTabs
    function CreateTabs(type)
        local setBefore, sizeBefore = previousTabSet, previousTabSize
        CreateTabsBeforeFactoryTab(type)
        if type == 'construction' and sortedOptions and Reforged() and (previousTabSet ~= setBefore or previousTabSize ~= sizeBefore) then
            local ok, why = pcall(function()
                if not FactorySelection() or not activeTab then return end
                local function UnitsOnly(tier)
                    for _, id in sortedOptions[tier] or {} do
                        if not IsFactoryUpgrade(id) then return true end
                    end
                    return false
                end
                if UnitsOnly(activeTab.ID) then return end
                for _, tier in { 't3', 't2', 't1' } do
                    if UnitsOnly(tier) then
                        for _, tab in controls.tabs do
                            if tab.ID == tier and not tab:IsDisabled() then
                                tab:SetCheck(true)
                                return
                            end
                        end
                    end
                end
            end)
            if not ok then WARN("Reforged build menu: the factory's first tab: " .. tostring(why)) end
        end
    end

    -- (2) the grid's order
    local FormatDataBeforeFactoryOrder = FormatData
    function FormatData(unitData, type)
        local items = FormatDataBeforeFactoryOrder(unitData, type)
        if type == 'construction' and items and Reforged() then
            local ok, why = pcall(function()
                if not FactorySelection() then return end
                local units, upgrades = {}, {}
                for _, entry in items do
                    if entry.type == 'item' and IsFactoryUpgrade(entry.id) then
                        table.insert(upgrades, entry)
                    else
                        table.insert(units, entry)
                    end
                end
                if not upgrades[1] then return end
                local out = {}
                for _, entry in units do
                    -- (no gap first, none twice in a row)
                    if entry.type ~= 'spacer' or (out[1] and out[table.getn(out)].type ~= 'spacer') then table.insert(out, entry) end
                end
                if out[1] and out[table.getn(out)].type == 'spacer' then table.remove(out) end
                if out[1] then table.insert(out, { type = 'spacer' }) end
                for _, entry in upgrades do table.insert(out, entry) end
                items = out
            end)
            if not ok then WARN("Reforged build menu: the factory's order: " .. tostring(why)) end
        end
        return items
    end
end

-- [rules1] (2026-12-19; Discord 16.12 "you cannot drop only some of the units") Choosing the cargo to unload, Reforged games
-- only (/moho64ui/reforged/cargo.lua): the buttons of the units aboard a selected transport (the selection tab's second
-- strip) choose them for the next Unload order by a click (Ctrl: all of the kind, right click: none); the program then
-- makes the Unload order a TransportUnloadSpecificUnits one for the chosen units. The strip shows again when the units
-- aboard change (a unit loaded or let go), keeping the choices of those still aboard.
do
    local function Cargo()
        local ok, c = pcall(function() return import('/moho64ui/reforged/cargo.lua') end)
        if ok and c.Reforged() then return c end
        return nil
    end

    local OnClickHandlerBeforeCargo = OnClickHandler
    function OnClickHandler(button, modifiers)
        local item = button and button.Data
        if item and item.type == 'attachedunit' and modifiers then
            local c = Cargo()
            if c then
                local ok, why = pcall(function()
                    PlaySound(Sound({ Cue = "UI_MFD_Click", Bank = "Interface" }))
                    c.Click(button, modifiers, controls.secondaryChoices.Items)
                end)
                if ok then return end
                WARN("Reforged cargo: " .. tostring(why))
            end
        end
        return OnClickHandlerBeforeCargo(button, modifiers)
    end

    local CommonLogicBeforeCargo = CommonLogic
    function CommonLogic()
        CommonLogicBeforeCargo()
        local grid = controls.secondaryChoices
        if not grid or not grid.SetControlToType or grid.ReforgedCargoWrapper == grid.SetControlToType then return end
        local SetBefore = grid.SetControlToType
        grid.ReforgedCargoWrapper = function(control, kind)
            SetBefore(control, kind)
            if kind ~= 'attachedunit' then return end
            local c = Cargo()
            if not c then return end
            pcall(function()
                if type(control.tooltipID) == 'string' then control.tooltipID = control.tooltipID .. c.HintText() end
                c.Restore(control)
            end)
        end
        grid.SetControlToType = grid.ReforgedCargoWrapper
        -- the strip is looked at four times a second
        local since = 0
        grid.OnFrame = function(self, delta)
            since = since + (delta or 0)
            if since < 0.25 then return end
            since = 0
            local c = Cargo()
            if not c or not controls.selectionTab or not controls.selectionTab:IsChecked() then return end
            if not sortedOptions or not sortedOptions.selection or controls.constructionGroup:IsHidden() then return end
            local ok, why = pcall(function()
                local list = EntityCategoryFilterDown(categories.MOBILE, GetAttachedUnitsList(sortedOptions.selection)) or {}
                if c.Poll(list) then SetSecondaryDisplay('attached') end
            end)
            if not ok then WARN("Reforged cargo: the strip: " .. tostring(why)) end
        end
        grid:SetNeedsFrameUpdate(true)
    end
end

-- [rules1] (2026-12-19; players' report 15.12 no. 8) Reforged games only: a commander (or support commander) with an upgrade
-- of its tech in its orders, or a factory with upgrade orders, offers the buildings and units of the tier to come, so that
-- they can be queued behind the upgrade with Shift (a factory: behind its upgrade); they are carried out when the upgrade is
-- done (/moho64ui/reforged/futurebuild.lua widens GetUnitCommandData's buildable categories, which this panel, the build
-- mode and the hotbuild keys all read). The panel is made again, as a click on the same selection does, when what the
-- selected units will be able to build changes.
do
    local function Reforged()
        local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
        return ok and not vanilla
    end

    local ok, why = pcall(function() import('/moho64ui/reforged/futurebuild.lua').Install() end)
    if not ok then WARN("Reforged build menu: the coming tiers: " .. tostring(why)) end

    local last, watching = '', false

    local function Watch()
        if watching then return end
        watching = true
        ForkThread(function()
            while true do
                WaitSeconds(0.4)
                pcall(function()
                    local sel = sortedOptions and sortedOptions.selection
                    if Reforged() and sel and sel[1] and controls.constructionGroup and not controls.constructionGroup:IsHidden() then
                        local sig = import('/moho64ui/reforged/futurebuild.lua').Signature(sel)
                        if sig ~= last then
                            last = sig
                            local _, _, cats = GetUnitCommandData(sel)
                            if cats then OnSelection(cats, sel, true) end
                        end
                    end
                end)
            end
        end)
    end

    local OnSelectionBeforeFuture = OnSelection
    function OnSelection(buildableCategories, selection, isOldSelection)
        if Reforged() then
            pcall(function()
                if selection and selection[1] then last = import('/moho64ui/reforged/futurebuild.lua').Signature(selection) else last = '' end
            end)
            Watch()
        end
        return OnSelectionBeforeFuture(buildableCategories, selection, isOldSelection)
    end
end

-- [ui8sacu] (2026-12-19, J12 / A11) Upgrades for several units at once: with two or more support commanders (or commanders)
-- selected the upgrade tab is open and one click orders an upgrade for every unit that can take it
-- (/moho64ui/reforged/enhance.lua; Reforged games only). The game opens the tab for a single unit alone, and lists the
-- upgrades of selection[1]: the selection handed to the game is arranged so that its first unit is of the biggest group of
-- one kind (only when it is not already; the selection itself is never changed). Each icon shows "x3" (units that will
-- start it) at its bottom right and "has 2" (units that have or have queued it) at its top right.
do
    local function Reforged() return not import('/moho64ui/reforged/mode.lua').Vanilla() end

    local OnSelectionBeforeGroup = OnSelection
    function OnSelection(buildableCategories, selection, isOldSelection)
        local grouped = false
        if selection and selection[1] and table.getn(selection) > 1 and Reforged() then
            local ok, why = pcall(function()
                local E = import('/moho64ui/reforged/enhance.lua')
                if E.Several(selection) then
                    selection = E.Arrange(selection)
                    grouped = true
                end
            end)
            if not ok then WARN("Reforged upgrades: the group: " .. tostring(why)) end
        end
        local result = OnSelectionBeforeGroup(buildableCategories, selection, isOldSelection)
        if grouped then
            local ok, why = pcall(function()
                controls.enhancementTab:Enable()
                if controls.enhancementTab:IsChecked() then ReforgedEnhanceRefresh() end
            end)
            if not ok then WARN("Reforged upgrades: the group's tab: " .. tostring(why)) end
        end
        return result
    end

    local function Label(control, field, color, text, atRight, atTop)
        if not control[field] then
            if text == '' then return end
            local t = UIUtil.CreateText(control.Icon, '', 11, UIUtil.bodyFont)
            t:SetColor(color)
            t:SetDropShadow(true)
            t:DisableHitTest()
            if atTop then LayoutHelpers.AtTopIn(t, control, 3) else LayoutHelpers.AtBottomIn(t, control, 4) end
            LayoutHelpers.AtRightIn(t, control, 4)
            t.Depth:Set(function() return control.Icon.Depth() + 2 end)
            control[field] = t
        end
        control[field]:SetText(text)
    end

    local CommonLogicBeforeGroup = CommonLogic
    function CommonLogic()
        CommonLogicBeforeGroup()
        local SetBefore = controls.choices and controls.choices.SetControlToType
        if not SetBefore or not Reforged() then return end
        controls.choices.SetControlToType = function(control, type)
            SetBefore(control, type)
            local ok, why = pcall(function()
                local g = (type == 'enhancement' and control.Data) and control.Data.ReforgedGroup or nil
                local take, have = '', ''
                if g then
                    if g.take > 0 then take = 'x' .. g.take end
                    if g.have > 0 then have = string.format(LOC("has %d"), g.have) end
                end
                Label(control, 'ReforgedGroupTake', 'ffffd060', take, true, false)
                Label(control, 'ReforgedGroupHave', 'ff9be08a', have, true, true)
            end)
            if not ok then WARN("Reforged upgrades: the group's marks: " .. tostring(why)) end
        end
    end
end
