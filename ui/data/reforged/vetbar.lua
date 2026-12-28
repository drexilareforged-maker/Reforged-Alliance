-- [ui3] The veterancy bar of the unit panel (ours, 2026-12-11; Q3-ui3, ui.md F-ui-071, its veterancy part). In a Reforged
-- game a unit gains veterancy from the mass of what it helped to kill (the balance package of our fixes); the
-- simulation tells each game the figures of the player's own units and their allies' (Sync.ReforgedVet: our fixes'
-- vetsync package; a watcher's game and a game that is over are told every army's). Under the stars of the panel
-- that describes the unit under the mouse a bar shows how far the unit is to its next level, with a title and the
-- figures as "current/needed" ("12.5K/20.0K"); at the last level the title is "Mass killed" and the figure the total.
-- The stars follow the unit's level. A Vanilla game, and a unit nothing is told of, keep the game's panel as it is.
-- ([ui3] the rest of F-ui-071, same file) Above the bar, in a Reforged game: "Reclaimed" with the mass and energy a unit has
-- reclaimed so far (Sync.ReforgedReclaimed: the vetsync package), the unit's mass and energy figures with decimals when
-- they are small (the game's own panel rounds up to whole numbers), the fitted upgrades of a commander as small icons
-- (left arm, right arm, back), the health regeneration beside the health, and, with the Options' "Display More Unit
-- Stats" on, the shield as "now / most +regeneration/s" and the build rate.
-- Called from our hook of /lua/ui/game/unitview.lua (UpdateWindow, every frame) and of /lua/UserSync.lua.
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap

-- for the tests: the figures told so far (by entity id as text), what the bar shows now
State = { units = {}, count = 0, shown = nil, reclaimed = {}, reclaimedCount = 0, extra = {} }

local BarWidth = 188
local BarHeight = 14
local MostKept = 20000   -- (units that died stay in the table; past this many it starts anew, and live ones are told again as they gain)

function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

-- each beat's Sync.ReforgedVet
function Received(list)
    if type(list) ~= 'table' then return end
    if State.count > MostKept then State.units, State.count = {}, 0 end
    for id, v in list do
        if v == false then   -- ([vetfresh] a new unit with a dead one's id)
            if State.units[id] ~= nil then State.units[id], State.count = nil, State.count - 1 end
        else
            if State.units[id] == nil then State.count = State.count + 1 end
            State.units[id] = v
        end
    end
end

 -- (the unit's reclaimed totals, each beat's Sync.ReforgedReclaimed)
function ReclaimedReceived(list)
    if type(list) ~= 'table' then return end
    if State.reclaimedCount > MostKept then State.reclaimed, State.reclaimedCount = {}, 0 end
    for id, v in list do
        if v == false then
            if State.reclaimed[id] ~= nil then State.reclaimed[id], State.reclaimedCount = nil, State.reclaimedCount - 1 end
        else
            if State.reclaimed[id] == nil then State.reclaimedCount = State.reclaimedCount + 1 end
            State.reclaimed[id] = v
        end
    end
end

-- 12500 -> "12.5K", 2000000 -> "2.0M", 800 -> "800"
function Short(n)
    n = n or 0
    if n >= 1000000 then return string.format('%.1fM', n / 1000000) end
    if n >= 1000 then return string.format('%.1fK', n / 1000) end
    return string.format('%d', math.floor(n + 0.5))
end

-- what the bar shows for a unit's figures: title, "current/needed", how full (0 to 1)
function Describe(v)
    if v.hi then
        local width = math.max(1, v.hi - v.lo)
        return 'Veterancy', Short(v.m - v.lo) .. '/' .. Short(width), math.max(0, math.min(1, (v.m - v.lo) / width))
    end
    return 'Mass killed', Short(v.m), 1
end

local bar = nil

local function Make(controls)
    bar = { parent = controls.bg }
    bar.bg = Bitmap(controls.bg)
    bar.bg:SetSolidColor('cc000000')
    bar.bg.Width:Set(BarWidth)
    bar.bg.Height:Set(BarHeight)
    LayoutHelpers.AtLeftIn(bar.bg, controls.bg, 12)
    bar.bg.Bottom:Set(function() return controls.bg.Top() - 3 end)
    bar.fill = Bitmap(bar.bg)
    bar.fill:SetSolidColor('ffd9a441')
    bar.fill.Left:Set(bar.bg.Left)
    bar.fill.Top:Set(bar.bg.Top)
    bar.fill.Bottom:Set(bar.bg.Bottom)
    bar.fill.Width:Set(0)
    bar.fill:DisableHitTest()
    bar.text = UIUtil.CreateText(bar.bg, '', 12, UIUtil.bodyFont)
    bar.text:SetDropShadow(true)
    LayoutHelpers.AtCenterIn(bar.text, bar.bg)
    bar.text:DisableHitTest()
    bar.bg:DisableHitTest()
    bar.bg:Hide()
end

local function Hide()
    State.shown = nil
    if bar and bar.bg and not bar.bg:IsHidden() then bar.bg:Hide() end
end

-- ---- the lines above the bar -------------------------------------------------------------------------------------

local lines = nil        -- the extra lines of text, made once for the panel they are on
local icons = nil        -- the fitted upgrades' icons
local Prefixes = { LCH = 'la-', RCH = 'ra-', Back = 'b-' }
local Factions = { a = 'aeon', e = 'uef', r = 'cybran', s = 'seraphim' }

-- 1.25 -> "+1.25", 0.6 -> "+0.6", 12.34 -> "+12.3", 130.2 -> "+130", -3 -> "-3"; ([ui3] 2026-12-11) below a tenth three
-- places, so that the small bonuses of adjacency show: 0.025 -> "+0.025", 0.004 -> "+0.004"
function Signed(v)
    local a = math.abs(v)
    local text
    if a >= 100 then
        text = string.format('%d', math.floor(a + 0.5))
    elseif a >= 10 then
        text = string.format('%.1f', a)
    elseif a >= 0.1 then
        text = string.format('%.2f', a)
    else
        text = string.format('%.3f', a)
    end
    if string.find(text, '%.') then
        text = string.gsub(text, '0+$', '')
        text = string.gsub(text, '%.$', '')
    end
    if text == '' then text = '0' end
    return (v < 0 and '-' or '+') .. text
end

local function MoreStats()
    local ok, v = pcall(function() return import('/lua/user/prefs.lua').GetOption('reforged_more_unit_stats') end)
    return ok and (v == 1 or v == true or v == 'on')
end

local function Lines(controls)
    if lines and lines.parent == controls.bg then return lines end
    lines = { parent = controls.bg }
    for i = 1, 3 do
        local t = UIUtil.CreateText(controls.bg, '', 12, UIUtil.bodyFont)
        t:SetDropShadow(true)
        t:DisableHitTest()
        LayoutHelpers.AtLeftIn(t, controls.bg, 12)
        t:Hide()
        lines[i] = t
    end
    icons = nil
    return lines
end

local function Icons(controls)
    if icons and icons.parent == controls.bg then return icons end
    icons = { parent = controls.bg }
    for i = 1, 3 do
        local b = Bitmap(controls.bg)
        b.Width:Set(22)
        b.Height:Set(22)
        b:DisableHitTest()
        b:Hide()
        icons[i] = b
    end
    return icons
end

-- the small icon of one enhancement (`e` of the blueprint `id`'s Enhancements, fitted in `slot`): the texture of the
-- faction's enhancement folder, or nil when there is none
function UpgradeTexture(id, slot, e)
    local faction = Factions[string.sub(tostring(id or ''), 2, 2)]
    if not faction or not Prefixes[slot] or type(e) ~= 'table' or not e.Icon then return nil end
    local dir = '/textures/ui/common/game/' .. faction .. '-enhancements/'
    for _, tex in { dir .. e.Icon .. '_btn_up.dds', dir .. Prefixes[slot] .. e.Icon .. '_btn_up.dds' } do
        if DiskGetFileInfo(tex) then return tex end
    end
    return nil
end

-- the fitted upgrades of the unit, as texture names in the order left arm, right arm, back
local function Upgrades(info, bp)
    local out = {}
    if info.ReforgedTheirs then return out end   -- ([enemystate] an enemy's: seen on the unit itself, as in the original)
    local ok = pcall(function()
        local fitted = import('/lua/enhancementcommon.lua').GetEnhancements(info.entityId)
        local id = info.blueprintId or (bp and bp.BlueprintId)
        if not fitted or not id or not bp or not bp.Enhancements then return end
        for _, slot in { 'LCH', 'RCH', 'Back' } do
            local name = fitted[slot]
            local tex = name and UpgradeTexture(id, slot, bp.Enhancements[name])
            if tex then table.insert(out, tex) end
        end
    end)
    return out
end

-- the stat boxes of the game's panel with decimals, the lines above the bar and the icons
local function Extras(controls, info, bp, barShown)
    local texts = {}
    local shown = { }
    -- the economy figures: the game's own panel shows whole numbers, rounded up
    local g = controls.statGroups
    if g and g[1] and info.massProduced and (info.massProduced > 0 or info.massRequested > 0) then
        g[1].value:SetText(Signed(info.massProduced - info.massRequested))
    end
    if g and g[2] and info.energyProduced and (info.energyProduced > 0 or info.energyRequested > 0) then
        g[2].value:SetText(Signed(info.energyProduced - info.energyRequested))
    end
    local id = info.entityId and tostring(info.entityId)
    local rec = id and State.reclaimed[id]
    if rec and (rec.m > 0 or rec.e > 0) then
        table.insert(texts, string.format('Reclaimed  %s mass  %s energy', Short(rec.m), Short(rec.e)))
    end
    -- [regenshown] (2026-12-27; a player's wish of 2026-12-22, sheet No. 117: "regeneration shown on the health bar") Beside
    -- the health, for every unit that heals by itself, whatever the option says; for one's own and one's allies' units (and a
    -- watcher) what it heals now, veterancy and auras in it (info.regenRate, the engine), for an enemy's its blueprint's.
    if info.health and bp then
        local rate = (bp.Defense or {}).RegenRate or 0
        local focus, owner = GetFocusArmy(), (info.armyIndex or -1) + 1
        if info.regenRate and owner > 0 and (focus == -1 or focus == owner or IsAlly(focus, owner)) then rate = info.regenRate end
        if rate > 0 then
            controls.health:SetText(string.format('%d / %d  %s/s', info.health, info.maxHealth, Signed(rate)))
        end
    end
    if MoreStats() and bp then
        local defense = bp.Defense or {}
        local shield = defense.Shield
        if shield and (shield.ShieldMaxHealth or 0) > 0 and info.shieldRatio and info.shieldRatio > 0 then
            table.insert(texts, string.format('Shield  %d / %d  %s/s', math.floor(info.shieldRatio * shield.ShieldMaxHealth + 0.5),
                shield.ShieldMaxHealth, Signed(shield.ShieldRegenRate or 0)))
        end
        -- (a unit that builds, repairs or assists: the blueprints give every unit a build rate)
        local caps = bp.General and bp.General.CommandCaps or {}
        local rate = bp.Economy and (bp.Economy.BuildableCategory or caps.RULEUCC_Repair or caps.RULEUCC_Reclaim) and bp.Economy.BuildRate
        if rate and rate > 0 then table.insert(texts, string.format('Build rate  %s', Short(rate))) end
    end
    local ls = Lines(controls)
    local bottom = (barShown and bar and bar.bg.Top() or controls.bg.Top()) - 3
    local n = 0
    for i = 1, 3 do
        local t = ls[i]
        local text = texts[i]
        if text then
            n = n + 1
            t:SetText(text)
            local at = bottom - 16 * (i - 1)
            if t.__at ~= at then
                t.Bottom:Set(at)
                t.__at = at
            end
            if t:IsHidden() then t:Show() end
        elseif not t:IsHidden() then
            t:Hide()
        end
        shown[i] = text
    end
    State.extra = shown
    -- the fitted upgrades
    local up = bp and Upgrades(info, bp) or {}
    local ic = Icons(controls)
    for i = 1, 3 do
        local b = ic[i]
        if up[i] then
            b:SetTexture(up[i])
            local x = controls.bg.Left() + 12 + BarWidth + 6 + (i - 1) * 24
            if b.__x ~= x or b.__bottom ~= bottom then
                b.Left:Set(x)
                b.Bottom:Set(bottom)
                b.__x, b.__bottom = x, bottom
            end
            if b:IsHidden() then b:Show() end
        elseif not b:IsHidden() then
            b:Hide()
        end
    end
    State.upgrades = table.getn(up)
end

local function HideExtras()
    State.extra = {}
    State.upgrades = 0
    if lines then for i = 1, 3 do if not lines[i]:IsHidden() then lines[i]:Hide() end end end
    if icons then for i = 1, 3 do if not icons[i]:IsHidden() then icons[i]:Hide() end end end
end

-- After the panel's own update for `info` (the rollover's table): the bar, and the stars of the unit's level.
function Update(controls, info, bp)
    if not controls or not controls.bg or not info or not Reforged() then
        Hide()
        HideExtras()
        return
    end
    local v = info.entityId and State.units[tostring(info.entityId)]
    if v then
        if not bar or bar.parent ~= controls.bg then Make(controls) end
        local title, figures, fraction = Describe(v)
        State.shown = { title = title, figures = figures, fraction = fraction, level = v.l }
        bar.text:SetText(title .. '  ' .. figures)
        bar.fill.Width:Set(math.floor(BarWidth * fraction))
        if bar.bg:IsHidden() then bar.bg:Show() end
        -- the stars: one for each level reached
        local icon = nil
        pcall(function()
            local Factions = import('/lua/factions.lua')
            icon = Factions.Factions[Factions.FactionIndexMap[string.lower(bp.General.FactionName)]].VeteranIcon
        end)
        for i = 1, 5 do
            local star = controls.vetIcons and controls.vetIcons[i]
            if star then
                if i <= (v.l or 0) and icon then
                    star:Show()
                    star:SetTexture(UIUtil.UIFile(icon))
                else
                    star:Hide()
                end
            end
        end
    else
        Hide()
    end
    local ok, why = pcall(Extras, controls, info, bp, v ~= nil)
    if not ok then WARN("Reforged unit panel: " .. tostring(why)) end
end
