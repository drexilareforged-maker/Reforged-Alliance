-- (ours, 2026-12-29; TODO 256) Upgrades in a row by plain clicks, selected once: a commander (three clicks), a support commander,
-- three support commanders at once; a step before the clicked one; one taken back by a right click; the tooltip's line.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function Run()
    WaitSeconds(4)
    local E = import('/moho64ui/reforged/enhance.lua')
    local C = import('/lua/ui/game/construction.lua')
    local EC = import('/lua/enhancementcommon.lua')
    local V = import('/lua/ui/game/unitviewDetail.lua')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local function got(u)
        local t = {}
        for _, id in EC.GetEnhancements(u:GetEntityId()) or {} do table.insert(t, id) end
        table.sort(t)
        return table.concat(t, ' ')
    end
    local function click(id) C.OnClickHandler({ Data = { type = 'enhancement', id = id } }, { Left = true }) WaitSeconds(0.4) end
    local function wait(units, want, limit)
        local t0 = GetGameTimeSeconds()
        while GetGameTimeSeconds() - t0 < limit do
            local all = true
            for _, u in units do if got(u) ~= want then all = false end end
            if all then break end
            WaitSeconds(0.5)
        end
        return math.floor(GetGameTimeSeconds() - t0)
    end
    SimCallback({ Func = 'Upgrades256', Args = { army = GetFocusArmy(), x = home[1], z = home[3] } })
    WaitSeconds(2)
    SelectUnits({ cdr }) WaitSeconds(0.5)
    C.controls.enhancementTab:SetCheck(true) WaitSeconds(0.3)
    -- 1. the tooltip's line, on an icon of the tab
    local tab = C.GetTabByID and C.GetTabByID('Back')
    if tab then tab:SetCheck(true) WaitSeconds(0.3) end
    local function Lines()
        local t = {}
        for _, v in V.View.Description.Value do if v:GetText() ~= '' then table.insert(t, v:GetText()) end end
        return t
    end
    local function hover(grid, kind, id)
        for _, c in grid.Items or {} do
            local d = c.Data
            if d and d.type == kind and (not id or d.id == id or d.enhancement == id) and not c:IsHidden() then
                C.OnRolloverHandler(c, 'enter')
                WaitSeconds(0.5)
                return true
            end
        end
        return false
    end
    check("an icon of the tab", hover(C.controls.choices, 'enhancement'), true)
    local t = Lines()
    check("the tooltip's last line", string.gsub(t[table.getn(t)] or "", " $", "") .. "", "Click more upgrades: they are done one after another.")
    moho64ui_CaptureForTests('D:/sc64-build/r107/h/out/keys-pics/upgrades256-tip.png') WaitSeconds(0.3)
    -- 2. the commander, three clicks, never selected again
    click('LeftPod') click('AdvancedEngineering') click('HeavyAntiMatterCannon')
    SelectUnits({ cdr }) WaitSeconds(0.3)
    C.controls.enhancementTab:SetCheck(true) WaitSeconds(0.3)
    check("the commander: three clicks, three queued", E.QueuedText(cdr), 'LeftPod AdvancedEngineering HeavyAntiMatterCannon')
    check("a queued one under the mouse", hover(C.controls.secondaryChoices, 'reforgedenh', 'AdvancedEngineering'), true)
    t = Lines()
    check("its last line", string.gsub(t[table.getn(t)] or "", " $", "") .. "", "Right click: take it out of the queue.")
    moho64ui_CaptureForTests('D:/sc64-build/r107/h/out/keys-pics/upgrades256-queue.png') WaitSeconds(0.3)
    SelectUnits(nil)
    LOG("TEST note: the commander's three after " .. wait({ cdr }, 'AdvancedEngineering HeavyAntiMatterCannon LeftPod', 60) .. " s")
    check("the commander: all three fitted, nothing selected", got(cdr), 'AdvancedEngineering HeavyAntiMatterCannon LeftPod')
    -- 3. support commanders
    SelectUnits(nil)
    local all = {}
    UISelectionByCategory('SUBCOMMANDER', false, false, false, false) WaitSeconds(0.5)
    for _, u in GetSelectedUnits() or {} do table.insert(all, u) end
    check("four support commanders", table.getn(all), 4)
    local names = {}
    for id, e in all[1]:GetBlueprint().Enhancements do
        if type(e) == 'table' and e.Slot and not string.find(id, 'Remove') then table.insert(names, id .. '(' .. e.Slot .. (e.Prerequisite and '<' .. e.Prerequisite or '') .. ')') end
    end
    table.sort(names)
    LOG("TEST note: its upgrades: " .. table.concat(names, ' '))
    local one, three = all[1], { all[2], all[3], all[4] }
    SelectUnits({ one }) WaitSeconds(0.5)
    -- (a step before the clicked one comes by itself: the shield before the field; one more; and one taken back)
    click('ShieldGeneratorField') click('ResourceAllocation') click('SensorRangeEnhancer')
    check("a support commander: the step before comes first", E.QueuedText(one), 'Shield ShieldGeneratorField ResourceAllocation SensorRangeEnhancer')
    C.controls.enhancementTab:SetCheck(true) WaitSeconds(0.3)
    local function right(id)
        for _, c in C.controls.secondaryChoices.Items or {} do
            if c.Data and c.Data.type == 'reforgedenh' and c.Data.enhancement == id then C.OnClickHandler(c, { Right = true }) WaitSeconds(0.6) return true end
        end
        return false
    end
    check("a right click on the third", right('ResourceAllocation'), true)
    check("it alone is gone", E.QueuedText(one), 'Shield ShieldGeneratorField SensorRangeEnhancer')
    check("a right click on the one under way", right('Shield'), true)
    check("it is gone and the step after it too", E.QueuedText(one), 'SensorRangeEnhancer')
    check("its orders agree", table.getn(one:GetCommandQueue()), 1)
    SelectUnits(three) WaitSeconds(0.5)
    click('Shield') click('ResourceAllocation') click('SensorRangeEnhancer')
    for i, u in three do LOG("TEST note: of three, " .. i .. ": " .. E.QueuedText(u)) end
    SelectUnits(nil)
    LOG("TEST note: one: " .. wait({ one }, 'SensorRangeEnhancer', 40) .. " s, three: " .. wait(three, 'ResourceAllocation SensorRangeEnhancer Shield', 110) .. " s")
    check("the support commander: only what was left", got(one), 'SensorRangeEnhancer')
    for i, u in three do check("three at once, number " .. i, got(u), 'ResourceAllocation SensorRangeEnhancer Shield') end
end
local over = false
ForkThread(function()
    Run()
    over = true
    LOG("TEST done: " .. failed .. " failed")
end)
-- (a limit of its own: an error ends the thread above without a word)
ForkThread(function()
    WaitSeconds(240)
    if not over then LOG("TEST FAIL not at its end after 240 s") LOG("TEST done: 1 failed") end
end)
