-- [wishes2, PR-67] An on / off switch for the economy panel's click-to-upgrade extractor buttons (Upgrade T1, Upgrade T2):
--   1. the Options' Interface tab has "Extractor Upgrade Buttons", a toggle, On at first;
--   2. On: with tech 1 extractors in the game the two buttons are shown under the extractor counts and a click on Upgrade T1
--      upgrades one idle extractor (the panel's own click handler, the economy stood in for as reforged_qol does);
--   3. Off: the counts stay, both buttons are hidden and the panel's back is only as wide as the text (no click can upgrade);
--      On again: the buttons are back.
--   (a Vanilla game, -Options ReforgedMode=vanilla: no economy panel, nothing to switch)
-- Run by run_test60.ps1 -ThreeArmies -Callbacks (the test callback TestSpawn). Every check logs "TEST ok ..." or
-- "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

ForkThread(function()
    WaitSeconds(5)
    local hud = import('/moho64ui/reforged/hud.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local cdr = GetArmyAvatars()[1]
    if import('/moho64ui/reforged/mode.lua').Vanilla() then
        -- a Vanilla game has no Reforged in-game information, so no economy panel and no buttons to switch
        check("Vanilla: no economy panel", hud.State.created, false)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the in-game information is up", hud.State.created, true)
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- 1. the option
    local item
    for _, it in import('/lua/options/options.lua').options.ui.items do
        if it.key == 'reforged_extractor_buttons' then item = it end
    end
    check("the Interface tab has the option", item ~= nil, true)
    check("it is a toggle with Off and On", item and item.type == 'toggle' and table.getn(item.custom.states) == 2, true)
    check("it is On at first", item and item.default, 1)
    check("its title", item and item.title, 'Extractor Upgrade Buttons')
    check("no option set: the switch reads On", hud.OptionOn('reforged_extractor_buttons'), true)

    -- 2. On
    local home = cdr:GetPosition()
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb1103', army = 1, x = home[1] + 12, z = home[3] + 12, count = 3 } }, false)
    WaitSeconds(3)
    local up1, up2 = hud.EconomyButtons()
    check("the panel's two buttons are there", up1 ~= nil and up2 ~= nil, true)
    check("On: Upgrade T1 shown", up1 and not up1:IsHidden(), true)
    local RealEconomy = _G.GetEconomyTotals
    _G.GetEconomyTotals = function()
        return { income = { MASS = 100, ENERGY = 1000 }, lastUseRequested = { MASS = 0, ENERGY = 0 }, stored = { MASS = 0, ENERGY = 0 } }
    end
    local told = hud.UpgradeExtractors(1, 1)
    _G.GetEconomyTotals = RealEconomy
    check("On: a click on Upgrade T1 upgrades one extractor", told, 1)

    -- 3. Off
    Prefs.SetOption('reforged_extractor_buttons', 0)
    WaitSeconds(3)
    check("Off: the switch reads Off", hud.OptionOn('reforged_extractor_buttons'), false)
    check("Off: Upgrade T1 hidden", up1 and up1:IsHidden(), true)
    check("Off: Upgrade T2 hidden", up2 and up2:IsHidden(), true)
    check("Off: the extractor counts are still there", hud.State.economy ~= nil and (hud.State.economy[1] or 0) >= 3, true)
    local panel = hud.EconomyPanel()
    check("Off: the panel's back ends at its text", panel and panel.back.Right() <= panel.text.Right() + 8, true)
    Prefs.SetOption('reforged_extractor_buttons', 1)
    WaitSeconds(3)
    check("On again: Upgrade T1 shown", up1 and not up1:IsHidden(), true)
    LOG("TEST done: " .. failed .. " failed")
end)
