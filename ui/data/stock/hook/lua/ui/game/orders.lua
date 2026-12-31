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

-- [Q3-ui2] (2026-12-11) The Stop button through /moho64ui/reforged/orderkeys.lua (ui.md F-ui-030): a missile silo with a
-- missile part-built is paused instead, the missile kept; while S is the soft stop's key a plain click is a soft stop
-- and a Shift click the Stop. A Vanilla game's button as the game's.
do
    local stop = defaultOrdersTable and defaultOrdersTable['RULEUCC_Stop']
    if stop then
        local StopBehaviorBefore = stop.behavior
        stop.behavior = function(self, modifiers)
            local done = false
            local ok, why = pcall(function()
                if import('/moho64ui/reforged/mode.lua').Vanilla() then return end
                import('/moho64ui/reforged/orderkeys.lua').StopButton(modifiers)
                done = true
            end)
            if not ok then WARN("Reforged stop: " .. tostring(why)) end
            if done then
                self:SetCheck(false)
            else
                StopBehaviorBefore(self, modifiers)
            end
        end
    end
end

-- [supcom-fork] Reforged's snipe mode on the Attack button (ours, 2026-12-11; built from the
-- clean-room notes only). A right click on the Attack button puts the selected units in snipe mode, or takes them out
-- of it when every one is in it already (/moho64ui/reforged/targeting.lua); a left click stays the Attack order. The
-- button wears a small red mark while every selected unit is in snipe mode, the game's own question mark while only
-- some are; its tip tells of the right click. Not in a Vanilla game.
do
    local Targeting = '/moho64ui/reforged/targeting.lua'
    local function Vanilla() return import('/moho64ui/reforged/mode.lua').Vanilla() end

    local attack = defaultOrdersTable.RULEUCC_Attack
    local AttackBehavior = attack.behavior
    attack.behavior = function(self, modifiers)
        if modifiers and modifiers.Right and not Vanilla() then
            import(Targeting).ToggleSnipe()
            return
        end
        return AttackBehavior(self, modifiers)
    end

    -- the marks of the button for the units' state ('all', 'mixed', 'none')
    local function Mark(button, units)
        if not button or IsDestroyed(button) then return end
        local state = (not button:IsDisabled()) and import(Targeting).SnipeState(units) or 'none'
        if not button.ReforgedSnipe then
            if state == 'none' then return end
            local red = Bitmap(button)
            red:SetSolidColor('ffe8262a')
            red.Width:Set(8)
            red.Height:Set(8)
            LayoutHelpers.AtRightTopIn(red, button, 7, 7)
            red:DisableHitTest()
            local mixed = Bitmap(button, UIUtil.UIFile('/game/orders-panel/question-mark_bmp.dds'))
            LayoutHelpers.AtRightTopIn(mixed, button, 3, 6)
            mixed:DisableHitTest()
            button.ReforgedSnipe = { red = red, mixed = mixed }
        end
        local m = button.ReforgedSnipe
        if state == 'all' then m.red:Show() else m.red:Hide() end
        if state == 'mixed' then m.mixed:Show() else m.mixed:Hide() end
        button.ReforgedSnipeState = state
    end

    local SetAvailableOrdersBeforeSnipe = SetAvailableOrders
    function SetAvailableOrders(availableOrders, availableToggles, newSelection)
        SetAvailableOrdersBeforeSnipe(availableOrders, availableToggles, newSelection)
        if Vanilla() then return end
        local ok, why = pcall(function()
            local button = orderCheckboxMap and orderCheckboxMap.RULEUCC_Attack
            if not button then return end
            button._curHelpText = import(Targeting).AttackTip()
            Mark(button, newSelection)
        end)
        if not ok then WARN("Reforged snipe mode: " .. tostring(why)) end
    end

    -- (the sets change a beat after the order: the marks follow)
    pcall(function()
        import(Targeting).SetWatcher('attack button', function()
            if Vanilla() then return end
            local button = orderCheckboxMap and orderCheckboxMap.RULEUCC_Attack
            if button then Mark(button, currentSelection or {}) end
        end)
    end)

    -- (for the tests) the Attack button's snipe state as shown: 'all', 'mixed', 'none', or nil without a button; and
    -- the button itself, to be clicked
    function ReforgedSnipeShown()
        local button = orderCheckboxMap and orderCheckboxMap.RULEUCC_Attack
        return button and (button.ReforgedSnipeState or 'none') or nil
    end
    function ReforgedAttackButtonForTests()
        return orderCheckboxMap and orderCheckboxMap.RULEUCC_Attack or nil
    end
end

-- [supcom-fork] Reforged's support units spread over the selection (ours, 2026-12-11; built
-- from the clean-room notes only): a right click on the Assist button gives each selected shield, stealth field and
-- scout a share of the rest of the selection to guard, then leaves only those selected
-- (/moho64ui/reforged/distribute.lua); a left click stays the Assist order. The button's tip tells of the right click.
-- Not in a Vanilla game.
do
    local Distribute = '/moho64ui/reforged/distribute.lua'
    local function Vanilla() return import('/moho64ui/reforged/mode.lua').Vanilla() end

    local guard = defaultOrdersTable.RULEUCC_Guard
    local GuardBehavior = guard.behavior
    guard.behavior = function(self, modifiers)
        if modifiers and modifiers.Right and not Vanilla() then
            import(Distribute).DistributeAssisters()
            return
        end
        return GuardBehavior(self, modifiers)
    end

    local SetAvailableOrdersBeforeAssisters = SetAvailableOrders
    function SetAvailableOrders(availableOrders, availableToggles, newSelection)
        SetAvailableOrdersBeforeAssisters(availableOrders, availableToggles, newSelection)
        if Vanilla() then return end
        local ok, why = pcall(function()
            local button = orderCheckboxMap and orderCheckboxMap.RULEUCC_Guard
            if button then button._curHelpText = import(Distribute).GuardTip() end
        end)
        if not ok then WARN("Reforged assisters: " .. tostring(why)) end
    end

    -- (for the tests) the Assist button, to be clicked
    function ReforgedGuardButtonForTests()
        return orderCheckboxMap and orderCheckboxMap.RULEUCC_Guard or nil
    end
end

-- [supcom-fork] (2026-12-11, builder fact) A carrier's auto-deploy (clean-room F-sim-377): a right click on the deploy
-- button of a selection holding carriers turns their auto-deploy on or off (/moho64ui/reforged/mobilefactories.lua);
-- the left click, and any click for other units, does what the game's does. Not in a Vanilla game.
do
    local order = defaultOrdersTable and defaultOrdersTable.RULEUCC_Transport
    local TransportBefore = order and order.behavior
    if TransportBefore then
        order.behavior = function(self, modifiers)
            if modifiers and modifiers.Right then
                local ok, done = pcall(function()
                    return import('/moho64ui/reforged/mobilefactories.lua').ToggleAutoDeploy(currentSelection)
                end)
                if not ok then WARN("Reforged auto-deploy: " .. tostring(done)) end
                if ok and done then
                    self:SetCheck(false)
                    return
                end
            end
            return TransportBefore(self, modifiers)
        end
    end

    -- (for the tests) the Unload button
    function ReforgedUnloadButtonForTests()
        return orderCheckboxMap and orderCheckboxMap.RULEUCC_Transport or nil
    end
end

-- [supcom-fork] (2026-12-11, builder fact) Mobile factories (clean-room F-sim-374): a selection of mobile factories
-- with their factory modules gets a button that selects the modules (their build queue, rally point and orders); a
-- selection of factory modules one that selects their units (/moho64ui/reforged/mobilefactories.lua, Others). It
-- takes slot 12 when free, else the first free one of the panel's second half, and stays out when that half is full.
-- Not in a Vanilla game.
do
    local Key = 'ReforgedSelectOther'
    local MF = '/moho64ui/reforged/mobilefactories.lua'

    defaultOrdersTable[Key] = {
        helpText = 'reforged_select_factory',
        bitmapId = 'production',
        preferredSlot = 12,
        behavior = function(self, modifiers)
            self:SetCheck(false)
            local ok, others = pcall(function() return import(MF).Others(currentSelection) end)
            if ok and others and others[1] then SelectUnits(others) end
        end,
    }

    -- room for one more button in the panel's second half, after the game's own
    local function Fits(availableOrders, availableToggles, selection)
        local alt = 0
        for i = 1, table.getn(availableOrders) do
            local o = availableOrders[i]
            if defaultOrdersTable[o] and not commonOrders[o] then alt = alt + 1 end
        end
        for i = 1, table.getn(availableToggles) do
            local t = availableToggles[i]
            if defaultOrdersTable[t] and not commonOrders[t] then alt = alt + 1 end
        end
        local extra = ReforgedExtraButtons
        if extra then alt = alt + extra(selection) end
        return alt + 1 <= numSlots - firstAltSlot + 1
    end

    local SetAvailableOrdersBeforeMobileFactories = SetAvailableOrders
    function SetAvailableOrders(availableOrders, availableToggles, newSelection)
        local orders = availableOrders
        local ok, why = pcall(function()
            local others, kind = import(MF).Others(newSelection)
            if not others or not Fits(availableOrders or {}, availableToggles or {}, newSelection or {}) then return end
            defaultOrdersTable[Key].helpText = kind == 'unit' and 'reforged_select_unit' or 'reforged_select_factory'
            orders = {}
            for i = 1, table.getn(availableOrders) do orders[i] = availableOrders[i] end
            table.insert(orders, Key)
        end)
        if not ok then WARN("Reforged mobile factories: the select button: " .. tostring(why)) end
        return SetAvailableOrdersBeforeMobileFactories(orders, availableToggles, newSelection)
    end

    -- (for the tests) the button as the panel has it now, or nil
    function ReforgedSelectOtherButton()
        return orderCheckboxMap and orderCheckboxMap[Key] or nil
    end
end

-- [Q3-ui2] (2026-12-11) Reforged's automatic overcharge button (ours, from clean-room F-sim-214): a selection that holds a
-- commander with the second overcharge weapon (the four commanders, and the Seraphim support commander once it has its
-- Overcharge enhancement) gets one more button in the panel's second half, the game's own Overcharge picture with the
-- word Auto on it. A click turns the automatic overcharge on for the selected units that have it, or off when every one is
-- on (/moho64ui/reforged/autooc.lua); the button is pressed while every one of them is on, as the simulation says
-- (Sync.ReforgedAutoOC, our hook of /lua/UserSync.lua). It comes before the attack-move and drone buttons when the
-- panel's second half has room for only some of them. Not in a Vanilla game.
do
    local Key = 'ReforgedAutoOvercharge'
    local AutoOC = '/moho64ui/reforged/autooc.lua'

    local function Behavior(self, modifiers)
        local want = import(AutoOC).Toggle()
        self:SetCheck(want == true)
    end

    defaultOrdersTable[Key] = {
        helpText = 'reforged_auto_overcharge',
        bitmapId = 'overcharge',
        preferredSlot = 10,
        behavior = Behavior,
    }

    local function Fits(availableOrders, availableToggles, selection)
        if SessionIsReplay() or not import(AutoOC).ShowsButton(selection) then return false end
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

    -- [ocframe] (2026-12-27; a player's wish of 2026-12-22, sheet No. 120: "a green border while auto-overcharge is on") The
    -- pressed picture alone is hard to tell from the button under the mouse: a green frame lies on it while every selected
    -- unit that can has it on.
    local function Frame(button, on)
        local frame = button.ReforgedFrame
        if not frame then
            if not on then return end
            frame = {}
            for i = 1, 4 do
                local line = Bitmap(button)
                line:SetSolidColor('ff48e868')
                line:DisableHitTest()
                line.Depth:Set(function() return button.Depth() + 6 end)
                frame[i] = line
            end
            local function Edge(line, left, top, right, bottom)
                line.Left:Set(left)
                line.Top:Set(top)
                line.Right:Set(right)
                line.Bottom:Set(bottom)
            end
            local l, t = function() return button.Left() + 4 end, function() return button.Top() + 4 end
            local r, b = function() return button.Right() - 4 end, function() return button.Bottom() - 4 end
            Edge(frame[1], l, t, r, function() return t() + 2 end)
            Edge(frame[2], l, function() return b() - 2 end, r, b)
            Edge(frame[3], l, t, function() return l() + 2 end, b)
            Edge(frame[4], function() return r() - 2 end, t, r, b)
            button.ReforgedFrame = frame
        end
        for _, line in frame do
            if on then line:Show() else line:Hide() end
        end
        button.ReforgedFrameOn = on   -- (for the tests)
    end

    local function Paint(selection)
        local button = orderCheckboxMap and orderCheckboxMap[Key]
        if button and not IsDestroyed(button) then
            local on = import(AutoOC).StateOf(selection) == 'all'
            button:SetCheck(on)
            Frame(button, on)
        end
    end

    local SetAvailableOrdersBeforeAutoOC = SetAvailableOrders
    function SetAvailableOrders(availableOrders, availableToggles, newSelection)
        local orders = availableOrders
        local ok, fits = pcall(Fits, availableOrders or {}, availableToggles or {}, newSelection or {})
        if ok and fits and import('/moho64ui/reforged/mode.lua').Vanilla() then fits = false end
        if ok and fits then
            orders = {}
            for i = 1, table.getn(availableOrders) do orders[i] = availableOrders[i] end
            table.insert(orders, Key)
        elseif not ok then
            WARN("Reforged: the automatic overcharge button: " .. tostring(fits))
        end
        SetAvailableOrdersBeforeAutoOC(orders, availableToggles, newSelection)
        local button = orderCheckboxMap and orderCheckboxMap[Key]
        if button then
            local label = UIUtil.CreateText(button, "Auto", 10, UIUtil.bodyFont)
            label:SetColor('ffe8f0ff')
            label:SetDropShadow(true)
            label:DisableHitTest()
            LayoutHelpers.AtHorizontalCenterIn(label, button)
            LayoutHelpers.AtBottomIn(label, button, 4)
            button.ReforgedLabel = label
            local ok2, why = pcall(Paint, newSelection or {})
            if not ok2 then WARN("Reforged: the automatic overcharge button: " .. tostring(why)) end
        end
    end

    -- (the simulation's word comes a beat after the click: the button follows it)
    pcall(function()
        import(AutoOC).SetWatcher('order button', function()
            if import('/moho64ui/reforged/mode.lua').Vanilla() then return end
            Paint(currentSelection or {})
        end)
    end)

    -- (for the tests) the button as the panel has it now, or nil
    function ReforgedAutoOverchargeButton()
        return orderCheckboxMap and orderCheckboxMap[Key] or nil
    end
end

-- [looks3] (2026-12-19, PR-129) The tooltips of the missile build buttons and of the teleport button say what a charge
-- costs (/moho64ui/reforged/chargecost.lua; Reforged games only, the game's own texts in a Vanilla game).
do
    local SetAvailableOrdersBeforeCost = SetAvailableOrders
    function SetAvailableOrders(availableOrders, availableToggles, newSelection)
        pcall(function() import('/moho64ui/reforged/chargecost.lua').Refresh(newSelection) end)
        return SetAvailableOrdersBeforeCost(availableOrders, availableToggles, newSelection)
    end
end

-- (for the tests) the orders panel's button of an order now, or nil
function ReforgedOrderButton(name)
    return orderCheckboxMap and orderCheckboxMap[name] or nil
end

-- [rules1] (2026-12-19, players' report 15.12 no. 25: "if a naval unit is ordered to surface or submerge while it is in motion,
-- the order will be ignored") In a Reforged game a Dive / Surface click without Shift (the button, and the dive keys without
-- Shift) takes effect at once: the simulation's ReforgedDiveNow turns the selected submarines to the other layer and their
-- orders go on (a Move goes on under water). With Shift held it is the game's own order, queued behind what the units are
-- doing. The game's own button is unchanged in a Vanilla game.
do
    local DiveBehaviorBefore = defaultOrdersTable.RULEUCC_Dive and defaultOrdersTable.RULEUCC_Dive.behavior

    function ReforgedDiveBehavior(self, modifiers)
        local vanilla = true
        pcall(function() vanilla = import('/moho64ui/reforged/mode.lua').Vanilla() end)
        if vanilla or not modifiers or not modifiers.Left or modifiers.Shift then
            return DiveBehaviorBefore(self, modifiers)
        end
        -- [312] (2026-12-31, a player's wish) a mixed group: the first click takes those on the surface below, those below stay;
        -- the next one brings all of them up. (One each on the way keeps going: the simulation leaves it alone.)
        local ids, up, down = {}, {}, false
        for _, u in (currentSelection or {}) do
            if not u:IsDead() then
                local id = u:GetEntityId()
                table.insert(ids, id)
                if u:IsInCategory('SUBMERSIBLE') then
                    if GetIsSubmerged({ u }) == -1 then down = true else table.insert(up, id) end
                end
            end
        end
        if down and up[1] then ids = up end
        if ids[1] then SimCallback({ Func = 'ReforgedDiveNow', Args = { Ids = ids } }) end
        self:ToggleCheck()
    end

    if DiveBehaviorBefore then defaultOrdersTable.RULEUCC_Dive.behavior = ReforgedDiveBehavior end

    local ToggleDiveOrderBefore = ToggleDiveOrder
    function ToggleDiveOrder()
        local diveCB = orderCheckboxMap and orderCheckboxMap["RULEUCC_Dive"]
        if not diveCB or not DiveBehaviorBefore then return ToggleDiveOrderBefore() end
        local shift = nil
        pcall(function() if IsKeyDown('SHIFT') then shift = true end end)
        ReforgedDiveBehavior(diveCB, { Left = true, Shift = shift })
    end
end
