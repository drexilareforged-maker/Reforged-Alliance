-- [supcom-fork] Reforged (ours, 2026-12-01; requested: the real game speed
-- counted beside the speed asked for, which at +20 is likely
-- lower). This file is a hook: the program reads it after the game's /lua/ui/game/score.lua, which stays as it
-- is. The score panel's clock says the speed asked for, as the original does ("12:34 (+20)"); the speed the game
-- really keeps is on our score board's game speed line under the panel ("Game speed +20  Real +13", since 2026-12-08:
-- in the clock's line it ran under the unit count). The real one is measured, game time against the PC's clock over the last three
-- seconds, on the game's own scale (each +10 ten times as fast: the engine's rate is 10^(speed/10)). Paused: none.
-- Below that: the armies' lines in a steady order, a watcher's clicks on them, and a watcher's unit count (2026-12-08).
ReforgedRealSpeed = { samples = {}, real = nil }

local function ReforgedMeasure()
    local s = ReforgedRealSpeed.samples
    local now, game = CurrentTime(), GetGameTimeSeconds()
    table.insert(s, { now, game })
    while table.getn(s) > 2 and now - s[1][1] > 3 do table.remove(s, 1) end
    local first = s[1]
    local dt = now - first[1]
    if dt < 1 then return ReforgedRealSpeed.real end
    local m = (game - first[2]) / dt
    if m <= 0.01 then
        ReforgedRealSpeed.real = nil  -- (paused)
    else
        ReforgedRealSpeed.real = 10 * math.log10(m)
    end
    return ReforgedRealSpeed.real
end

-- The real speed measured, for our score board's game speed line (/moho64ui/reforged/hud.lua: "Real +13"). Until
-- 2026-12-08 it was written into the clock's own line ("12:34 (+20, real +13)"), which then ran under the unit count
-- at the panel's right (reported: the unit count covered part of the interface at the top right): the clock is
-- the original's line again. `ReforgedRealSpeed.shown`: the number shown (nil: paused, or not measured yet).
function ReforgedClock()
    if not (controls and controls.time) then return end
    local real = ReforgedMeasure()
    ReforgedRealSpeed.shown = real and math.floor(real + 0.5)
end

-- ---- the armies' lines (2026-12-08) --------------------------------------------------------------------------------
-- Reported: the AIs' lines on the score panel kept changing places and colours (the original sorts its lines by score at
-- every beat: eight AIs of one name, their scores a point apart, change places every second, so only their colours
-- seem to change), and "when I spectate, I can no longer select the different teams like we had it before" (FAF's
-- list did it; the original's lines answer a click only in a replay). So here:
-- - the lines keep one order: by team (each army with its allies; the teams in the order of their first army), then
--   by army number; the Observer line last. Our score board below the panel keeps the same order (ReforgedArmyOrder);
-- - a player who watches (an observer from the start, or one who watches on after their defeat) has the replay's
--   lines in a game too: a click on an army's line shows the game as that army sees it, the Observer line (it appears
--   once they watch) the whole map again; the Observer line's game speed slider only for the game's host when the
--   game's speed is adjustable;
-- - the unit count at the panel's top right: while watching the whole map, every army's units together (the original
--   shows the focus army's alone, so a watcher saw none); an army looked through: that army's, as in the original.

-- The order key of each army: { team = the first army of its team, army = its number }. 0 is the Observer line.
-- Second: the armies' teams (army -> the first army of its team).
function ReforgedArmyOrder()
    local armies = GetArmiesTable().armiesTable or {}
    local n = table.getn(armies)
    local team = {}
    for i = 1, n do
        team[i] = i
        for j = 1, i - 1 do
            if IsAlly(i, j) and IsAlly(j, i) then team[i] = team[j]; break end
        end
    end
    return function(a, b)  -- (army numbers: true when a comes first)
        if a == b then return false end
        if a == 0 or b == 0 then return b == 0 end
        local ta, tb = team[a] or a, team[b] or b
        if ta ~= tb then return ta < tb end
        return a < b
    end, team
end

-- Whether this player hosts the game (the engine's moho64ui_IsGameHost, game build ui-45 on; before it: a local game's
-- one player).
function ReforgedIsHost()
    local asked = rawget(_G, 'moho64ui_IsGameHost')
    if asked then return asked() end
    return not SessionIsMultiplayer()
end

-- [takeover] (2026-12-10) Whether the player commands this army and at least one other (a teammate's who left, taken
-- over with the option "When a player leaves": "A teammate takes over"): its line then switches to it when clicked.
function ReforgedCommandsTwo(army)
    local ok, yes = pcall(function() return import('/moho64ui/reforged/hud.lua').CommandsOthers(army) end)
    return ok and yes or false
end

ReforgedWatch = { on = false }
-- Whether the player watches: a replay, or a game in which they have no army (or no longer one) to look through.
function ReforgedWatching()
    if SessionIsReplay() then return true end
    if not ReforgedWatch.on and GetFocusArmy() == -1 and GameTick() > 0 then ReforgedWatch.on = true end
    return ReforgedWatch.on
end

-- Which of the Observer line's parts may show. Each refuses a Show otherwise: the panel's own Show shows every child
-- again (the engine's SetHidden runs OnHide first and stops when it returns true), and before 2026-12-08 that put the
-- hidden Observer line and slider over a player's own line.
local ReforgedWanted = { line = true, slider = true, lines = true }
local function ReforgedGuard(c, key)
    if not c or c.ReforgedGuarded then return end
    c.ReforgedGuarded = true
    local before = c.OnHide
    c.OnHide = function(self, hidden)
        if not hidden and not ReforgedWanted[key] then return true end
        if before then return before(self, hidden) end
    end
end

local function ReforgedSpeedSlider(show)
    if not observerLine or not observerLine.speedSlider then return end
    ReforgedWanted.slider = show
    for _, c in { observerLine.speedSlider, observerLine.speedText } do
        ReforgedGuard(c, 'slider')
        if show then c:Show() else c:Hide() end
    end
    observerLine.Height:Set(show and 40 or 14)
end

-- The Observer line in the list while the player watches, out of it while they play.
local function ReforgedObserverLineShown(show)
    if SessionIsReplay() or not observerLine or not controls.armyLines then return end
    ReforgedGuard(observerLine, 'line')
    local at = nil
    for i, line in controls.armyLines do if line == observerLine then at = i end end
    if show and not at then
        ReforgedWanted.line = true
        table.insert(controls.armyLines, observerLine)
        observerLine:Show()
        local options = sessionInfo and sessionInfo.Options or {}
        ReforgedSpeedSlider(ReforgedIsHost() and options.GameSpeed == 'adjustable')
    elseif not show and at then
        table.remove(controls.armyLines, at)
        -- (out of the list it is laid out by nothing: a place of its own, or its sides are each other's)
        LayoutHelpers.AtLeftTopIn(observerLine, controls.armyGroup)
        ReforgedWanted.line = false
        observerLine:Hide()
        ReforgedSpeedSlider(false)
    end
end

local ReforgedSetupPlayerLines = SetupPlayerLines
function SetupPlayerLines()
    if SessionIsReplay() then return ReforgedSetupPlayerLines() end
    -- (the original's lines as it makes them for a replay: each one a button, and the Observer line)
    local replay = SessionIsReplay
    SessionIsReplay = function() return true end
    local ok, why = pcall(ReforgedSetupPlayerLines)
    SessionIsReplay = replay
    if not ok then error(why, 0) end
    for _, line in controls.armyLines or {} do
        local click = line.HandleEvent
        line.HandleEvent = function(self, event)
            -- ([takeover] 2026-12-10: also a player who commands this army beside their own, having taken it over
            -- for a teammate who left: /moho64ui/reforged/hud.lua CommandsOthers. The click switches to it)
            if not ReforgedWatching() and not ReforgedCommandsTwo(self.armyID) then return false end
            if click then click(self, event) end
            return event.Type == 'ButtonPress'
        end
    end
    ReforgedObserverLineShown(false)
end

local ReforgedVanilla = nil
local function ReforgedSteadyLines()
    if not controls.armyLines then return end
    ReforgedObserverLineShown(ReforgedWatching())
    -- (a Vanilla game keeps the original's order, by score: /moho64ui/reforged/mode.lua. The watcher's clicks, unit
    -- count and the host's pause are the launcher's Spectate, in both kinds of game)
    if ReforgedVanilla == nil then ReforgedVanilla = import('/moho64ui/reforged/mode.lua').Vanilla() end
    if not ReforgedVanilla then
        local before = ReforgedArmyOrder()
        table.sort(controls.armyLines, function(x, y) return before(x.armyID, y.armyID) end)
    end
    import(UIUtil.GetLayoutFilename('score')).LayoutArmyLines()
end

local function ReforgedUnitCount()
    if not controls.units or GetFocusArmy() ~= -1 or type(currentScores) ~= 'table' then return end
    local armies = GetArmiesTable().armiesTable or {}
    local total = 0
    for index, s in currentScores do
        local a = armies[index]
        local units = s.general and s.general.currentunits and s.general.currentunits.count
        if a and not a.civilian and units then total = total + units end
    end
    controls.units:SetText(string.format("%d", total))
end

-- [hidescores] (TODO 85) an army whose score this player is not told (the lobby's Scores of Enemies): a dash, not 0
local function ReforgedHiddenScores()
    if type(currentScores) ~= 'table' then return end
    for _, line in controls.armyLines or {} do
        local s = currentScores[line.armyID]
        if s and s.ReforgedHidden and line.score then line.score:SetText('-') end
    end
end

-- (ours, 2026-12-29; TODO 250) the enemies' names in the lines as "Show Player Names" has them (a Vanilla game has no such option)
local function ReforgedLineNames()
    if ReforgedVanilla then return end
    local armies = GetArmiesTable().armiesTable or {}
    local Chat = import('/moho64ui/reforged/chat.lua')
    for _, line in controls.armyLines or {} do
        local a = armies[line.armyID]
        if a and line.name then
            local shown = Chat.ShownName(line.armyID, a.nickname)
            if line.name:GetText() ~= shown then line.name:SetText(shown) end
        end
    end
end

-- [scoretable] (2026-12-30, TODO 298) One score table in place of this list and our board under it
-- (/moho64ui/reforged/scoretable.lua, which says what it shows). While it is on (`on`; `board` is its group):
-- - the panel's frame is as large as the table and its picture clear; the clock and the unit count lie on the table's head;
-- - the armies' lines are hidden, and the game's work on them at every beat is left out: its own _OnBeat runs with one
--   stand-in for the line of the army looked through, so the clock, No Rush, the unit count and "Unit Cap Reached" stay its own;
-- - the Observer line is the game's, laid out by the table.
ReforgedOne = { on = false, board = nil }

function ReforgedLineOf(army)
    for _, line in controls.armyLines or {} do
        if line.armyID == army then return line end
    end
end

-- the Observer line while it is in the list
function ReforgedObserverLine()
    return observerLine and ReforgedLineOf(0) or nil
end

local function ReforgedOneLayout()
    local t = ReforgedOne.board
    controls.bgTop.Width:Set(t.Width)
    controls.bgBottom.Top:Set(function() return t.Bottom() - controls.bgBottom.Height() end)
    for _, c in { controls.bgTop, controls.bgStretch } do c.Depth:Set(function() return t.Depth() + 20 end) end
    for _, c in { controls.bgTop, controls.bgStretch, controls.bgBottom } do c:SetAlpha(0) end
    import('/moho64ui/reforged/scoretable.lua').Relay()
end

function ReforgedSetOne(on, board)
    if ReforgedOne.on == on then return end
    ReforgedOne.on, ReforgedOne.board = on, board
    ReforgedWanted.lines = not on
    local away = controls.bg:IsHidden()
    for _, line in controls.armyLines or {} do
        if line.armyID ~= 0 then
            ReforgedGuard(line, 'lines')
            if on then line:Hide() elseif not away then line:Show() end
        end
    end
    if on then return ReforgedOneLayout() end
    controls.bgTop.Width:Set(function() return controls.bgTop.BitmapWidth() end)
    for _, c in { controls.bgTop, controls.bgStretch } do c.Depth:Set(function() return controls.bg.Depth() + 1 end) end
    for _, c in { controls.bgTop, controls.bgStretch, controls.bgBottom } do c:SetAlpha(1) end
    if observerLine then
        observerLine.Width:Set(210)
        observerLine.speedSlider.Left:Set(function() return observerLine.Left() + 5 end)
    end
    local right = controls.bg.Right()   -- (the layout puts the panel in its place: not when it is folded away)
    SetLayout()
    if away then controls.bg.Right:Set(right) end
end

local ReforgedGameSetLayout = SetLayout
function SetLayout()
    ReforgedGameSetLayout()
    if controls.armyGroup then controls.armyGroup.ReforgedTop = nil end
    if ReforgedOne.on and controls.bg then ReforgedOneLayout() end
end

local ReforgedStandIns = {}
local function ReforgedStandIn(army)
    local s = ReforgedStandIns[army]
    if not s then
        local function nothing() end
        local part = { SetText = nothing, SetColor = nothing, SetFont = nothing, SetTexture = nothing, SetSolidColor = nothing, GetText = function() return '0' end }
        local side = { Set = nothing }
        s = { armyID = army, OOG = false, score = part, name = part, faction = part, color = part,
              Left = side, Top = side, Right = side, Bottom = side, Height = function() return 14 end }
        ReforgedStandIns[army] = s
    end
    return s
end

-- [norush] (ours; TODO 358) The game's clock says what is left of No Rush while that option runs, without a word about it: it read
-- as a clock that counts down. In a Reforged game the clock is the time played, and No Rush's time stands under it with its
-- name: in the one table's line of titles, else in a line of its own over the armies. A Vanilla game's clock is the original's.
function ReforgedNoRush()
    if ReforgedVanilla == nil then ReforgedVanilla = import('/moho64ui/reforged/mode.lua').Vanilla() end
    local minutes = not ReforgedVanilla and sessionInfo and sessionInfo.Options and tonumber(sessionInfo.Options.NoRushOption)
    local left = minutes and minutes * 60 - GetGameTimeSeconds() or 0
    local text = ''
    if left > 0 then
        left = math.ceil(left)
        text = string.format(import('/moho64ui/reforged/scoretable.lua').Word('No Rush %d:%02d'), math.floor(left / 60), math.mod(left, 60))
        controls.time:SetText(sessionInfo.Options.GameSpeed == 'adjustable' and string.format("%s (%+d)", GetGameTime(), gameSpeed) or GetGameTime())
    end
    import('/moho64ui/reforged/scoretable.lua').NoRush(ReforgedOne.on and text or '')
    local own = ReforgedOne.on and '' or text
    local line = controls.reforgedNoRush
    if not line then
        if own == '' then return end
        line = UIUtil.CreateText(controls.bgTop, '', 12, UIUtil.bodyFont)
        line:SetColor('ffffc45e')
        line:DisableHitTest()
        LayoutHelpers.AtLeftIn(line, controls.time)
        LayoutHelpers.AtTopIn(line, controls.bgTop, 23)
        controls.reforgedNoRush = line
        if controls.bgTop:IsHidden() then line:Hide() end
    end
    if line.said ~= own then
        line.said = own
        line:SetText(own)
    end
    -- (the armies' lines make room for it; the layout puts them back at 25)
    local top = own ~= '' and 39 or 25
    if controls.armyGroup.ReforgedTop ~= top then
        controls.armyGroup.ReforgedTop = top
        LayoutHelpers.AtLeftTopIn(controls.armyGroup, controls.bgTop, 10, top)
    end
end

local ReforgedGameOnBeat = _OnBeat
local function ReforgedOneBeat()
    local lines, focus = controls.armyLines, GetFocusArmy()
    controls.armyLines = focus > 0 and { ReforgedStandIn(focus) } or {}
    local ok, why = pcall(ReforgedGameOnBeat)
    controls.armyLines = lines
    if not ok then error(why, 0) end
    ReforgedNoRush()
    ReforgedClock()
    ReforgedObserverLineShown(ReforgedWatching())
    ReforgedUnitCount()
    import('/moho64ui/reforged/scoretable.lua').Beat()
end

function _OnBeat()
    if ReforgedOne.on then return ReforgedOneBeat() end
    ReforgedGameOnBeat()
    ReforgedNoRush()
    ReforgedHiddenScores()
    ReforgedClock()
    ReforgedSteadyLines()
    ReforgedLineNames()
    ReforgedUnitCount()
end

local ReforgedGameSpeedChanged = NoteGameSpeedChanged
function NoteGameSpeedChanged(newSpeed)
    ReforgedGameSpeedChanged(newSpeed)
    ReforgedClock()
end
