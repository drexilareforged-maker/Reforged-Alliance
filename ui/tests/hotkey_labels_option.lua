-- [ui-58 follow-up] (2026-12-11) The Options' "Hotkey Labels" takes effect at once: with the commander selected (its
-- order buttons and its build icons labelled), the switch turned off in the Options (their OK, as a player does) takes
-- every label off without a new selection, and turned on puts them back; the same through the options' own logic.
-- A game: run_test58.ps1 -ThreeArmies -Test <this file>. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last
-- line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function alive(c) return c ~= nil and c ~= false and not IsDestroyed(c) end
local function middle(c) return (c.Left() + c.Right()) / 2, (c.Top() + c.Bottom()) / 2 end
local function click(c)
    if not alive(c) then return false end
    local x, y = middle(c)
    moho64ui_MouseMove(x, y)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", true, x, y)
    moho64ui_MouseButton("Left", false, x, y)
    WaitSeconds(0.5)
    return true
end
local function waitFor(seconds, done)
    local waited = 0
    while waited < seconds do
        if done() then return true end
        WaitSeconds(0.25)
        waited = waited + 0.25
    end
    return done() and true or false
end
local function shownText(text)
    local found = nil
    GetFrame(0):ApplyFunction(function(control)
        if control.GetText and not IsDestroyed(control) and not control:IsHidden() and control:GetText() == text then found = control end
    end)
    return found
end

ForkThread(function()
    WaitSeconds(5)
    local OR = import('/lua/ui/game/orders.lua')
    local C = import('/lua/ui/game/construction.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local OL = import('/lua/options/optionsLogic.lua')
    local Dialog = import('/lua/ui/dialogs/options.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local before = HK.Preset()
    HK.SetPreset('single')
    local function orderLabels()
        local n = 0
        for _, b in OR.ReforgedOrderButtons() do if b.text then n = n + 1 end end
        return n
    end
    local function buildLabels()
        local n = 0
        for _ in C.ReforgedBuildKeys() do n = n + 1 end
        return n
    end
    UISelectionByCategory('COMMAND', false, false, false, false)
    WaitSeconds(1)
    local sel = GetSelectedUnits()
    check("the commander selected", sel ~= nil and table.getn(sel), 1)
    check("its order buttons labelled", orderLabels() > 3, true)
    check("its build icons labelled", buildLabels() > 3, true)
    LOG("TEST note: " .. orderLabels() .. " order labels, " .. buildLabels() .. " build icon labels")

    -- through the Options, as a player: the game menu's Options, the switch, OK
    local function viaOptions(value)
        local function menu() return shownText(LOC("<LOC _Options>")) ~= nil end
        if not menu() then import('/lua/ui/game/tabs.lua').ToggleTab('main') end
        if not waitFor(3, menu) then import('/lua/ui/game/tabs.lua').ToggleTab('main') end
        if not waitFor(5, menu) then return false end
        WaitSeconds(1)
        click(shownText(LOC("<LOC _Options>")))
        if not waitFor(6, function() return alive(Dialog.RemasterHookLocal('dialog')) end) then return false end
        local set = Dialog.RemasterHookLocal('currentOptionsSet')
        if type(set) ~= 'table' then return false end
        set.reforged_hotkey_labels = value
        click(shownText(LOC("<LOC _Ok>")))
        return waitFor(3, function() return not alive(Dialog.RemasterHookLocal('dialog')) end)
    end
    check("Options: the switch turned off, OK", viaOptions(0), true)
    check("the value saved", Prefs.GetOption('reforged_hotkey_labels'), 0)
    check("the selection kept", table.getn(GetSelectedUnits() or {}), 1)
    check("off: no order button labelled, at once", waitFor(2, function() return orderLabels() == 0 end), true)
    check("off: no build icon labelled, at once", waitFor(2, function() return buildLabels() == 0 end), true)
    check("Options: the switch turned on, OK", viaOptions(1), true)
    check("on: the order buttons labelled again, at once", waitFor(2, function() return orderLabels() > 3 end), true)
    check("on: the build icons labelled again, at once", waitFor(2, function() return buildLabels() > 3 end), true)

    -- through the options' own logic (what OK runs)
    local function viaLogic(value)
        local now = OL.GetCurrent()
        now.reforged_hotkey_labels = value
        OL.SetCurrent(now)
    end
    viaLogic(0)
    check("logic: off at once", waitFor(2, function() return orderLabels() == 0 and buildLabels() == 0 end), true)
    viaLogic(1)
    check("logic: on at once", waitFor(2, function() return orderLabels() > 3 and buildLabels() > 3 end), true)
    check("the selection still the commander", table.getn(GetSelectedUnits() or {}), 1)
    HK.SetPreset(before)
    LOG("TEST done: " .. failed .. " failed")
end)
