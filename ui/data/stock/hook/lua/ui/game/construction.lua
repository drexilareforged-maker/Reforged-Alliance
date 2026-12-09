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
                if not f then return end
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
