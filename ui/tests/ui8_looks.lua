-- [ui8] (2026-12-20; players' reports: 14.12 "the pause icon is too large", 15.12 "unfinished buildings have icons", "drones cover the
-- screen", PR-137 "shells hard to see zoomed out", 15.12 point 4 "bold borders round the HQ") The four Options rows and their console
-- variables (/moho64ui/reforged/lookopts.lua; ENGINE CHANGE: the program must be the ui8 build), and the frame iconbadge.lua draws round
-- an HQ factory's icon. Run as a Reforged or a Vanilla game (cheats on, tools/run_test60.ps1 -Callbacks).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function near(what, got, want)
    check(what, type(got) == 'number' and math.abs(got - want) < 0.001, true)
end
ForkThread(function()
    WaitSeconds(4)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local Prefs = import('/lua/user/prefs.lua')
    local LO = import('/moho64ui/reforged/lookopts.lua')
    local R = import('/moho64ui/reforged/locru.lua')
    local rows = {}
    for _, it in import('/lua/options/options.lua').options.ui.items do if it.key then rows[it.key] = it end end
    local keys = { 'reforged_pause_icon', 'reforged_unfinished_icons', 'reforged_drone_display', 'reforged_shot_marks', 'reforged_deposit_marks', 'reforged_planned_look' }  -- (the last two: fix-ui2)
    -- the game's start put the console variables
    local l = moho64ui_Looks()
    if vanilla then
        for _, k in keys do check("Vanilla: no row " .. k, rows[k], nil) end
        near("Vanilla: pause icon as the original", l.pauseMarkSize, 1)
        near("Vanilla: unfinished icons as the original", l.unfinishedDim, 1)
        near("Vanilla: drone display normal", l.droneMode, 0)
        near("Vanilla: projectile marks as the original", l.shotMarkSize, 1)
        near("Vanilla: mass marks as the original (fix-ui2)", l.depositMarks, 0)
        near("Vanilla: planned buildings as the original (fix-ui2)", l.plannedLook, 0)
        -- a profile that has the Reforged values saved still gets the original's in a Vanilla game
        Prefs.SetOption('reforged_pause_icon', 35)
        Prefs.SetOption('reforged_drone_display', 2)
        LO.Apply()
        l = moho64ui_Looks()
        near("Vanilla: the saved pause size is ignored", l.pauseMarkSize, 1)
        near("Vanilla: the saved drone display is ignored", l.droneMode, 0)
    else
        local want = { reforged_pause_icon = 75, reforged_unfinished_icons = 50, reforged_drone_display = 1, reforged_shot_marks = 150, reforged_deposit_marks = 1, reforged_planned_look = 1 }
        for _, k in keys do
            local row = rows[k]
            check("the row exists: " .. k, row ~= nil, true)
            if row then
                check("  default " .. tostring(want[k]), row.default, want[k])
                check("  a tip", string.len(row.tip) > 40, true)
                local def = false
                for _, s in row.custom.states do if s.key == row.default then def = true end end
                check("  the default is one of its states", def, true)
                R.Config.language = 'ru'
                check("  Russian title", string.find(R.Text(row.title) or '', '[\208\209]') ~= nil, true)
                check("  Russian tip", string.find(R.Text(row.tip) or '', '[\208\209]') ~= nil, true)
                for _, s in row.custom.states do
                    if string.sub(s.text, 1, 5) ~= '<LOC ' then
                        check("  Russian state " .. s.text, string.find(R.Text(s.text) or '', '[\208\209]') ~= nil, true)
                    end
                end
                R.Config.language = 'en'
            end
        end
        near("at first: the pause mark three quarters of the original's", l.pauseMarkSize, 0.75)
        near("at first: unfinished symbols at half", l.unfinishedDim, 0.5)
        near("at first: drones faded", l.droneMode, 1)
        near("at first: projectile marks 1.5 times", l.shotMarkSize, 1.5)
        near("at first: clear mass marks (fix-ui2)", l.depositMarks, 1)
        near("at first: clear planned buildings (fix-ui2)", l.plannedLook, 1)
        Prefs.SetOption('reforged_pause_icon', 100)
        Prefs.SetOption('reforged_unfinished_icons', 100)
        Prefs.SetOption('reforged_drone_display', 0)
        Prefs.SetOption('reforged_shot_marks', 100)
        Prefs.SetOption('reforged_deposit_marks', 0)
        Prefs.SetOption('reforged_planned_look', 0)
        LO.Apply()
        l = moho64ui_Looks()
        near("Original look of the mass marks: 0", l.depositMarks, 0)
        near("Original look of the planned buildings: 0", l.plannedLook, 0)
        near("Original size: 1", l.pauseMarkSize, 1)
        near("Unfinished Off: 1", l.unfinishedDim, 1)
        near("Drones Normal: 0", l.droneMode, 0)
        near("Marks Normal: 1", l.shotMarkSize, 1)
        Prefs.SetOption('reforged_pause_icon', 35)
        Prefs.SetOption('reforged_unfinished_icons', 25)
        Prefs.SetOption('reforged_drone_display', 2)
        Prefs.SetOption('reforged_shot_marks', 200)
        LO.Apply()
        l = moho64ui_Looks()
        near("Tiny: 0.35", l.pauseMarkSize, 0.35)
        near("Faint: 0.25", l.unfinishedDim, 0.25)
        near("Hidden: 2", l.droneMode, 2)
        near("Largest: 2", l.shotMarkSize, 2)
        -- the console clamps nonsense
        ConExecute("remaster_pause_icon_size 7")
        ConExecute("remaster_shot_marks 0.1")
        ConExecute("remaster_deposit_marks 9")
        ConExecute("remaster_planned_look -3")
        l = moho64ui_Looks()
        near("a mass mark look above 1 is 1", l.depositMarks, 1)
        near("a planned building look below 0 is 0", l.plannedLook, 0)
        near("a pause size above 1 is 1", l.pauseMarkSize, 1)
        near("projectile marks below 1 are 1", l.shotMarkSize, 1)
        Prefs.SetOption('reforged_pause_icon', 75)
        Prefs.SetOption('reforged_unfinished_icons', 50)
        Prefs.SetOption('reforged_drone_display', 1)
        Prefs.SetOption('reforged_shot_marks', 150)
        Prefs.SetOption('reforged_deposit_marks', 1)
        Prefs.SetOption('reforged_planned_look', 1)
        LO.Apply()
    end
    -- HQ frame (iconbadge.lua): made on an HQ factory's icon, hidden on another, nothing in a Vanilla game
    local B = import('/moho64ui/reforged/iconbadge.lua')
    local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
    local holder = Bitmap(GetFrame(0))
    holder.Left:Set(100) holder.Top:Set(100) holder.Width:Set(48) holder.Height:Set(48)
    holder:SetSolidColor('ff202020')
    local hq, sup
    for id, bp in __blueprints do
        local f = bp.ReforgedFactory
        if type(id) == 'string' and type(f) == 'table' and f.kind == 'hq' and not hq then hq = id end
        if type(id) == 'string' and type(f) == 'table' and f.kind == 'support' and not sup then sup = id end
    end
    if vanilla then
        check("Vanilla: no HQ factories", hq, nil)
        B.Mark(holder, holder, 'uab0201', 10)
        check("Vanilla: no frame", holder.ReforgedFrame, nil)
    else
        check("an HQ factory blueprint exists", hq ~= nil, true)
        local text, color, border = B.Label(hq)
        check("the HQ word", text, 'HQ')
        check("the HQ frame is bold (3 pixels)", border, 3)
        B.Mark(holder, holder, hq, 10)
        check("the frame is made: four edges", holder.ReforgedFrame and table.getn(holder.ReforgedFrame), 4)
        local shown = 0
        for _, e in holder.ReforgedFrame do if not e:IsHidden() then shown = shown + 1 end end
        check("  all four shown", shown, 4)
        local e1, e3 = holder.ReforgedFrame[1], holder.ReforgedFrame[3]
        LOG("TEST note: icon " .. holder.Width() .. " x " .. holder.Height() .. ", top edge " .. e1.Width() .. " x " .. e1.Height() .. ", left edge " .. e3.Width() .. " x " .. e3.Height())
        check("  the top edge is as wide as the icon and 3 high", e1.Width() == holder.Width() and e1.Height() == 3, true)
        check("  the left edge is as high as the icon and 3 wide", e3.Height() == holder.Height() and e3.Width() == 3, true)
        check("  the edges lie on the icon's corner", e1.Left() == holder.Left() and e1.Top() == holder.Top() and e3.Left() == holder.Left(), true)
        B.Mark(holder, holder, sup, 10)
        shown = 0
        for _, e in holder.ReforgedFrame do if not e:IsHidden() then shown = shown + 1 end end
        check("a support factory has no frame", shown, 0)
        local _, _, sb = B.Label(sup)
        check("  Label gives it none", sb, nil)
        B.Mark(holder, holder, hq, 10)
        shown = 0
        for _, e in holder.ReforgedFrame do if not e:IsHidden() then shown = shown + 1 end end
        check("an HQ again: the frame is back", shown, 4)
        local _, _, ab = B.Label('rrl0312')
        check("the new T3 AA unit has a 2 pixel frame", ab, 2)
        local _, _, nb = B.Label('uel0301')
        check("an ordinary unit has none", nb, nil)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
