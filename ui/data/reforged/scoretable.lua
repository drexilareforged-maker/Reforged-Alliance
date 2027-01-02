-- [scoretable] (ours, 2026-12-30; TODO 298, a player: "The two tables are inconvenient. I suggest combining them into
-- one") One score table at the top right in place of two: the game's list of players and our score board under it
-- (/moho64ui/reforged/hud.lua). Reforged games and their replays; the option "Score Table" (reforged_score_table: 'one',
-- the default, 'full': never short, or 'two') and with Score Board off, the two as before.
--
-- - The place is the game's own score panel's: its frame, its arrow, its sliding in and out, its hiding for the photo
--   mode, its clock and unit count all stay the game's (our hook of /lua/ui/game/score.lua, ReforgedOne). Only its
--   list's lines and its picture are not shown; the frame is as large as this table. The commander's and idle units'
--   icons start under it, as they start under the game's panel.
-- - Head: the clock with the speed asked for, the real speed or "Game paused", the units and the cap.
-- - A line for each army: colour, faction (a skull when defeated), clan tag, name, rating, a slow link's ping, and the
--   score; for the armies whose figures our board shows (the player's and allies'; all for a watcher) also units, value,
--   kills, mass and energy. An enemy's line has the score alone. The player's own line first, then the allies, then the
--   others, team by team with a small gap; a watcher's lines keep one order whatever army is looked through.
-- - Clicks: the board's (Shift or Ctrl on a figure of one's own or an ally's line: hud.LineClick) and the list's (a
--   watcher sees through that army; also a player who commands two). The Observer line is the game's own, with its slider.
-- - Short form: the name, mass, energy and score, no map line. Taken when there are more than 8 armies, when the whole
--   table would cover more of the map than the two did, or when it would reach the game's buttons (or Survival's panel) at the top centre. It opens after a quarter of a second under the mouse and closes
--   when the mouse has left (pointing and not a click: a click on a line already means something). The figures that are
--   always there are at the right, so that opening moves none of them from under the mouse.
-- - Cost: filled in when new figures have come (once a second), and only what changed is set; the game's own work on its
--   ten times a second for its lines is not done while they are hidden.
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Prefs = import('/lua/user/prefs.lua')
local Tooltip = import('/lua/ui/game/tooltip.lua')

-- for the tests: what the table shows
State = { on = false, open = false, short = false, rows = {}, refreshes = 0 }

local T = nil           -- the table's group
local dirty = true      -- new figures since the last filling in
local lastFocus, lastScores, lastAt = nil, nil, -100

-- (small enough for the whole table of a 1v1 to 4v4 to cover no more than the two did)
local HeadHeight, TitleHeight, RowHeight, MapHeight, TeamGap = 22, 14, 14, 14, 3
local NameLeft, NameWidth, PingWidth, Edge = 21, 150, 36, 8
local ManyArmies = 8    -- (more than these: the short form)
local OpenAfter, CloseAfter = 0.25, 0.4

-- the figures, from the left; `click`: the column's number in hud.LineClick, `value`: its place in the board's row
local Columns = {
    { key = 'Units', width = 38, extra = true, click = 3, value = 3 },
    { key = 'Value', width = 44, extra = true, value = 4 },
    { key = 'Kills', width = 44, extra = true, value = 5 },
    { key = 'Mass', width = 44, click = 1, value = 1 },
    { key = 'Energy', width = 48, click = 2, value = 2 },
    { key = 'Score', width = 50, score = true },
}
local ExtraWidth, AlwaysWidth = 0, 0
local function Lay()
    -- (`off`: from the line's right end to the column's right end)
    ExtraWidth, AlwaysWidth = 0, 0
    local off = Edge
    for i = table.getn(Columns), 1, -1 do
        local c = Columns[i]
        c.off = off
        off = off + c.width
        if c.extra then ExtraWidth = ExtraWidth + c.width else AlwaysWidth = AlwaysWidth + c.width end
    end
    FullWidth = NameLeft + NameWidth + ExtraWidth + AlwaysWidth + Edge
    ShortWidth = NameLeft + NameWidth + AlwaysWidth + Edge
end
Lay()

-- [iface] (ours, 2027-01-01; TODO 366, the mod "Reforged Interface") The table in the mod's form, asked for before it is made
-- (Create): larger lines; the rating in a column of its own, signs for titles, the units last and always there; in a game
-- with teams each team's figures together under the players' lines (an enemy team's: the ratings and the score, which every
-- line shows); short only with more than 8 armies or where the whole table would reach the buttons at the top centre.
-- `signs`: the folder of the titles' pictures. What is shown of an enemy is the same as without it.
local Wide = nil
local Look = { font = 12, title = 11, mass = 'ffb7e75f', energy = 'fff7e75f', own = 'ffffa030', name = 'ffffffff', sum = 'ffa9c8f5' }
function UseWide(signs, sumColor)
    if T or Wide then return end
    Wide = signs
    HeadHeight, TitleHeight, RowHeight, MapHeight, TeamGap = 27, 19, 18, 18, 4
    NameLeft, NameWidth, Edge = 29, 148, 11
    Look = { font = 13, title = 11, mass = 'ffa6e84a', energy = 'ffffb52e', own = 'ffffffff', name = 'ffd6e4f5', sum = sumColor or Look.sum, wide = true }
    Columns = {
        { key = 'Rating', width = 44, extra = true, rating = true, sign = 'rating' },
        { key = 'Value', width = 46, extra = true, value = 4 },
        { key = 'Kills', width = 44, extra = true, value = 5, sign = 'kills' },
        { key = 'Mass', width = 48, click = 1, value = 1, sign = 'mass' },
        { key = 'Energy', width = 52, click = 2, value = 2, sign = 'energy' },
        { key = 'Score', width = 50, score = true },
        { key = 'Units', width = 40, click = 3, value = 3, sign = 'units' },
    }
    Lay()
end

local function Hud() return import('/moho64ui/reforged/hud.lua') end
local function Score() return import('/lua/ui/game/score.lua') end

-- this table's words: in Russian for a Russian game (locru.lua, under "[score table] ..."; not under the bare word, which
-- other parts of the interface may show too)
function Word(en)
    local ru = import('/moho64ui/reforged/locru.lua')
    return ru.Russian() and ru.Text('[score table] ' .. en) or en
end

-- whether the player has the one table (not where even its short form would reach the buttons at the top centre, as on
-- a screen 1280 wide with the interface at 200%: there the two)
local Narrowest = 830
function Wanted()
    return Hud().OptionOn('reforged_score_board') and Prefs.GetOption('reforged_score_table') ~= 'two' and GetFrame(0).Width() >= Narrowest
end

-- a control that shows only while `ok()` says so (the panel's Show shows every child again; OnHide returning true refuses)
local function ShownWhile(c, ok)
    c.OnHide = function(self, hidden)
        if not hidden and not ok() then return true end
    end
end

local function SetText(t, text)
    if t.was ~= text then
        t.was = text
        t:SetText(text)
    end
end

-- A name too long for its place is shortened before its rating, never through it ("[2210]" cut off read "[221").
local function SetName(r, name, room)
    if r.fitName == name and r.fitRoom == room then return end
    r.fitName, r.fitRoom = name, room
    local text = name
    if r.name:GetStringAdvance(text) > room then
        local _, _, head, tail = string.find(name, '^(.-)( %[[^%[%]]+%])$')
        if not head then head, tail = name, '' end
        while head ~= '' and r.name:GetStringAdvance(text) > room do
            -- (the last letter: its lead byte and what follows it, 128 to 191)
            local n = string.len(head)
            while n > 1 and string.byte(head, n) >= 128 and string.byte(head, n) < 192 do n = n - 1 end
            head = string.gsub(string.sub(head, 1, n - 1), '%s+$', '')
            text = head .. '...' .. tail
        end
    end
    SetText(r.name, text)
end

local function SetColor(t, color)
    if t.wasColor ~= color then
        t.wasColor = color
        t:SetColor(color)
    end
end

-- ---- opening under the mouse ------------------------------------------------------------------------------------------

-- (the short form opens under the players' lines alone: the clock's tip, the switch and the Observer line's slider would
-- else move away from under the mouse; open, it stays so while the mouse is anywhere on it)
local function Inside()
    local at = GetMouseScreenPos()
    if not at or at[1] < T.Left() or at[1] > T.Right() then return false end
    if State.open then return at[2] >= T.Top() and at[2] <= T.Bottom() end
    return at[2] >= T.Top() + HeadHeight + TitleHeight and at[2] < T.Top() + (T.linesEnd or 0)
end

local function SetOpen(open)
    if State.open == open then return end
    State.open = open
    Refresh()
end

-- the mouse came over the table in its short form: watched by the frame until it has left again
local function Pointed()
    if not State.short or T.watching then return end
    T.watching = true
    T.timer = 0
    T:SetNeedsFrameUpdate(true)
end

local function OnFrame(self, delta)
    local inside = Inside()
    if State.open == inside then self.timer = 0 else self.timer = self.timer + delta end
    if not State.short or (not State.open and not inside) then
        self.watching = false
        self:SetNeedsFrameUpdate(false)
        SetOpen(false)
    elseif self.timer >= (inside and OpenAfter or CloseAfter) then
        self.timer = 0
        SetOpen(inside)
    end
end

-- ---- the lines ----------------------------------------------------------------------------------------------------------

local function ColumnAt(r, x)
    local from = r.Right() - x
    for _, c in Columns do
        if from >= c.off and from < c.off + c.width and (T.full or not c.extra) then return c.click end
    end
    return nil
end

local function PaintLine(r)
    local color = '00000000'
    if Wide then
        if r.sum then color = '00000000'
        elseif r.army == GetFocusArmy() then color = r.hover and 'e0304a6c' or 'e0203a5c'  -- (the look's list gives these two the faction's colour)
        elseif r.ally then color = r.hover and '3054c86a' or '1054c86a'
        elseif r.hover then color = '28ffffff' end
    elseif r.army == GetFocusArmy() then color = r.hover and '30ffd090' or '14ffd090'
    elseif r.ally then color = r.hover and '3854c86a' or '1c54c86a'
    elseif r.hover then color = '28ffffff' end
    if r.painted ~= color then
        r.painted = color
        r.back:SetSolidColor(color)
    end
end

-- the cells of a line: the ones the short form leaves out in a group of their own
local function Cells(r, size)
    r.extra = Group(r)
    LayoutHelpers.FillParent(r.extra, r)
    r.extra:DisableHitTest()
    ShownWhile(r.extra, function() return T.full end)
    r.cells = {}
    for i, c in Columns do
        local t = UIUtil.CreateText(c.extra and r.extra or r, '', size, UIUtil.bodyFont)
        LayoutHelpers.AtVerticalCenterIn(t, r)
        local off = c.off
        t.Right:Set(function() return r.Right() - off end)
        t:DisableHitTest()
        r.cells[i] = t
    end
end

local function Line()
    local r = Group(T)
    r.Width:Set(T.Width)
    r.Height:Set(RowHeight)
    r.back = Bitmap(r)
    LayoutHelpers.FillParent(r.back, r)
    r.back.Depth:Set(r.Depth)
    r.back:SetSolidColor('00000000')
    r.color = Bitmap(r)
    r.color.Width:Set(Wide and 15 or 13)
    r.color.Height:Set(Wide and 15 or 13)
    r.color:DisableHitTest()
    LayoutHelpers.AtLeftIn(r.color, r, Wide and 9 or 4)
    LayoutHelpers.AtVerticalCenterIn(r.color, r)
    r.faction = Bitmap(r.color)
    LayoutHelpers.FillParent(r.faction, r.color)
    r.faction:DisableHitTest()
    r.name = UIUtil.CreateText(r, '', Look.font, UIUtil.bodyFont)
    r.name:DisableHitTest()
    LayoutHelpers.AtLeftIn(r.name, r, NameLeft)
    LayoutHelpers.AtVerticalCenterIn(r.name, r)
    -- (an enemy's line has no figures but the score: a long name may run on in their place)
    r.nameWidth = import('/lua/lazyvar.lua').Create(NameWidth)
    r.name.Right:Set(function() return r.Left() + NameLeft + r.nameWidth() end)
    r.name:SetClipToWidth(true)
    r.ping = UIUtil.CreateText(r, '', 10, UIUtil.bodyFont)
    r.ping:DisableHitTest()
    LayoutHelpers.AtVerticalCenterIn(r.ping, r)
    r.ping.Right:Set(function() return r.Left() + NameLeft + NameWidth end)
    Cells(r, Look.font)
    r:DisableHitTest()
    ShownWhile(r, function() return r.used end)
    r.back.HandleEvent = function(self, event)
        local hud = Hud()
        if event.Type == 'MouseEnter' then
            r.hover = true
            PaintLine(r)
            Pointed()
        elseif event.Type == 'MouseExit' then
            r.hover = false
            PaintLine(r)
            hud.SetHoverStorage(false)
        elseif event.Type == 'MouseMotion' then
            local c = r.shown and ColumnAt(r, event.MouseX)
            hud.SetHoverStorage(c == 1 or c == 2)
        elseif event.Type == 'ButtonPress' and r.army then
            local m = event.Modifiers or {}
            if r.shown and hud.LineClick(r.army, ColumnAt(r, event.MouseX), m.Shift, m.Ctrl) then return true end
            local score = Score()
            if score.ReforgedWatching() or score.ReforgedCommandsTwo(r.army) then
                ConExecute('SetFocusArmy ' .. tostring(r.army - 1))
                return true
            end
        end
        return false
    end
    return r
end

-- ---- making it ------------------------------------------------------------------------------------------------------------

-- The dark ground, its corners cut as the brackets of the game's frame are, a line a step: a plain rectangle's corners stood
-- out beyond them (TODO 317, a player: "It's also noticeable that it's rectangular and doesn't quite fit correctly into
-- the game's interface").
local Cut = 7
local Dark = 'c0081014'
local function Ground()
    T.back = Bitmap(T)
    if Wide then
        T.back:SetSolidColor('d0101822')   -- (the look's list makes it a panel)
        LayoutHelpers.FillParent(T.back, T)
        T.back:DisableHitTest()
        return
    end
    T.back:SetSolidColor(Dark)
    T.back.Left:Set(T.Left)
    T.back.Right:Set(T.Right)
    T.back.Top:Set(function() return T.Top() + Cut end)
    T.back.Bottom:Set(function() return T.Bottom() - Cut end)
    T.back:DisableHitTest()
    for i = 0, Cut - 1 do
        for side = 1, 2 do
            local inset, step, top = Cut - i, i, side == 1
            local line = Bitmap(T.back)
            line:SetSolidColor(Dark)
            line.Depth:Set(T.back.Depth)
            line.Height:Set(1)
            line.Left:Set(function() return T.Left() + inset end)
            line.Right:Set(function() return T.Right() - inset end)
            line.Top:Set(function() return top and T.Top() + step or T.Bottom() - step - 1 end)
            line:DisableHitTest()
        end
    end
end

function Create()
    local score = Score().controls
    if T or not (score and score.bg and score.bgBottom) then return end
    T = Group(score.bg)
    T.full = true
    T.Width:Set(FullWidth)
    T.Height:Set(HeadHeight)
    T.Left:Set(score.bgTop.Left)
    T.Top:Set(score.bgTop.Top)
    T:DisableHitTest()
    ShownWhile(T, function() return State.on end)
    T.OnFrame = OnFrame
    Ground()

    -- the head: the game's clock and unit count lie on it; between them the speed (score.lua's hook measures the real one)
    T.speed = UIUtil.CreateText(T, '', 12, UIUtil.bodyFont)
    T.speed:SetColor('ffe8eef2')
    T.speed:DisableHitTest()
    LayoutHelpers.RightOf(T.speed, score.time, 10)
    LayoutHelpers.AtVerticalCenterIn(T.speed, score.time)
    T.real = UIUtil.CreateText(T, '', 12, UIUtil.bodyFont)
    T.real:DisableHitTest()
    T.real.Left:Set(function() return T.speed.Right() + (T.speed.Width() > 0 and 10 or 0) end)
    LayoutHelpers.AtVerticalCenterIn(T.real, score.time)

    if Wide then
        for _, t in { score.time, score.units } do if t then t:SetFont(UIUtil.bodyFont, 13) end end
        if score.time and score.timeIcon then LayoutHelpers.RightOf(score.time, score.timeIcon, 4) end
        if score.time then score.time:SetColor('ffffffff') end
        if score.units then score.units:SetColor('ffffffff') end
    end

    -- the columns' titles, and the switch of the mass and energy columns
    local h = Group(T)
    T.head = h
    h.Width:Set(T.Width)
    h.Height:Set(TitleHeight)
    LayoutHelpers.AtLeftTopIn(h, T, 0, HeadHeight)
    h:DisableHitTest()
    Cells(h, Look.title)
    local tips = Hud().HeadTips("the switch at the left of this line", Word)
    tips.Rating = { text = Word("Rating"), body = Word("The player's rating in this game's ladder or lobby.") }
    tips.Score = { text = Word("Score"), body = Word("The army's score, as the game counts it. A dash: this game keeps the enemies' scores hidden until its end.") }
    for i, c in Columns do
        local t = h.cells[i]
        t:SetText(Word(c.key))
        t:SetColor(Wide and Look.sum or 'ff7fa8bf')
        if Wide and c.sign then
            -- (the title is a picture where the figures end; the word stays its tip)
            t:SetText('')
            t = Bitmap(c.extra and h.extra or h, Wide .. c.sign .. '.dds')
            LayoutHelpers.AtVerticalCenterIn(t, h)
            local off = c.off
            t.Right:Set(function() return h.Right() - off end)
        end
        t:EnableHitTest()
        Tooltip.AddControlTooltip(t, tips[c.key])
    end
    T.mode = Hud().ModeSwitch(h, 54)
    LayoutHelpers.AtLeftIn(T.mode, h, Wide and 9 or 5)

    T.noRush = UIUtil.CreateText(h, '', 12, UIUtil.bodyFont)
    T.noRush:SetColor('ffffc45e')
    T.noRush:DisableHitTest()
    LayoutHelpers.RightOf(T.noRush, T.mode, 8)
    LayoutHelpers.AtVerticalCenterIn(T.noRush, h)

    T.mapLine = Hud().MapLine(T, Word)
    ShownWhile(T.mapLine, function() return T.full end)
    LayoutHelpers.AtLeftIn(T.mapLine, T, Wide and 10 or 6)
    LayoutHelpers.AtTopIn(T.mapLine, T, HeadHeight)
    T.mapLine.Right:Set(function() return T.Right() - 6 end)
    T.lines = {}
    T.sums = {}
    T:Hide()
end

-- the one table shown, or the two again. False when there is no table to show (made too early, or no score panel)
function Set(on)
    if not T then return false end
    if State.on ~= on then
        State.on = on
        State.open = false
        Score().ReforgedSetOne(on, T)
        if on then
            if not Score().controls.bg:IsHidden() then T:Show() end
            Refresh()
        else
            T:Hide()
        end
    end
    return on
end

-- the game has laid out its own (hidden) lines and the Observer line again: they are put under and into the table anew
function Relay()
    if not T then return end
    for _, r in T.lines do r.army = nil end
    T.observer = nil
    dirty = true
end

-- No Rush's time left under the clock, '' when there is none (score.lua's hook, every beat)
function NoRush(text) if T then SetText(T.noRush, text) end end

-- (for the tests: the table itself)
function Panel() return T end

-- ---- filling it in --------------------------------------------------------------------------------------------------------

-- new figures have come (hud.lua, Sync.ReforgedBoard)
function Dirty() dirty = true end

-- every beat (score.lua's hook): filled in when there are new figures or another army is looked through
function Beat()
    if dirty or Score().currentScores ~= lastScores or GetFocusArmy() ~= lastFocus then Refresh() end
end

-- the once a second of a paused game, and what comes with no figures (the speed, a ping, an option changed)
function Tick()
    if CurrentTime() - lastAt > 0.9 then Refresh() end
end

-- the area the two tables covered with `n` armies, `own` of them on the board (the game's panel: its pictures' sizes, 14 a line)
local function TwoArea(score, n, own)
    local list = 25 + math.max(14 * n, 50) - 14 + score.bgBottom.BitmapHeight()
    return score.bgTop.BitmapWidth() * list + Hud().BoardArea(own)
end

local info = nil
-- (the game's table does not change while it is played; asking for it copies all of it)
function GameInfo()
    if not info then info = SessionGetScenarioInfo() or {} end
    return info
end

-- whether the whole table would reach what stands at the top centre: the game's buttons, or Survival's own panel (440 or 560
-- wide); so on a screen (or an interface) about 1130 wide or less, in Survival 1360
local function MeetsCentre()
    local o = GameInfo().Options or {}
    local half = o.ReforgedRSurvival == 'on' and 284 or o.ReforgedSurvival == 'on' and 224 or 95
    local width = GetFrame(0).Width()
    return width - 21 - FullWidth < width / 2 + half
end

-- whether a replay has played to its end (its clock stands and nothing said why: TODO 317)
function ReplayOver()
    if not SessionIsReplay() then return false end
    local t = rawget(_G, 'moho64ui_ReplayTimeline') and moho64ui_ReplayTimeline()
    return t and t.ticks > 0 and t.tick >= t.ticks and not t.live and not t.seeking or false
end

-- the names, made again only when what they are made of has changed
local names = {}
local lastScore = {}   -- (army -> the score its line showed last: a defeated army's stays, as in the game's list)
local function NameOf(hud, army, nickname)
    local shown = hud.Nickname(army)
    local s = hud.State
    local n = names[army]
    if not n or n.shown ~= shown or n.nick ~= nickname or n.r ~= s.ratings or n.d ~= s.divisions or n.t ~= s.clanTags then
        n = { shown = shown, nick = nickname, r = s.ratings, d = s.divisions, t = s.clanTags }
        if Wide then n.text, n.rating = hud.NameAndRating(army) else n.text = hud.BoardName(army) end
        names[army] = n
    end
    return n.text, n.rating
end

-- [iface] a team's line: its figures together (TeamSums: which teams have one, in the lines' order)
local function SumLine(i)
    local r = T.sums[i]
    if not r then
        r = Line()
        r.sum = true
        r.color:Hide()
        r.color.OnHide = function(self, hidden) return not hidden end
        T.sums[i] = r
    end
    return r
end

local function TeamSums(list)
    local sums, at = {}, {}
    for _, e in list do
        local t = at[e.team]
        if not t then
            t = { team = e.team, armies = {}, shown = {}, rating = 0, score = 0, all = true }
            at[e.team] = t
            table.insert(sums, t)
        end
        table.insert(t.armies, e.index)
        if e.sumS and e.shown then table.insert(t.shown, { army = e.index, s = e.sumS }) else t.all = false end
        if e.sumRating then t.rating, t.rated = t.rating + e.sumRating, true end
        if e.sumScore then t.score = t.score + e.sumScore else t.hidden = true end
    end
    return sums
end

function FillSums(list, sumLines, y, full)
    if sumLines > 0 then
        y = y + TeamGap
        for i, t in TeamSums(list) do
            local r = SumLine(i)
            if r.y ~= y then
                r.y = y
                LayoutHelpers.AtLeftTopIn(r, T, 0, y)
            end
            y = y + RowHeight
            local values = t.all and Hud().TeamValues(t.shown) or nil
            SetText(r.name, string.format(Word('Team %d'), i))
            SetColor(r.name, Look.sum)
            for k, cell in r.cells do
                local c = Columns[k]
                local text = c.value and (values and values[c.value] or '') or c.rating and (t.rated and string.format('%d', t.rating) or '') or c.score and (t.hidden and '-' or string.format('%d', t.score)) or ''
                SetText(cell, text)
                local color = c.value == 1 and Look.mass or c.value == 2 and Look.energy or Look.sum
                if (c.value == 1 or c.value == 2) and text ~= '-' and string.sub(text, 1, 1) == '-' then color = 'ffff7a5a' end
                SetColor(cell, color)
            end
            if not full then r.extra:Hide() end
            if not r.used then
                r.used = true
                r:Show()
            end
        end
    end
    for i = sumLines + 1, table.getn(T.sums) do
        local r = T.sums[i]
        if r.used then
            r.used = false
            r:Hide()
        end
    end
    return y
end

function Refresh()
    if not (T and State.on) then return end
    local score, hud = Score(), Hud()
    local controls = score.controls
    if controls.bg:IsHidden() then return end   -- (folded away, or the photo mode)
    if T:IsHidden() then T:Show() end
    local scores, focus = score.currentScores, GetFocusArmy()
    dirty, lastScores, lastFocus, lastAt = false, scores, focus, CurrentTime()
    State.refreshes = State.refreshes + 1
    local watching = score.ReforgedWatching()

    -- the lines' order
    local armies = GetArmiesTable().armiesTable or {}
    local _, team = score.ReforgedArmyOrder()
    local list, size, teams, own = {}, {}, false, 0
    for index, a in armies do
        if not a.civilian and a.showScore ~= false then
            local t = team[index] or index
            size[t] = (size[t] or 0) + 1
            if size[t] > 1 then teams = true end
            local first = 2
            if not watching and focus ~= -1 then
                if index == focus then first = 0 elseif t == team[focus] then first = 1 end
            end
            local e = { index = index, a = a, team = t, shown = hud.Shown(index), key = first * 1000000 + t * 1000 + index }
            if e.shown then own = own + 1 end
            table.insert(list, e)
        end
    end
    table.sort(list, function(x, y) return x.key < y.key end)
    local n = table.getn(list)

    -- the form and the sizes
    local gaps = 0
    if teams then for i = 2, n do if list[i].team ~= list[i - 1].team then gaps = gaps + 1 end end end
    local observer = score.ReforgedObserverLine()
    local body = HeadHeight + TitleHeight + RowHeight * n + TeamGap * gaps + (observer and observer.Height() + 2 or 0) + 2
    local sumLines = Look.wide and teams and gaps + 1 or 0
    if sumLines > 0 then body = body + sumLines * RowHeight + TeamGap end
    -- (TODO 328, a player's wish: 'full' never the short form, but where the whole table would lie on the buttons at the top middle)
    State.short = Prefs.GetOption('reforged_score_table') ~= 'full' and (n > ManyArmies or not Look.wide and FullWidth * (body + MapHeight) > TwoArea(controls, n, watching and n or own)) or MeetsCentre()
    if not State.short then State.open = false end
    local full = not State.short or State.open
    if T.full ~= full then
        T.full = full
        for _, r in T.lines do if full and r.used then r.extra:Show() else r.extra:Hide() end end
        for _, r in T.sums do if full and r.used then r.extra:Show() else r.extra:Hide() end end
        if full then T.head.extra:Show() T.mapLine:Show() else T.head.extra:Hide() T.mapLine:Hide() end
    end
    local height = body + (full and MapHeight or 0)
    local width = full and FullWidth or ShortWidth
    local key = width .. '/' .. height
    if T.key ~= key then
        T.key = key
        T.Width:Set(width)
        T.Height:Set(height)
        LayoutHelpers.AtTopIn(T.mapLine, T, height - MapHeight)
    end

    -- the head
    local paused = SessionIsPaused and SessionIsPaused()
    local real = score.ReforgedRealSpeed.shown
    local asked = GetGameSpeed() or 0
    -- (the clock says the speed asked for where it can be changed: "00:12:34 (+2)"; else only one that is not +0 is said)
    local said = asked == 0 or (GameInfo().Options or {}).GameSpeed == 'adjustable'
    local over = ReplayOver()
    SetText(T.speed, over and Word('Replay over') or paused and Word('Game paused') or said and '' or string.format(Word('Game speed %+d'), asked))
    SetText(T.real, not paused and not over and real and string.format(Word('Real %+d'), real) or '')
    if real then SetColor(T.real, real >= asked and 'ff7fe07f' or real >= asked - 3 and 'ffffd75e' or 'ffff9d3c') end
    hud.ModeWord(T.mode, Word)
    hud.CapNotice(scores, focus)

    -- the lines
    local board, rows = {}, {}
    local y = HeadHeight + TitleHeight
    for i, e in list do
        local r = T.lines[i]
        if not r then
            r = Line()
            T.lines[i] = r
            if not full then r.extra:Hide() end
        end
        if teams and i > 1 and e.team ~= list[i - 1].team then y = y + TeamGap end
        if r.y ~= y then
            r.y = y
            LayoutHelpers.AtLeftTopIn(r, T, 0, y)
        end
        y = y + RowHeight
        if r.army ~= e.index then
            r.army = e.index
            r.icon = nil
            -- (the game's own hidden line lies under this one: "<player> has been defeated" grows out of it, ArmyAnnounce)
            local line = score.ReforgedLineOf(e.index)
            if line then LayoutHelpers.AtLeftTopIn(line, r) end
        end
        local s = type(scores) == 'table' and scores[e.index] or nil
        local gen = s and s.general or {}
        local out = e.a.outOfGame and true or false
        local icon = tostring(out) .. (out and '' or e.a.color or '')
        if r.icon ~= icon then
            r.icon = icon
            r.color:SetSolidColor(out and 'ff000000' or e.a.color or 'ffffffff')
            r.faction:SetTexture(UIUtil.UIFile(out and '/game/unit-over/icon-skull_bmp.dds' or UIUtil.GetFactionIcon(e.a.faction)))
        end
        r.shown = e.shown and s and true or false
        r.ally = e.index ~= focus and focus ~= -1 and IsAlly(focus, e.index)
        local color = out and 'ffa0a0a0' or e.index == focus and Look.own or Look.name
        local name, rating = NameOf(hud, e.index, e.a.nickname)
        SetColor(r.name, color)
        local pingText, pingColor = nil, nil
        if not out then pingText, pingColor = hud.PingText(e.a.nickname) end
        SetText(r.ping, pingText or '')
        if pingText then SetColor(r.ping, pingColor) end
        local room = NameWidth + ((r.shown or Look.wide) and 0 or (full and ExtraWidth or 0) + AlwaysWidth - Columns[6].width)
        if pingText then room = NameWidth - PingWidth end
        if r.room ~= room then
            r.room = room
            r.nameWidth:Set(room)
        end
        SetName(r, name, room)
        local values = r.shown and hud.BoardValues(e.index, s) or nil
        local points = s and (s.ReforgedHidden and '-' or gen.score ~= nil and tostring(gen.score)) or ''
        if out and lastScore[e.index] then points = lastScore[e.index] end
        lastScore[e.index] = points ~= '' and points ~= '-' and points or nil
        e.sumS, e.sumRating, e.sumScore = s, tonumber(rating), tonumber(points)
        for k, t in r.cells do
            local at = Columns[k].value
            local text = at and (values and values[at] or '') or Columns[k].rating and (rating or '') or not at and not Columns[k].rating and points
            SetText(t, text)
            local c = at == 1 and Look.mass or at == 2 and Look.energy or Columns[k].rating and not out and Look.sum or color
            if out then c = 'ff909090' elseif (at == 1 or at == 2) and text ~= '-' and string.sub(text, 1, 1) == '-' then c = 'ffff7a5a' end
            SetColor(t, c)
        end
        PaintLine(r)
        if not r.used then
            r.used = true
            r:Show()
        end
        rows[i] = { army = e.index, name = name, text = r.name.was, ping = pingText, score = points, values = values, out = out, team = e.team }
        if r.shown then table.insert(board, { name = e.a.nickname, shown = name, values = values, army = e.index, ping = pingText }) end
    end
    for i = n + 1, table.getn(T.lines) do
        local r = T.lines[i]
        if r.used then
            r.used = false
            r.army = nil
            r:Hide()
        end
    end
    T.linesEnd = y
    y = FillSums(list, sumLines, y, full)
    if observer then
        if T.observer ~= observer or T.observerY ~= y then
            LayoutHelpers.AtLeftTopIn(observer, T, 4, y + 2)
            observer.Width:Set(function() return T.Width() - 12 end)
            -- (the slider from the right end: it stays where it is when the table opens or closes)
            observer.speedSlider.Left:Set(function() return observer.Right() - ShortWidth + 17 end)
        end
        T.observerY = y
    end
    T.observer = observer
    State.rows, State.full = rows, full
    hud.State.board = board
    hud.State.speed = T.speed:GetText() .. T.real:GetText()
end
