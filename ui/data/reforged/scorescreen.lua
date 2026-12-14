-- The end-of-game score screen's extra pages (ours, 2026-12-11; ui.md F-ui-154, interface from the clean-room notes and
-- the original game's own scripts; Reforged games only). The game's own score screen (/lua/ui/dialogs/score.lua: the
-- General, Units and Resources grids) is the "Standard" page and stays as it is. Our hook of that file calls Attach once the
-- screen is made; Attach puts a strip of tabs across the top of the screen:
--   Standard   the game's own screen, as it is
--   Chart      bars for each army, five pages: Overview, Mass, Energy, Units built, Kills
--   Graph      a line for each army over the game's time, one measure at a time (a button's list of 31, six quick buttons)
--   Dual       the Graph and the Chart side by side
--   Exit       leaves the game as the game's own Continue does
-- The numbers: the Chart reads the last sample of that history, else the game's own final score (scoreaccum.lua's scoreData.current); the Graph reads the
-- history the simulation keeps every 10 seconds of game time and hands over when the game is over (our fixes' aibrain.lua,
-- block 8: Sync.ReforgedScoreHistory; Received below keeps it). The enemies' economy is shown only then.
-- For the tests: State.
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap

State = { screen = false, tab = 'standard', chart = 'overview', measure = 1, history = {}, historyArmies = 0, drawn = { bars = 0, segments = 0 } }

-- the 33 numbers the simulation keeps for an army, in its order (fixes aibrain.lua block 8)
Field = { score = 1, kills = 2, built = 3, lost = 4, killsMass = 5, builtMass = 6, lostMass = 7, massIn = 8, massRate = 9, massOut = 10,
    massOver = 11, energyIn = 12, energyRate = 13, energyOut = 14, energyOver = 15,
    cdrKilled = 16, cdrBuilt = 17, cdrLost = 18, landKilled = 19, landBuilt = 20, landLost = 21, airKilled = 22, airBuilt = 23,
    airLost = 24, navalKilled = 25, navalBuilt = 26, navalLost = 27, structKilled = 28, structBuilt = 29, structLost = 30,
    expKilled = 31, expBuilt = 32, expLost = 33 }

-- the Graph's measures: a title and the field (or { plus, minus } for a difference)
Measures = {
    { 'Score', Field.score }, { 'Total units built', Field.built }, { 'Units alive', { Field.built, Field.lost } },
    { 'Mass produced', Field.massIn }, { 'Mass rate', Field.massRate }, { 'Mass spent', Field.massOut }, { 'Mass wasted', Field.massOver },
    { 'Energy produced', Field.energyIn }, { 'Energy rate', Field.energyRate }, { 'Energy spent', Field.energyOut }, { 'Energy wasted', Field.energyOver },
    { 'Kills', Field.kills }, { 'Losses', Field.lost },
    { 'Air units built', Field.airBuilt }, { 'Air units killed', Field.airKilled }, { 'Air units lost', Field.airLost },
    { 'Land units built', Field.landBuilt }, { 'Land units killed', Field.landKilled }, { 'Land units lost', Field.landLost },
    { 'Naval units built', Field.navalBuilt }, { 'Naval units killed', Field.navalKilled }, { 'Naval units lost', Field.navalLost },
    { 'Experimentals built', Field.expBuilt }, { 'Experimentals killed', Field.expKilled }, { 'Experimentals lost', Field.expLost },
    { 'Structures built', Field.structBuilt }, { 'Structures killed', Field.structKilled }, { 'Structures lost', Field.structLost },
    { 'Commanders killed', Field.cdrKilled }, { 'Commanders lost', Field.cdrLost }, { 'Army value (mass built less lost)', { Field.builtMass, Field.lostMass } },
}
-- the quick buttons: a title and the measure's number
Quick = { { 'Score', 1 }, { 'Units', 2 }, { 'Mass', 4 }, { 'Energy', 8 }, { 'Kills', 12 }, { 'Losses', 13 } }

-- the Chart's pages: a title and its groups of bars { title, field }
ChartPages = {
    overview = { title = 'Overview', groups = { { 'Score', Field.score }, { 'Units built', Field.built }, { 'Units lost', Field.lost }, { 'Kills', Field.kills }, { 'Army value', { Field.builtMass, Field.lostMass } } } },
    mass = { title = 'Mass', groups = { { 'Produced', Field.massIn }, { 'Spent', Field.massOut }, { 'Wasted', Field.massOver }, { 'Income', Field.massRate } } },
    energy = { title = 'Energy', groups = { { 'Produced', Field.energyIn }, { 'Spent', Field.energyOut }, { 'Wasted', Field.energyOver }, { 'Income', Field.energyRate } } },
    built = { title = 'Units built', groups = { { 'Land', Field.landBuilt }, { 'Air', Field.airBuilt }, { 'Naval', Field.navalBuilt }, { 'Structures', Field.structBuilt }, { 'Experimentals', Field.expBuilt }, { 'Commanders', Field.cdrBuilt } } },
    kills = { title = 'Kills', groups = { { 'Land', Field.landKilled }, { 'Air', Field.airKilled }, { 'Naval', Field.navalKilled }, { 'Structures', Field.structKilled }, { 'Experimentals', Field.expKilled }, { 'Commanders', Field.cdrKilled } } },
}
ChartOrder = { 'overview', 'mass', 'energy', 'built', 'kills' }

local function S(n) return LayoutHelpers.ScaleNumber(n) end
local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and v
end

-- numbers as short text: 950, 12.3k, 4.56M
function Short(n)
    n = n or 0
    local a = math.abs(n)
    if a < 1000 then return string.format('%d', math.floor(n + 0.5)) end
    if a < 100000 then return string.format('%.1fk', n / 1000) end
    if a < 1000000 then return string.format('%dk', math.floor(n / 1000 + 0.5)) end
    return string.format('%.2fM', n / 1000000)
end

-- a game time as h:mm:ss or m:ss
function Clock(seconds)
    seconds = math.floor((seconds or 0) + 0.5)
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds - h * 3600) / 60)
    local s = seconds - h * 3600 - m * 60
    if h > 0 then return string.format('%d:%02d:%02d', h, m, s) end
    return string.format('%d:%02d', m, s)
end

-- ---- the numbers ------------------------------------------------------------------------------------------------

-- the armies the screen shows, as the game's own does: not civilian, showing their score; { index, name, color }
function Armies()
    local list = {}
    local armies = GetArmiesTable().armiesTable or {}
    for index, a in armies do
        if not a.civilian and a.showScore then
            local color = a.color
            if type(color) == 'string' and string.len(color) == 6 then color = 'ff' .. color end
            table.insert(list, { index = index, name = a.nickname or ('Army ' .. index), color = color or 'ffffffff' })
        end
    end
    table.sort(list, function(a, b) return a.index < b.index end)
    return list
end

-- an army's 33 numbers from the game's own final score
function GameScore(army)
    local c = import('/lua/ui/game/scoreaccum.lua').scoreData.current or {}
    local s = c[army]
    local v = {}
    for k = 1, 33 do v[k] = 0 end
    if type(s) ~= 'table' then return v end
    local g, u, r = s.general or {}, s.units or {}, s.resources or {}
    local function N(t, key) local x = t and t[key]; if type(x) == 'table' then return x.count or x.total or 0 end return x or 0 end
    v[1] = g.score or 0
    v[2], v[3], v[4] = N(g, 'kills'), N(g, 'built'), N(g, 'lost')
    v[5] = (g.kills or {}).mass or 0
    v[6] = (g.built or {}).mass or 0
    v[7] = (g.lost or {}).mass or 0
    local function Res(name, n) local x = r[name] or {}; if type(x) == 'table' then return x.total or 0, x.rate or 0 end return x, 0 end
    v[8], v[9] = Res('massin'); v[10] = Res('massout'); v[11] = Res('massover')
    v[12], v[13] = Res('energyin'); v[14] = Res('energyout'); v[15] = Res('energyover')
    local n = 15
    for _, name in { 'cdr', 'land', 'air', 'naval', 'structures', 'experimental' } do
        local x = u[name] or {}
        v[n + 1], v[n + 2], v[n + 3] = x.kills or 0, x.built or 0, x.lost or 0
        n = n + 3
    end
    return v
end

-- an army's 33 numbers at the end: the simulation's last sample when the history came (it is whole: a player's game
-- is told zeros for the enemies' economy while it goes on, and the game's own score may still hold them when the game
-- is ended from the menu), else the game's own final score
function Final(army)
    local h = State.history[army]
    if h and h.count and h.count > 0 then
        local v = {}
        for k = 1, 33 do v[k] = (h.f[k] and h.f[k][h.count]) or 0 end
        return v
    end
    return GameScore(army)
end

local function Value(v, spec)
    if type(spec) == 'table' then return (v[spec[1]] or 0) - (v[spec[2]] or 0) end
    return v[spec] or 0
end

-- Sync.ReforgedScoreHistory of a beat (our hook of /lua/UserSync.lua): { army, count, t, f } for each army
function Received(list)
    if type(list) ~= 'table' then return end
    for _, h in list do
        if type(h) == 'table' and h.army and type(h.t) == 'table' and type(h.f) == 'table' then
            -- (an army told twice: this is another game's)
            if State.history[h.army] then State.history, State.historyArmies = {}, 0 end
            State.historyArmies = State.historyArmies + 1
            State.history[h.army] = { count = h.count or table.getn(h.t), t = h.t, f = h.f }
        end
    end
    if State.screen and not IsDestroyed(State.screen.root) and (State.tab == 'graph' or State.tab == 'dual') then Show(State.tab) end
end

-- the history as a list of samples for one army and a measure: { times, values } or nil
function Series(army, measure)
    local h = State.history[army]
    if not h then return nil end
    local spec = Measures[measure][2]
    local n = h.count
    local values = {}
    for i = 1, n do
        if type(spec) == 'table' then values[i] = (h.f[spec[1]][i] or 0) - (h.f[spec[2]][i] or 0)
        else values[i] = h.f[spec][i] or 0 end
    end
    return h.t, values, n
end

-- ---- little controls ----------------------------------------------------------------------------------------------

local function Rect(parent, x, y, w, h, color)
    local b = Bitmap(parent)
    b:SetSolidColor(color)
    LayoutHelpers.AtLeftTopIn(b, parent, x, y)
    b.Width:Set(S(w))
    b.Height:Set(S(h))
    b:DisableHitTest()
    return b
end

local function Label(parent, text, x, y, size, color)
    local t = UIUtil.CreateText(parent, text, size or 14, UIUtil.bodyFont)
    t:SetColor(color or 'ffe8eef2')
    t:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(t, parent, x, y)
    return t
end

local function Button(parent, text, x, y, w, size, f)
    local b = Bitmap(parent)
    b:SetSolidColor('ff2c3a48')
    LayoutHelpers.AtLeftTopIn(b, parent, x, y)
    b.Width:Set(S(w))
    b.Height:Set(S(24))
    local t = UIUtil.CreateText(b, text, size or 14, UIUtil.bodyFont)
    t:SetColor('ffe8eef2')
    t:DisableHitTest()
    LayoutHelpers.AtCenterIn(t, b)
    b.label = t
    b.picked = false
    b.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then self:SetSolidColor('ff3f5468') return true end
        if event.Type == 'MouseExit' then self:SetSolidColor(self.picked and 'ff4a6f8f' or 'ff2c3a48') return true end
        if event.Type == 'ButtonPress' or event.Type == 'ButtonDClick' then f() return true end
        return true
    end
    b.Pick = function(self, on)
        self.picked = on
        self:SetSolidColor(on and 'ff4a6f8f' or 'ff2c3a48')
    end
    return b
end

-- (PR-54) a handler that keeps its own value: the loops below made closures over their loop variable, which Lua 5.0 shares and
-- clears when the loop ends, so every click got nil (no tab switched, no measure picked)
local function With(f, v)
    return function() f(v) end
end

-- a group that holds what a page draws; Clear takes it all away
local function Holder(parent, x, y, w, h)
    local g = Group(parent)
    LayoutHelpers.AtLeftTopIn(g, parent, x, y)
    g.Width:Set(S(w))
    g.Height:Set(S(h))
    g.kids = {}
    g.Clear = function(self)
        for _, k in self.kids do
            if not IsDestroyed(k) then k:Destroy() end
        end
        self.kids = {}
        self.stamp = (self.stamp or 0) + 1
    end
    g.Add = function(self, c) table.insert(self.kids, c) return c end
    return g
end

-- the armies' colours and names in a row at y
function DrawLegend(holder, armies, y)
    local x = 0
    for _, army in armies do
        holder:Add(Rect(holder, x, y + 3, 12, 12, army.color))
        holder:Add(Label(holder, army.name, x + 16, y, 12, 'ffbfd0dc'))
        x = x + 16 + math.max(40, string.len(army.name) * 7) + 14
    end
end

-- ---- the Chart ----------------------------------------------------------------------------------------------------

-- bars for each army in groups; w and h in design units
local function DrawChart(holder, w, h, page)
    holder:Clear()
    State.drawn.bars = 0
    local armies = Armies()
    local def = ChartPages[page]
    local P, G = table.getn(armies), table.getn(def.groups)
    if P == 0 or G == 0 then return end
    -- the buttons of the pages
    local bx = 0
    local pagePicked = {}
    for _, key in ChartOrder do
        local b = holder:Add(Button(holder, ChartPages[key].title, bx, 0, 104, 13, With(function(k)
            State.chart = k
            DrawChart(holder, w, h, k)
        end, key)))
        b:Pick(key == page)
        bx = bx + 108
    end
    local readout = holder:Add(Label(holder, '', 560, 4, 14, 'ffb8d8e8'))
    DrawLegend(holder, armies, h - 22)
    local top, bottom = 56, h - 56
    local plotH = bottom - top
    holder:Add(Rect(holder, 0, bottom, w, 1, 'ff5a6a7a'))
    local gw = w / G
    local bw = math.min(46, (gw - 24) / P)
    local values = {}
    local maxima = {}
    for k, army in armies do
        values[k] = Final(army.index)
    end
    for g = 1, G do
        local m = 0
        for k = 1, P do m = math.max(m, Value(values[k], def.groups[g][2])) end
        maxima[g] = m
    end
    for g = 1, G do
        local gx = (g - 1) * gw + (gw - bw * P) / 2
        holder:Add(Label(holder, def.groups[g][1], (g - 1) * gw + 6, bottom + 6, 14, 'ffbfd0dc'))
        for k = 1, P do
            local army = armies[k]
            local gname = def.groups[g][1]   -- (PR-54: not the loop's variable, which the handler would see changed)
            local v = Value(values[k], def.groups[g][2])
            local bh = maxima[g] > 0 and math.max(v > 0 and 2 or 0, math.floor(plotH * v / maxima[g])) or 0
            local x = gx + (k - 1) * bw
            if bh > 0 then
                local bar = holder:Add(Rect(holder, x + 1, bottom - bh, bw - 2, bh, army.color))
                bar:EnableHitTest()
                bar.HandleEvent = function(self, event)
                    if event.Type == 'MouseEnter' then
                        readout:SetText(army.name .. ': ' .. gname .. ' ' .. string.format('%d', math.floor(v + 0.5)))
                    elseif event.Type == 'MouseExit' then
                        readout:SetText('')
                    end
                    return true
                end
                State.drawn.bars = State.drawn.bars + 1
            end
            if bw >= 24 or v == maxima[g] then
                local t = holder:Add(Label(holder, Short(v), x + 1, bottom - bh - 16, 11, 'ffe8eef2'))
            end
        end
    end
    State.bars = { page = page, groups = G, armies = P, maxima = maxima }
end

-- ---- the Graph ----------------------------------------------------------------------------------------------------

local function DrawGraph(holder, w, h, owner)
    holder:Clear()
    State.drawn.segments = 0
    local armies = Armies()
    local measure = State.measure
    -- the measure's button and the quick buttons
    local list = false
    local mb
    mb = holder:Add(Button(holder, Measures[measure][1] .. '  v', 0, 0, 230, 13, function()
        if list and not IsDestroyed(list) then list:Destroy() list = false return end
        list = holder:Add(Holder(holder, 0, 26, 460, 14 * 24 + 6))
        local bg = Bitmap(list)
        bg:SetSolidColor('f0101820')
        LayoutHelpers.FillParent(bg, list)
        table.insert(list.kids, bg)
        local count = table.getn(Measures)
        local rows = math.ceil(count / 2)
        for i = 1, count do
            local col = i <= rows and 0 or 1
            local row = i <= rows and i - 1 or i - 1 - rows
            local b = Button(list, Measures[i][1], 3 + col * 228, 3 + row * 24, 224, 12, With(function(m)
                State.measure = m
                DrawGraph(holder, w, h, owner)
            end, i))
            b:Pick(i == State.measure)
            table.insert(list.kids, b)
        end
        State.graphList = list
    end))
    local qx = 238
    for _, q in Quick do
        local bw = math.max(40, math.floor((w - qx) / 6) - 4)
        local b = holder:Add(Button(holder, q[1], qx, 0, bw, 12, With(function(m)
            State.measure = m
            DrawGraph(holder, w, h, owner)
        end, q[2])))
        b:Pick(State.measure == q[2])
        qx = qx + bw + 4
    end
    -- the plot
    local left, top, right, bottom = 64, 44, w - 96, h - 46
    DrawLegend(holder, armies, h - 18)
    local plotW, plotH = right - left, bottom - top
    holder:Add(Rect(holder, left, top, plotW, plotH, 'ff0e151c'))
    local drawn = {}
    local maxT, maxV, haveAny = 1, 0, false
    for k, army in armies do
        local t, v, n = Series(army.index, measure)
        if t then
            haveAny = true
            drawn[k] = { t = t, v = v, n = n }
            maxT = math.max(maxT, t[n] or 1)
            for i = 1, n do maxV = math.max(maxV, v[i]) end
        end
    end
    if not haveAny then
        holder:Add(Label(holder, "The figures over time are not available for this game.", left + 20, top + 20, 16, 'ffe8c070'))
        State.graph = { measure = measure, lines = 0 }
        return
    end
    if maxV <= 0 then maxV = 1 end
    -- the grid, its numbers and times
    for i = 0, 4 do
        local y = bottom - plotH * i / 4
        holder:Add(Rect(holder, left, y, plotW, 1, i == 0 and 'ff5a6a7a' or 'ff26323e'))
        holder:Add(Label(holder, Short(maxV * i / 4), 2, y - 8, 12, 'ffbfd0dc'))
    end
    for i = 0, 4 do
        holder:Add(Label(holder, Clock(maxT * i / 4), left + plotW * i / 4 - 14, bottom + 6, 12, 'ffbfd0dc'))
    end
    -- the lines: a part of a pixel width each, drawn a part of a frame at a time
    local stamp = holder.stamp
    local step = math.max(1, math.floor(plotW / 150))
    State.graph = { measure = measure, lines = 0, maxV = maxV, maxT = maxT, left = left, top = top, plotW = plotW, plotH = plotH }
    ForkThread(function()
        local made = 0
        for k, army in armies do
            local d = drawn[k]
            if d then
                local px, py = false, false
                local first = true
                local x = 0
                while x <= plotW do
                    local at = maxT * x / plotW
                    -- the value at that time: the last sample at or before it, as a line between samples
                    local lo, hi = 1, d.n
                    while lo < hi do
                        local mid = math.floor((lo + hi + 1) / 2)
                        if d.t[mid] <= at then lo = mid else hi = mid - 1 end
                    end
                    local v = d.v[lo]
                    if lo < d.n and d.t[lo + 1] > d.t[lo] then
                        v = v + (d.v[lo + 1] - v) * (at - d.t[lo]) / (d.t[lo + 1] - d.t[lo])
                    end
                    local y = bottom - plotH * v / maxV
                    if IsDestroyed(holder) or holder.stamp ~= stamp then return end
                    if px then
                        local y1, y2 = math.min(py, y), math.max(py, y)
                        local seg = Rect(holder, left + px, y1 - 1, x - px + 1, (y2 - y1) + 3, army.color)
                        table.insert(holder.kids, seg)
                        made = made + 1
                        State.drawn.segments = made
                    end
                    px, py = x, y
                    if x >= plotW then break end
                    x = math.min(plotW, x + step)
                    if math.mod(made, 120) == 119 then WaitSeconds(0.02) end
                end
                -- the end value at the line's end
                if not IsDestroyed(holder) and holder.stamp == stamp then
                    local last = d.v[d.n]
                    local t = Label(holder, Short(last), left + plotW + 6, math.max(top, math.min(bottom - 14, py - 8)), 13, army.color)
                    table.insert(holder.kids, t)
                end
                State.graph.lines = State.graph.lines + 1
            end
        end
        State.graph.done = true
    end)
    -- the mouse on the plot: the time and every army's number there
    local plot = holder:Add(Bitmap(holder))
    plot:SetSolidColor('00000000')
    LayoutHelpers.AtLeftTopIn(plot, holder, left, top)
    plot.Width:Set(S(plotW))
    plot.Height:Set(S(plotH))
    State.plot = plot
    local cursor = holder:Add(Rect(holder, left, top, 1, plotH, '00ffffff'))
    local panel = holder:Add(Bitmap(holder))
    panel:SetSolidColor('00000000')
    LayoutHelpers.AtLeftTopIn(panel, holder, left + 8, top + 4)
    panel.Width:Set(S(220))
    panel.Height:Set(S(18 + 16 * table.getn(armies)))
    panel:DisableHitTest()
    local lines = { panel_time = Label(holder, '', left + 12, top + 6, 13, 'ffe8eef2') }
    for k, army in armies do lines[k] = Label(holder, '', left + 12, top + 6 + 16 * k, 13, army.color) end
    plot.HandleEvent = function(self, event)
        if event.Type == 'MouseMotion' or event.Type == 'MouseEnter' then
            local mx = event.MouseX - self.Left()
            local frac = math.max(0, math.min(1, mx / math.max(1, self.Width())))
            local at = maxT * frac
            cursor:SetSolidColor('80ffffff')
            cursor.Left:Set(function() return self.Left() + self.Width() * frac end)
            panel:SetSolidColor('c0101820')
            lines.panel_time:SetText(Clock(at))
            for k, army in armies do
                local d = drawn[k]
                local text = army.name .. ': -'
                if d then
                    local idx = 1
                    for i = 1, d.n do if d.t[i] <= at then idx = i end end
                    text = army.name .. ': ' .. Short(d.v[idx])
                end
                lines[k]:SetText(text)
            end
            State.graph.hoverAt = at
        elseif event.Type == 'MouseExit' then
            cursor:SetSolidColor('00ffffff')
            panel:SetSolidColor('00000000')
            lines.panel_time:SetText('')
            for k, army in armies do lines[k]:SetText('') end
        end
        return true
    end
end

-- ---- the screen ---------------------------------------------------------------------------------------------------

-- which tab: 'standard' (the game's own screen), 'chart', 'graph', 'dual'
function Show(tab)
    local s = State.screen
    if not s or IsDestroyed(s.root) then return end
    State.tab = tab
    for key, b in s.tabs do b:Pick(key == tab) end
    s.chart:Clear()
    s.graph:Clear()
    s.page:Hide()
    if tab == 'standard' then return end
    s.page:Show()
    local w, h = s.pageW, s.pageH
    if tab == 'chart' then
        s.chart.Width:Set(S(w - 40)); s.chart.Height:Set(S(h - 60))
        LayoutHelpers.AtLeftTopIn(s.chart, s.page, 20, 50)
        DrawChart(s.chart, w - 40, h - 60, State.chart)
    elseif tab == 'graph' then
        s.graph.Width:Set(S(w - 40)); s.graph.Height:Set(S(h - 60))
        LayoutHelpers.AtLeftTopIn(s.graph, s.page, 20, 50)
        DrawGraph(s.graph, w - 40, h - 60, s)
    else
        local half = math.floor((w - 60) / 2)
        s.graph.Width:Set(S(half)); s.graph.Height:Set(S(h - 60))
        LayoutHelpers.AtLeftTopIn(s.graph, s.page, 20, 50)
        DrawGraph(s.graph, half, h - 60, s)
        s.chart.Width:Set(S(half)); s.chart.Height:Set(S(h - 60))
        LayoutHelpers.AtLeftTopIn(s.chart, s.page, 40 + half, 50)
        DrawChart(s.chart, half, h - 60, State.chart)
    end
    s.title:SetText(tab == 'chart' and 'Chart' or tab == 'graph' and 'Graph' or 'Graph and Chart')
end

-- the game's own Continue
function Leave()
    ConExecute("ren_Oblivion false")
    if HasCommandLineArg("/online") or HasCommandLineArg("/gpgnet") then
        ExitApplication()
    else
        ExitGame()
    end
end

-- Our hook of the game's score screen calls this once the screen is made: dialog is its black base.
function Attach(dialog)
    if Vanilla() or not dialog or IsDestroyed(dialog) then return end
    if State.screen and not IsDestroyed(State.screen.root) then State.screen.root:Destroy() end
    local frame = GetFrame(0)
    local root = Group(dialog)
    LayoutHelpers.FillParent(root, dialog)
    root:DisableHitTest()  -- (PR-54: the group fills the whole screen at the top depth: it took every click meant for the game's own tabs and Continue)
    local depth = frame:GetTopmostDepth() + 10
    root.Depth:Set(function() return depth end)
    local scale = S(100) / 100
    local w = math.floor(math.min(1180, frame.Width() / scale - 40))
    local h = math.floor(math.min(760, frame.Height() / scale - 60))
    local s = { root = root, tabs = {}, pageW = w, pageH = h }
    State.screen = s
    -- the page: over the game's own screen, below the strip
    s.page = Bitmap(root)
    s.page:SetSolidColor('ff0a1118')
    LayoutHelpers.AtCenterIn(s.page, root, 16, 0)
    s.page.Width:Set(S(w))
    s.page.Height:Set(S(h))
    s.page:Hide()
    s.title = UIUtil.CreateText(s.page, '', 20, UIUtil.titleFont)
    s.title:SetColor('ffe8eef2')
    s.title:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(s.title, s.page, 20, 12)
    s.chart = Holder(s.page, 20, 50, w - 40, h - 60)
    s.graph = Holder(s.page, 20, 50, w - 40, h - 60)
    -- the strip across the top
    s.strip = Bitmap(root)
    s.strip:SetSolidColor('e00a1118')
    LayoutHelpers.AtHorizontalCenterIn(s.strip, root)
    LayoutHelpers.AtTopIn(s.strip, root, 4)
    s.strip.Width:Set(S(5 * 126 + 12))
    s.strip.Height:Set(S(34))
    local tabs = { { 'standard', 'Standard' }, { 'chart', 'Chart' }, { 'graph', 'Graph' }, { 'dual', 'Dual' } }
    local x = 6
    for _, t in tabs do
        s.tabs[t[1]] = Button(s.strip, t[2], x, 5, 120, 15, With(Show, t[1]))
        x = x + 126
    end
    Button(s.strip, 'Exit', x, 5, 120, 15, Leave)
    State.tab = 'standard'
    Show('standard')
end
