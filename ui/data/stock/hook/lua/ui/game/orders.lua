-- [supcom-fork] Reforged's attack-move button in the orders panel (ours, 2026-12-01; requested: our own
-- scripts in place of the removed FAF scripts, so that their functions come back).
-- This file is a hook: the program reads it after the game's /lua/ui/game/orders.lua, which stays as it is, in the same
-- chunk, so it sees that file's locals (defaultOrdersTable, orderCheckboxMap, commonOrders, the slots).
--
-- The button shows for a selection that can both move and attack, as one more of the panel's second-half orders:
-- slot 8 when that is free, else the first free one, after the game's own buttons have taken their places. It stays
-- out when that half has no room left after the game's own, its ability and drone buttons counted (the game places
-- those itself). It looks like the game's own Move button, from the player's install, with our mark on it.
-- A click starts the attack-move's order mode (/moho64ui/reforged/attackmove.lua); the button shows as pressed while
-- that mode is on, whichever way it was started (the button or the key action "reforged_attack_move").
do
    local Key = 'ReforgedAttackMove'
    local AttackMove = '/moho64ui/reforged/attackmove.lua'
    local Mark = '/moho64ui/reforged/textures/attack_move_mark.png'

    local function Behavior(self, modifiers)
        import(AttackMove).Start()
        self:SetCheck(import(AttackMove).IsActive())
    end

    defaultOrdersTable[Key] = {
        helpText = 'reforged_attack_move',
        bitmapId = 'move',
        preferredSlot = 8,
        behavior = Behavior,
    }

    -- The buttons the game's CreateAltOrders adds by itself for the selection: its units' ability buttons, and the drone
    -- buttons of a drone platform's (or one drone's) drones, counted as it counts them.
    local function ExtraButtons(selection)
        local n = 0
        if not selection[1] then return 0 end
        if categories.ABILITYBUTTON then
            for _, u in EntityCategoryFilterDown(categories.ABILITYBUTTON, selection) do
                local data = UnitData[u:GetEntityId()]
                for _, ability in (data and data.Abilities or {}) do
                    if ability.Active ~= false then n = n + 1 end
                end
            end
        end
        local platforms = EntityCategoryFilterDown(categories.PODSTAGINGPLATFORM, selection)
        local pods = EntityCategoryFilterDown(categories.POD, selection)
        if table.getn(platforms) == 0 and table.getn(pods) == 1 then
            n = n + 1
        elseif table.getn(platforms) == 1 then
            n = n + math.min(2, table.getn(GetAssistingUnitsList(platforms) or {}))
        end
        return n
    end

    -- whether the selection gets the button: it can move and attack, and the panel's second half has room for one more
    -- after the game's own
    local function Fits(availableOrders, availableToggles, selection)
        local canMove, canAttack, alt = false, false, 0
        for i = 1, table.getn(availableOrders) do
            local o = availableOrders[i]
            if o == 'RULEUCC_Move' then canMove = true elseif o == 'RULEUCC_Attack' then canAttack = true end
            if defaultOrdersTable[o] and not commonOrders[o] then alt = alt + 1 end
        end
        for i = 1, table.getn(availableToggles) do
            local t = availableToggles[i]
            if defaultOrdersTable[t] and not commonOrders[t] then alt = alt + 1 end
        end
        if not (canMove and canAttack) then return false end
        return alt + ExtraButtons(selection) + 1 <= numSlots - firstAltSlot + 1
    end

    local SetAvailableOrdersBeforeAttackMove = SetAvailableOrders
    function SetAvailableOrders(availableOrders, availableToggles, newSelection)
        local orders = availableOrders
        local ok, fits = pcall(Fits, availableOrders or {}, availableToggles or {}, newSelection or {})
        if ok and fits and import('/moho64ui/reforged/mode.lua').Vanilla() then fits = false end  -- (a Vanilla game: /moho64ui/reforged/mode.lua)
        if ok and fits then
            orders = {}
            for i = 1, table.getn(availableOrders) do orders[i] = availableOrders[i] end
            table.insert(orders, Key)
        elseif not ok then
            WARN("Reforged: the attack-move button: " .. tostring(fits))
        end
        SetAvailableOrdersBeforeAttackMove(orders, availableToggles, newSelection)
        local button = orderCheckboxMap and orderCheckboxMap[Key]
        if button then
            local mark = Bitmap(button, Mark)
            mark.Width:Set(20)
            mark.Height:Set(20)
            LayoutHelpers.AtRightTopIn(mark, button, 5, 5)
            mark:DisableHitTest()
            button.ReforgedMark = mark
            button:SetCheck(import(AttackMove).IsActive())
        end
    end

    -- the button pressed while the mode is on, however it was started (registered with the game's own, once the panel
    -- is made: commandmode.lua and this file import each other)
    local SetupOrdersControlBeforeAttackMove = SetupOrdersControl
    function SetupOrdersControl(parent, mfd)
        local bg = SetupOrdersControlBeforeAttackMove(parent, mfd)
        CM.AddStartBehavior(function(mode, data)
            local button = orderCheckboxMap and orderCheckboxMap[Key]
            if button then button:SetCheck(import(AttackMove).IsOurs(mode, data)) end
        end)
        CM.AddEndBehavior(function(mode, data)
            local button = orderCheckboxMap and orderCheckboxMap[Key]
            if button and import(AttackMove).IsOurs(mode, data) then button:SetCheck(false) end
        end)
        return bg
    end

    -- (for the tests) the button as the panel has it now, or nil
    function ReforgedAttackMoveButton()
        return orderCheckboxMap and orderCheckboxMap[Key] or nil
    end
    ReforgedExtraButtons = ExtraButtons
end

-- [supcom-fork] Reforged's engineering drone button (ours, 2026-12-01; requested: the UEF commander's
-- helper drones as a lobby option for every faction). With the lobby option ReforgedDrones = 'all',
-- a selection that holds a commander of a faction other than the UEF gets this button: a click buys an engineering
-- drone for each such commander that has room for one (two at most), the simulation's ReforgedDrone (our hook of
-- /lua/SimCallbacks.lua). The UEF commander keeps the game's own drone upgrades. The button is the panel's own Assist
-- picture with the word Drone on it; it comes before the attack-move button when the panel's second half has room for
-- only one of them.
do
    local Key = 'ReforgedDrone'

    local function On()
        local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
        return info and info.Options and info.Options.ReforgedDrones == 'all'
    end

    local function Behavior(self, modifiers)
        SimCallback({ Func = 'ReforgedDrone', Args = {} }, true)
        self:SetCheck(false)
    end

    defaultOrdersTable[Key] = {
        helpText = 'reforged_drone',
        bitmapId = 'guard',   -- (the game's own Assist picture; it has no "custom" one)
        preferredSlot = 9,
        behavior = Behavior,
    }

    local function Fits(availableOrders, availableToggles, selection)
        if not On() or SessionIsReplay() then return false end
        local commanders = EntityCategoryFilterDown(categories.COMMAND - categories.UEF, selection)
        if not commanders[1] then return false end
        local alt = 0
        for i = 1, table.getn(availableOrders) do
            local o = availableOrders[i]
            if defaultOrdersTable[o] and not commonOrders[o] then alt = alt + 1 end
        end
        for i = 1, table.getn(availableToggles) do
            local t = availableToggles[i]
            if defaultOrdersTable[t] and not commonOrders[t] then alt = alt + 1 end
        end
        return alt + ReforgedExtraButtons(selection) + 1 <= numSlots - firstAltSlot + 1
    end

    local SetAvailableOrdersBeforeDrone = SetAvailableOrders
    function SetAvailableOrders(availableOrders, availableToggles, newSelection)
        local orders = availableOrders
        local ok, fits = pcall(Fits, availableOrders or {}, availableToggles or {}, newSelection or {})
        if ok and fits and import('/moho64ui/reforged/mode.lua').Vanilla() then fits = false end  -- (a Vanilla game: /moho64ui/reforged/mode.lua)
        if ok and fits then
            orders = {}
            for i = 1, table.getn(availableOrders) do orders[i] = availableOrders[i] end
            table.insert(orders, Key)
        elseif not ok then
            WARN("Reforged: the drone button: " .. tostring(fits))
        end
        SetAvailableOrdersBeforeDrone(orders, availableToggles, newSelection)
        local button = orderCheckboxMap and orderCheckboxMap[Key]
        if button then
            local label = UIUtil.CreateText(button, "Drone", 10, UIUtil.bodyFont)
            label:SetColor('ffe8f0ff')
            label:SetDropShadow(true)
            label:DisableHitTest()
            LayoutHelpers.AtHorizontalCenterIn(label, button)
            LayoutHelpers.AtBottomIn(label, button, 4)
            button.ReforgedLabel = label
        end
    end

    -- (for the tests) the button as the panel has it now, or nil
    function ReforgedDroneButton()
        return orderCheckboxMap and orderCheckboxMap[Key] or nil
    end
end

-- [supcom-fork] Hotkey labels (ours, 2026-12-01; the QoL list's "Hotkey labels"): each order button shows the key that
-- gives its order, in its corner, from the player's own key bindings (the key action its tooltip names: the game's
-- tooltips.lua keyID, as the game's tooltip adds the key to its title; our attack-move button its own action). A
-- button whose order has no key, or whose key is shared (the fire states), shows none. The Options' "Hotkey Labels"
-- turns them off.
-- ([ui-58] 2026-12-11, a player's report: "'E' is labeled for reclaim, but it doesn't actually work") The key a label
-- shows is the one that gives the order for the selection now (hotkeys.lua OrderKey: a key whose hotbuild family the
-- selection can build builds instead, its Shift twin too), and the labels are made again whenever the keys change
-- (hotkeys.lua Changed: a preset, a key bound), not only when the selection does.
do
    local function On()
        local v = import('/lua/user/prefs.lua').GetOption('reforged_hotkey_labels')
        return v == nil or v == 1 or v == true
    end

    -- "Ctrl-M" -> "C+M": short enough for a button's corner
    local short = { Ctrl = 'C', Shift = 'S', Alt = 'A' }
    local function Label(key)
        local parts = {}
        for token in string.gfind(key, '[^-]+') do table.insert(parts, token) end
        local last = table.remove(parts)
        local ok, name = pcall(function() return import('/lua/ui/dialogs/keybindings.lua').formatkeyname(last) end)
        local text = (ok and name and name ~= '') and name or last
        if string.len(text) > 5 then text = string.sub(text, 1, 5) end
        for i = table.getn(parts), 1, -1 do text = (short[parts[i]] or parts[i]) .. '+' .. text end
        return text
    end

    -- the key action a button's order is given by: the one its tooltip names (the game's tooltips.lua keyID), our
    -- attack-move button its own; nil for none or a shared one (the fire states' 'mode')
    local function ActionOf(name, button, tips)
        if name == 'ReforgedAttackMove' then return 'reforged_attack_move' end
        local help = button._data and button._data.helpText
        local action = help and tips[help] and tips[help].keyID
        if not action or action == '' or action == 'mode' then return nil end
        return action
    end

    -- every order button's label made again (the old ones gone first)
    function ReforgedRefreshKeyLabels()
        for _, button in orderCheckboxMap or {} do
            if button.ReforgedKeyLabel then
                pcall(button.ReforgedKeyLabel.Destroy, button.ReforgedKeyLabel)
                button.ReforgedKeyLabel = nil
            end
            button.ReforgedKey, button.ReforgedKeyAction = nil, nil
        end
        local ok, why = pcall(function()
            local tips = import('/lua/ui/help/tooltips.lua').Tooltips or {}
            for name, button in orderCheckboxMap or {} do button.ReforgedKeyAction = ActionOf(name, button, tips) end
            if not On() or import('/moho64ui/reforged/mode.lua').Vanilla() then return end
            local HK = import('/moho64ui/reforged/hotkeys.lua')
            local map = import('/lua/keymap/keymapper.lua').GetCurrentKeyMap() or {}
            for name, button in orderCheckboxMap or {} do
                local key = HK.OrderKey(button.ReforgedKeyAction, map)
                if key then
                    local label = UIUtil.CreateText(button, Label(key), 10, UIUtil.bodyFont)
                    label:SetColor('ffe8eef2')
                    label:SetDropShadow(true)
                    label:DisableHitTest()
                    LayoutHelpers.AtLeftTopIn(label, button, 6, 4)
                    button.ReforgedKeyLabel = label
                    button.ReforgedKey = key
                end
            end
        end)
        if not ok then WARN("Reforged hotkey labels: " .. tostring(why)) end
    end

    local SetAvailableOrdersBeforeLabels = SetAvailableOrders
    function SetAvailableOrders(availableOrders, availableToggles, newSelection)
        SetAvailableOrdersBeforeLabels(availableOrders, availableToggles, newSelection)
        ReforgedRefreshKeyLabels()
    end
end

-- (for the tests) the order buttons' hotkey labels now: { [order] = text }
function ReforgedKeyLabels()
    local out = {}
    for name, button in orderCheckboxMap or {} do
        if button.ReforgedKeyLabel then out[name] = button.ReforgedKeyLabel:GetText() end
    end
    return out
end

-- ([ui-58], for the tests) every order button now: { [order] = { action = its key action or nil, key = the key its
-- label shows or nil, text = the label's text or nil, help = its tooltip's id, control = the button } }
function ReforgedOrderButtons()
    local out = {}
    for name, button in orderCheckboxMap or {} do
        out[name] = {
            control = button,
            help = button._data and button._data.helpText,
            action = button.ReforgedKeyAction,
            key = button.ReforgedKey,
            text = button.ReforgedKeyLabel and button.ReforgedKeyLabel:GetText() or nil,
        }
    end
    return out
end
