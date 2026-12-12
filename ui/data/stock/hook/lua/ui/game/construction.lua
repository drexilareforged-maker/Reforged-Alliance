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
                local ok, why = pcall(function() import('/moho64ui/reforged/enhance.lua').Adjust(items, sortedOptions.selection[1]) end)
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

    -- the upgrade's own details on the mouse over it
    local OnRolloverHandlerBeforeStrip = OnRolloverHandler
    function OnRolloverHandler(button, state)
        local item = button and button.Data
        if item and item.type == 'reforgedenh' and state == 'enter' then
            local ok, why = pcall(function()
                button.Glow:SetNeedsFrameUpdate(true)
                UnitViewDetail.ShowEnhancement(item.enhTable, item.unitID, item.icon, GetEnhancementPrefix(item.unitID, item.icon), sortedOptions.selection[1])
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
do
    local SetControlToTypeHook = nil
    local CommonLogicBeforeHQ = CommonLogic
    function CommonLogic()
        CommonLogicBeforeHQ()
        local SetBefore = controls.choices and controls.choices.SetControlToType
        if not SetBefore or SetBefore == SetControlToTypeHook then return end
        SetControlToTypeHook = function(control, type)
            SetBefore(control, type)
            local ok, why = pcall(function()
                local k = type == 'item' and control.Data and import('/moho64ui/reforged/factories_ui.lua').KindOf(control.Data.id)
                local text = (k and k.kind == 'hq') and 'HQ' or ''
                if not control.ReforgedHQ then
                    if text == '' then return end
                    local t = UIUtil.CreateText(control.Icon, '', 10, UIUtil.bodyFont)
                    t:SetColor('ffffd24a')
                    t:SetDropShadow(true)
                    t:DisableHitTest()
                    LayoutHelpers.AtBottomIn(t, control, 4)
                    LayoutHelpers.AtLeftIn(t, control, 5)
                    t.Depth:Set(function() return control.Icon.Depth() + 2 end)
                    control.ReforgedHQ = t
                end
                control.ReforgedHQ:SetText(text)
            end)
            if not ok then WARN("Reforged factories: build icon: " .. tostring(why)) end
        end
        controls.choices.SetControlToType = SetControlToTypeHook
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

    -- the button
    local saveButton = nil
    local function UpdateSaveButton()
        pcall(function()
            local show = (not Vanilla()) and On() and QT().AllFactories(sortedOptions and sortedOptions.selection)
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
                LayoutHelpers.RightOf(saveButton, controls.extraBtn2, 3)
                if show then saveButton:Show() else saveButton:Hide() end
            end
        end)
    end
    local CreateExtraControlsBeforeQueueTemplates = CreateExtraControls
    function CreateExtraControls(controlType)
        CreateExtraControlsBeforeQueueTemplates(controlType)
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
