-- (ours, 2026-12-30; TODO 298) The one score table (/moho64ui/reforged/scoretable.lua) against the two it replaces, in the
-- same game at the same tick: figures, places, clicks, folding, the photo mode, the option both ways, a watcher.
-- Run with a table of 8 players, the player the second (-PlayersFile, 4 against 4) or 16; the game option Pics = a folder and
-- a name's start for the pictures.
-- A replay of such a run: -Replay <its LastGame.SCFAReplay> (the front end launches it, then the same checks as a watcher).
if not rawget(_G, 'SessionIsActive') or not SessionIsActive() then
    local file = (GetCommandLineArg('/replay', 1) or {})[1]
    LOG("TEST note: the replay starts: " .. tostring(file and LaunchReplaySession(file)))
    return
end
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local hud, one, score, Prefs, c
local pics = SessionGetScenarioInfo().Options.Pics
if pics and SessionIsReplay() then pics = pics .. 'replay-' end
local function pic(name)
    if not pics then return end
    moho64ui_CaptureForTests(pics .. name .. '.png')
    WaitSeconds(0.4)
end
local function box(x) return string.format('%d,%d,%d,%d', x.Left(), x.Top(), x.Right(), x.Bottom()) end
local function away() moho64ui_MouseMove(500, 420) WaitSeconds(0.8) end
local function over(x, dx, dy) moho64ui_MouseMove(x.Left() + (dx or 10), x.Top() + (dy or 7)) end
local function click(x, dx, dy)
    over(x, dx, dy) WaitFrames(3)
    moho64ui_MouseButton("Left", true, x.Left() + (dx or 10), x.Top() + (dy or 7))
    moho64ui_MouseButton("Left", false, x.Left() + (dx or 10), x.Top() + (dy or 7))
    WaitSeconds(0.6)
end
local function lineOf(army) for _, l in c.armyLines do if l.armyID == army then return l end end end
local function mode(m) Prefs.SetOption('reforged_score_table', m) hud.RefreshBoard() end

-- what the two tables say, and right after it (no beat between) what the one says
local function compare(what)
    mode('two')
    score._OnBeat()
    hud.RefreshBoard()
    local list, board = {}, {}
    for _, l in c.armyLines do if l.armyID ~= 0 then list[l.armyID] = l.score:GetText() end end
    for _, r in hud.State.board do board[r.army] = r end
    local units, time, tick = c.units:GetText(), c.time:GetText(), GameTick()
    mode('one')
    score._OnBeat()
    one.Refresh()
    local bad, n = 0, 0
    for _, r in one.State.rows do
        n = n + 1
        local b = board[r.army]
        if list[r.army] ~= r.score and not r.out then bad = bad + 1 LOG('TEST note: score of ' .. r.army .. ': list ' .. tostring(list[r.army]) .. ', table ' .. tostring(r.score)) end
        if (b ~= nil) ~= (r.values ~= nil) then bad = bad + 1 LOG('TEST note: figures shown differ for ' .. r.army) end
        for k = 1, 5 do if b and r.values and b.values[k] ~= r.values[k] then bad = bad + 1 LOG('TEST note: figure ' .. k .. ' of ' .. r.army .. ': ' .. b.values[k] .. ' / ' .. r.values[k]) end end
        if b and b.shown ~= r.name then bad = bad + 1 end
        list[r.army] = nil
    end
    check(what .. ': tick ' .. tick .. ', ' .. n .. ' lines, every figure as in the two', bad, 0)
    check(what .. ': no army of the list missing', next(list), nil)
    check(what .. ': the units', c.units:GetText(), units)
    check(what .. ': the clock', c.time:GetText(), time)
end

ForkThread(function()
    WaitSeconds(4)
    hud, one, score = import('/moho64ui/reforged/hud.lua'), import('/moho64ui/reforged/scoretable.lua'), import('/lua/ui/game/score.lua')
    Prefs = import('/lua/user/prefs.lua')
    c = score.controls
    local info = SessionGetScenarioInfo()
    local T = one.Panel()
    check("the one table from the start", one.State.on and not T:IsHidden(), true)
    hud.State.ratings = { Commander = 1512.4, Bo = 803, ['Alphonse the Unbreakable Wall'] = 2210 }
    hud.State.clanTags = { Commander = 'REF', ['Alphonse the Unbreakable Wall'] = 'WALL' }
    ConExecute('WLD_GameSpeed 5')
    while GetGameTimeSeconds() < 45 do WaitSeconds(0.5) end
    ConExecute('WLD_GameSpeed 0')
    WaitSeconds(3)
    away()
    local n = table.getn(one.State.rows)
    local cut, whole = 0, true
    for _, r in one.State.rows do
        local _, _, rating = string.find(r.name, '(%[[^%[%]]+%])$')
        if r.text ~= r.name then cut = cut + 1 end
        if rating and string.sub(r.text or '', -string.len(rating)) ~= rating then whole = false LOG('TEST note: ' .. r.name .. ' shown as ' .. tostring(r.text)) end
    end
    LOG('TEST note: names shortened: ' .. cut)
    check("a name too long is shortened before its rating, the rating whole", whole, true)
    LOG('TEST note: ' .. n .. ' lines, short ' .. tostring(one.State.short) .. ', table ' .. box(T) .. ', first ' .. one.State.rows[1].name)
    pic('one')

    -- the figures, three times
    for i = 1, 3 do compare('figures ' .. i) WaitSeconds(1.3) end

    -- there and back: the two exactly as they were
    mode('two') WaitSeconds(1.5)
    local board = nil
    for i = 1, 60 do local k, v = debug.getupvalue(hud.RefreshBoard, i) if not k then break end if k == 'controls' then board = v.board end end
    local bg, tableArea = box(c.bg), T.Width() * T.Height()
    local two = (c.bgBottom.Right() - c.bgTop.Left()) * (c.bgBottom.Bottom() - c.bgTop.Top()) + board.Width() * board.Height()
    LOG('TEST note: the two: panel ' .. box(c.bgTop) .. ' to ' .. box(c.bgBottom) .. ', board ' .. box(board) .. ': ' .. two .. ' px; the one ' .. tableArea .. ' px')
    check("the two: the board shows, the one is away", not board:IsHidden() and T:IsHidden(), true)
    check("the two: every line shows", lineOf(1):IsHidden() or lineOf(2):IsHidden(), false)
    check("the one covers no more than the two", tableArea <= two, true)
    pic('two')
    mode('one') WaitSeconds(1.2)
    check("the one: the lines and the board are away", lineOf(1):IsHidden() and board:IsHidden() and not T:IsHidden(), true)
    mode('two') WaitSeconds(1.2)
    check("back again: the panel in its place and size", box(c.bg), bg)
    mode('one') WaitSeconds(1.2)
    local shut = box(T)

    -- pointing, with the real mouse
    local r1, r2 = T.lines[1], T.lines[2]
    if one.State.short then
        over(r1, 200) WaitSeconds(0.12)
        check("pointed at for a moment: still short", one.State.open, false)
        WaitSeconds(0.5)
        check("pointed at: open", one.State.open and T.Width() == one.FullWidth, true)
        check("open: the right edge where it was", tostring(T.Right()), (string.gsub(shut, '^%d+,%d+,(%d+),.*', '%1')))
        pic('open')
        away()
        check("left: short again", box(T), shut)
    else
        over(r1, 200) WaitSeconds(0.6)
        check("the whole table stays as it is under the mouse", box(T), shut)
        away()
    end

    -- (TODO 328) always full: never short, whatever the number of players; and the way it was again
    mode('full') WaitSeconds(1.2)
    check("always full: whole without the mouse", not one.State.short and T.full and T.Width() == one.FullWidth and not T.mapLine:IsHidden(), true)
    pic('full')
    over(r1, 200) WaitSeconds(0.6) away()
    check("always full: still whole when the mouse has left", T.full and T.Width() == one.FullWidth, true)
    mode('one') WaitSeconds(1.2)
    check("back to one: as before", box(T), shut)

    -- the switch, a figure under the mouse, Shift and Ctrl
    Prefs.SetToCurrentProfile('reforged_board_eco', nil) hud.RefreshBoard()
    click(T.mode, 20, 5)
    check("a click on the switch: Balance", hud.EcoMode(), 'balance')
    click(T.mode, 20, 5) click(T.mode, 20, 5)
    check("twice more: Income", hud.EcoMode(), 'income')
    local function at(r, right) return { Type = 'ButtonPress', MouseX = r.Right() - right, MouseY = r.Top() + 5, Modifiers = {} } end
    local function send(r, right, kind, mod) local e = at(r, right) e.Type = kind or e.Type if mod then e.Modifiers[mod] = true end return r.back.HandleEvent(r.back, e) end
    local mass, energy, unitsAt, scoreAt = 8 + 50 + 48 + 10, 8 + 50 + 10, 8 + 50 + 48 + 44 + 44 + 44 + 10, 20
    if GetFocusArmy() > 0 and not IsAlly(one.State.rows[2].army, GetFocusArmy()) then
        LOG('TEST note: nobody is allied: no clicks on an ally\'s line; the enemies\' scores: ' .. one.State.rows[n].score)
        if info.Options.ReforgedScores == 'team' then check("hidden scores: a dash", one.State.rows[n].score, '-') end
    elseif GetFocusArmy() > 0 then
        moho64ui_MouseMove(r2.Right() - mass, r2.Top() + 6) WaitSeconds(0.2)
        check("the mouse over a mass figure: Stored", T.mode.label:GetText(), one.Word('Stored'))
        moho64ui_MouseMove(r2.Right() - scoreAt, r2.Top() + 6) WaitSeconds(0.2)
        check("over the score: Income", T.mode.label:GetText(), one.Word('Income'))
        check("the player's line is first, the ally's next", one.State.rows[1].army == GetFocusArmy() and IsAlly(one.State.rows[2].army, GetFocusArmy()), true)
        hud.State.said = nil
        check("Ctrl on the own mass", send(r1, mass, nil, 'Ctrl') and hud.State.said, 'Give me mass')
        check("Shift on the own energy", send(r1, energy, nil, 'Shift') and hud.State.said, 'Who needs energy?')
        check("Ctrl on the ally's energy", send(r2, energy, nil, 'Ctrl') and hud.State.said, hud.Nickname(one.State.rows[2].army) .. ', give me energy')
        local shortNow = not T.full
        over(r2, 200) WaitSeconds(0.6)   -- (open, where it was short)
        hud.State.said = nil
        check("Ctrl on the ally's units", send(r2, unitsAt, nil, 'Ctrl') and hud.State.said, hud.Nickname(one.State.rows[2].army) .. ', give me an engineer')
        local last = T.lines[n]
        hud.State.said = nil
        check("an enemy's line: Ctrl on the units says nothing", tostring(send(last, unitsAt, nil, 'Ctrl')) .. tostring(hud.State.said), 'falsenil')
        check("an enemy's line shows no figures", one.State.rows[n].values, nil)
        local notices = table.getn(hud.State.notices)
        SelectUnits({ GetArmyAvatars()[1] })
        send(r2, unitsAt, nil, 'Shift')
        check("Shift on the ally's units with the commander selected: told to select units", table.getn(hud.State.notices), notices + 1)
        local before = GetEconomyTotals().stored.MASS
        local notices2 = table.getn(hud.State.notices)
        send(r2, mass, nil, 'Shift')
        WaitSeconds(1)
        LOG('TEST note: Shift on the ally\'s mass: ' .. tostring(hud.State.notices[table.getn(hud.State.notices)]) .. ' (' .. before .. ' stored before)')
        check("Shift on the ally's mass: sent or said why not", table.getn(hud.State.notices) > notices2, true)
        away()
        click(T.lines[n], 40)
        check("a player's plain click on an enemy's line changes nothing", GetFocusArmy(), 2)
        away()
    end

    -- folded away with the arrow and back
    local arrow = c.collapseArrow
    click(arrow, 6, 10) WaitSeconds(1.5)
    check("folded away", c.bg:IsHidden() and T:IsHidden(), true)
    WaitSeconds(1.5)
    check("and stays away", T:IsHidden() and Prefs.GetFromCurrentProfile('scoreoverlay'), false)
    pic('folded')
    click(arrow, 6, 10) WaitSeconds(1.8)
    away()
    check("back in its place", box(T), shut)
    check("the hidden lines stay hidden", lineOf(1):IsHidden(), true)

    -- the photo mode's hiding
    local main = import('/lua/ui/game/gamemain.lua')
    main.HideGameUI() WaitSeconds(1.5)
    check("the panels put away: the table too", T:IsHidden() and T.back:IsHidden() and T.lines[1].name:IsHidden(), true)
    main.HideGameUI('off') WaitSeconds(1.5)
    check("and back", not T:IsHidden() and box(T), shut)
    check("only the lines in use show", T.lines[n + 1] == nil or T.lines[n + 1]:IsHidden(), true)

    -- the interface laid out again (another faction's look)
    main.SetLayout(import('/lua/ui/uiutil.lua').currentLayout) WaitSeconds(1)
    check("laid out again: the same place", box(T), shut)
    check("the icons start under the table", import('/lua/ui/game/avatars.lua').controls.avatarGroup.Top() >= T.Bottom(), true)

    -- an army's announcement grows out of its line
    local l1 = lineOf(one.State.rows[1].army)
    check("the game's hidden line lies on the table's line", l1.Left() == T.lines[1].Left() and l1.Top() == T.lines[1].Top(), true)
    score.ArmyAnnounce(1, 'Test: an army is announced') WaitSeconds(0.8) pic('announce') WaitSeconds(3)

    -- Russian, sizes and scales
    if info.Options.Looks and not SessionIsReplay() then
        for _, s in { 1.25, 1.5, 2, 1 } do
            moho64ui_SetInterfaceScale(s) WaitSeconds(2.5)
            LOG('TEST note: scale ' .. s .. ': table ' .. box(T) .. ' in ' .. GetFrame(0).Width() .. 'x' .. GetFrame(0).Height())
            check(s .. ": the one, or the two where there is no room", one.State.on, GetFrame(0).Width() >= 830)
            check("clear of the buttons at the top centre", not one.State.on or T.Left() >= GetFrame(0).Width() / 2 + 84, true)
            check("in the screen", not one.State.on or T.Left() > 0 and T.Right() < GetFrame(0).Width() and T.Bottom() < GetFrame(0).Height(), true)
            pic('scale-' .. s * 100)
        end
        local L = import('/moho64ui/reforged/locru.lua')
        L.Config.language = 'ru'
        -- (made anew in Russian: the titles are written once)
        for i, k in { 'Units', 'Value', 'Kills', 'Mass', 'Energy', 'Score' } do T.head.cells[i]:SetText(one.Word(k)) end
        SessionRequestPause() WaitSeconds(1.5)
        over(r1, 200) WaitSeconds(0.8)
        pic('russian')
        for i, t in T.head.cells do if i > 1 then check("Russian title " .. i .. " fits", t.Left() > T.head.cells[i - 1].Right(), true) end end
        SessionResume() WaitSeconds(1) away()
        L.Config.language = nil
    end

    -- an enemy defeated: grey, a skull, still in its place
    if not SessionIsReplay() then
        local row, place = one.State.rows[n], T.lines[n].y
        SimCallback({ Func = 'Test298Defeat', Args = { army = row.army } }, false)
        local last = nil   -- (its score as last shown while it played: the game's list keeps that one)
        for i = 1, 60 do
            local now = one.State.rows[n]
            if now.out then break end
            last = now.score
            WaitFrames(1)
        end
        WaitSeconds(1.5) pic('defeat-said') WaitSeconds(2)
        -- (table16: half the armies have no start on the map and are out from the beginning)
        if not row.out then check("a defeated army's score stays", last ~= nil and one.State.rows[n].score, last) end
        check("a defeated army's line: out, in its place", one.State.rows[n].out and one.State.rows[n].army == row.army and T.lines[n].y == place, true)
        check("and grey", T.lines[n].name.wasColor, 'ffa0a0a0')
    end

    -- a watcher: every figure, a click looks through an army, the Observer line sees all again
    if info.Options.Watch then
        if not SessionIsReplay() then ConExecute('SetFocusArmy -1') end
        WaitSeconds(2.5)
        local obs = lineOf(0)
        check("a watcher: the Observer line shows on the table", obs and not obs:IsHidden() and obs.Top() > T.lines[n].Top() and obs.Bottom() <= T.Bottom(), true)
        compare('a watcher')
        local order = ''
        for _, r in one.State.rows do order = order .. r.army .. ' ' end
        away() pic('watcher')
        click(T.lines[3], 60)
        check("a click: through that army's eyes", GetFocusArmy(), one.State.rows[3].army)
        compare('looking through one')
        local now = ''
        for _, r in one.State.rows do now = now .. r.army .. ' ' end
        check("the lines keep their order", now, order)
        away() pic('through')
        click(lineOf(0), 60, 6)
        check("Observer: the whole map", GetFocusArmy(), -1)
    end
    if SessionIsReplay() then
        local obs = lineOf(0)
        local slider = obs.speedSlider
        check("a replay: the speed's slider on the table", not slider:IsHidden() and slider.Left() > T.Left() and slider.Right() < T.Right() and slider.Bottom() < T.Bottom(), true)
        slider:OnValueSet(3) WaitSeconds(0.6)
        check("it sets the speed", GetGameSpeed(), 3)
        check("and the slider's number says it", obs.speedText:GetText(), '+3')
        slider:OnValueSet(0) WaitSeconds(0.5)
    end
    LOG('TEST done: ' .. failed .. ' failed')
end)
