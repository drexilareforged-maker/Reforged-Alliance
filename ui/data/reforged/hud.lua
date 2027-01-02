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
--   and buttons that upgrade idle tech 1 or tech 2 extractors: one a click, five with Shift, nearest the commander
--   first, only while the economy can carry them (since 2026-12-11; before: all at once). The counts are the simulation's (our hook
--   of /lua/simInit.lua, Sync.ReforgedEconomy, every 2 seconds).
-- - Stall warning: when mass or energy runs dry while more is wanted than comes in, a sound and a note (at most every
--   15 seconds for each); the game's own economy bar flashes as it always has (its option econ_warnings).
-- - Notify: a commander's upgrade starting, finishing or stopping, told to the army's allies (our hook of
--   /lua/sim/Unit.lua, Sync.ReforgedNotify; shown by /moho64ui/reforged/notify.lua with the constructions' notices
--   and the labels over upgrading commanders).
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

-- (Survival's panel above them is taller while its extra lines show: the notices start `y` from the top of the screen, 110 at first)
function SetNoticeTop(y)
    if controls.noticeGroup then LayoutHelpers.AtTopIn(controls.noticeGroup, GetFrame(0), y or 110) end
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

function Nickname(army)
    local a = GetArmiesTable().armiesTable[army]
    -- ([ui3] F-ui-091: with Show Player Names on "Allies Only", an enemy is "Player <n>")
    local ok, shown = pcall(function() return import('/moho64ui/reforged/chat.lua').ShownName(army, a and a.nickname) end)
    if ok and shown then return shown end
    return a and a.nickname or ('Army ' .. tostring(army))
end

-- Sync.ReforgedNotify of a beat. ([ui3] 2026-12-11: the notices, the constructions' and the labels over the commanders
-- are /moho64ui/reforged/notify.lua's)
function Notify(list)
    import('/moho64ui/reforged/notify.lua').Notify(list)
end

-- ---- the economy panel -----------------------------------------------------------------------------------------------

-- Sync.ReforgedEconomy: every army's counts
function Economy(all)
    if type(all) ~= 'table' then return end
    local focus = GetFocusArmy()
    economy = focus ~= -1 and all[focus] or nil
    State.economy = economy
    if controls.eco then controls.eco:Refresh() end
    RunAutoUpgrades()
end

-- [extractor-upgrade] (a player's report on ui-56, 2026-12-11: one click upgraded every idle extractor of the tier at
-- once and stalled the economy) A click on Upgrade T1 / Upgrade T2 starts ONE upgrade, Shift and a click five
-- (ExtractorUpgradeCount). They are taken in a fixed order (ExtractorOrder): the lowest tier first, then the nearest to
-- the commander (the army's start when it has none), then the lowest entity id, so the same click on the same game
-- gives the same orders. An upgrade starts only while the economy can carry it to its end (Spare): its mass and its
-- energy a second no more than the income less what is asked for, plus what is stored spread over the upgrade's time;
-- each one started takes its share before the next is weighed, and so do upgrades told in the last seconds that the
-- simulation does not show under way yet (pending), so quick clicks cannot start more than the economy carries.

ExtractorUpgradeCount = { click = 1, shift = 5 }

local pending = {}    -- entity id -> { mass, energy (a second), tick (GameTick when told) }
local startSpot = nil -- where the focus army's commander was first seen (the army's start), and for which army

-- What the extractor upgrades to, and what that takes: mass and energy a second, and seconds. nil: no upgrade.
function UpgradeCost(u)
    local bp = u:GetBlueprint()
    local to = bp.General and bp.General.UpgradesTo
    local tbp = to and to ~= '' and __blueprints[to]
    if not tbp then return nil end
    local e = tbp.Economy or {}
    local rate = (bp.Economy and bp.Economy.BuildRate) or 1
    local seconds = (e.BuildTime or 1) / math.max(rate, 0.01)
    return { to = to, seconds = seconds, mass = (e.BuildCostMass or 0) / seconds, energy = (e.BuildCostEnergy or 0) / seconds }
end

-- The place the order counts distance from: the focus army's commander; without one, where it was first seen.
local function Home()
    local focus = GetFocusArmy()
    for _, c in GetArmyAvatars() or {} do
        if not c:IsDead() and EntityCategoryContains(categories.COMMAND, c) then
            local p = c:GetPosition()
            if not startSpot or startSpot.army ~= focus then startSpot = { army = focus, p[1], p[3] } end
            return p[1], p[3]
        end
    end
    if startSpot and startSpot.army == focus then return startSpot[1], startSpot[2] end
    return nil
end

local function TierOf(u)
    for t = 1, 3 do
        if EntityCategoryContains(categories['TECH' .. t], u) then return t end
    end
    return 4
end

-- The extractors in the button's order: lowest tier, nearest to Home, lowest entity id.
function ExtractorOrder(units)
    local hx, hz = Home()
    local rows = {}
    for _, u in units do
        local p = u:GetPosition()
        local d = hx and ((p[1] - hx) * (p[1] - hx) + (p[3] - hz) * (p[3] - hz)) or 0
        table.insert(rows, { u = u, tier = TierOf(u), d = d, id = tonumber(u:GetEntityId()) or 0 })
    end
    table.sort(rows, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local out = {}
    for i, r in rows do out[i] = r.u end
    return out
end

-- What the economy has to spare a second for an upgrade of `seconds` (mass, energy): income less what is asked for,
-- plus what is stored spread over the upgrade's time, less what upgrades told but not yet under way will take. `keep`: that
-- share of the storage's size is left out of what is stored.
function Spare(seconds, keep)
    local econ = GetEconomyTotals()
    local perTick = GetSimTicksPerSecond and GetSimTicksPerSecond() or 10
    local function of(kind)
        local income = (econ.income and econ.income[kind] or 0) * perTick
        local asked = (econ.lastUseRequested and econ.lastUseRequested[kind] or 0) * perTick
        local stored = (econ.stored and econ.stored[kind] or 0) - (keep or 0) * (econ.maxStorage and econ.maxStorage[kind] or 0)
        return income - asked + stored / math.max(seconds, 1)
    end
    local mass, energy = of('MASS'), of('ENERGY')
    for _, p in pending do
        mass = mass - p.mass
        energy = energy - p.energy
    end
    return mass, energy
end

-- Orders told that the simulation now shows (the unit busy, or gone), or older than 5 s, leave `pending`.
local function DropPending()
    local now = GameTick()
    for id, p in pending do
        local u = GetUnitById(id)
        if not u or u:IsDead() or not u:IsIdle() or now - p.tick > 50 then pending[id] = nil end
    end
end

-- Up to `count` (1 when not given) idle extractors of the tier (1 or 2) told to upgrade, in ExtractorOrder, each only
-- while the economy carries it; the selection is put back as it was. Returns how many were told and the list of them.
function UpgradeExtractors(tier, count)
    count = count or ExtractorUpgradeCount.click
    if SessionIsReplay() or GetFocusArmy() == -1 then return 0, {} end
    DropPending()
    local before = GetSelectedUnits() or {}
    UISelectionByCategory('MASSEXTRACTION STRUCTURE TECH' .. tier, false, false, false, true)
    local found = GetSelectedUnits() or {}
    local idle = {}
    for _, u in found do
        if u:IsIdle() and not pending[u:GetEntityId()] and UpgradeCost(u) then table.insert(idle, u) end
    end
    local told, short = {}, nil
    for _, u in ExtractorOrder(idle) do
        if table.getn(told) >= count then break end
        local cost = UpgradeCost(u)
        local mass, energy = Spare(cost.seconds)
        if mass < cost.mass or energy < cost.energy then
            short = { mass = mass, energy = energy, cost = cost }
            break
        end
        SelectUnits({ u })
        IssueBlueprintCommand("UNITCOMMAND_Upgrade", cost.to, 1, false)
        pending[u:GetEntityId()] = { mass = cost.mass, energy = cost.energy, tick = GameTick() }
        table.insert(told, u)
    end
    SelectUnits(before)
    local n = table.getn(told)
    if n > 0 then
        Notice(string.format(LOC(n == 1 and "%d tech %d extractor upgrading" or "%d tech %d extractors upgrading"), n, tier), 'ff8fe388', 4)
    end
    if short then
        local what = short.mass < short.cost.mass and string.format(LOC("mass %+.0f/s of %.0f/s"), short.mass, short.cost.mass)
            or string.format(LOC("energy %+.0f/s of %.0f/s"), short.energy, short.cost.energy)
        Notice(string.format(LOC(n > 0 and "Not enough to spare for another tech %d upgrade (%s)" or "Not enough to spare for a tech %d upgrade (%s)"), tier, what), 'ffffb060', 4)
    elseif n == 0 then
        Notice(string.format(LOC("No idle tech %d extractor to upgrade"), tier), nil, 4)
    end
    return n, told
end

-- [autoex] (a player's wish of 2027-01-01, TODO 351) A right click on Upgrade T1 or Upgrade T2 has the extractors of that
-- tier upgrade by themselves until the next right click: every 2 seconds (with the simulation's counts) the next one in
-- ExtractorOrder starts while the economy carries it to its end, a fifth of the storage left alone. With both on, no tech
-- 2 one starts while a tech 1 one still waits. One the player stops is not started again by itself. Off in every new
-- game; not in a Vanilla one. The orders go to the extractor itself: what the player has selected or aims stays as it is.
local AutoKeep = 0.2
local auto = { false, false }
local autoTold = {}     -- entity id -> the tick it was told by itself; false: the player stopped it

function CanAuto()
    if SessionIsReplay() or GetFocusArmy() == -1 then return false end
    return ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode ~= 'vanilla'
end

function AutoUpgrades(tier) return auto[tier] end

function SetAutoUpgrades(tier, on)
    if not CanAuto() or auto[tier] == on then return end
    auto[tier] = on
    if on then
        autoTold = {}
        Notice(string.format(LOC("Tech %d extractors now upgrade by themselves while the economy can carry it. Right-click again to stop."), tier), 'ff8fe388', 6)
    else
        Notice(string.format(LOC("Tech %d extractors no longer upgrade by themselves"), tier), nil, 4)
    end
    if controls.eco then controls.eco:Refresh() end
end

function RunAutoUpgrades()
    if not (auto[1] or auto[2]) or not (economy and economy.idle) or not CanAuto() then return end
    DropPending()
    local now = GameTick()
    for tier = 1, 2 do
        if auto[tier] then
            local idle = {}
            for _, id in economy.idle[tier] or {} do
                local u = GetUnitById(id)
                if u and not u:IsDead() and u:IsIdle() and not pending[id] and UpgradeCost(u) then
                    if autoTold[id] and now - autoTold[id] > 50 then autoTold[id] = false end
                    if autoTold[id] == nil then table.insert(idle, u) end
                end
            end
            local u = ExtractorOrder(idle)[1]
            if u then
                local cost = UpgradeCost(u)
                local mass, energy = Spare(cost.seconds, AutoKeep)
                if mass >= cost.mass and energy >= cost.energy then
                    local id = u:GetEntityId()
                    import('/lua/ui/game/commandmode.lua').ReforgedQuietly(function()
                        IssueBlueprintCommandToUnit(u, "UNITCOMMAND_Upgrade", cost.to, 1, false)
                    end)
                    pending[id] = { mass = cost.mass, energy = cost.energy, tick = now }
                    autoTold[id] = now
                end
                return
            end
        end
    end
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
            onClick(event)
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
-- [camp] (2026-12-12, players' report PR-04) A teammate's army is taken over only in a network game: in a
-- single-player session (a campaign operation, a skirmish) the one player's command source is given to every army
-- by the session, which is no takeover, so none is listed there and the bar of army buttons never shows.
function Commanded()
    local f = rawget(_G, 'moho64ui_CommandedArmies')
    if not f or SessionIsReplay() or not SessionIsMultiplayer() then return {} end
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
    pcall(function() import('/moho64ui/reforged/playerlines.lua').Takeover(list, Nickname) end)  -- ([ui5] PR-113: the chat's lines)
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
    if PanelsAway() then bar:Hide() end  -- [panelsaway]
end

-- [panelsaway] (2026-12-23, TODO 44: the photo mode left the economy numbers and the score board on the screen) Whether the
-- game's panels are put away (its own HideGameUI: the photo mode, a cinematic, the player's key). What is drawn anew by
-- itself every beat or second asks this first: a control shown under a hidden parent is on the screen.
function PanelsAway()
    return import('/lua/ui/game/gamemain.lua').gameUIHidden and true or false
end

-- The panels put away or brought back just now (gamemain.lua's hook of HideGameUI), a paused game's too.
function PanelsChanged()
    if not State.created then return end
    local away = PanelsAway()
    for _, c in { controls.noticeGroup, controls.armyBar } do
        if c and not IsDestroyed(c) then if away then c:Hide() else c:Show() end end
    end
    -- (the economy bar's reclaim figures hang on its warning light, which does not hide with the bar)
    local bar = import('/lua/ui/game/economy.lua').GUI
    for _, group in { bar.mass, bar.energy } do
        for _, c in { group.sc64Reclaim, group.sc64ReclaimTotal } do
            if c and not IsDestroyed(c) then if away then c:Hide() else c:Show() end end
        end
    end
    RefreshBoard()
    if controls.eco then controls.eco:Refresh() end
end

-- (Reforged Interface, 2027-01-01: the line is a panel of its own there, and the ping panel under it makes room while it shows)
EconomyOwn = false
function UseOwnEconomyPanel() EconomyOwn = true end

local function CreateEconomyPanel()
    local econ = import('/lua/ui/game/economy.lua').GUI
    if not (econ and econ.bg) then return end
    local g = Group(econ.bg)
    g.Depth:Set(function() return econ.bg.Depth() + 20 end)
    LayoutHelpers.Below(g, econ.bg, 2)
    LayoutHelpers.AtLeftIn(g, econ.bg, EconomyOwn and 4 or 12)
    g.Height:Set(EconomyOwn and 20 or 18)
    g.Width:Set(300)
    g.back = Bitmap(g)
    g.back:SetSolidColor('a0081014')
    g.back:DisableHitTest()
    -- [selection] (2026-12-11, a player's report on ui-56: "Units often fail to be selected") The group is 300 pixels wide
    -- whatever shows of it, and took every click there: on the world beside the panel too. Only what shows takes one now:
    -- its back (as far as the buttons reach) and the buttons; the back at the group's depth, under the buttons.
    g:DisableHitTest()
    g.back:EnableHitTest()
    g.back.Depth:Set(function() return g.Depth() end)
    g.text = UIUtil.CreateText(g, '', 11, UIUtil.bodyFont)
    g.text:SetColor('ffb8d8e8')
    g.text:DisableHitTest()
    LayoutHelpers.AtLeftIn(g.text, g, EconomyOwn and 9 or 6)
    LayoutHelpers.AtVerticalCenterIn(g.text, g)
    -- (a click: one extractor; Shift and a click: five; see UpgradeExtractors)
    local function Press(tier)
        return function(event)
            local shift = event and event.Modifiers and event.Modifiers.Shift
            if event and event.Modifiers and event.Modifiers.Right and CanAuto() then  -- [autoex]
                SetAutoUpgrades(tier, not AutoUpgrades(tier))
                return
            end
            UpgradeExtractors(tier, shift and ExtractorUpgradeCount.shift or ExtractorUpgradeCount.click)
        end
    end
    g.up1 = SmallButton(g, 'Upgrade T1', Press(1))
    g.up2 = SmallButton(g, 'Upgrade T2', Press(2))
    local Tooltip = import('/lua/ui/game/tooltip.lua')
    for tier, b in { g.up1, g.up2 } do
        Tooltip.AddControlTooltip(b, { text = string.format(LOC('Upgrade T%d extractors'), tier),
            body = string.format(LOC('Click: upgrade one idle tech %d mass extractor. Shift+click: upgrade %d. The nearest to your commander go first. An upgrade starts only while your spare mass and energy can carry it.'), tier, ExtractorUpgradeCount.shift)
                .. (CanAuto() and ' ' .. LOC('Right-click: they upgrade by themselves, one after the other, until you right-click again.') or '') })
    end
    LayoutHelpers.RightOf(g.up1, g.text, 8)
    LayoutHelpers.AtVerticalCenterIn(g.up1, g)
    LayoutHelpers.RightOf(g.up2, g.up1, 4)
    LayoutHelpers.AtVerticalCenterIn(g.up2, g)
    g.back.Left:Set(g.Left)
    g.back.Top:Set(g.Top)
    g.back.Bottom:Set(g.Bottom)
    g.back.Right:Set(function() return g.up2.Right() + 4 end)
    -- (EconomyOwn, and the left and right layouts: the ping panel stands under the line while it shows, else where the game put
    -- it; the left layout's orders and build panels, which hang under the ping panel, make the same room)
    local function Room(shown)
        if not EconomyOwn and UIUtil.currentLayout == 'bottom' then return end
        local c = import('/lua/ui/game/multifunction.lua').controls
        if not (c and c.bg and c.collapseArrow) or IsDestroyed(c.bg) then return end
        if g.room == shown and g.roomOf == c.bg and g.roomLayout == UIUtil.currentLayout then return end
        LayoutHelpers.Below(c.bg, econ.bg, shown and 25 or 5)
        LayoutHelpers.AtTopIn(c.collapseArrow, GetFrame(0), shown and 117 or 97)
        if UIUtil.currentLayout == 'left' then
            local b = import('/lua/ui/game/borders.lua').controls
            b.controlClusterGroup.Top:Set(function() return b.statusClusterGroup.Bottom() + (shown and 20 or 0) end)
        end
        g.room, g.roomOf, g.roomLayout = shown, c.bg, UIUtil.currentLayout
    end
    g.Refresh = function(self)
        if not OptionOn('reforged_economy_panel') or not economy or PanelsAway() then
            self:Hide()
            Room(false)
            return
        end
        self:Show()
        Room(true)
        local c = economy
        local up = c.up and c.up > 0 and string.format(LOC('  (%d upgrading)'), c.up) or ''
        for tier, b in { self.up1, self.up2 } do  -- [autoex]
            b.label:SetText(string.format(LOC(auto[tier] and 'Auto T%d' or 'Upgrade T%d'), tier))
            b.label:SetColor(auto[tier] and 'ff8fe388' or 'ffd8e6ee')
        end
        self.text:SetText(string.format(LOC('Extractors  T1 %d  T2 %d  T3 %d%s'), c[1] or 0, c[2] or 0, c[3] or 0, up))
        -- (PR-67: the buttons are their own switch, the option "Extractor Upgrade Buttons"; the panel's back is only as wide
        -- as what it holds)
        local buttons = OptionOn('reforged_extractor_buttons')
        if self.buttonsShown ~= buttons then
            self.buttonsShown = buttons
            if buttons then
                self.back.Right:Set(function() return self.up2.Right() + 4 end)
            else
                self.back.Right:Set(function() return self.text.Right() + 6 end)
            end
        end
        if SessionIsReplay() or GetFocusArmy() == -1 or not buttons then
            self.up1:Hide()
            self.up2:Hide()
        else
            if (c[1] or 0) > 0 then self.up1:Show() else self.up1:Hide() end
            if (c[2] or 0) > 0 then self.up2:Show() else self.up2:Hide() end
        end
    end
    -- the game has laid its panels out anew
    g.LayoutChanged = function(self)
        self.room = nil
        self:Refresh()
    end
    g:Hide()
    controls.eco = g
end

-- The game has changed its layout (gamemain.lua's hook of SetLayout).
function LayoutChanged()
    if controls.eco and not IsDestroyed(controls.eco) then controls.eco:LayoutChanged() end
end

-- (for the tests: the panel itself)
function EconomyPanel() return controls.eco end
-- (for the tests: the panel's two buttons, Upgrade T1 and Upgrade T2, once the panel is made)
function EconomyButtons()
    if not controls.eco then return nil end
    return controls.eco.up1, controls.eco.up2
end

-- ---- the score board -------------------------------------------------------------------------------------------------

local Columns = { { 'Mass', 44 }, { 'Energy', 50 }, { 'Units', 40 }, { 'Value', 46 }, { 'Kills', 46 } }
-- ([ui3] 2026-12-12: 168 wide, 96 before: "[tag] name [rating]" in 132 of it, a slow link's ping in the last 36)
local NameWidth = 168
local PingWidth = 36
-- (for the tests: where the figures begin)
function NameColumn() return NameWidth end

-- [ui3] (2026-12-11; F-ui-065 and 120's clan tag) A player's clan tag, from the game's option ClanTags (the lobby puts
-- each player's tag there, by their name): the tag as the board shows it, "[TAG]" before the name, or nil. A tag is text
-- without brackets or control characters, at most 6 bytes long (the lobby refuses a longer one). `State.clanTags` stands in for the option (for the tests).
function ClanTagOf(nickname)
    if type(nickname) ~= 'string' then return nil end
    local tags = State.clanTags
    if type(tags) ~= 'table' then
        local ok, info = pcall(function() return SessionGetScenarioInfo() end)
        tags = ok and type(info) == 'table' and type(info.Options) == 'table' and info.Options.ClanTags or nil
    end
    local tag = type(tags) == 'table' and tags[nickname]
    if type(tag) ~= 'string' then return nil end
    tag = string.gsub(tag, '[%[%]%c]', '')
    tag = string.gsub(tag, '^%s+', '')
    tag = string.gsub(tag, '%s+$', '')
    if tag == '' then return nil end
    return string.sub(tag, 1, 6)
end

-- [ui3] (2026-12-12; F-ui-120, Reader R-q5 Q23) What stands after a player's name on the board, in brackets: in a game
-- that has the game option Divisions (a table: the matchmaker's lobby makes it) the player's division, first letter in
-- capitals, and nothing for a player the table does not hold; otherwise the player's rating from the game option Ratings
-- (name -> number), rounded to the whole number, a player the table does not hold counting 0. A game whose Ratings is empty
-- or missing (a lobby that has no ratings) shows nothing. `State.divisions` and `State.ratings` stand in for the options (for
-- the tests). Returns the text without the brackets, or nil.
function RatingOf(nickname)
    if type(nickname) ~= 'string' then return nil end
    local options
    if type(State.divisions) ~= 'table' and type(State.ratings) ~= 'table' then
        local ok, info = pcall(function() return SessionGetScenarioInfo() end)
        options = ok and type(info) == 'table' and type(info.Options) == 'table' and info.Options or {}
    else
        options = {}
    end
    local divisions = State.divisions or options.Divisions
    if type(divisions) == 'table' then
        local d = divisions[nickname]
        if type(d) ~= 'string' or d == '' then return nil end
        return string.upper(string.sub(d, 1, 1)) .. string.sub(d, 2)
    end
    local ratings = State.ratings or options.Ratings
    if type(ratings) ~= 'table' or next(ratings) == nil then return nil end
    return string.format('%d', math.floor((tonumber(ratings[nickname]) or 0) + 0.5))
end

-- ([ui3] 2026-12-12, F-ui-134: the ping text of the board's lines, /moho64ui/reforged/netping.lua)
local function Ping()
    return import('/moho64ui/reforged/netping.lua')
end

-- the name a board line shows: the clan tag in brackets before the name, and the rating (or the division) in brackets
-- after it (both when the name is the player's own, not the "Player <n>" an enemy is with Show Player Names on Allies Only)
function BoardName(army)
    local shown = Nickname(army)
    local a = GetArmiesTable().armiesTable[army]
    local own = a and shown == a.nickname
    local tag = own and ClanTagOf(a.nickname)
    local rating = own and RatingOf(a.nickname)
    return (tag and ('[' .. tag .. '] ') or '') .. shown .. (rating and (' [' .. rating .. ']') or '')
end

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

function Shown(army)
    local focus = GetFocusArmy()
    if focus == -1 or SessionIsReplay() then return true end
    return army == focus or IsAlly(focus, army)
end

-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-063 to 065) What the score board's mass and energy columns show, and what a
-- click on a line does.
-- - The columns show one of three things, chosen with the small switch in their heading (I, B, S; kept in the
--   profile, reforged_board_eco): income a second, reclaim left out (I); income less spending (B); what is stored
--   (S). While the mouse is over a mass or energy figure every line shows what is stored. The figures are the
--   simulation's, every second, each army's average over the last second (our hook of /lua/simInit.lua,
--   Sync.ReforgedBoard); until the first comes, income is the game's own score figure.
-- - Clicks on a line (a player's, not a watcher's or in a replay; only the player's own line and allies' are shown):
--   Shift+click on an ally's mass or energy sends them what fills their storage, at most a quarter of what you have
--   stored; Ctrl+click asks them for it in the team chat. On your own line, Shift+click asks the team who needs it and
--   Ctrl+click asks for it. Shift+click on an ally's units gives them the units you have selected (your commander
--   stays yours); Ctrl+click asks them for an engineer.
-- - Your own line first, then your allies' (in the steady order below), an ally's line faintly green, a line under the
--   mouse brighter; a defeated army's square black and its line grey. Under the lines, the map line: what happens to a
--   defeated player's units (the lobby's Share Units option), the map's size and its name (its description and more in
--   its tip). Once a game, "Unit cap reached" when your army can build no more.
local EcoModes = { 'income', 'balance', 'storage' }
local EcoWord = { income = 'Income', balance = 'Balance', storage = 'Stored' }  -- (TODO 292: whole words; behind a lone "S" nobody found the income)
local figures = {}          -- army -> { mi, mo, ms, mm, ei, eo, es, em }: a second's income (reclaim left out), spending, stored, storage
local hoverStorage = false  -- the mouse is over a mass or energy figure
local capSaid = false

-- the columns' mode: 'income', 'balance' or 'storage'
function EcoMode()
    local m = Prefs.GetFromCurrentProfile('reforged_board_eco')
    for _, k in EcoModes do
        if k == m then return m end
    end
    return 'income'
end

-- the next mode (the switch's click); returns it
function NextEcoMode()
    local now = EcoMode()
    local nextMode = EcoModes[1]
    for i, k in EcoModes do
        if k == now then nextMode = EcoModes[math.mod(i, table.getn(EcoModes)) + 1] end
    end
    Prefs.SetToCurrentProfile('reforged_board_eco', nextMode)
    RefreshBoard()
    return nextMode
end

-- Sync.ReforgedBoard: the armies' figures of the last second
function Board(all)
    if type(all) ~= 'table' then return end
    for army, f in all do
        if type(f) == 'table' then figures[army] = f end
    end
    State.figures = figures
    Table().Dirty()
end

local function Signed(v)
    v = tonumber(v) or 0
    local a, s = math.abs(v), v < 0 and '-' or '+'
    if a >= 1000 then return string.format('%s%.1fk', s, a / 1000) end
    if a >= 100 then return string.format('%s%d', s, math.floor(a + 0.5)) end
    return string.format('%s%.1f', s, a)
end

-- the mass and energy cells of an army, as the mode (or the mouse) asks
local function EcoText(f, res)
    local mode = hoverStorage and 'storage' or EcoMode()
    if mode == 'storage' then
        if not f then return '-', '-' end
        return Short(f.ms), Short(f.es)
    elseif mode == 'balance' then
        if not f then return '-', '-' end
        return Signed(f.mi - f.mo), Signed(f.ei - f.eo)
    end
    if f then return Signed(f.mi), Signed(f.ei) end
    return Rate(res.massin and res.massin.rate), Rate(res.energyin and res.energyin.rate)
end

local function EcoCells(index, res) return EcoText(figures[index], res) end

function SetHoverStorage(on)
    if hoverStorage == on then return end
    hoverStorage = on
    State.hoverStorage = on
    RefreshBoard()
end

-- a line in the team chat (the game's own: its allies' clients)
function SayToTeam(text)
    State.said = text
    local chat = import('/lua/ui/game/chat.lua')
    SessionSendChatMessage(chat.FindClients(), { to = 'allies', Chat = true, text = text })
end

local function Playing()
    return GetFocusArmy() ~= -1 and not SessionIsReplay()
end

-- Shift+click on an ally's mass or energy: what fills their storage, at most a quarter of what the player has stored
-- (kind: 'mass' or 'energy'). Returns the amount sent.
function GiveResources(army, kind)
    local focus = GetFocusArmy()
    if not Playing() or army == focus or not IsAlly(focus, army) then return 0 end
    local key = kind == 'mass' and 'MASS' or 'ENERGY'
    local e = GetEconomyTotals()
    local mine = e and e.stored and e.stored[key] or 0
    local f = figures[army]
    local stored = f and (kind == 'mass' and f.ms or f.es)
    local most = f and (kind == 'mass' and f.mm or f.em)
    local room = (stored and most) and math.max(0, most - stored) or 0
    local amount = math.floor(math.min(room, mine * 0.25))
    if amount < 1 then
        Notice(room < 1 and string.format("%s has no room for more %s", Nickname(army), kind)
            or string.format("You have no %s stored to send", kind), nil, 4)
        return 0
    end
    local share = amount / mine
    SimCallback({ Func = 'GiveResourcesToPlayer', Args = { From = focus, To = army,
        Mass = kind == 'mass' and share or 0, Energy = kind == 'energy' and share or 0 } })
    -- (shown at once: the next figures come within a second)
    if kind == 'mass' then f.ms = stored + amount else f.es = stored + amount end
    -- ([ui3] F-ui-144: the chat options can hide this notice)
    local hide = false
    pcall(function() hide = import('/moho64ui/reforged/chat.lua').Option('hide_resources_given') and true or false end)
    if not hide then Notice(string.format("%d %s sent to %s", amount, kind, Nickname(army)), 'ff8fe388', 4) end
    RefreshBoard()
    return amount
end

-- Shift+click on an ally's units: the selected units given to them, the commander kept. Returns how many.
-- ([U5] 2026-12-11: and the lobby's Players May Give Units: /moho64ui/reforged/gift.lua's rule)
function GiveUnits(army)
    local focus = GetFocusArmy()
    if not Playing() or army == focus or not IsAlly(focus, army) then return 0 end
    local gift = import('/moho64ui/reforged/gift.lua')
    local off = gift.Off()
    if off then
        Notice(off, nil, 4)
        return 0
    end
    local give, kept = gift.Giveable(GetSelectedUnits() or {})
    local n = table.getn(give)
    if n == 0 then
        Notice("Select the units to give first (your commander stays yours)", nil, 4)
        return 0
    end
    SelectUnits(give)
    SimCallback({ Func = 'GiveUnitsToPlayer', Args = { From = focus, To = army } }, true)
    SelectUnits(kept)
    Notice(string.format("%d unit%s given to %s", n, n == 1 and '' or 's', Nickname(army)), 'ff8fe388', 4)
    return n
end

-- a click on a line's column (1 mass, 2 energy, 3 units); true when it did something
function LineClick(army, column, shift, ctrl)
    if not Playing() or not army or not (shift or ctrl) then return false end
    local own = army == GetFocusArmy()
    if column == 3 then
        if own then return false end
        if shift then GiveUnits(army) else SayToTeam(string.format("%s, give me an engineer", Nickname(army))) end
        return true
    end
    local kind = column == 1 and 'mass' or column == 2 and 'energy'
    if not kind then return false end
    if own then
        SayToTeam(shift and string.format("Who needs %s?", kind) or string.format("Give me %s", kind))
    elseif shift then
        GiveResources(army, kind)
    else
        SayToTeam(string.format("%s, give me %s", Nickname(army), kind))
    end
    return true
end

-- the column under x on a line (1 to 5), or nil
local function ColumnAt(r, x)
    local right = r.Left() + 16 + NameWidth
    for i, c in Columns do
        if x > right - 4 and x <= right + c[2] then return i end
        right = right + c[2]
    end
    return nil
end

local function PaintLine(r)
    local color = '00000000'
    if r.army and r.army == GetFocusArmy() then color = r.hover and '30ffd090' or '14ffd090'
    elseif r.ally then color = r.hover and '3854c86a' or '1c54c86a'
    elseif r.hover then color = '28ffffff' end
    r.back:SetSolidColor(color)
end

local function BoardRow(parent)
    local r = Group(parent)
    r.Height:Set(14)
    r.Width:Set(parent.Width)
    r.back = Bitmap(r)
    LayoutHelpers.FillParent(r.back, r)
    r.back:SetSolidColor('00000000')
    r.color = Bitmap(r)
    r.color.Width:Set(8)
    r.color.Height:Set(10)
    LayoutHelpers.AtLeftIn(r.color, r, 4)
    LayoutHelpers.AtVerticalCenterIn(r.color, r)
    r.name = UIUtil.CreateText(r, '', 11, UIUtil.bodyFont)
    LayoutHelpers.AtLeftIn(r.name, r, 16)
    LayoutHelpers.AtVerticalCenterIn(r.name, r)
    r.name.Right:Set(function() return r.Left() + 16 + NameWidth - PingWidth end)
    r.name:SetClipToWidth(true)
    -- ([ui3] 2026-12-12, F-ui-134) a slow link's ping, or its loss, at the right end of the name's place
    r.ping = UIUtil.CreateText(r, '', 10, UIUtil.bodyFont)
    LayoutHelpers.AtVerticalCenterIn(r.ping, r)
    r.ping.Right:Set(function() return r.Left() + 16 + NameWidth end)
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
    -- ([ui3] the line's own events: the mouse over it, over a mass or energy figure, and its clicks)
    r.back:EnableHitTest()
    r.back.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            r.hover = true
            PaintLine(r)
        elseif event.Type == 'MouseExit' then
            r.hover = false
            PaintLine(r)
            SetHoverStorage(false)
        elseif event.Type == 'MouseMotion' then
            local c = ColumnAt(r, event.MouseX)
            SetHoverStorage(c == 1 or c == 2)
        elseif event.Type == 'ButtonPress' and r.army then
            local m = event.Modifiers or {}
            return LineClick(r.army, ColumnAt(r, event.MouseX), m.Shift, m.Ctrl)
        end
        return false
    end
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

-- [scoretable] (2026-12-30, TODO 298: one score table in place of the game's list and this board, /moho64ui/reforged/scoretable.lua)
-- The parts both have, and which of them shows. `word`: the table's own words (nil: as written here).

-- the figures of an army's line, from its score `s`: mass, energy, units, value, kills
function BoardValues(army, s)
    local gen, res = s.general or {}, s.resources or {}
    local built = gen.built and gen.built.mass or 0
    local lost = gen.lost and gen.lost.mass or 0
    local mass, energy = EcoCells(army, res)
    return {
        mass,
        energy,
        Short(gen.currentunits and gen.currentunits.count),
        Short(math.max(0, built - lost)),
        Short(gen.kills and gen.kills.mass),
    }
end

-- [iface] (ours, 2027-01-01, TODO 366; for the score table of the mod "Reforged Interface") A team's figures together, as
-- BoardValues gives an army's; `list`: { { army = , s = its score }, ... }
function TeamValues(list)
    local f, all = { mi = 0, mo = 0, ms = 0, ei = 0, eo = 0, es = 0 }, true
    local units, value, kills, massin, energyin = 0, 0, 0, 0, 0
    for _, e in list do
        local gen, res, own = e.s.general or {}, e.s.resources or {}, figures[e.army]
        for k in f do
            if own then f[k] = f[k] + (tonumber(own[k]) or 0) else all = false end
        end
        units = units + (gen.currentunits and tonumber(gen.currentunits.count) or 0)
        value = value + math.max(0, (gen.built and gen.built.mass or 0) - (gen.lost and gen.lost.mass or 0))
        kills = kills + (gen.kills and gen.kills.mass or 0)
        massin = massin + (res.massin and res.massin.rate or 0)
        energyin = energyin + (res.energyin and res.energyin.rate or 0)
    end
    local mass, energy = EcoText(all and f or nil, { massin = { rate = massin }, energyin = { rate = energyin } })
    return { mass, energy, Short(units), Short(value), Short(kills) }
end

-- (the same) the name without its rating, and the rating (nil: none, or the name is not shown)
function NameAndRating(army)
    local text, a = BoardName(army), GetArmiesTable().armiesTable[army]
    local rating = a and Nickname(army) == a.nickname and RatingOf(a.nickname) or nil
    if rating then text = string.sub(text, 1, string.len(text) - string.len(rating) - 3) end
    return text, rating
end

-- a slow link's ping and its colour, or nil
function PingText(nickname)
    local ok, text, color = pcall(function() return Ping().Text(nickname) end)
    if ok then return text, color end
end

-- the tips of the columns' titles, by title; `switch`: where the switch is
function HeadTips(switch, word)
    word = word or function(en) return en end
    local eco = "Income a second, reclaim left out (Income), income less spending (Balance), or what is stored (Stored): a click on %s changes it. With the mouse over a figure every line shows what is stored."
    local clicks = "\n\nOn an ally's line: Shift+click sends them what fills their storage, at most a quarter of yours; Ctrl+click asks them for it in the team chat. On your own line: Shift+click asks who needs it, Ctrl+click asks for it."
    local function Eco(where) return string.format(word(eco), word(switch or where)) .. word(clicks) end
    return {
        Mass = { text = word("Mass"), body = Eco("the switch beside it") },
        Energy = { text = word("Energy"), body = Eco("the switch beside the mass") },
        Units = { text = word("Units"), body = word("Units the army has now.\n\nOn an ally's line: Shift+click gives them the units you have selected (your commander stays yours); Ctrl+click asks them for an engineer.") },
        Value = { text = word("Value"), body = word("The mass of what the army built, less what it lost.") },
        Kills = { text = word("Kills"), body = word("The mass of what the army destroyed.") },
    }
end

-- the switch of the mass and energy columns: Income, Balance, Stored (the caller gives it its place across)
function ModeSwitch(head, width)
    local b = Bitmap(head)
    b.Width:Set(width)
    b.Height:Set(12)
    LayoutHelpers.AtVerticalCenterIn(b, head)
    b:SetSolidColor('cc1c2a33')
    b.label = UIUtil.CreateText(b, EcoWord.income, 10, UIUtil.bodyFont)
    b.label:SetColor('ffd8e6ee')
    b.label:DisableHitTest()
    LayoutHelpers.AtCenterIn(b.label, b)
    b:EnableHitTest()
    b.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            self:SetSolidColor('ee2e4757')
        elseif event.Type == 'MouseExit' then
            self:SetSolidColor('cc1c2a33')
        elseif event.Type == 'ButtonPress' then
            PlaySound(Sound({ Cue = 'UI_Economy_Click', Bank = 'Interface' }))
            NextEcoMode()
            return true
        end
        return false
    end
    return b
end

-- ([ui3] the switch's word: Stored while the mouse is over a figure)
function ModeWord(switch, word)
    local mode = EcoMode()
    State.ecoMode = mode
    local en = EcoWord[hoverStorage and 'storage' or mode]
    switch.label:SetText(word and word(en) or en)
end

-- ([ui3] once a game: the player's army can build no more)
function CapNotice(scores, focus)
    local own = focus ~= -1 and type(scores) == 'table' and scores[focus]
    local g0 = own and own.general
    if not capSaid and g0 and g0.currentcap and (g0.currentcap.count or 0) > 0 and g0.currentunits
        and (g0.currentunits.count or 0) >= g0.currentcap.count and not SessionIsReplay() then
        capSaid = true
        State.capSaid = true
        Notice("Unit cap reached", 'ffffa040', 8)
    end
end

-- the map line: what happens to a defeated player's units, the map's size, its name (its tip says more)
function MapLine(parent, word)
    word = word or function(en) return en end
    local Tooltip = import('/lua/ui/game/tooltip.lua')
    local t = UIUtil.CreateText(parent, '', 11, UIUtil.bodyFont)
    t:SetColor('ff9fb8c8')
    t:SetClipToWidth(true)
    local info = SessionGetScenarioInfo() or {}
    local options = info.Options or {}
    -- ([U3] 2026-12-11: the lobby's other choices, our fixes' aibrain.lua part 3)
    local shares = {
        allies = { "Units to a teammate", "A defeated player's units, all but the commander, go to a teammate still in the game (the lobby's Share Units)." },
        untildeath = { "Units until death", "A defeated player's units are destroyed, what they lent to teammates too; what teammates lent them goes back (the lobby's Share Units)." },
        partial = { "Bases to a teammate", "A defeated player's structures and engineers go to a teammate still in the game; the rest is destroyed (the lobby's Share Units)." },
        traitors = { "Units to the killer", "A defeated player's units, all but the commander, go to the army that killed them (the lobby's Share Units)." },
        defectors = { "Units to an enemy", "A defeated player's units, all but the commander, go to an enemy still in the game (the lobby's Share Units)." },
        civilians = { "Units to civilians", "A defeated player's units, all but the commander, go to the map's civilians (the lobby's Share Units)." },
    }
    local s = shares[options.ReforgedShare] or { "Units destroyed", "A defeated player's units are destroyed, as in the original game (the lobby's Share Units)." }
    local share, shareTip = word(s[1]), word(s[2])
    local size = info.size or {}
    local w, h = tonumber(size[1]) or 0, tonumber(size[2]) or 0
    local km = (w > 0 and h > 0) and string.format(word("%dx%d km"), math.floor(w / 51.2 + 0.5), math.floor(h / 51.2 + 0.5)) or ''
    local name = info.name and LOC(info.name) or ''
    local parts = {}
    for _, p in { share, km, name } do if p ~= '' then table.insert(parts, p) end end
    t:SetText(table.concat(parts, '  ·  '))
    State.mapLine = t:GetText()
    local description = info.description and LOC(info.description) or ''
    if description == '' then description = word("No description set by its maker.") end
    local body = shareTip .. "\n\n" .. description
    if info.map_version then body = body .. "\n\n" .. word("Map version") .. " " .. tostring(info.map_version) end
    t:EnableHitTest()
    Tooltip.AddControlTooltip(t, { text = name ~= '' and name or word("The map"), body = body })
    return t
end

-- what the board covers with `n` lines
function BoardArea(n)
    if n == 0 then return SpeedWidth * (SpeedLine + 2) end
    return BoardWidth * (SpeedLine + 2 + 14 * (n + 2))
end

function Table() return import('/moho64ui/reforged/scoretable.lua') end

-- the one of the two that the player has, filled in anew (`tick`: the once a second, which the one table needs only when
-- no figures came)
function RefreshBoard(tick)
    if not controls.board then return end
    local t = Table()
    if t.Set(t.Wanted()) then
        if not controls.board:IsHidden() then controls.board:Hide() end
        if tick then t.Tick() else t.Refresh() end
    else
        controls.board:Refresh()
    end
end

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
    -- ([ui3] the heading is no line to click: its own events off again, its titles with their tips)
    g.head.back:DisableHitTest()
    local Tooltip = import('/lua/ui/game/tooltip.lua')
    local tips = HeadTips()
    for i, c in Columns do
        local t = tips[c[1]]
        g.head.cells[i]:EnableHitTest()
        Tooltip.AddControlTooltip(g.head.cells[i], t)
    end
    -- the switch of the mass and energy columns: Income, Balance, Stored
    g.mode = ModeSwitch(g.head, 46)
    g.mode.Right:Set(function() return g.head.Left() + 16 + NameWidth + 2 end)
    -- the map line: what happens to a defeated player's units, the map's size, its name (its tip says more)
    g.mapLine = MapLine(g)
    g.mapLine.Right:Set(function() return g.Right() - 6 end)
    g.mapLine.Left:Set(function() return g.Left() + 6 end)
    LayoutHelpers.AtTopIn(g.mapLine, g, SpeedLine + 1)  -- (a place from the start: [panelsaway]'s Refresh gives it none while the panels are away)
    g.Refresh = function(self)
        if PanelsAway() then  -- [panelsaway]
            self:Hide()
            return
        end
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
        -- ([ui3] a player's own line first, then the rest in that order)
        local focus = GetFocusArmy()
        table.sort(list, function(x, y)
            if x.index == focus or y.index == focus then return x.index == focus and y.index ~= focus end
            if before then return before(x.index, y.index) end
            return x.index < y.index
        end)
        -- ([ui3] the mode switch's word: Stored while the mouse is over a figure)
        ModeWord(self.mode)
        CapNotice(scores, focus)
        State.board = {}
        for i, e in list do
            local r = self.rows[i]
            if not r then
                r = BoardRow(self)
                self.rows[i] = r
            end
            LayoutHelpers.AtLeftTopIn(r, self, 0, SpeedLine + 14 * i)
            r:Show()
            local values = BoardValues(e.index, e.s)
            local out = e.army.outOfGame
            r.color:SetSolidColor(out and 'ff000000' or (e.army.color or 'ffffffff'))
            local shownName = BoardName(e.index)
            r.name:SetText(shownName)
            local color = out and 'ff808080' or (e.index == focus and 'ffffc060' or 'ffe8eef2')
            r.name:SetColor(color)
            local pingText, pingColor = nil, nil
            if not out then pingText, pingColor = PingText(e.army.nickname) end
            r.ping:SetText(pingText or '')
            if pingText then r.ping:SetColor(pingColor) end
            for k, t in r.cells do
                t:SetText(values[k])
                local c = k == 1 and 'ffb7e75f' or k == 2 and 'fff7e75f' or color
                if out then c = 'ff808080' elseif (k == 1 or k == 2) and string.sub(values[k], 1, 1) == '-' and values[k] ~= '-' then c = 'ffff7a5a' end
                t:SetColor(c)
            end
            r.army = e.index
            r.ally = e.index ~= focus and focus ~= -1 and IsAlly(focus, e.index)
            PaintLine(r)
            table.insert(State.board, { name = e.army.nickname, shown = shownName, values = values, army = e.index, ping = pingText })
        end
        local n = table.getn(list)
        -- (no rows, as with the board turned off: the speed line alone, narrower; [ui3] with rows, the map line under them)
        self.Width:Set(n > 0 and BoardWidth or SpeedWidth)
        self.Height:Set(n > 0 and (SpeedLine + 2 + 14 * (n + 2)) or (SpeedLine + 2))
        LayoutHelpers.AtTopIn(self.mapLine, self, SpeedLine + 14 * (n + 1) + 1)
        self:Show()
        -- (after the Show, which shows every child again: the rows not used now hidden. Before 2026-12-08 they were
        -- hidden first and so came back: a watcher looking through one army still saw every army's row)
        if n == 0 then
            self.head:Hide()
            self.mapLine:Hide()
        end
        for i = n + 1, table.getn(self.rows) do self.rows[i]:Hide() end
        local limit = IconsLeft(self.Top() + self.Height())
        if self.limit() ~= limit then self.limit:Set(limit) end
    end
    g:Hide()
    controls.board = g
    Table().Create()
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
            if ok then
                -- ([net1] Fast rejoin, a lobby option: the player catches up first and the others play on)
                local pl = import('/moho64ui/reforged/playerlines.lua')
                local fast = false
                pcall(function() fast = SessionGetScenarioInfo().Options.ReforgedFastRejoin == 'on' end)
                Notice(tostring(m[3]) .. " " .. pl.Tr(fast and "is rejoining the battle: catching up with the game, the others play on"
                    or "is rejoining the battle: the game waits a moment for them"), 'ff8fe388', 10)
                pcall(function() import('/moho64ui/reforged/playerlines.lua').Rejoining(m[3]) end)  -- ([ui5] PR-113: the chat's line)
            end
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
                    -- ([ui5] PR-113) the chat's lines for a player who left or came back
                    local okp, whyp = pcall(function() import('/moho64ui/reforged/playerlines.lua').Poll() end)
                    if not okp then WARN("Reforged player lines: " .. tostring(whyp)) end
                end
                if math.mod(t, 4) == 0 then
                    CheckStalls()
                    RefreshBoard(true)
                    if controls.eco then controls.eco:Refresh() end
                end
            end)
            if not ok2 then WARN("Reforged in-game information: " .. tostring(why2)) end
        end
    end)
    if PanelsAway() then PanelsChanged() end  -- [panelsaway] (made during the opening, before the game's own panels come)
    LOG("Reforged: the in-game information is up")
end
