-- The build bar in more than one row (ours, 2027-01-01; TODO 348: a player with a large interface and unit mods, for whom 3 of 11
-- build icons fitted, the rest behind the arrows; "set exact grid dimensions (e.g., 6x3, 5x5)"). The Options' Build Bar Rows: One
-- (the original's), up to two, up to three. The panel grows upwards only while the icons do not fit in fewer rows; its queue, its
-- arrows and its buttons stay where they are. Used by our hook of /lua/ui/game/construction.lua: Calc stands in the place of the
-- icon row's CalcVisible (/lua/ui/controls/specialgrid.lua). The bar along the bottom only: the upright bars of the left and
-- right layouts keep the original's, and so does a Vanilla game.
--   How it looks: the game's own panel picture, cut through the middle of the icon row, with one or two more rows let in.
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap

-- how much higher the panel stands now, for what has its place above it (targetmenu/main.lua)
Higher = import('/lua/lazyvar.lua').Create(0)

-- The game's layout now: 'bottom', 'left' or 'right' (gamemain.lua's hook of SetLayout sets it).
Layout = import('/lua/lazyvar.lua').Create(UIUtil.currentLayout or 'bottom')

-- The place of a small label of ours, `up` pixels over the screen's foot in the bottom and right layouts (over the build panel);
-- in the left layout beside the build panel, over the unit's panel and the two lines of a build icon's.
function LabelPlace(up)
    return function() return Layout() == 'left' and 212 or 660 end,
        function() return GetFrame(0).Height() - up - (Layout() == 'left' and 40 or Higher()) end
end

local RowHeight = 51   -- (a slot and the line under it: the panel's own distance between the icons and the queue)
local Narrow = { arrow = true, spacer = true }

function Most()
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return 1 end
    local v = tonumber(import('/lua/user/prefs.lua').GetOption('reforged_build_rows')) or 1
    return math.max(1, math.min(3, v))
end

-- the rows a list needs in this width, as it is laid out below
local function Needed(data, room)
    local rows, x = 1, 0
    for _, d in data or {} do
        local w = Narrow[d.type] and 20 or 48
        if x + w > room then rows = rows + 1 x = 0 end
        x = x + w
    end
    return rows
end

-- the panel's pictures now: with tier tabs, or the plain one of the Selection tab (the layout's LayoutTabs)
local function Pictures(tabs)
    if tabs then
        return { minBG = 'construct-panel_bmp_l', midBG1 = 'construct-panel_bmp_m1', midBG2 = 'construct-panel_bmp_m2', midBG3 = 'construct-panel_bmp_m3',
            maxBG = 'construct-panel_bmp_r' }
    end
    return { minBG = 'construct-panel_s_bmp_l', midBG1 = 'construct-panel_s_bmp_m', midBG2 = 'construct-panel_s_bmp_m', midBG3 = 'construct-panel_s_bmp_m',
        maxBG = 'construct-panel_bmp_r' }
end

local Names = { 'minBG', 'midBG1', 'midBG2', 'midBG3', 'maxBG' }

local function Panel(controls)
    local P = controls.ReforgedRowsPanel
    if P then return P end
    -- (parts: the panel's picture in pieces, one under the other: 1 its head down to the middle of the icon row, 2 and 3 from there a
    -- row further, each the same piece again, 4 the rest down to its foot)
    P = { parts = {}, slots = {}, rows = 1 }
    for k = 1, 4 do
        P.parts[k] = {}
        for _, name in Names do
            local own = controls[name]
            local b = Bitmap(controls.constructionGroup)
            b.Left:Set(own.Left)
            b.Right:Set(own.Right)
            LayoutHelpers.ResetWidth(b)
            b.Depth:Set(own.Depth)
            P.parts[k][name] = b
        end
    end
    for row = 1, 2 do
        local set = {}
        for _, name in { 'choicesBGMin', 'choicesBGMid', 'choicesBGMax' } do
            local own = controls[name]
            local b = Bitmap(controls.constructionGroup)
            b:SetTexture(UIUtil.UIFile('/game/construct-panel/que-panel_bmp_' .. (name == 'choicesBGMin' and 'l' or name == 'choicesBGMax' and 'r' or 'm') .. '.dds'))
            b.Left:Set(own.Left)
            b.Right:Set(own.Right)
            LayoutHelpers.ResetWidth(b)
            local down = row * RowHeight
            b.Top:Set(function() return own.Top() + down end)
            b.Depth:Set(own.Depth)
            b:DisableHitTest()
            table.insert(set, b)
        end
        P.slots[row] = set
    end
    controls.ReforgedRowsPanel = P
    return P
end

-- The rows taken away before the game lays the panel out anew (another layout: its pictures are others, or gone).
function Drop(controls)
    local P = controls.ReforgedRowsPanel
    if controls.choices then controls.choices.ReforgedRows = 1 end
    Higher:Set(0)
    if not P then return end
    for _, part in P.parts do for _, b in part do b:Destroy() end end
    for _, set in P.slots do for _, b in set do b:Destroy() end end
    for _, name in Names do if controls[name] then controls[name]:SetAlpha(1) end end
    controls.ReforgedRowsPanel = nil
end

-- the panel for this many rows (again after each thing of the game's that lays it out: the change of a tab)
function Place(controls)
    local grid = controls.choices
    local rows = grid.ReforgedRows or 1
    if rows == 1 and not controls.ReforgedRowsPanel then return end
    local P = Panel(controls)
    local tabs = table.getsize(controls.tabs or {}) > 0
    local shift = (rows - 1) * RowHeight
    local base = tabs and 31 or 4
    local hidden = rows == 1 or controls.constructionGroup:IsHidden()
    Higher:Set(shift)
    if rows > 1 or P.rows > 1 then
        local files = Pictures(tabs)
        local cut = base + 25   -- (below the panel's top: the middle of the icon row, where its sides are plain)
        for k, part in P.parts do
            for name, b in part do
                local own = controls[name]
                b:SetTexture(UIUtil.UIFile('/game/construct-panel/' .. files[name] .. '.dds'))
                -- this piece in the picture's own pixels: from..to; on the screen `up` higher
                local high = own.BitmapHeight()
                local at = cut - (own.Top() - controls.minBG.Top())
                local from, to, up = 0, at, shift
                if k == 4 then from, to, up = at, high, 0
                elseif k > 1 then from, to, up = at, at + RowHeight, shift - (k - 2) * RowHeight end
                b:SetUV(0, from / high, 1, to / high)
                b.Top:Set(function() return own.Top() + from - up end)
                b.Bottom:Set(function() return own.Top() + to - up end)
                LayoutHelpers.ResetHeight(b)
                if hidden or (k > 1 and k < 4 and k > rows) then b:Hide() else b:Show() end
            end
        end
        for _, name in Names do controls[name]:SetAlpha(rows == 1 and 1 or 0) end
        P.rows = rows
    end
    for row, set in P.slots do
        for _, b in set do if hidden or row >= rows then b:Hide() else b:Show() end end
    end
    grid.Top:Set(function() return controls.minBG.Top() + base - shift end)
    grid.Height:Set(50 + shift)
    for _, tab in controls.tabs or {} do   -- (the first one; the others stand beside it)
        LayoutHelpers.AtLeftTopIn(tab, controls.minBG, 82, -shift)
        break
    end
    controls.rightBracketMin.Top:Set(function() return controls.maxBG.Top() - 6 - shift end)
    for _, name in { 'scrollMin', 'scrollMax', 'pageMin', 'pageMax' } do   -- (beside the lowest row, where they always are)
        local b = controls[name]
        b.Top:Set(function() return grid.Bottom() - 25 - b.Height() / 2 end)
    end
end

function Calc(grid, controls, Before)
    local data = grid.DisplayData
    local room = grid.Right() - grid.Left()
    local rows = 1
    if not grid._vertical and data and room > 48 then rows = math.min(Most(), Needed(data, room)) end
    if rows ~= (grid.ReforgedRows or 1) then
        grid.ReforgedRows = rows
        grid:ClearItems()   -- (the row's icons hang on each other, these on the grid)
    end
    Place(controls)
    if rows == 1 then return Before(grid) end

    local n = table.getn(data)
    local i, x, row, full = 1, 0, 0, false
    for index = grid.top, n do
        local control = grid.Items[i]
        if not control then
            control = grid.CreateElement()
            grid.Items[i] = control
        end
        control:Show()
        control.Data = data[index]
        grid.SetControlToType(control, data[index].type)
        if control.OptionMenu then
            control.OptionMenu:Destroy()
            control.OptionMenu = nil
        end
        local w = control.Width()
        if x + w > room then row = row + 1 x = 0 end
        if row >= rows then full = true break end
        local left, top = x, row * RowHeight + 1
        control.Left:Set(function() return grid.Left() + left end)
        control.Top:Set(function() return grid.Top() + top end)
        x = x + w
        i = i + 1
    end
    for k = table.getn(grid.Items), i, -1 do
        grid.Items[k]:Destroy()
        grid.Items[k] = nil
    end
    for _, b in { grid._scrollMin, grid._pageMin } do if grid.top > 1 then b:Enable() else b:Disable() end end
    for _, b in { grid._scrollMax, grid._pageMax } do if full then b:Enable() else b:Disable() end end
end

-- one turn of an arrow: a whole row
function Row(grid)
    return math.max(1, math.floor(table.getn(grid.Items) / (grid.ReforgedRows or 1)))
end
