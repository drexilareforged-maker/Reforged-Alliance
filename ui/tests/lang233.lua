-- (ours, 2026-12-28; TODO 233 "there is no language selection option in the game settings") The Options' Language row, in the front end.
--   /lang233 one    a copy with one language: the row is there, names it and offers nothing else
--   /lang233 set    a copy with a second one (de): German chosen in the dialog, kept in the preferences
--   /lang233 reset  a start on preferences with German chosen: "Reset to defaults" gives Automatic
--   /lang233 other  a start on preferences with German and two profiles that never had the row: both show it, choosing the other keeps it
--   /lang233 after  the next start on the same preferences: the texts come from it, the row shows it, then Automatic again
local case = (GetCommandLineArg("/lang233", 1) or {})[1] or "one"
local picture = (GetCommandLineArg("/lang233_picture", 1) or {})[1]
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(3)
    local D, logic = import('/lua/ui/dialogs/options.lua'), import('/lua/options/optionslogic.lua')
    LOG("TEST note: the game's language is '" .. tostring(__language) .. "', the preference '" .. tostring(GetPreference('options_overrides.language', '')) .. "'")
    if case == "after" then
        check("the next start speaks it", __language, "de")
        check("its texts are the game's", LOC("<LOC _Yes>Yes"), "Ja (Pruefung)")
        check("a text it lacks is English", LOC("<LOC no_such_key_233>Plain"), "Plain")
    end
    if case == "reset" or case == "other" then
        local function pref() return GetPreference('options_overrides.language', '') end
        check("the row shows the language in use", logic.GetCurrent().reforged_language, "de")
        if case == "other" then  -- (as the profile dialog's OK does it: lua/ui/dialogs/profile.lua)
            local old = table.deepcopy(logic.GetCurrent())
            SetPreference('profile.current', 2)
            logic.SetCurrent(logic.GetCurrent(), old)
            check("the other profile keeps it", pref() .. " " .. tostring(logic.GetCurrent().reforged_language), "de de")
        end
        logic.ResetToDefaults()
        check("a reset gives Automatic", pref() .. " " .. tostring(logic.GetCurrent().reforged_language), " auto")
        LOG("TEST done: " .. failed .. " failed")
        WaitSeconds(1)
        ExitApplication()
        return
    end
    D.CreateDialog(GetFrame(0))
    WaitSeconds(0.5)
    local dialog = D.RemasterOptionsTabButtons(GetFrame(0))[1]:GetParent()
    dialog.remasterSearchEdit:SetText('language') WaitSeconds(0.5)
    local item = logic.FindOptionItem('reforged_language')
    check("the row is there", item ~= nil, true)
    if item then
        local keys = '' for _, s in item.custom.states do keys = keys .. s.key .. '=' .. s.text .. ' ' end
        LOG("TEST note: offered: " .. keys)
        check("offered as many as the copy has, and Automatic", table.getn(item.custom.states), case == "one" and 1 or 3)
        check("the row is drawn", item.control ~= nil and not IsDestroyed(item.control), true)
        check("it shows what is chosen", logic.GetCurrent().reforged_language, case == "after" and "de" or "auto")
        if picture then moho64ui_CaptureForTests(picture) WaitSeconds(1) end
        if case ~= "one" then
            local want = case == "set" and "de" or "auto"
            local new = table.deepcopy(logic.GetCurrent())
            new.reforged_language = want
            logic.SetCurrent(new)
            WaitSeconds(0.5)
            check("chosen, it is the game's preference", GetPreference('options_overrides.language', '?'), case == "set" and "de" or "")
            check("and the profile's option", logic.GetCurrent().reforged_language, want)
        end
    end
    dialog.cancelBtn.OnClick(dialog.cancelBtn) WaitSeconds(0.5)
    if case == "set" then check("Cancel afterwards takes nothing back", GetPreference('options_overrides.language', '?'), "de") end
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(1)
    ExitApplication()
end)
