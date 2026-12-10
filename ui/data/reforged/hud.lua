-- Reforged's in-game information (ours, 2026-12-01; the QoL list's part B: the economy panel, the score board, Notify,
-- the stall warning, and the server's notices in a running game). Our own; nothing of FAF's. Started once the game's
-- interface is up (our hook of /lua/ui/game/gamemain.lua, OnFirstUpdate); fed by our hook of /lua/UserSync.lua.
--
-- - Score board: under the game's score panel, a row for each army the player may see in full (their own and their
--   allies'; every army for an observer and in a replay): mass and energy income a second, units, army value (the mass
--   of what it built less what it lost) and the mass of what it killed. Enemies keep only their score, in the game's
--   own panel above. From the game's own score data (Sync.Score, every second).
--   The rows in the score panel's order (by team, then army number). Above them the game speed line: the speed asked
--   for and the real one (shown with the board turned off too).
-- - Economy panel: under the economy bar, the focus army's mass extractors by tier (how many of each are upgrading),
--   and buttons that upgrade every idle tech 1 or tech 2 extractor at once. The counts are the simulation's (our hook
--   of /lua/simInit.lua, Sync.ReforgedEconomy, every 2 seconds).
-- - Stall warning: when mass or energy runs dry while more is wanted than comes in, a sound and a note (at most every
--   15 seconds for each); the game's own economy bar flashes as it always has (its option econ_warnings).
-- - Notify: a commander's upgrade starting, finishing or stopping, told to the army's allies (our hook of
--   /lua/sim/Unit.lua, Sync.ReforgedNotify).
-- - Notices: a few lines of text near the top of the screen that fade: the above, the chat commands' answers, and
--   what the launcher passes on from the server (a maintenance warning: GPGNet's ReforgedNotice).
-- The Options' Interface tab turns each on or off.
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Prefs = import('/lua/user/prefs.lua')

-- for the tests: what the parts show now
State = { notices = {}, economy = nil, board = {}, stalls = 0, created = false, gpgnet = 0 }

local controls = {}
local economy = nil      -- the focus army's last counts { t1, t2, t3, up }
local lastStall = { MASS = -100, ENERGY = -100 }

-- an option of ours: on unless the player turned it off
function OptionOn(key)
    local v = Prefs.GetOption(key)
    return v == nil or v == 1 or v == true or v == 'on'
end

-- ---- notices -------------------------------------------------------------------------------------------------------

local NoticeLines = 6
local NoticeSeconds = 10

local function LayoutNotices()
    local y = 0
    for i, n in controls.notices or {} do
        LayoutHelpers.AtHorizontalCenterIn(n, controls.noticeGroup)
        LayoutHelpers.AtTopIn(n, controls.noticeGroup, y)
        y = y + n.Height() + 2
    end
end

-- A line of text near the top of the screen for `seconds` (10), in `color` (a light grey).
function Notice(text, color, seconds)
    text = tostring(text or '')
    table.insert(State.notices, text)
    if table.getn(State.notices) > 50 then table.remove(State.notices, 1) end
    LOG("Reforged notice: " .. text)
    if not controls.noticeGroup then return end
    local line = UIUtil.CreateText(controls.noticeGroup, text, 14, UIUtil.bodyFont)
    line:SetColor(color or 'ffe8eef2')
    line:SetDropShadow(true)
    line:DisableHitTest()
    line.born = CurrentTime()
    line.life = seconds or NoticeSeconds
    controls.notices = controls.notices or {}
    table.insert(controls.notices, line)
    while table.getn(controls.notices) > NoticeLines do
        table.remove(controls.notices, 1):Destroy()
    end
    LayoutNotices()
end

local function FadeNotices()
    local now = CurrentTime()
    local changed = false
    for i = table.getn(controls.notices or {}), 1, -1 do
        local n = controls.notices[i]
        local left = n.life - (now - n.born)
        if left <= 0 then
            table.remove(controls.notices, i):Destroy()
            changed = true
        elseif left < 1.5 then
            n:SetAlpha(left / 1.5)
        end
    end
    if changed then LayoutNotices() end
end

-- ---- Notify ----------------------------------------------------------------------------------------------------------

local function Nickname(army)
    local a = GetArmiesTable().armiesTable[army]
    return a and a.nickname or ('Army ' .. tostring(army))
end

local function EnhancementName(unit, work)
    local bp = __blueprints and (__blueprints[unit] or __blueprints[string.lower(unit or '')])
    local e = bp and bp.Enhancements and bp.Enhancements[work]
    local name = e and e.Name and LOC(e.Name)
    return name and name ~= '' and name or work
end

-- Sync.ReforgedNotify of a beat
function Notify(list)
    if type(list) ~= 'table' or not OptionOn('reforged_notify') then return end
    local focus = GetFocusArmy()
    for _, n in list do
        if type(n) == 'table' and n.army and n.army ~= focus and (focus == -1 or IsAlly(focus, n.army)) then
            local what = n.what == 'start' and 'started' or n.what == 'done' and 'finished' or 'stopped'
            local color = n.what == 'done' and 'ff8fe388' or n.what == 'stopped' and 'ffe0a060' or 'ffe8eef2'
            Notice(string.format("%s's commander: %s upgrade %s", Nickname(n.army), EnhancementName(n.unit, n.work), what), color)
        end
    end
end

-- ---- the economy panel -----------------------------------------------------------------------------------------------

-- Sync.ReforgedEconomy: every army's counts
function Economy(all)
    if type(all) ~= 'table' then return end
    local focus = GetFocusArmy()
    economy = focus ~= -1 and all[focus] or nil
    State.economy = economy
    if controls.eco then controls.eco:Refresh() end
end

-- Every idle extractor of the tier (1 or 2) told to upgrade, each to what its blueprint upgrades to; the selection is
-- put back as it was. Returns how many were told.
function UpgradeExtractors(tier)
    if SessionIsReplay() or GetFocusArmy() == -1 then return 0 end
    local before = GetSelectedUnits() or {}
    UISelectionByCategory('MASSEXTRACTION STRUCTURE TECH' .. tier, false, false, false, true)
    local found = GetSelectedUnits() or {}
    local groups, n = {}, 0
    for _, u in found do
        local to = u:GetBlueprint().General and u:GetBlueprint().General.UpgradesTo
        if to and to ~= '' and u:IsIdle() then
            groups[to] = groups[to] or {}
            table.insert(groups[to], u)
        end
    end
    for to, units in groups do
        SelectUnits(units)
        IssueBlueprintCommand("UNITCOMMAND_Upgrade", to, 1, false)
        n = n + table.getn(units)
    end
    SelectUnits(before)
    if n > 0 then
        Notice(string.format("%d tech %d extractor%s upgrading", n, tier, n == 1 and '' or 's'), 'ff8fe388', 4)
    else
        Notice(string.format("No idle tech %d extractor to upgrade", tier), nil, 4)
    end
    return n
end

local function SmallButton(parent, text, onClick)
    local b = Bitmap(parent)
    b:SetSolidColor('cc1c2a33')
    b.label = UIUtil.CreateText(b, text, 11, UIUtil.bodyFont)
    b.label:SetColor('ffd8e6ee')
    b.label:DisableHitTest()
    LayoutHelpers.AtCenterIn(b.label, b)
    b.Width:Set(function() return b.label.Width() + 12 end)
    b.Height:Set(16)
    b.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            self:SetSolidColor('ee2e4757')
        elseif event.Type == 'MouseExit' then
            self:SetSolidColor('cc1c2a33')
        elseif event.Type == 'ButtonPress' then
            PlaySound(Sound({ Cue = 'UI_Economy_Click', Bank = 'Interface' }))
            onClick()
            return true
        end
        return false
    end
    return b
end

-- ---- a teammate takes over (2026-12-10) -----------------------------------------------------------------------------
-- The lobby option "When a player leaves": "A teammate takes over" (SC64AITakeover 'teammate'; our fixes' aibrain.lua):
-- the army of a player who left goes to a teammate still in the game, who commands it beside their own. Each player
-- is told (Sync.ReforgedTakeover); that teammate gets a row of buttons at the top of the screen, one per army they
-- command, which switches the view and the orders between them (the game's SetFocusArmy, which the engine allows for
-- an army the player's command source commands); a click on the army's line in the score panel does the same. When
-- the army goes back to its player (they rejoined) while it is shown, the view goes back to the player's own army.
-- The engine's moho64ui_CommandedArmies (game ui-54) says which armies the player commands (one out of the game is
-- left out here).

State.commanded = {}   -- (for the tests: the armies the player commands, as last seen)
State.takeovers = 0
local lastCommanded = {}

local function Has(list, x)
    for _, v in list or {} do if v == x then return true end end
    return false
end

-- (a list of numbers as words: the game's Lua 5.0 table.concat takes strings only)
local function Words(list)
    local t = {}
    for i, v in list or {} do t[i] = tostring(v) end
    return table.concat(t, ',')
end

-- the armies (from 1) this player commands now, the ones out of the game left out
function Commanded()
    local f = rawget(_G, 'moho64ui_CommandedArmies')
    if not f or SessionIsReplay() then return {} end
    local armies = (GetArmiesTable() or {}).armiesTable or {}
    local list = {}
    for _, army in f() or {} do
        if not (armies[army] and armies[army].outOfGame) then table.insert(list, army) end
    end
    return list
end

-- whether the player commands this army and another one too
function CommandsOthers(army)
    local now = Commanded()
    return table.getn(now) > 1 and Has(now, army)
end

-- the view and the orders to one of the armies the player commands (true when it is one)
function SwitchArmy(army)
    if not Has(Commanded(), army) then return false end
    ConExecute('SetFocusArmy ' .. tostring(army - 1))
    return true
end

-- Sync.ReforgedTakeover of a beat: a list of { army, by, what = 'teammate' | 'ai' | 'back' }
function Takeover(list)
    if type(list) ~= 'table' then return end
    for _, t in list do
        if type(t) == 'table' and t.army then
            State.takeovers = State.takeovers + 1
            local who = Nickname(t.army)
            if t.what == 'teammate' and t.by then
                if t.by == controls.ownArmy then
                    Notice(who .. " left: you command their army too. Switch between the armies with the buttons at the top of the screen.", 'ff8fe388', 15)
                else
                    Notice(who .. " left: " .. Nickname(t.by) .. " takes over their army.", 'ffe8eef2', 10)
                end
            elseif t.what == 'ai' then
                Notice(who .. " left: an AI takes over their army.", 'ffe8eef2', 10)
            elseif t.what == 'back' then
                Notice(who .. " is back and commands their army again.", 'ff8fe388', 10)
            end
        end
    end
end

local function ArmyButton(parent, army, shown)
    local name = Nickname(army)
    if army == controls.ownArmy then name = name .. ' (yours)' end
    local b = SmallButton(parent, name, function() SwitchArmy(army) end)
    b.Height:Set(20)
    local base = shown and 'ee3a6a4a' or 'cc1c2a33'
    b:SetSolidColor(base)
    local handle = b.HandleEvent
    b.HandleEvent = function(self, event)
        local r = handle(self, event)
        if event.Type == 'MouseExit' then self:SetSolidColor(base) end
        return r
    end
    b.army = army
    return b
end

local function RefreshCommanded()
    local now = Commanded()
    local focus = GetFocusArmy()
    -- (the army shown was the player's and is no longer: back to their own, or another of theirs)
    if focus ~= -1 and Has(lastCommanded, focus) and not Has(now, focus) and now[1] then
        local back = Has(now, controls.ownArmy) and controls.ownArmy or now[1]
        ConExecute('SetFocusArmy ' .. tostring(back - 1))
        focus = back
    end
    lastCommanded = now
    State.commanded = now
    local key = Words(now) .. '/' .. tostring(focus)
    if key == controls.commandedKey then return end
    controls.commandedKey = key
    if controls.armyBar then
        controls.armyBar:Destroy()
        controls.armyBar = nil
    end
    if table.getn(now) < 2 then return end
    local frame = GetFrame(0)
    local bar = Group(frame)
    bar.Depth:Set(1000)
    local label = UIUtil.CreateText(bar, 'Your armies:', 12, UIUtil.bodyFont)
    label:SetColor('ffd8e6ee')
    label:SetDropShadow(true)
    label:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(label, bar, 0, 3)
    local x = label.Width() + 8
    bar.buttons = {}
    for _, army in now do
        local b = ArmyButton(bar, army, army == focus)
        LayoutHelpers.AtLeftTopIn(b, bar, x, 0)
        x = x + b.Width() + 6
        table.insert(bar.buttons, b)
    end
    bar.Width:Set(x)
    bar.Height:Set(20)
    LayoutHelpers.AtHorizontalCenterIn(bar, frame)
    LayoutHelpers.AtTopIn(bar, frame, 84)
    controls.armyBar = bar
end

local function CreateEconomyPanel()
    local econ = import('/lua/ui/game/economy.lua').GUI
    if not (econ and econ.bg) then return end
    local g = Group(econ.bg)
    g.Depth:Set(function() return econ.bg.Depth() + 20 end)
    LayoutHelpers.Below(g, econ.bg, 2)
    LayoutHelpers.AtLeftIn(g, econ.bg, 12)
    g.Height:Set(18)
    g.Width:Set(300)
    g.back = Bitmap(g)
    g.back:SetSolidColor('a0081014')
    g.back:DisableHitTest()
    g.text = UIUtil.CreateText(g, '', 11, UIUtil.bodyFont)
    g.text:SetColor('ffb8d8e8')
    g.text:DisableHitTest()
    LayoutHelpers.AtLeftIn(g.text, g, 6)
    LayoutHelpers.AtVerticalCenterIn(g.text, g)
    g.up1 = SmallButton(g, 'Upgrade T1', function() UpgradeExtractors(1) end)
    g.up2 = SmallButton(g, 'Upgrade T2', function() UpgradeExtractors(2) end)
    LayoutHelpers.RightOf(g.up1, g.text, 8)
    LayoutHelpers.AtVerticalCenterIn(g.up1, g)
    LayoutHelpers.RightOf(g.up2, g.up1, 4)
    LayoutHelpers.AtVerticalCenterIn(g.up2, g)
    g.back.Left:Set(g.Left)
    g.back.Top:Set(g.Top)
    g.back.Bottom:Set(g.Bottom)
    g.back.Right:Set(function() return g.up2.Right() + 4 end)
    g.Refresh = function(self)
        if not OptionOn('reforged_economy_panel') or not economy then
            self:Hide()
            return
        end
        self:Show()
        local c = economy
        local up = c.up and c.up > 0 and string.format('  (%d upgrading)', c.up) or ''
        self.text:SetText(string.format('Extractors  T1 %d  T2 %d  T3 %d%s', c[1] or 0, c[2] or 0, c[3] or 0, up))
        if SessionIsReplay() or GetFocusArmy() == -1 then
            self.up1:Hide()
            self.up2:Hide()
        else
            if (c[1] or 0) > 0 then self.up1:Show() else self.up1:Hide() end
            if (c[2] or 0) > 0 then self.up2:Show() else self.up2:Hide() end
        end
    end
    g:Hide()
    controls.eco = g
end

-- ---- the score board -------------------------------------------------------------------------------------------------

local Columns = { { 'Mass', 44 }, { 'Energy', 50 }, { 'Units', 40 }, { 'Value', 46 }, { 'Kills', 46 } }
local NameWidth = 96

local function Short(v)
    v = tonumber(v) or 0
    if v >= 100000 then return string.format('%dk', math.floor(v / 1000 + 0.5)) end
    if v >= 10000 then return string.format('%.1fk', v / 1000) end
    return string.format('%d', math.floor(v + 0.5))
end

local function Rate(v)
    v = (tonumber(v) or 0) * 10  -- (the game's stat is per tick)
    if v >= 1000 then return string.format('+%.1fk', v / 1000) end
    if v >= 100 then return string.format('+%d', math.floor(v + 0.5)) end
    return string.format('+%.1f', v)
end

local function Shown(army)
    local focus = GetFocusArmy()
    if focus == -1 or SessionIsReplay() then return true end
    return army == focus or IsAlly(focus, army)
end

local function BoardRow(parent)
    local r = Group(parent)
    r.Height:Set(14)
    r.Width:Set(parent.Width)
    r.color = Bitmap(r)
    r.color.Width:Set(8)
    r.color.Height:Set(10)
    LayoutHelpers.AtLeftIn(r.color, r, 4)
    LayoutHelpers.AtVerticalCenterIn(r.color, r)
    r.name = UIUtil.CreateText(r, '', 11, UIUtil.bodyFont)
    LayoutHelpers.AtLeftIn(r.name, r, 16)
    LayoutHelpers.AtVerticalCenterIn(r.name, r)
    r.name.Right:Set(function() return r.Left() + 16 + NameWidth end)
    r.name:SetClipToWidth(true)
    r.cells = {}
    local x = 16 + NameWidth
    for i, c in Columns do
        x = x + c[2]
        local t = UIUtil.CreateText(r, '', 11, UIUtil.bodyFont)
        LayoutHelpers.AtVerticalCenterIn(t, r)
        local right = x
        t.Right:Set(function() return r.Left() + right end)
        r.cells[i] = t
    end
    r:DisableHitTest(true)
    return r
end

-- How far right the board may reach: 6 px left of the original's commander and idle-unit icons when they start above
-- the board's bottom, else no limit. (The icons come and go with the units, so each is asked with care)
function IconsLeft(bottom)
    local av = import('/lua/ui/game/avatars.lua').controls
    local left, top
    local function take(c)
        if not c then return end
        local ok, l, t = pcall(function() if not c:IsHidden() then return c.Left(), c.Top() end end)
        if ok and l then
            left = math.min(left or l, l)
            top = math.min(top or t, t)
        end
    end
    if av and av.avatarGroup and not av.avatarGroup:IsHidden() then
        for _, a in av.avatars or {} do take(a) end
        take(av.idleEngineers or nil)
        take(av.idleFactories or nil)
    end
    if left and top < bottom then return left - 6 end
    return 100000
end

local SpeedLine, SpeedWidth = 18, 170  -- (the game speed line's height, and the board's width with it alone)
local BoardWidth = 16 + NameWidth + 8
for _, c in Columns do BoardWidth = BoardWidth + c[2] end

local function CreateScoreBoard()
    local score = import('/lua/ui/game/score.lua').controls
    if not (score and score.bg and score.bgBottom) then return end
    local g = Group(score.bg)
    g.Width:Set(BoardWidth)
    g.Height:Set(14)
    LayoutHelpers.Below(g, score.bgBottom, 2)
    -- (the right edge stays left of the original's commander and idle-unit icons, at the screen's right edge from about
    -- y 150, whenever the board reaches down to them: in a 4v4 it covered the commander's icon, 2026-12-08. Refresh
    -- sets the limit)
    g.limit = import('/lua/lazyvar.lua').Create(100000)
    g.Right:Set(function() return math.min(score.bgBottom.Right(), g.limit()) end)
    g.Left:Set(function() return g.Right() - g.Width() end)
    g.back = Bitmap(g)
    g.back:SetSolidColor('b0081014')
    LayoutHelpers.FillParent(g.back, g)
    g.back:DisableHitTest()
    -- the game speed line (reported: the chosen and the real speed differ, and ui-45's first staging showed
    -- only the real one, small, in the header): the speed asked for and the real one, on a line of their own at the
    -- top, the real one green when it keeps up, yellow a little behind, orange far behind. Before ui-45 the clock said
    -- "(+10, real +6)" and ran under the unit count. The line shows with the board turned off too.
    g.speed = UIUtil.CreateText(g, '', 12, UIUtil.bodyFont)
    LayoutHelpers.AtLeftTopIn(g.speed, g, 6, 2)
    g.speed:SetColor('ffe8eef2')
    g.speedReal = UIUtil.CreateText(g, '', 12, UIUtil.bodyFont)
    LayoutHelpers.RightOf(g.speedReal, g.speed, 12)
    g.head = BoardRow(g)
    LayoutHelpers.AtLeftTopIn(g.head, g, 0, SpeedLine)
    g.head.color:Hide()
    for i, c in Columns do
        g.head.cells[i]:SetText(c[1])
        g.head.cells[i]:SetColor('ff7fa8bf')
    end
    g.head.name:SetText('Reforged')
    g.head.name:SetColor('ff7fa8bf')
    g.rows = {}
    g:DisableHitTest(true)
    g.Refresh = function(self)
        local scorePanel = import('/lua/ui/game/score.lua')
        local scores = scorePanel.currentScores
        -- the game speed line: the speed asked for, and the real one (the score panel's measure)
        local real = scorePanel.ReforgedRealSpeed and scorePanel.ReforgedRealSpeed.shown
        local asked = GetGameSpeed() or 0
        if SessionIsPaused and SessionIsPaused() then
            self.speed:SetText('Game paused')
            self.speedReal:SetText('')
        else
            self.speed:SetText(string.format('Game speed %+d', asked))
            self.speedReal:SetText(real and string.format('Real %+d', real) or '')
            if real then self.speedReal:SetColor(real >= asked and 'ff7fe07f' or real >= asked - 3 and 'ffffd75e' or 'ffff9d3c') end
        end
        State.speed = self.speed:GetText() .. (real and self.speedReal:GetText() ~= '' and (', ' .. self.speedReal:GetText()) or '')
        local list = {}
        if OptionOn('reforged_score_board') and type(scores) == 'table' then
            for index, a in GetArmiesTable().armiesTable do
                if not a.civilian and a.showScore ~= false and scores[index] and Shown(index) then
                    table.insert(list, { index = index, army = a, s = scores[index] })
                end
            end
        end
        -- (the score panel's own steady order, by team then army number, since 2026-12-08: by score the rows changed
        -- places every second, "like a Christmas tree")
        local before = scorePanel.ReforgedArmyOrder and scorePanel.ReforgedArmyOrder()
        table.sort(list, function(x, y)
            if before then return before(x.index, y.index) end
            return x.index < y.index
        end)
        State.board = {}
        for i, e in list do
            local r = self.rows[i]
            if not r then
                r = BoardRow(self)
                self.rows[i] = r
            end
            LayoutHelpers.AtLeftTopIn(r, self, 0, SpeedLine + 14 * i)
            r:Show()
            local s, gen, res = e.s, e.s.general or {}, e.s.resources or {}
            local built = gen.built and gen.built.mass or 0
            local lost = gen.lost and gen.lost.mass or 0
            local values = {
                Rate(res.massin and res.massin.rate),
                Rate(res.energyin and res.energyin.rate),
                Short(gen.currentunits and gen.currentunits.count),
                Short(math.max(0, built - lost)),
                Short(gen.kills and gen.kills.mass),
            }
            r.color:SetSolidColor(e.army.color or 'ffffffff')
            r.name:SetText(e.army.nickname or '')
            local out = e.army.outOfGame
            local color = out and 'ff808080' or (e.index == GetFocusArmy() and 'ffffc060' or 'ffe8eef2')
            r.name:SetColor(color)
            for k, t in r.cells do
                t:SetText(values[k])
                t:SetColor(k == 1 and 'ffb7e75f' or k == 2 and 'fff7e75f' or color)
            end
            table.insert(State.board, { name = e.army.nickname, values = values })
        end
        local n = table.getn(list)
        -- (no rows, as with the board turned off: the speed line alone, narrower)
        self.Width:Set(n > 0 and BoardWidth or SpeedWidth)
        self.Height:Set(n > 0 and (SpeedLine + 2 + 14 * (n + 1)) or (SpeedLine + 2))
        self:Show()
        -- (after the Show, which shows every child again: the rows not used now hidden. Before 2026-12-08 they were
        -- hidden first and so came back: a watcher looking through one army still saw every army's row)
        if n == 0 then self.head:Hide() end
        for i = n + 1, table.getn(self.rows) do self.rows[i]:Hide() end
        local limit = IconsLeft(self.Top() + self.Height())
        if self.limit() ~= limit then self.limit:Set(limit) end
    end
    g:Hide()
    controls.board = g
end

-- ---- the stall warning -----------------------------------------------------------------------------------------------

local function CheckStalls()
    if SessionIsReplay() or GetFocusArmy() == -1 or not OptionOn('reforged_stall_warning') then return end
    local e = GetEconomyTotals()
    if not e then return end
    local now = CurrentTime()
    for _, kind in { 'MASS', 'ENERGY' } do
        local stored = e.stored and e.stored[kind] or 0
        local income = e.income and e.income[kind] or 0
        local wanted = e.lastUseRequested and e.lastUseRequested[kind] or 0
        if stored < 1 and wanted > income * 1.05 and wanted > 0 then
            if now - lastStall[kind] > 15 then
                lastStall[kind] = now
                State.stalls = State.stalls + 1
                PlaySound(Sound({ Cue = 'UI_Menu_Error_01', Bank = 'Interface' }))
                Notice(kind == 'MASS' and 'Out of mass: building slows down' or 'Out of energy: building and shields slow down',
                    'fff07060', 5)
            end
        end
    end
end

-- ---- the launcher's messages (GPGNet) ----------------------------------------------------------------------------

local function PollLauncher()
    if not (rawget(_G, 'moho64ui_GpgNetPoll') and rawget(_G, 'GpgNetActive') and GpgNetActive()) then return end
    -- (2026-12-05: the launcher's messages for this display that the menu's own loop took first, ui/menus/main.lua's
    -- hook, are read before the link's: a server notice sent as the battle began was lost there, app_test)
    local left = rawget(_G, 'SC64LauncherForHud')
    if left then rawset(_G, 'SC64LauncherForHud', nil) end
    local li = 1
    local function Next()
        if left and left[li] then li = li + 1 return left[li - 1] end
        return moho64ui_GpgNetPoll()
    end
    local m = Next()
    while m do
        State.gpgnet = State.gpgnet + 1
        if m[1] == 'ReforgedNotice' then
            Notice('Server: ' .. tostring(m[2] or ''), 'ffffd070', 30)
        elseif m[1] == 'ReforgedAnswer' then
            Notice(tostring(m[2] or ''), 'ffb8d8e8', 8)
        elseif m[1] == 'ReforgedRejoinPeer' then
            -- (a player who left comes back: [127.0.0.1:port of the launcher's relay link for them, name, id]; the
            -- engine connects, and their game asks to be let back in: ui/app/game_session.cpp NetRejoinPeer)
            local ok = rawget(_G, 'moho64ui_RejoinPeer') and moho64ui_RejoinPeer(tostring(m[2]), tonumber(m[4]) or -1)
            LOG("Reforged: " .. tostring(m[3]) .. " comes back into the battle at tick " .. GameTick() .. ": " .. (ok and "connecting" or "not in this game"))
            if ok then Notice(tostring(m[3]) .. " is rejoining the battle: the game waits a moment for them", 'ff8fe388', 10) end
        end
        m = Next()
    end
end

-- ---- start ---------------------------------------------------------------------------------------------------------

function Create()
    if State.created then return end
    State.created = true
    local frame = GetFrame(0)
    controls.noticeGroup = Group(frame)
    controls.noticeGroup.Depth:Set(1000)
    controls.noticeGroup.Width:Set(600)
    controls.noticeGroup.Height:Set(120)
    LayoutHelpers.AtHorizontalCenterIn(controls.noticeGroup, frame)
    LayoutHelpers.AtTopIn(controls.noticeGroup, frame, 110)
    controls.noticeGroup:DisableHitTest(true)
    controls.ownArmy = GetFocusArmy()  -- ([takeover] the player's own army, as the game began)
    local ok, why = pcall(CreateEconomyPanel)
    if not ok then WARN("Reforged economy panel: " .. tostring(why)) end
    ok, why = pcall(CreateScoreBoard)
    if not ok then WARN("Reforged score board: " .. tostring(why)) end
    import('/moho64ui/reforged/paint.lua').Reset()
    ForkThread(function()
        local t = 0
        while true do
            WaitSeconds(0.25)
            t = t + 1
            local ok2, why2 = pcall(function()
                FadeNotices()
                if math.mod(t, 2) == 0 then
                    PollLauncher()
                    RefreshCommanded()
                end
                if math.mod(t, 4) == 0 then
                    CheckStalls()
                    if controls.board then controls.board:Refresh() end
                    if controls.eco then controls.eco:Refresh() end
                end
            end)
            if not ok2 then WARN("Reforged in-game information: " .. tostring(why2)) end
        end
    end)
    LOG("Reforged: the in-game information is up")
end
