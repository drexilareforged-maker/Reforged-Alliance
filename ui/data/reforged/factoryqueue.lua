-- [ui3] The factory queue shown when hovering a factory (ours, 2026-12-12; Q3-ui3, ui.md F-ui-073). With the mouse over a factory (a
-- structure that builds, or a mobile factory: then its attached factory's queue), the first 7 entries of its build queue are
-- drawn above the unit panel: the unit's picture and the count. Not for the one unit that is selected (the build menu has its
-- queue). Called from our hook of /lua/ui/game/unitview.lua (UpdateWindow).
-- The Options' "Show Factory Queue On Hover": Off, Only When Observing (the default: a watcher, or a player whose army is
-- out of the game, or a game that is over) or Always. A player who is still in the game sees the queues of his own and his
-- allies' factories only, never an enemy's (the interface is told what a player may know). Not in a Vanilla game.
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Group = import('/lua/maui/group.lua').Group
local UIUtil = import('/lua/ui/uiutil.lua')
local Prefs = import('/lua/user/prefs.lua')

local MAXIMUM = 7
local SIZE = 36
local GAP = 3

-- for the tests: what is drawn now { shown, entries = { {id, count} ... }, key }
State = { shown = false, entries = {}, key = '' }

local strip = false
local slots = {}

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return not ok or v
end

-- 0 off, 1 only when observing, 2 always
function Mode()
    local v = Prefs.GetOption('reforged_factory_queue')
    if v == 0 or v == false then return 0 end
    if v == 2 then return 2 end
    return 1
end

-- watching, out of the game, or the game over: every factory's queue may be shown
function Observing()
    local focus = GetFocusArmy()
    if focus == -1 or SessionIsReplay() or SessionIsGameOver() then return true end
    local army = GetArmiesTable().armiesTable[focus]
    return army ~= nil and army.outOfGame == true
end

-- whether the queue of a factory of this army may be shown now
function MayShow(army)
    local mode = Mode()
    if Vanilla() or mode == 0 then return false end
    if Observing() then return true end
    if mode ~= 2 then return false end
    local focus = GetFocusArmy()
    return army == focus or IsAlly(focus, army)
end

-- the entries of a queue as the build menu merges them: neighbours of one kind are one entry
function Merge(orders)
    local out = {}
    for _, o in orders or {} do
        local last = out[table.getn(out)]
        if last and last.id == o.id then
            last.count = last.count + (o.count or 1)
        elseif o.id then
            table.insert(out, { id = o.id, count = o.count or 1 })
        end
    end
    return out
end

local function FactoryOf(u)
    local ok, f = pcall(function() return import('/moho64ui/reforged/mobilefactories.lua').FactoryOf(u) end)
    return ok and f or nil
end

-- the unit whose queue the hovered unit shows, or nil
function QueueUnit(u)
    if not u or u:IsDead() then return nil end
    local f = FactoryOf(u)
    if f then return f end
    if u:IsInCategory('FACTORY') or u:IsInCategory('STRUCTURE') then return u end
    return nil
end

local function IconOf(id)
    local bp = __blueprints[id]
    local name = bp and bp.Display and bp.Display.IconName
    local file = name and ('/textures/ui/common/icons/units/' .. name .. '_icon.dds') or nil
    if not file or DiskGetFileInfo(file) == false then file = '/textures/ui/common/icons/units/default_icon.dds' end
    return file
end

function Hide()
    if strip and not IsDestroyed(strip) then strip:Hide() end
    State = { shown = false, entries = {}, key = '' }
end

local function Build(controls)
    local bg = controls.bg
    strip = Group(bg)
    strip.Depth:Set(function() return bg.Depth() + 20 end)
    strip.Width:Set(MAXIMUM * SIZE + (MAXIMUM - 1) * GAP)
    strip.Height:Set(SIZE)
    strip.Left:Set(function() return bg.Left() end)
    strip.Bottom:Set(function() return bg.Top() - 2 end)
    strip:DisableHitTest(true)
    strip.OnFrame = function(self, delta)
        -- it fades and goes with the unit panel
        if bg:IsHidden() then
            if not self:IsHidden() then self:Hide() end
            State.shown = false
        else
            self:SetAlpha(bg:GetAlpha())
        end
    end
    strip:SetNeedsFrameUpdate(true)
    for i = 1, MAXIMUM do
        local slot = {}
        slot.back = Bitmap(strip)
        slot.back:SetSolidColor('c0101820')
        slot.back.Width:Set(SIZE)
        slot.back.Height:Set(SIZE)
        slot.back.Left:Set(function() return strip.Left() + (i - 1) * (SIZE + GAP) end)
        slot.back.Top:Set(function() return strip.Top() end)
        slot.back:DisableHitTest(true)
        slot.icon = Bitmap(slot.back)
        slot.icon.Width:Set(SIZE - 4)
        slot.icon.Height:Set(SIZE - 4)
        slot.icon.Left:Set(function() return slot.back.Left() + 2 end)
        slot.icon.Top:Set(function() return slot.back.Top() + 2 end)
        slot.icon.Depth:Set(function() return slot.back.Depth() + 1 end)
        slot.icon:DisableHitTest(true)
        slot.count = UIUtil.CreateText(slot.back, '', 13, UIUtil.bodyFont)
        slot.count:SetColor('ffffffff')
        slot.count:SetDropShadow(true)
        slot.count.Right:Set(function() return slot.back.Right() - 2 end)
        slot.count.Bottom:Set(function() return slot.back.Bottom() - 1 end)
        slot.count.Depth:Set(function() return slot.icon.Depth() + 1 end)
        slot.count:DisableHitTest(true)
        slots[i] = slot
    end
end

-- called with the panel's controls and the table the panel was given for the unit under the mouse
function Update(controls, info)
    if not controls or not controls.bg then return end
    local u = info and not info.single and info.userUnit or nil
    local factory = u and QueueUnit(u) or nil
    if not factory or not MayShow(u:GetArmy()) then return Hide() end
    -- not the one unit selected: its queue is in the build menu
    local selected = GetSelectedUnits()
    if selected and table.getn(selected) == 1 and (selected[1] == u or selected[1] == factory) then return Hide() end
    local orders = GetQueueOrders and GetQueueOrders(factory) or nil
    local entries = Merge(orders)
    if not entries[1] then return Hide() end
    local shown, key = {}, ''
    for i = 1, MAXIMUM do
        if not entries[i] then break end
        shown[i] = entries[i]
        key = key .. entries[i].id .. '*' .. entries[i].count .. ','
    end
    if not strip or IsDestroyed(strip) then
        strip = false
        slots = {}
        Build(controls)
    end
    if key ~= State.key or not State.shown then
        for i = 1, MAXIMUM do
            local e, slot = shown[i], slots[i]
            if e then
                slot.icon:SetTexture(IconOf(e.id))
                slot.count:SetText(e.count > 1 and tostring(e.count) or '')
                slot.back:Show()
                slot.icon:Show()
                slot.count:Show()
            else
                slot.back:Hide()
            end
        end
    end
    strip:Show()
    strip:SetAlpha(controls.bg:GetAlpha())
    for i = 1, MAXIMUM do
        if not shown[i] then slots[i].back:Hide() end
    end
    State = { shown = true, entries = shown, key = key }
end
