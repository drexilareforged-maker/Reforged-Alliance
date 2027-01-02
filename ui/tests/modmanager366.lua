-- (TODO 366, test only; the front end) the game's Mod Manager: every row's description stays in its row, a cut one has its whole text as a
-- tip. Arguments: /pics <path's start>.
ForkThread(function()
    local pics = (GetCommandLineArg('/pics', 1) or { 'pic' })[1]
    local failed, passed = 0, 0
    local function check(what, good, got) if good then passed = passed + 1 LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. " got " .. tostring(got)) end end
    local function shot(name) moho64ui_CaptureForTests(pics .. "-" .. name .. ".png") WaitSeconds(0.4) end
    WaitSeconds(4)
    local made, M = {}, import('/lua/maui/multilinetext.lua').MultiLineText
    local manager = import('/lua/ui/dialogs/modmanager.lua')
    local long = {}
    for uid, mod in import('/lua/mods.lua').AllSelectableMods() do table.insert(long, mod) end
    LOG("TEST note: " .. table.getn(long) .. " mods")
    manager.CreateDialog(GetFrame(0), false, function() end, true)
    WaitSeconds(1)
    local cut = manager.ReforgedCutRows or {}
    check('some descriptions are cut', table.getn(cut) > 0, table.getn(cut))
    local worst, dots, wide = -100, true, -1000
    -- (a row outside the list's view has no place yet: the list goes down to show each)
    local group, seen = cut[1].row:GetParent(), 0
    local looked = {}
    local function look()
        for i, c in cut do
            if not looked[i] and not c.row:IsHidden() then
                looked[i] = true
                seen = seen + 1
                local d = c.desc
                local n = table.getn(d._text)
                worst = math.max(worst, d._text[n].Bottom() - c.row.Bottom())
                if string.sub(d._text[n]:GetText(), -3) ~= '...' then dots = false end
                for _, t in d._text do wide = math.max(wide, t:GetStringAdvance(string.gsub(t:GetText(), '%s+$', '')) - d.Width()) end
            end
        end
    end
    look()
    for top = 2, table.getn(long) do group:ScrollSetTop('Vert', top) WaitSeconds(0.05) look() end
    shot('end')
    group:ScrollSetTop('Vert', 1)
    WaitSeconds(0.2)
    check('every cut row was looked at', seen == table.getn(cut), seen)
    LOG("TEST note: " .. seen .. " cut rows, the lowest line ends " .. (-worst) .. " above its row's end")
    check('the last line ends in its row', worst <= 0, worst)
    check('a cut text ends in dots', dots)
    check('no line wider than its place', wide <= 1, wide)
    shot('mods')
    for _, c in cut do
        -- (a mod that needs another one asks first: not that)
        local needs = import('/lua/mods.lua').GetDependencies(c.row.modInfo.uid)
        if not c.row:IsHidden() and not needs.missing and not needs.requires and not needs.conflicts then
            moho64ui_MouseMove(c.row.Left() + 300, c.row.Top() + 20) WaitSeconds(0.2) moho64ui_MouseMove(c.row.Left() + 304, c.row.Top() + 22) WaitSeconds(1.2)
            check('the tip', import('/lua/ui/game/tooltip.lua').ReforgedTooltipTitle() == LOC(c.row.modInfo.name), import('/lua/ui/game/tooltip.lua').ReforgedTooltipTitle())
            shot('tip')
            local was = c.row.active
            moho64ui_MouseButton('Left', true, c.row.Left() + 304, c.row.Top() + 22, '') moho64ui_MouseButton('Left', false, c.row.Left() + 304, c.row.Top() + 22, '') WaitSeconds(0.3)
            check('a click still chooses it', c.row.active ~= was)
            break
        end
    end
    LOG("TEST done: " .. failed .. " failed, " .. passed .. " passed")
end)
