-- The commander's upgrade tabs (fix 39, 2026-12-09; a long-time player's report: "the ACU upgrade menu is broken: all
-- upgrades are now located in one place"). In the construction panel's enhancement tab each slot tab (Back, the left
-- arm, the right arm) lists only its own slot's upgrades, as in the original game, for every faction's commander and
-- support commander; an upgrade clicked on each slot's tab is ordered (the order is that upgrade's, the unit's queue
-- holds it, its work begins). Everything through the mouse, as a player clicks. With the option "Commander Upgrades on
-- One Bar" turned on (reforged_upgrades_all_slots = 1 in the profile, and /allslots on the command line) every slot
-- tab lists every slot's upgrades in a Reforged game, and still only its own in a Vanilla one.
-- Run: work/panels/run.ps1 -Test upgrade_slots.lua [-Faction 1..4] [-Scale 2] [-Options 'ReforgedMode=vanilla']
-- [-Prefs 'reforged_upgrades_all_slots = 1' -GameArgs '/allslots'] [-Window -GameArgs '/shots,<folder>'], or
-- tools/reforged_tests.ps1 -Test upgrade_slots.lua (cheats on: the units come by the test callback TestSpawn).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function arg(name)
    local a = GetCommandLineArg(name, 1)
    return a and a[1]
end

ForkThread(function()
    WaitSeconds(5)
    local C = import('/lua/ui/game/construction.lua')
    local EnhanceCommon = import('/lua/enhancementcommon.lua')
    local vanilla = false
    pcall(function() vanilla = import('/moho64ui/reforged/mode.lua').Vanilla() end)
    local option = import('/lua/user/prefs.lua').GetOption('reforged_upgrades_all_slots')
    local allSlots = GetCommandLineArg('/allslots', 0) and true or false
    local shots = arg('/shots')
    local scale = moho64ui_InterfaceScale and moho64ui_InterfaceScale() or 1
    LOG(string.format("TEST note: %s game, option reforged_upgrades_all_slots %s, interface scale %s, every slot's upgrades expected on each tab: %s",
        vanilla and 'Vanilla' or 'Reforged', tostring(option), tostring(scale), tostring(allSlots and not vanilla)))
    if allSlots then
        check("the option is on as the profile says", option, 1)
    else
        check("Commander Upgrades on One Bar is off on a new profile", option, 0)
    end
    local wantAll = allSlots and not vanilla

    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("the player's commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    local own = cdr:GetBlueprint().BlueprintId
    -- the other factions' commanders and every faction's support commander, the player's own
    local ids = { 'uel0001', 'ual0001', 'url0001', 'xsl0001', 'uel0301', 'ual0301', 'url0301', 'xsl0301' }
    for i, id in ids do
        if id ~= own then
            SimCallback({ Func = 'TestSpawn', Args = { bp = id, army = GetFocusArmy(), x = home[1] - 28 + 7 * i, z = home[3] + 18, count = 1 } }, false)
        end
    end
    WaitSeconds(3)
    local units = {}
    UISelectionByCategory('ALLUNITS', false, false, false, false)
    for _, u in GetSelectedUnits() or {} do units[u:GetBlueprint().BlueprintId] = u end
    SelectUnits(nil)
    WaitSeconds(0.3)

    local function click(control)
        local x, y = control.Left() + control.Width() / 2, control.Top() + control.Height() / 2
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.05)
        moho64ui_MouseButton('Left', true, x, y)
        moho64ui_MouseButton('Left', false, x, y)
        WaitSeconds(0.05)
    end
    -- the upgrades a slot has (no removal, none the game's options restrict), sorted
    local function slotUpgrades(bp, slot)
        local restricted = {}
        for _, e in EnhanceCommon.GetRestricted() or {} do restricted[e] = true end
        local list = {}
        for name, e in bp.Enhancements or {} do
            if type(e) == 'table' and e.Slot == slot and not string.find(name, 'Remove') and not restricted[name] then
                table.insert(list, name)
            end
        end
        table.sort(list)
        return list
    end
    local function allUpgrades(bp)
        local list = {}
        for _, slot in { 'Back', 'LCH', 'RCH' } do
            for _, n in slotUpgrades(bp, slot) do table.insert(list, n) end
        end
        table.sort(list)
        return list
    end

    for _, id in ids do
        local u = units[id]
        check(id .. " is there", u ~= nil, true)
        if u then
            local bp = u:GetBlueprint()
            SelectUnits({ u })
            WaitSeconds(0.6)
            local tab = C.controls.enhancementTab
            check(id .. ": the enhancement tab is offered", tab and not tab:IsDisabled(), true)
            if tab then click(tab) end
            WaitSeconds(0.4)
            check(id .. ": the enhancement tab is chosen", tab and tab:IsChecked(), true)
            local slotsSeen = {}
            for slot in (bp.Enhancements or {}).Slots or {} do table.insert(slotsSeen, slot) end
            table.sort(slotsSeen)
            local tabs = {}
            for _, t in C.controls.tabs or {} do if t.ID and not t:IsHidden() then table.insert(tabs, t.ID) end end
            table.sort(tabs)
            check(id .. ": a tab for each slot", table.concat(tabs, ','), table.concat(slotsSeen, ','))
            -- the order a click gives, as the panel hands it to the program
            local orders = {}
            local IssueCommandBefore = IssueCommand
            IssueCommand = function(command, data, clear)
                if command == 'UNITCOMMAND_Script' and type(data) == 'table' then table.insert(orders, tostring(data.Enhancement)) end
                return IssueCommandBefore(command, data, clear)
            end
            for _, t in C.controls.tabs or {} do
                local slot = t.ID
                if slot == 'Back' or slot == 'LCH' or slot == 'RCH' then
                    -- (the slot before's upgrade stopped first, before this tab is looked at: the work seen next is
                    -- this one's, and the panel's refresh the stop brings comes before any scrolling)
                    IssueCommand('UNITCOMMAND_Stop')
                    local w = 0
                    while w < 3 and (u:GetWorkProgress() or 0) > 0 do
                        WaitSeconds(0.1)
                        w = w + 0.1
                    end
                    WaitSeconds(0.3)
                    click(t)
                    WaitSeconds(0.4)
                    check(id .. " " .. slot .. ": its tab is chosen", t:IsChecked(), true)
                    local listed, shownSlots = {}, {}
                    for _, d in C.controls.choices.DisplayData or {} do
                        if d.type == 'enhancement' then table.insert(listed, d.id) end
                    end
                    table.sort(listed)
                    -- the icons in view: their slots, and the first of this slot's that can be ordered
                    local function inView()
                        local first = nil
                        for _, c in C.controls.choices.Items or {} do
                            if not c:IsHidden() and c.Data and c.Data.type == 'enhancement' then
                                shownSlots[c.Data.enhTable.Slot] = true
                                if not first and c.Data.enhTable.Slot == slot and not c.Data.Disabled and not c.Data.Selected then first = c end
                            end
                        end
                        return first
                    end
                    local firstOrderable = inView()
                    local slotsShown = {}
                    for s in shownSlots do table.insert(slotsShown, s) end
                    table.sort(slotsShown)
                    if wantAll then
                        check(id .. " " .. slot .. ": the tab lists every slot's upgrades", table.concat(listed, ','), table.concat(allUpgrades(bp), ','))
                    else
                        check(id .. " " .. slot .. ": the tab lists its own slot's upgrades and no other", table.concat(listed, ','), table.concat(slotUpgrades(bp, slot), ','))
                        check(id .. " " .. slot .. ": every icon shown is of this slot", table.concat(slotsShown, ','), slot)
                    end
                    if shots and id == own then
                        local file = string.format('%s\\upgrades-%s-%s-%s.png', shots, id, slot, tostring(scale))
                        LOG("TEST note: picture " .. file .. " " .. tostring(moho64ui_InterfacePng(file)))
                    end
                    -- order the first upgrade of this slot the tab offers, with a click on its icon; scrolled into view
                    -- with the panel's own arrows if it is out of it (with every slot on one bar at a large interface
                    -- scale the right arm's come last, past the panel's end)
                    local scrolls = 0
                    for _, arrow in { 'scrollMax', 'scrollMin' } do
                        local b = C.controls[arrow]
                        local n = 0
                        while not firstOrderable and b and not b:IsHidden() and n < 20 do
                            click(b)
                            WaitSeconds(0.1)
                            n = n + 1
                            scrolls = scrolls + 1
                            firstOrderable = inView()
                        end
                    end
                    if scrolls > 0 then LOG(string.format("TEST note: %s %s: %d clicks on the panel's arrows to bring an upgrade of this slot into view", id, slot, scrolls)) end
                    check(id .. " " .. slot .. ": an upgrade to order is shown", firstOrderable ~= nil, true)
                    if firstOrderable then
                        local want = firstOrderable.Data.id
                        local n = table.getn(orders)
                        click(firstOrderable)
                        WaitSeconds(0.2)
                        check(id .. " " .. slot .. ": the click orders " .. want, orders[n + 1], want)
                        check(id .. " " .. slot .. ": an upgrade of this slot", bp.Enhancements[want] and bp.Enhancements[want].Slot, slot)
                        local queued = 0
                        for _, c in u:GetCommandQueue() or {} do if c.type == 'Script' then queued = queued + 1 end end
                        check(id .. " " .. slot .. ": the unit's queue holds the order", queued >= 1, true)
                        local waited = 0
                        while waited < 4 and not ((u:GetWorkProgress() or 0) > 0) do
                            WaitSeconds(0.2)
                            waited = waited + 0.2
                        end
                        check(id .. " " .. slot .. ": the unit begins its work", (u:GetWorkProgress() or 0) > 0, true)
                    end
                end
            end
            IssueCommand = IssueCommandBefore
            IssueCommand('UNITCOMMAND_Stop')
            WaitSeconds(0.3)
            SelectUnits(nil)
            WaitSeconds(0.3)
        end
    end
    LOG("TEST done: " .. failed .. " failed")
end)
