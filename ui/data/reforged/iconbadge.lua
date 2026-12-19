-- Icon badges (ours, 2026-12-19; players' reports PR-121, 123, 124, 125 "different units share one icon"). Reforged's own
-- units are drawn with a build icon of the original game's (the engine mounts the player's own icon in memory under
-- the unit's id): the support commander presets wear their plain support commander's, the support factories their HQ's,
-- the new tier 3 mobile anti-air units their tier 2 one's and their Megalith egg the engineer egg's. So that they can be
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
    local text, color
    if type(f) == 'table' then
        if f.kind == 'hq' then text, color = 'HQ', GOLD
        elseif f.kind == 'support' then text, color = 'SUP', BLUE end
    elseif type(p) == 'table' then
        text, color = PresetWords[p.Key] or string.upper(string.sub(tostring(p.Key), 1, 3)), GREEN
    elseif NewAA[id] then
        text, color = 'T3 AA', ORANGE
    end
    if not text then return nil end
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    if ok and vanilla then return nil end
    return text, color
end

--- what an HQ factory's description gets after the game's own words ("Land Factory" -> "Land Factory HQ"), or ''
function DescriptionSuffix(id)
    local bps = rawget(_G, '__blueprints')
    local bp = bps and type(id) == 'string' and bps[id]
    local f = bp and bp.ReforgedFactory
    if type(f) == 'table' and f.kind == 'hq' and Label(id) then return ' HQ' end
    return ''
end

--- Writes the unit's word over the bottom left corner of `holder`, on `icon` (a Bitmap), or clears it. `holder` is the control
--- the text is kept on (a field of its own, ReforgedBadge) and laid out against.
--- A text child is made once, and only for a unit that has a word.
function Mark(holder, icon, id, size)
    local ok, why = pcall(function()
        local text, color = Label(id)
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
