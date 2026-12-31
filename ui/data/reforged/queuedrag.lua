-- [ui3] Draggable build queue (ours, 2026-12-12; Q3-ui3, ui.md F-ui-075). In a Reforged game, with the Options' "Draggable
-- Build Queue" on, an entry of a factory's build queue (the row of icons under the build icons) can be pressed with the left
-- button and dragged onto another entry: the entry moves there, with a pulsing mark over the place it would go while the
-- button is held. A click without moving does what the game's click does (one more; Shift or Ctrl five more); the right
-- button is the game's (one less). Also here: Alt and a left click on a build icon first takes the selected factory's whole
-- queue away but the unit under way, then adds the unit; and the queue's entry for a tech 3 support factory upgrade is not
-- taken away by a right click.
--
-- The simulation has no order that moves a queue entry, and none is needed: the moved entries and the ones behind them are
-- taken out (the game's own DecreaseBuildCountInQueue, last entry first) and given again in the new order
-- (IssueBlueprintCommand BuildFactory, ordinary orders every player's game and the replay see alike). The first entry, the
-- unit under way, is never touched, so its progress stays. A factory upgrade is moved like a unit (321, a player's report: it
-- could not be moved, nor anything across it), but not before an upgrade it follows, and a unit the factory can build only
-- after an upgrade does not go before that. The selected factories get the orders alike (the game's orders go to the selection); the queue
-- shown is the first selected factory's.
local Prefs = import('/lua/user/prefs.lua')
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Dragger = import('/lua/maui/dragger.lua').Dragger

-- for the tests: what the last drag did
State = { begins = 0, moves = 0, clicks = 0, refused = nil, target = nil, last = nil }

local function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

function Enabled()
    if not Reforged() then return false end
    local v = Prefs.GetOption('reforged_queue_drag')
    return v == 1 or v == true or v == 'on'
end

-- the entry of `entries` (queueorders.Entries) that a queue icon's data names, or nil
function IndexOf(entries, data)
    if type(data) ~= 'table' then return nil end
    for i = 1, table.getn(entries) do
        local e = entries[i]
        if e.position == data.position and (data.reforgedOffset == nil or e.offset == data.reforgedOffset) then return i end
    end
    return nil
end

-- (a building's next stage: not the eggs of the original's Megalith, which are factories too and are built by one that walks)
local function IsUpgrade(id, by)
    if not id or not EntityCategoryContains(categories.FACTORY - categories.MOBILE, id) then return false end
    return not (by and EntityCategoryContains(categories.MOBILE, by))
end

-- whether a unit of blueprint `by` may build `id`
local function Builds(by, id)
    local bp = __blueprints and __blueprints[by]
    for _, c in (bp and bp.Economy and bp.Economy.BuildableCategory) or {} do
        if EntityCategoryContains(ParseEntityCategory(c), id) then return true end
    end
    return false
end

-- what the factory is when it comes to each entry (its blueprint after the upgrades before it), and the upgrades in order
local function Chain(factory, list)
    local by, ups, now = {}, {}, factory:GetBlueprint().BlueprintId
    for i = 1, table.getn(list) do
        by[list[i]] = now
        if IsUpgrade(list[i].id, now) then
            now = list[i].id
            table.insert(ups, now)
        end
    end
    return by, ups
end

-- why the entries may not stand in this order (old, new: the same entries), or nil
local function Wrong(factory, old, new)
    local was, ups = Chain(factory, old)
    local is, upsNew = Chain(factory, new)
    for i = 1, table.getn(ups) do
        if ups[i] ~= upsNew[i] then return 'an upgrade before the one it follows' end
    end
    for i = 1, table.getn(new) do
        local e = new[i]
        if not IsUpgrade(e.id, was[e]) and is[e] ~= was[e] and not Builds(is[e], e.id) and Builds(was[e], e.id) then return 'needs the upgrade' end
    end
    return nil
end

-- Entry `from` of the factory's queue goes to place `to` (the shown entries, 1 the unit under way). Returns true, or false
-- and the reason.
function Move(factory, from, to)
    if not factory or IsDestroyed(factory) then return false, 'no factory' end
    local entries = import('/moho64ui/reforged/queueorders.lua').Entries(factory)
    local n = table.getn(entries)
    if from < 2 then return false, 'the unit under way stays' end
    if from > n or to < 1 or to > n then return false, 'no such place' end
    if to < 2 then to = 2 end
    if from == to then return false, 'same place' end
    local order = {}
    for i = 1, n do order[i] = entries[i] end
    local moved = table.remove(order, from)
    table.insert(order, to, moved)
    local wrong = Wrong(factory, entries, order)
    if wrong then return false, wrong end
    local first, own = math.min(from, to), factory:GetBlueprint().BlueprintId
    for i = n, first, -1 do
        DecreaseBuildCountInQueue(entries[i].position, entries[i].count)
    end
    for i = first, n do
        IssueBlueprintCommand(IsUpgrade(order[i].id, own) and "UNITCOMMAND_Upgrade" or "UNITCOMMAND_BuildFactory", order[i].id, order[i].count, false, true)
    end
    State.moves = State.moves + 1
    State.last = { from = from, to = to }
    return true
end

-- Alt and a left click on a build icon: the queue away but the unit under way (and the rest of its entry's count but one)
function ClearButFirst(factory)
    if not factory or IsDestroyed(factory) then return false end
    local entries = import('/moho64ui/reforged/queueorders.lua').Entries(factory)
    local n, own = table.getn(entries), factory:GetBlueprint().BlueprintId
    if n < 1 then return false end
    for i = n, 2, -1 do
        if not IsUpgrade(entries[i].id, own) then DecreaseBuildCountInQueue(entries[i].position, entries[i].count) end
    end
    if entries[1].count > 1 and not IsUpgrade(entries[1].id, own) then
        DecreaseBuildCountInQueue(entries[1].position, entries[1].count - 1)
    end
    return true
end

-- a right click on this queue entry or build icon must not take it away: a tech 3 support factory upgrade
function KeepEntry(id)
    if not Reforged() or type(id) ~= 'string' then return false end
    local ok, yes = pcall(function() return EntityCategoryContains(categories.REFORGEDSUPPORT * categories.TECH3, id) end)
    return ok and yes and true or false
end

-- the pulsing mark over the entry a drag would drop on
local marker = nil
local function Mark(over)
    if not over then
        if marker and not IsDestroyed(marker) then marker:Hide() end
        State.target = nil
        return
    end
    if not marker or IsDestroyed(marker) then
        local frame = GetFrame(0)
        marker = Bitmap(frame)
        marker:SetSolidColor('ffffd24a')
        marker.Depth:Set(function() return frame.Depth() + 300 end)
        marker:DisableHitTest()
        marker.t = 0
        marker.OnFrame = function(self, delta)
            self.t = self.t + delta
            self:SetAlpha(0.2 + 0.35 * (1 + math.sin(self.t * 9)) / 2, true)
        end
        marker:SetNeedsFrameUpdate(true)
    end
    marker.Left:Set(over.Left())
    marker.Top:Set(over.Top())
    marker.Width:Set(over.Width())
    marker.Height:Set(over.Height())
    marker:Show()
end

-- (for the tests) is the mark shown now, and over what
function MarkShown()
    return marker ~= nil and not IsDestroyed(marker) and not marker:IsHidden()
end

local function Inside(c, x, y)
    return x >= c.Left() and x <= c.Left() + c.Width() and y >= c.Top() and y <= c.Top() + c.Height()
end

local function ItemAt(items, x, y)
    for _, c in items do
        if c.Data and c.Data.type == 'queuestack' and not c:IsHidden() and Inside(c, x, y) then return c end
    end
    return nil
end

-- the press on a queue icon. ctx = { factory, button, items (the queue grid's controls), modifiers (as the press had them),
-- click (a function(modifiers): the panel's own click) }
local QueueDragger = Class(Dragger) {
    __init = function(self, ctx)
        Dragger.__init(self)
        self.ctx = ctx
        self.moved = false
        self.target = nil
        PostDragger(GetFrame(0), 'LBUTTON', self)
    end,
    OnMove = function(self, x, y)
        local ctx = self.ctx
        if not self.moved and not Inside(ctx.button, x, y) then self.moved = true end
        if not self.moved then return end
        local over = ItemAt(ctx.items, x, y)
        if over == ctx.button then over = nil end
        self.target = over
        State.target = over and over.Data or nil
        Mark(over)
    end,
    OnRelease = function(self, x, y)
        local ctx = self.ctx
        Mark(nil)
        local ok, why = pcall(function()
            if not self.moved then
                State.clicks = State.clicks + 1
                ctx.click(ctx.modifiers)
                return
            end
            local over = self.target
            if not over then return end
            local entries = import('/moho64ui/reforged/queueorders.lua').Entries(ctx.factory)
            local from, to = IndexOf(entries, ctx.button.Data), IndexOf(entries, over.Data)
            if not from or not to then State.refused = 'entry not found' return end
            local done, reason = Move(ctx.factory, from, to)
            State.refused = (not done) and reason or nil
        end)
        if not ok then WARN("Reforged queue drag: " .. tostring(why)) end
        self:Destroy()
    end,
    OnCancel = function(self)
        Mark(nil)
        self:Destroy()
    end,
}

-- the press: true when the drag has begun (the press is ours), false when the game's own click should take it
function Begin(ctx)
    if not Enabled() then return false end
    State.begins = State.begins + 1
    State.refused = nil
    QueueDragger(ctx)
    return true
end
