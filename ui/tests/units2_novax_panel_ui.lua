-- units2 (2026-12-19) PR-93: what the build panel shows for a Novax centre: with its satellite in the queue, with the
-- satellite alive (nothing left to build), after the commander was selected before (does the commander's list stay?).
-- Run as the game of tools/reforged_tests.ps1 with -SimTest units2_rich_sim.lua (cheats on; TestSpawn, TestRich).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(6)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local C = import('/lua/ui/game/construction.lua')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    -- what the panel's grid shows (the ids of its items that are shown)
    local function shown()
        local ids = {}
        local items = C.controls.choices.Items
        for i = 1, 400 do
            local it = items and items[i]
            if not it then break end
            if it.Data and it.Data.id and not it:IsHidden() then table.insert(ids, tostring(it.Data.id)) end
        end
        return table.concat(ids, ',')
    end
    local function state(tag)
        WaitSeconds(1)
        local g = shown()
        LOG("TEST note: " .. tag .. ": construction tab disabled " .. tostring(C.controls.constructionTab:IsDisabled()) ..
            ", checked " .. tostring(C.controls.constructionTab:IsChecked()) .. ", grid shows [" .. g .. "]")
        return g
    end
    SimCallback({ Func = 'TestRich', Args = { army = 1 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'xeb2402', army = 1, x = home[1] + 30, z = home[3] + 30, count = 1 } }, false)
    WaitSeconds(3)
    UISelectionByCategory('ALLUNITS', false, false, false, false)
    local c
    for _, u in GetSelectedUnits() or {} do
        if u:GetBlueprint().BlueprintId == 'xeb2402' then c = u end
    end
    SelectUnits(nil)
    check('centre found', c ~= nil, true)
    if not c then LOG("TEST done: " .. failed .. " failed") return end
    SelectUnits({ cdr })
    state('the commander selected')
    SelectUnits({ c })
    local g = state('the centre selected (its satellite queued or building)')
    if vanilla then
        check('Vanilla (the game\'s own centre builds nothing): no build list', g ~= 'ueb0101,ueb0102,ueb0103,ueb1103,ueb1101,ueb2101,ueb2104,ueb2109,ueb5101', true)
    else
        check('the grid shows the centre\'s satellite, not the commander\'s list', g, 'xea0002')
    end
    -- the satellite is finished and out
    for i = 1, 40 do
        WaitSeconds(3)
        local orders, toggles, cats = GetUnitCommandData({ c })
        local list = cats and EntityCategoryGetUnitList(cats) or {}
        if table.getn(list) == 0 then break end
    end
    SelectUnits({ cdr })
    state('the commander selected again')
    SelectUnits({ c })
    local g2 = state('the centre selected, its satellite out')
    check('with its satellite out the centre offers nothing to build (its own icon shown)', g2, 'xeb2402')
    SelectUnits({ c })
    state('the centre selected again (the same selection)')
    LOG("TEST done: " .. failed .. " failed")
end)
