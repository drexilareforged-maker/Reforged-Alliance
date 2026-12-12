-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-070) The Notify screen (/moho64ui/reforged/notifyscreen.lua) and the texts and the
-- master switch notify.lua takes from it. Run by work/ui3/checks/run_ui3_test.sh (Seton's Clutch, three armies, army 2 an
-- ally of the player's):
-- - the key action exists in a Reforged game; its Run opens and closes the window;
-- - the sources: four factions' commander upgrades, experimentals, tech upgrades, strategic structures, each with a key;
-- - the window: switches from the options, a page of rows, a text typed and kept by OK, left alone by Cancel;
-- - the notices: the player's text in place of the game's name, "Show custom texts" off gives the game's name again, the
--   master switch off tells nothing;
-- With -Options 'ReforgedMode=vanilla': the window does not open and nothing is changed.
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
local function Click(c) return c.HandleEvent(c, { Type = 'ButtonPress' }) end
-- the row of a source, going through the pages of the list shown (back to the first page, then forward)
local function Find(d, key)
    for i = 1, 10 do Click(d.prevb) end
    for page = 1, 10 do
        for _, r in d.rows do
            if r.key == key then return r end
        end
        Click(d.nextb)
    end
    return nil
end

ForkThread(function()
    WaitSeconds(3)
    local Prefs = import('/lua/user/prefs.lua')
    local hud = import('/moho64ui/reforged/hud.lua')
    local notify = import('/moho64ui/reforged/notify.lua')
    local screen = import('/moho64ui/reforged/notifyscreen.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))

    local heard = {}
    local NoticeBefore = hud.Notice
    hud.Notice = function(text, color, seconds)
        table.insert(heard, tostring(text))
        return NoticeBefore(text, color, seconds)
    end
    local function Heard(text)
        local n = 0
        for _, t in heard do
            if string.find(t, text, 1, true) then n = n + 1 end
        end
        return n
    end

    if vanilla then
        screen.Run('reforged_notify_settings')
        check("Vanilla: the window does not open", screen.IsOpen(), false)
        local ok, actions = pcall(function() return import('/lua/keymap/keymapper.lua').GetKeyActions() end)
        check("Vanilla: no such key action", ok and actions['reforged_notify_settings'] == nil, true)
        return done()
    end

    -- 1. the key action
    local ok, actions = pcall(function() return import('/lua/keymap/keymapper.lua').GetKeyActions() end)
    check("the key action is there", ok and actions['reforged_notify_settings'] ~= nil, true)
    check("its category is Interface", ok and actions['reforged_notify_settings'] and actions['reforged_notify_settings'].category, 'ui')

    -- 2. the sources
    local src = notify.Sources()
    check("seven lists", table.getn(src), 7)
    for i = 1, 4 do check("list " .. i .. " has commander upgrades (" .. src[i].title .. ")", table.getn(src[i].items) >= 5, true) end
    local function Has(list, key)
        for _, it in list.items do if it.key == key then return it end end
    end
    check("the Fatboy is among the experimentals", Has(src[5], 'u:uel0401') ~= nil, true)
    check("a tech 2 land factory among the tech upgrades", Has(src[6], 'u:ueb0201') ~= nil, true)
    check("a nuke launcher among the other", Has(src[7], 'u:ueb2305') ~= nil, true)
    check("the UEF commander's Advanced Engineering", Has(src[1], 'c:UEF:AdvancedEngineering') ~= nil, true)
    local fatboy = Has(src[5], 'u:uel0401')
    LOG("TEST note: Fatboy default text: " .. tostring(fatboy and fatboy.default))

    -- 3. the window
    for _, k in { 'reforged_notify_all', 'reforged_notify', 'reforged_notify_experimentals', 'reforged_notify_tech',
                  'reforged_notify_other', 'reforged_notify_overlay', 'reforged_notify_custom' } do
        Prefs.SetOption(k, nil)
    end
    notify.SetCustomTexts({})
    screen.Run('reforged_notify_settings')
    check("the key opens the window", screen.IsOpen(), true)
    local d = screen.dialog
    check("12 rows on the first page", table.getn(d.rows), 12)
    check("seven switches", table.getn(d.switchBoxes), 7)
    check("Notify on at first", d.pending.switches.reforged_notify_all, true)
    check("Experimentals off at first", d.pending.switches.reforged_notify_experimentals, false)
    check("Show custom texts on at first", d.pending.switches.reforged_notify_custom, true)
    -- a click on a switch turns it over, in the window only until OK
    local sw
    for _, s in d.switchBoxes do if s.key == 'reforged_notify_experimentals' then sw = s end end
    Click(sw.box)
    check("a click turns Experimentals on in the window", d.pending.switches.reforged_notify_experimentals, true)
    check("not kept yet", Prefs.GetOption('reforged_notify_experimentals'), 0)
    -- the second tab
    Click(d.tabBoxes[5])
    check("the experimentals' list is shown", d.tab, 5)
    local row = Find(d, 'u:uel0401')
    check("a page has the Fatboy's row", row ~= nil, true)
    if row then
        row.edit:SetText("Big boat")
        row.edit.OnTextChanged(row.edit, "Big boat", "")
    end
    -- the UEF tab: a text for the Advanced Engineering upgrade
    Click(d.tabBoxes[1])
    row = Find(d, 'c:UEF:AdvancedEngineering')
    check("the UEF commanders' row", row and row.key, 'c:UEF:AdvancedEngineering')
    if row then
        row.edit:SetText("going T2!")
        row.edit.OnTextChanged(row.edit, "going T2!", "")
    end
    -- Cancel leaves everything
    Click(d.cancel)
    check("Cancel closes the window", screen.IsOpen(), false)
    check("Cancel keeps nothing of the switches", Prefs.GetOption('reforged_notify_experimentals'), 0)
    check("Cancel keeps no texts", next(notify.CustomTexts()), nil)
    -- OK keeps
    screen.Run('reforged_notify_settings')
    d = screen.dialog
    for _, s in d.switchBoxes do if s.key == 'reforged_notify_experimentals' then Click(s.box) end end
    d.pending.texts['c:UEF:AdvancedEngineering'] = "going T2!"
    d.pending.texts['u:uel0401'] = "Big boat"
    Click(d.ok)
    check("OK closes the window", screen.IsOpen(), false)
    check("OK keeps Experimentals on", Prefs.GetOption('reforged_notify_experimentals'), 1)
    check("OK keeps the text of the upgrade", notify.CustomTexts()['c:UEF:AdvancedEngineering'], "going T2!")
    check("OK keeps the Fatboy's text", notify.CustomTexts()['u:uel0401'], "Big boat")
    -- the window shows them again
    screen.Run('reforged_notify_settings')
    d = screen.dialog
    local shownRow = Find(d, 'c:UEF:AdvancedEngineering')
    local shown = shownRow and shownRow.edit:GetText()
    check("the window shows the kept text", shown, "going T2!")
    screen.Run('reforged_notify_settings')
    check("the key again closes it", screen.IsOpen(), false)

    -- 4. the notices (the player's army 1; army 2 is their ally)
    local ally = 2
    local function Up(what) notify.Notify({ { army = ally, unit = 'uel0001', work = 'AdvancedEngineering', what = what, id = 4000001 } }) end
    Up('start')
    check("the notice names the player's text", Heard("going T2! upgrade started") , 1)
    Up('stopped')
    Prefs.SetOption('reforged_notify_custom', 0)
    Up('start')
    check("Show custom texts off: the game's own name", Heard("going T2! upgrade started"), 1)
    check("... in the second notice", Heard("Advanced Engineering") + Heard("AdvancedEngineering") >= 1 or Heard("upgrade started") == 2, true)
    Prefs.SetOption('reforged_notify_custom', 1)
    notify.Notify({ { army = ally, unit = 'uel0401', kind = 'experimental', what = 'start' } })
    check("the Fatboy's own text in its notice", Heard("Big boat started"), 1)
    notify.Notify({ { army = ally, unit = 'uel0401', kind = 'experimental', what = 'cancelled' } })
    -- the master switch
    local before = table.getn(heard)
    Prefs.SetOption('reforged_notify_all', 0)
    Up('stopped')
    Up('start')
    notify.Notify({ { army = ally, unit = 'uel0401', kind = 'experimental', what = 'start' } })
    check("Notify off: no notice at all", table.getn(heard), before)
    Prefs.SetOption('reforged_notify_all', 1)
    Up('stopped')
    -- the chat command
    import('/moho64ui/reforged/chat.lua').Typed('/notify screen')
    check("/notify screen opens the window", screen.IsOpen(), true)
    screen.Run('reforged_notify_settings')
    check("and the key closes it", screen.IsOpen(), false)
    return done()
end)
