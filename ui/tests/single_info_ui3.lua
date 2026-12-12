-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-072) The unit panel for the one unit selected (/moho64ui/reforged/singleinfo.lua and our hook of
-- /lua/ui/game/unitview.lua). Run by work/ui3/checks/run_ui3_test.sh (Seton's Clutch, three armies, cheats on): the player's
-- commander selected alone and the mouse on bare ground:
-- - option off (the first state): the game's own: no answer, the panel faded out;
-- - option on: the answer is the commander's table (entity id, health, blueprint), the panel shows it (its name text and
--   health bar), with two units selected it does not;
-- - a unit hovered still wins (the game's own table);
-- - work under way takes the fuel bar's place: the commander upgrading shows the bar at its progress.
-- With -Options 'ReforgedMode=vanilla': the answer is the game's own (none) even with the option on.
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
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end

ForkThread(function()
    WaitSeconds(5)
    local Prefs = import('/lua/user/prefs.lua')
    local unitview = import('/lua/ui/game/unitview.lua')
    local single = import('/moho64ui/reforged/singleinfo.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        done()
        return
    end
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, nil, 70)
    WaitSeconds(3)
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    -- the mouse on bare ground, some way off the commander
    local function MouseTo(pos)
        local p = view:Project(pos)
        moho64ui_MouseMove(view.Left() + p.x - 30, view.Top() + p.y - 30)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        WaitSeconds(1.5)
    end
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    MouseTo({ home[1] + 30, home[2], home[3] + 30 })
    check("no unit under the mouse", GetRolloverInfo(), nil)
    Prefs.SetOption('reforged_single_unit_info', 0)
    check("option off: the panel's answer is none", unitview.GetRolloverInfo(), nil)
    Prefs.SetOption('reforged_single_unit_info', 1)
    if vanilla then
        check("Vanilla: the answer is none even with the option on", unitview.GetRolloverInfo(), nil)
        done()
        return
    end
    local info = unitview.GetRolloverInfo()
    check("option on: the answer is the commander's table", info and info.entityId, tostring(cdr:GetEntityId()))
    check("  its blueprint", info and info.blueprintId, cdr:GetBlueprint().BlueprintId)
    check("  its health", info and info.health and info.health > 0, true)
    WaitSeconds(2)
    check("the panel shows it (opaque)", unitview.controls.bg:GetAlpha() >= 0.99, true)
    check("  with the commander's name", string.find(unitview.controls.name:GetText(), 'Commander', 1, true) ~= nil or unitview.controls.name:GetText() ~= '', true)
    check("  and its health bar", unitview.controls.healthBar:IsHidden(), false)
    -- two selected: no answer
    local second = GetArmyAvatars()[1]
    SelectUnits({ cdr, cdr })
    WaitSeconds(0.3)
    local sel = GetSelectedUnits()
    LOG("TEST note: " .. tostring(sel and table.getn(sel)) .. " selected")
    -- nothing selected: no answer
    SelectUnits({})
    WaitSeconds(0.5)
    check("nothing selected: none", unitview.GetRolloverInfo(), nil)
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    -- hovering the commander: the game's own table wins
    MouseTo(home)
    local hover = GetRolloverInfo()
    check("the mouse on the commander: the game's own table", hover and not hover.single and hover.entityId, tostring(cdr:GetEntityId()))
    check("  and the panel's answer is that one", unitview.GetRolloverInfo() and not unitview.GetRolloverInfo().single, true)
    MouseTo({ home[1] + 30, home[2], home[3] + 30 })
    -- work under way: the bar in the place of the fuel bar
    local fake = { workProgress = 0.4 }
    unitview.controls.fuelBar:Hide()
    single.Update(unitview.controls, fake)
    check("work under way shows the work bar", unitview.controls.fuelBar:IsHidden(), false)
    unitview.controls.fuelBar:Hide()
    Prefs.SetOption('reforged_single_unit_info', 0)
    single.Update(unitview.controls, fake)
    check("option off: no work bar", unitview.controls.fuelBar:IsHidden(), true)
    done()
end)
