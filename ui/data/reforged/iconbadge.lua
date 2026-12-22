-- Icon badges (ours, 2026-12-19; players' reports PR-121, 123, 124, 125 "different units share one icon"). Reforged's own
-- units are drawn with a build icon of the original game's (the engine mounts the player's own icon in memory under
-- the unit's id): the support commander presets wear their plain support commander's, the support factories their HQ's,
-- the new tier 3 mobile anti-air units their tier 2 one's and their Megalith egg the original's Flak crab egg's (data/art/unit_icons.txt; it
-- wore the engineer egg's, so the Megalith's panel showed two tiles with one picture: fix-ui2, 2026-12-21, PR-123). So that they can be
-- told apart, a short word is written over the icon's bottom left corner, in code (no picture is made or copied): the
-- HQ's "HQ", the support factory's "SUP", a preset's kind ("ECO", "CMB", ...), the new anti-air units' "T3 AA". Reforged
-- games only: the original game has none of these units, and in a Vanilla game Label answers nil.
-- Used by our hooks of /lua/ui/game/construction.lua (the build grid, the queue and the selection), unitview.lua (the
-- unit panel) and unitviewDetail.lua (the build menu's tooltip): Mark(parent, anchor, id) does it all.

local PresetWords = {
    eco = 'ECO', combat = 'CMB', engineer = 'ENG', heavy = 'HVY', bubble = 'BUB', intel = 'INT', regen = 'REG',
    shield = 'SHD', stealth = 'STL', cloak = 'CLK', antiair = 'AA', advanced = 'ADV', missile = 'MIS',
}
-- the new tier 3 mobile anti-air units (data/fixes-stock/rules/11-new-units.lua) and the Megalith's egg of the Cybran one
local NewAA = { ral0311 = true, rel0311 = true, rrl0311 = true, rsl0311 = true, rrl0312 = true }

local GOLD, BLUE, GREEN, ORANGE = 'ffffd24a', 'ff8fe3ff', 'ffa6ff9f', 'ffffa04a'

--- the word for a unit's icon and its colour, or nil when the unit needs none (or in a Vanilla game)
function Label(id)
    if type(id) ~= 'string' then return nil end
    local bps = rawget(_G, '__blueprints')
    local bp = bps and bps[id]
    if not bp then return nil end
    local f, p = bp.ReforgedFactory, bp.ReforgedPreset
    local text, color, border
    if type(f) == 'table' then
        if f.kind == 'hq' then text, color, border = 'HQ', GOLD, 3
        elseif f.kind == 'support' then text, color = 'SUP', BLUE end
    elseif type(p) == 'table' then
        text, color = PresetWords[p.Key] or string.upper(string.sub(tostring(p.Key), 1, 3)), GREEN
    elseif NewAA[id] then
        text, color, border = 'T3 AA', ORANGE, 2
    end
    if not text then return nil end
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    if ok and vanilla then return nil end
    return text, color, border
end

--- what an HQ factory's description gets after the game's own words ("Land Factory" -> "Land Factory HQ"), or ''
function DescriptionSuffix(id)
    local bps = rawget(_G, '__blueprints')
    local bp = bps and type(id) == 'string' and bps[id]
    local f = bp and bp.ReforgedFactory
    if type(f) == 'table' and f.kind == 'hq' and Label(id) then return ' HQ' end
    return ''
end

-- the four edges of a frame round `holder`, made once on `icon`; `color` nil hides them
local function Border(holder, icon, color, thick)
    local edges = holder.ReforgedFrame
    if not edges then
        if not color then return end
        local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
        edges = {}
        for i = 1, 4 do
            local e = Bitmap(icon)
            e:DisableHitTest()
            e.Depth:Set(function() return icon.Depth() + 2 end)
            edges[i] = e
        end
        holder.ReforgedFrame = edges
        holder.ReforgedFrameThick = 3
    end
    holder.ReforgedFrameThick = thick or 3
    local n = holder.ReforgedFrameThick
    local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
    local function W() return holder.Width() end
    local function H() return holder.Height() end
    top.Left:Set(holder.Left); top.Top:Set(holder.Top); top.Width:Set(W); top.Height:Set(n)
    bottom.Left:Set(holder.Left); bottom.Top:Set(function() return holder.Top() + holder.Height() - n end); bottom.Width:Set(W); bottom.Height:Set(n)
    left.Left:Set(holder.Left); left.Top:Set(holder.Top); left.Width:Set(n); left.Height:Set(H)
    right.Left:Set(function() return holder.Left() + holder.Width() - n end); right.Top:Set(holder.Top); right.Width:Set(n); right.Height:Set(H)
    for _, e in edges do
        if color then
            e:SetSolidColor(color)
            e:Show()
        else
            e:Hide()
        end
    end
end

--- Writes the unit's word over the bottom left corner of `holder`, on `icon` (a Bitmap), or clears it. `holder` is the control
--- the text is kept on (a field of its own, ReforgedBadge) and laid out against.
--- A text child is made once, and only for a unit that has a word.
function Mark(holder, icon, id, size)
    local ok, why = pcall(function()
        local text, color, border = Label(id)
        -- ([ui8] 2026-12-20, 15.12 point 4 "the HQ and support icons are the same: at least bold borders round the HQ") a bold frame in the
        -- word's colour round the icon of an HQ factory (3 pixels, gold) and of the new tier 3 anti-air units (2 pixels, orange)
        Border(holder, icon, border and color, border)
        local t = holder.ReforgedBadge
        if not t then
            if not text then return end
            local UIUtil = import('/lua/ui/uiutil.lua')
            local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
            t = UIUtil.CreateText(icon, '', size or 10, UIUtil.bodyFont)
            t:SetDropShadow(true)
            t:DisableHitTest()
            LayoutHelpers.AtBottomIn(t, holder, 4)
            LayoutHelpers.AtLeftIn(t, holder, 5)
            t.Depth:Set(function() return icon.Depth() + 3 end)
            holder.ReforgedBadge = t
        end
        if text then
            t:SetColor(color)
            t:SetText(text)
            t:Show()
        else
            t:SetText('')
            t:Hide()
        end
    end)
    if not ok then WARN('Reforged icon badge: ' .. tostring(why)) end
end
