-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-061) The economy bar in a Reforged game. This file is a hook: the program reads
-- it after the original game's /lua/ui/game/economy.lua, which stays as it is; a Vanilla game (/moho64ui/reforged/
-- mode.lua) keeps the original's bar in every way.
-- In a Reforged game the bar shows, for mass and for energy:
-- - a reclaim column left of the income and spending: what reclaim brought in at the last beat, a second's worth
--   ("+12"), and under it all the army has reclaimed this game. Its tip says so.
-- - income with reclaim left out (reclaim is in its own column, so it is never counted twice); spending as the
--   original shows it (what is spent while something is stored, what is asked for once storage is empty). Both are
--   always shown: a click on them no longer hides them.
-- - the rate (or efficiency: a click on it, as in the original) coloured as in the original: green rising, yellow
--   falling with something stored, red falling and empty.
-- - warnings (the original's "Economy Warnings" option): energy as in the original (under a fifth stored: red below 25%
--   efficiency, yellow below 75%); mass now warns of waste: over four fifths full, yellow when income is over what is
--   spent, red when it is over twice that. The rate flashes grey and white while mass storage is full and still
--   rising, or energy is under a fifth and falling; after 100 beats of the same the flashing stops.
-- The bar's figures are the last beat's (GetEconomyTotals) times the beats a second, as the original's.

local SC64GameEconomyBeat = _BeatFunction
local SC64Prefs = import('/lua/user/prefs.lua')

SC64Economy = { reclaimed = {}, rate = {}, flash = {}, flashSame = {}, warning = {}, open = true }   -- (for the tests: what was shown)

-- (the original keeps whether the bar is open in a local of its own, which a hook does not see: followed here)
local SC64GameContract, SC64GameExpand = Contract, Expand
function Contract()
    SC64Economy.open = false
    return SC64GameContract()
end
function Expand()
    SC64Economy.open = true
    return SC64GameExpand()
end

local function SC64Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

local function SC64ReclaimColumn(group, prefix)
    if group.sc64Reclaim then return end
    local UIUtil = import('/lua/ui/uiutil.lua')
    local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
    group.sc64Reclaim = UIUtil.CreateText(group.warningBG, '', 10, UIUtil.bodyFont)
    group.sc64Reclaim:SetDropShadow(true)
    group.sc64Reclaim:SetColor('ffd8c08a')
    group.sc64ReclaimTotal = UIUtil.CreateText(group.warningBG, '', 10, UIUtil.bodyFont)
    group.sc64ReclaimTotal:SetDropShadow(true)
    group.sc64ReclaimTotal:SetColor('ffa8946a')
    LayoutHelpers.AtRightIn(group.sc64Reclaim, group, 56)
    LayoutHelpers.AtTopIn(group.sc64Reclaim, group)
    LayoutHelpers.AtRightIn(group.sc64ReclaimTotal, group, 56)
    LayoutHelpers.AtBottomIn(group.sc64ReclaimTotal, group)
    LayoutHelpers.ResetTop(group.sc64ReclaimTotal)
    local tip = { text = prefix == 'mass' and "Mass from reclaim" or "Energy from reclaim",
        body = "Top: income from reclaim at the last moment, a second's worth. Bottom: all reclaimed so far this game. The income beside it leaves reclaim out." }
    for _, t in { group.sc64Reclaim, group.sc64ReclaimTotal } do
        t:EnableHitTest()
        t.HandleEvent = function(self, event)
            local Tooltip = import('/lua/ui/game/tooltip.lua')
            if event.Type == 'MouseEnter' then
                Tooltip.CreateMouseoverDisplay(self, tip, nil, true)
            elseif event.Type == 'MouseExit' then
                Tooltip.DestroyMouseoverDisplay()
            end
            return true
        end
    end
end

local function SC64Short(v)
    v = math.max(0, v or 0)
    if v >= 100000 then return string.format('%dk', math.floor(v / 1000 + 0.5)) end
    if v >= 10000 then return string.format('%.1fk', v / 1000) end
    return string.format('%d', math.floor(v + 0.5))
end

local function SC64Show(controls, key, prefix, e, perSecond)
    local most = e.maxStorage[key] or 0
    local stored = e.stored[key] or 0
    local reclaimedNow = e.reclaimed and e.reclaimed[key] or 0
    -- (the last beat's reclaim: the total's step since the beat before; none on the first beat seen, or after a jump back)
    local before = SC64Economy.reclaimed[key]
    local reclaimRate = 0
    if before and reclaimedNow >= before then reclaimRate = (reclaimedNow - before) * perSecond end
    SC64Economy.reclaimed[key] = reclaimedNow
    local income = math.max(0, (e.income[key] or 0) * perSecond)
    local incomeOwn = math.max(0, income - reclaimRate)
    local requested = (e.lastUseRequested[key] or 0) * perSecond
    local actual = (e.lastUseActual[key] or 0) * perSecond
    local spent = stored > 0.5 and actual or requested
    controls.storageBar:SetRange(0, most)
    controls.storageBar:SetValue(stored)
    controls.curStorage:SetText(math.ceil(stored))
    controls.maxStorage:SetText(math.ceil(most))
    controls.income:SetText(string.format('+%d', math.ceil(math.min(incomeOwn, 999999))))
    controls.expense:SetText(string.format('-%d', math.ceil(math.min(spent, 999999))))
    -- ([panelsaway] not while the game's panels are put away, as in the photo mode: shown by themselves they stayed there)
    local away = GameMain.gameUIHidden
    if not away then
        controls.income:Show()
        controls.expense:Show()
    end
    SC64ReclaimColumn(controls, prefix)
    controls.sc64Reclaim:SetText(string.format('+%d', math.ceil(reclaimRate)))
    controls.sc64ReclaimTotal:SetText(SC64Short(reclaimedNow))
    if not away then
        controls.sc64Reclaim:Show()
        controls.sc64ReclaimTotal:Show()
    end

    local rate = math.ceil(income - spent)
    local efficiency
    if requested == 0 then
        efficiency = math.ceil(income) * 100
    else
        efficiency = math.ceil((income / (stored > 0.5 and math.max(actual, 0.001) or requested)) * 100)
    end
    if States[prefix .. 'ViewState'] == 2 then
        controls.rate:SetText(string.format('%d%%', math.min(efficiency, 100)))
    else
        controls.rate:SetText(string.format('%+d', math.min(math.max(rate, -999999), 999999)))
    end
    local color = rate < 0 and (stored > 0 and 'yellow' or 'red') or 'ffb7e75f'

    -- the warnings
    local fill = most > 0 and stored / most or 0
    local state = 'hide'
    if SC64Prefs.GetOption('econ_warnings') and SC64Economy.open then
        if key == 'MASS' then
            if fill > 0.8 and income > spent then state = income > 2 * spent and 'red' or 'yellow' end
        elseif fill < 0.2 then
            if efficiency < 25 then state = 'red' elseif efficiency < 75 then state = 'yellow' end
        end
    end
    controls.warningBG:SetToState(state)
    SC64Economy.warning[key] = state

    -- the rate flashing grey and white: mass full and still rising, or energy under a fifth and falling
    local flashing = (key == 'MASS' and fill >= 0.999 and rate > 0) or (key == 'ENERGY' and fill < 0.2 and rate < 0)
    if flashing then
        SC64Economy.flashSame[key] = (SC64Economy.flashSame[key] or 0) + 1
    else
        SC64Economy.flashSame[key] = 0
    end
    local n = SC64Economy.flashSame[key]
    SC64Economy.flash[key] = flashing and n <= 100
    if flashing and n <= 100 then color = math.mod(n, 2) == 0 and 'ffffffff' or 'ff9a9a9a' end
    controls.rate:SetColor(color)
    SC64Economy.rate[key] = { income = incomeOwn, reclaim = reclaimRate, total = reclaimedNow, spent = spent, rate = rate, color = color }
end

function _BeatFunction()
    if not SC64Reforged() then return SC64GameEconomyBeat() end
    local e = GetEconomyTotals()
    if not e then return end
    local perSecond = GetSimTicksPerSecond()
    SC64Show(GUI.mass, 'MASS', 'mass', e, perSecond)
    SC64Show(GUI.energy, 'ENERGY', 'energy', e, perSecond)
end
