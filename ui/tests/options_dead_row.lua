-- [no-dead-row] (builder bugs1, 2026-12-11) The Options menu has no "Score Screen Extras" row any more: on the original
-- game's scripts nothing read it, so it changed nothing (ui/data/stock/hook/lua/options/options.lua). In a game of
-- either mode (the game option ReforgedMode = 'vanilla' or not): no tab has the row or its key, the Interface tab keeps
-- its other rows, and the Options dialog opens, shows every tab and closes with OK, with no script error on the way.
--   moho64ui ... --stage setup --session <session.lua> --game-lua ui/tests/options_dead_row.lua
--   (work/bugs1/checks/options_row.ps1 runs it in both modes)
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

ForkThread(function()
    WaitSeconds(3)
    local info = SessionGetScenarioInfo()
    local vanilla = (info and info.Options and info.Options.ReforgedMode) == 'vanilla'
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")

    local options = import('/lua/options/options.lua').options
    local found, tabs, uiRows = {}, 0, 0
    for tab, t in options do
        if type(t) == 'table' and type(t.items) == 'table' then
            tabs = tabs + 1
            for _, item in t.items do
                if item.key == 'remaster_score_extras' or item.title == "Score Screen Extras" then
                    table.insert(found, tostring(tab) .. ":" .. tostring(item.key))
                end
                if tab == 'ui' and item.type ~= 'header' then uiRows = uiRows + 1 end
            end
        end
    end
    check("the option tabs are there", tabs >= 4, true)
    check("no tab has a Score Screen Extras row", table.concat(found, " "), "")
    check("the Interface tab keeps its other rows", uiRows > 0, true)

    local Dialog = import('/lua/ui/dialogs/options.lua')
    local made, why = pcall(Dialog.CreateDialog, GetFrame(0))
    check("the Options dialog opens", made and "yes" or tostring(why), "yes")
    WaitSeconds(0.5)
    local buttons = Dialog.RemasterOptionsTabButtons and Dialog.RemasterOptionsTabButtons(GetFrame(0)) or {}
    check("with its tabs", table.getn(buttons) >= 4, true)
    local clicked, shown = 0, 0
    for _, b in buttons do
        if not b:IsHidden() then
            shown = shown + 1
            local ok, err = pcall(b.OnClick, b)
            if ok then clicked = clicked + 1 else LOG("TEST note: a tab's click: " .. tostring(err)) end
        end
        WaitSeconds(0.3)
    end
    check("every tab shown in turn", clicked, shown)
    local ok = false
    GetFrame(0):ApplyFunction(function(control)
        if not ok and control.label and control.label.GetText and control.label:GetText() == LOC("<LOC _Ok>") and control.OnClick then ok = control end
    end)
    check("the dialog's OK", ok ~= false, true)
    if ok then ok:OnClick() end
    WaitSeconds(1)
    local profile = import('/lua/user/prefs.lua').GetFromCurrentProfile('options') or {}
    check("OK keeps no value for the row", profile.remaster_score_extras, nil)

    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
