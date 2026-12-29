-- Reforged's queued enhancements for commanders and support commanders (ours, 2026-12-11; task AQ item 2, built from
-- the plain-words descriptions in the clean-room notes ui-p1.md F-ui-005 and sim-p1.md F-sim-009). A click on an
-- upgrade in the construction panel's upgrade tab (our hook of /lua/ui/game/construction.lua sends it here; a Vanilla
-- game keeps the game's own click):
--   - with Shift the upgrade goes behind the unit's orders; any number can be queued;
--   - without Shift it replaces the unit's orders, unless the unit is busy with an upgrade now (its first order is one
--     of the upgrades queued here): then it goes behind, so a click never cancels an upgrade under way;
--   - the steps before it (its Prerequisite, and theirs) that the unit has neither fitted nor queued come first, in
--     order; an upgrade fitted or queued already adds nothing, nor does a step before the fitted one (TODO 214, 239);
--   - a slot holding (or about to hold) another upgrade, not a step of the clicked one's line: the game's question,
--     "Choosing this enhancement will destroy the existing enhancement in this slot. Are you sure?"; Yes queues the
--     old one's removal (the game's own "<name>Remove" upgrade), then the line; No leaves that unit out. A unit with
--     that removal queued already is not asked;
--   - each unit of the selection gets its own list (one may need a step another has).
-- Every upgrade is one order of the game's enhancement task (UNITCOMMAND_Script, TaskName EnhanceTask), so the unit
-- works through them by itself; the simulation's side (data/fixes-stock/hook/lua/sim/tasks/EnhanceTask.lua) ends one
-- that cannot start cleanly and goes on. The list of what was queued here is the interface's only (each order's ID in
-- the unit's queue): an order gone from the queue (done, stopped, cleared) drops out of it the next time it is read.
-- The upgrade tab shows the steps of a line as choosable (they come by themselves now), and an upgrade that a queued
-- one in the same slot rules out as not.
-- (ui8sacu, 2026-12-19, J12 / A11) Several units at once: with two or more support commanders (or commanders) selected the
-- upgrade tab is open (the game's own opens it for one unit only); it lists the upgrades of the biggest group of one kind
-- (a preset counts as its plain unit), each icon with "x3", how many units will start it, and "has 2", how many have it
-- or have it queued already. One click orders it for every unit that can take it, each with its own steps first; a unit
-- that already has it, that lacks it altogether (another faction) or holds another upgrade in that slot is skipped
-- without a question (a single unit still gets the question), and a notice counts started, had and skipped.

local EnhanceCommon = import('/lua/enhancementcommon.lua')

local function Vanilla()
    return import('/moho64ui/reforged/mode.lua').Vanilla()
end

-- [entity id] = { { cmd = the order's ID, id = the upgrade }, ... } first to last
local issued = {}

-- (for the tests) what the last click did: { [entity id] = "Up1 Up2 ..." } and the units asked about a slot
Last = nil

local function Key(u) return tostring(u:GetEntityId()) end
local function List(u) return u:GetBlueprint().Enhancements end

-- The upgrades queued for the unit by this file that are still in its orders, first to last
function Queued(u)
    local key = Key(u)
    local list = issued[key]
    if not list or not list[1] then return {} end
    local present = {}
    for _, c in u:GetCommandQueue() or {} do
        if c.ID ~= nil then present[tostring(c.ID)] = true end
    end
    local keep, out = {}, {}
    for _, e in list do
        if present[e.cmd] then
            table.insert(keep, e)
            table.insert(out, e.id)
        end
    end
    issued[key] = keep
    return out
end

-- busy with an upgrade now: its first order is one queued here
function Busy(u)
    local q = u:GetCommandQueue() or {}
    local first = q[1]
    if not first or first.ID == nil then return false end
    Queued(u)
    for _, e in issued[Key(u)] or {} do
        if e.cmd == tostring(first.ID) then return true end
    end
    return false
end

-- each slot's upgrade once `list` has run, from what the unit has fitted now
function After(u, list)
    local all = List(u) or {}
    local state = {}
    for slot, id in EnhanceCommon.GetEnhancements(u:GetEntityId()) or {} do state[slot] = id end
    for _, id in list or {} do
        local e = all[id]
        if e then
            if e.RemoveEnhancements then
                for _, r in e.RemoveEnhancements do
                    for slot, v in state do
                        if v == r then state[slot] = nil end
                    end
                end
            else
                state[e.Slot or ''] = id
            end
        end
    end
    return state
end

-- an upgrade's line: its prerequisites from the first, then itself
function Line(u, id)
    local all = List(u) or {}
    local line = { id }
    local p = all[id] and all[id].Prerequisite
    local n = 0
    while p and all[p] and n < 16 do
        table.insert(line, 1, p)
        p = all[p].Prerequisite
        n = n + 1
    end
    return line
end

-- (TODO 239) whether `id` is a step before `later` in its line: whoever has `later` is past it
local function Before(u, id, later)
    if id == later then return false end
    for _, step in Line(u, later) do if step == id then return true end end
    return false
end

local function Restricted(id)
    for _, r in EnhanceCommon.GetRestricted() or {} do
        if r == id then return true end
    end
    return false
end

-- What a click on `id` asks of unit `u` with `base` (the upgrades queued before, or none when the orders are replaced)
-- run first: the upgrades to queue in order, and the removal to ask about first (nil when the slot is free); nil when
-- the unit has no such upgrade or a step of it is restricted
function Plan(u, id, base)
    local all = List(u)
    local e = all and all[id]
    if type(e) ~= 'table' then return nil end
    for _, q in base do
        if q == id then return {} end
    end
    local state = After(u, base)
    local slot = e.Slot or ''
    if state[slot] == id then return {} end
    local line = Line(u, id)
    for _, step in line do
        if Restricted(step) then return nil end
    end
    local now = state[slot]
    local from = 1
    if now then
        local at = nil
        for i, step in line do
            if step == now then at = i end
        end
        if not at then
            -- (TODO 214, 239) a step the unit is already past (the first drone with both, the plain resource upgrade under the
            -- advanced one) is not asked for, in any line of any unit: the question's Yes would take the later one off, both
            -- paid for again.
            if Before(u, id, now) then return {} end
            local removal = now .. 'Remove'
            if not all[removal] then return nil end
            return line, removal
        end
        from = at + 1
    end
    local out = {}
    for i = from, table.getn(line) do table.insert(out, line[i]) end
    return out
end

-- ---- several units at once -------------------------------------------------------------------------------------------

local function Alive(u) return u and not u:IsDead() end

-- the units of `units` that have upgrades at all (a support commander, a commander), alive
function Upgradable(units)
    local out = {}
    for _, u in units or {} do
        if Alive(u) and List(u) then table.insert(out, u) end
    end
    return out
end

-- whether two or more of `units` have upgrades (stops looking at the second: a big selection costs one pass at most)
function Several(units)
    local n = 0
    for _, u in units or {} do
        if Alive(u) and List(u) then
            n = n + 1
            if n >= 2 then return true end
        end
    end
    return false
end

-- the kind of a unit: its plain unit's id (a preset is its plain support commander)
local function KindOf(u)
    local id = u:GetBlueprint().BlueprintId
    local ok, p = pcall(function() return import('/moho64ui/reforged/presets.lua').PresetOf(id) end)
    if ok and p then return p.Base end
    return id
end

-- `units` with the one the upgrade tab shows first: the first of the biggest group of one kind (the earliest on a
-- tie). The list itself when that is its first already, else a new list (the selection's own is never changed).
function Arrange(units)
    local up = Upgradable(units)
    if not up[1] then return units end
    local count, first, order = {}, {}, {}
    for i, u in up do
        local k = KindOf(u)
        if not count[k] then count[k] = 0 first[k] = u table.insert(order, k) end
        count[k] = count[k] + 1
    end
    local best = order[1]
    for _, k in order do
        if count[k] > count[best] then best = k end
    end
    local ref = first[best]
    if units[1] == ref then return units end
    local out = { ref }
    for _, u in units do
        if u ~= ref then table.insert(out, u) end
    end
    return out
end

-- what an upgrade means for one unit: 'take' (it will start), 'have' (fitted, queued, or a later step of it fitted),
-- 'skip' (it lacks it, a step is restricted, or another upgrade of its kind holds the slot)
function Status(u, id, shift)
    local all = List(u)
    if not all or type(all[id]) ~= 'table' then return 'skip' end
    local append = shift or Busy(u)
    local base = append and Queued(u) or {}
    local list, removal = Plan(u, id, base)
    if not list then return 'skip' end
    if removal then return 'skip' end
    if list[1] then return 'take' end
    return 'have'
end

-- how many of the units that have upgrades will start `id`, have it, or are skipped: { take, have, skip, total }
function Tally(units, id, shift)
    local t = { take = 0, have = 0, skip = 0, total = 0 }
    for _, u in Upgradable(units) do
        local s = Status(u, id, shift)
        t[s] = t[s] + 1
        t.total = t.total + 1
    end
    return t
end

-- the orders, one per upgrade, the first replacing the unit's orders when `clear`
local function Issue(u, list, clear)
    local key = Key(u)
    if clear or not issued[key] then issued[key] = {} end
    for i, id in list do
        IssueUnitCommand({ u }, "UNITCOMMAND_Script", { TaskName = "EnhanceTask", Enhancement = id }, clear and i == 1)
        local q = u:GetCommandQueue() or {}
        local last = q[table.getn(q)]
        if last and last.ID ~= nil then table.insert(issued[key], { cmd = tostring(last.ID), id = id }) end
    end
    if Last then Last[key] = table.concat(list, " ") end
end

-- A click on an upgrade (the panel's item: item.id the upgrade) for the selected units. True when it was taken here.
-- `done` (optional) is called once the orders are given (after the question, when there is one).
function Click(item, modifiers, units, done)
    if Vanilla() or type(item) ~= 'table' or type(item.id) ~= 'string' then return false end
    local shift = modifiers and modifiers.Shift
    local ready, asking = {}, {}
    Last = { asked = 0 }
    local up = Upgradable(units)
    local group = table.getn(up) > 1
    local had, skipped = 0, 0
    for _, u in up do
        local append = shift or Busy(u)
        local base = append and Queued(u) or {}
        local list, removal = Plan(u, item.id, base)
        if list and removal then
            if group then
                skipped = skipped + 1   -- (several units: no question)
            else
                table.insert(asking, { u = u, list = list, removal = removal, clear = not append })
            end
        elseif list and list[1] then
            table.insert(ready, { u = u, list = list, clear = not append })
        elseif list then
            had = had + 1
        else
            skipped = skipped + 1
        end
    end
    for _, r in ready do Issue(r.u, r.list, r.clear) end
    if group then
        Last.group = { take = table.getn(ready), have = had, skip = skipped, total = table.getn(up) }
        pcall(function()
            local text = string.format(LOC("Group upgrade: %d started, %d already have it, %d cannot take it"), table.getn(ready), had, skipped)
            import('/moho64ui/reforged/hud.lua').Notice(text, 'ffb8e0ff', 4)
        end)
    end
    if asking[1] then
        Last.asked = table.getn(asking)
        local UIUtil = import('/lua/ui/uiutil.lua')
        UIUtil.QuickDialog(GetFrame(0), "<LOC enhancedlg_0000>Choosing this enhancement will destroy the existing enhancement in this slot.  Are you sure?",
            "<LOC _Yes>", function()
                for _, a in asking do
                    if not a.u:IsDead() then
                        local all = { a.removal }
                        for _, id in a.list do table.insert(all, id) end
                        Issue(a.u, all, a.clear)
                    end
                end
                if done then done() end
            end,
            "<LOC _No>", nil,
            nil, nil,
            true, { worldCover = true, enterButton = 1, escapeButton = 2 })
    end
    if done then done() end
    return true
end

-- The upgrade tab's items for unit `u` (the panel's FormatData list, changed in place): the steps of a line choosable,
-- an upgrade ruled out by one queued in its slot not, and the queued ones marked (item.ReforgedQueued, their place in
-- the queue from 1)
function Adjust(items, u, units)
    if Vanilla() or not u or u:IsDead() then return items end
    if units and table.getn(Upgradable(units)) > 1 then
        -- several units: each icon by how many of them take it (ReforgedGroup = { take, have, skip, total })
        for _, item in items or {} do
            if item.type == 'enhancement' and item.id then
                local t = Tally(units, item.id, false)
                item.ReforgedGroup = t
                item.ReforgedQueued = nil
                item.Disabled = t.take == 0 and t.have == 0
                item.Selected = t.have > 0 and t.take == 0
            end
        end
        return items
    end
    local queued = Queued(u)
    local fitted = EnhanceCommon.GetEnhancements(u:GetEntityId()) or {}
    local after = After(u, queued)
    local place = {}
    for i, id in queued do place[id] = place[id] or i end
    local all = List(u) or {}
    for _, item in items or {} do
        if item.type == 'enhancement' and item.id then
            local e = all[item.id]
            local slot = e and e.Slot or ''
            local coming = after[slot]
            local ruledOut = false
            if coming and coming ~= fitted[slot] then
                -- a queued upgrade fills the slot: only its own line, and the steps beyond it, stay choosable
                local inLine = false
                for _, step in Line(u, coming) do if step == item.id then inLine = true end end
                for _, step in Line(u, item.id) do if step == coming then inLine = true end end
                ruledOut = not inLine
            end
            if coming and item.id ~= fitted[slot] and not place[item.id] and Before(u, item.id, coming) then
                -- (TODO 214, 239) a step before the fitted one: done already, not to be chosen again
                ruledOut = true
            end
            item.Disabled = ruledOut
            item.ReforgedQueued = place[item.id]
        end
    end
    return items
end

-- (TODO 256) One queued upgrade taken back (a right click on it in the strip under the build menu): its order goes, and with it
-- the queued ones that can no longer start without it (a later step of its line). True when it was one of ours.
function Cancel(u, cmd)
    if Vanilla() or not u or u:IsDead() then return false end
    Queued(u)
    local all, keep, gone = List(u) or {}, {}, {}
    local state = {}
    for slot, id in EnhanceCommon.GetEnhancements(u:GetEntityId()) or {} do state[slot] = id end
    local found = false
    for _, e in issued[Key(u)] or {} do
        local bp = all[e.id] or {}
        local slot = bp.Slot or ''
        if e.cmd == cmd then
            found = true
            table.insert(gone, e)
        elseif found and state[slot] ~= bp.Prerequisite then
            table.insert(gone, e)  -- (as the simulation's check: the slot holds just the step before it, or nothing)
        else
            table.insert(keep, e)
            if bp.RemoveEnhancements then
                for _, r in bp.RemoveEnhancements do
                    for s, v in state do if v == r then state[s] = nil end end
                end
            else
                state[slot] = e.id
            end
        end
    end
    if not found then return false end
    for _, c in u:GetCommandQueue() or {} do
        for _, e in gone do
            if tostring(c.ID) == e.cmd then DeleteCommand(c.ID) end
        end
    end
    issued[Key(u)] = keep
    return true
end

-- (for the tests) the queued upgrades of a unit as "Up1 Up2 ..."
function QueuedText(u)
    return table.concat(Queued(u), " ")
end

-- The build-queue strip under the build menu for a single selected unit `u`, with its queued upgrades among its build
-- orders in their real order: `stacks` is the panel's own list for the strip (the game's, {id, count} each, one per
-- run of the same build). Returns the strip's items (the game's 'queuestack' items as the panel makes them, and ours
-- 'reforgedenh' with the upgrade's icon), or nil when the unit has none of ours queued (the panel then shows its own).
-- Each build order of the unit's queue takes one from the stacks in turn; should the two not agree, the upgrades in
-- front of the first build order come first, the stacks next, the other upgrades last.
function Strip(u, stacks)
    if Vanilla() or not u or u:IsDead() then return nil end
    Queued(u)
    local mine = {}
    local any = false
    for _, e in issued[Key(u)] or {} do mine[e.cmd] = e.id any = true end
    if not any then return nil end
    local bpId = u:GetBlueprint().BlueprintId
    local all = List(u) or {}
    local function Enh(id, cmd)
        local e = {}
        for k, v in all[id] or {} do e[k] = v end
        e.ID, e.UnitID = id, bpId
        return { type = 'reforgedenh', id = bpId, unitID = bpId, enhancement = id, enhTable = e, icon = e.Icon, cmd = cmd }
    end
    stacks = stacks or {}
    local builds, total = 0, 0
    local q = u:GetCommandQueue() or {}
    for _, c in q do
        if not mine[tostring(c.ID)] and c.type and string.find(c.type, 'Build') then builds = builds + 1 end
    end
    for _, s in stacks do total = total + (s.count or 1) end
    local out = {}
    local function Stack(i)
        local s = stacks[i]
        table.insert(out, { type = 'queuestack', id = s.id, count = s.count, position = i })
    end
    if builds == total then
        local si, left = 1, 0
        for _, c in q do
            local enh = mine[tostring(c.ID)]
            if enh then
                table.insert(out, Enh(enh, tostring(c.ID)))
            elseif c.type and string.find(c.type, 'Build') and stacks[si] then
                if left == 0 then
                    Stack(si)
                    left = stacks[si].count or 1
                end
                left = left - 1
                if left == 0 then si = si + 1 end
            end
        end
        for i = si + ((left > 0) and 1 or 0), table.getn(stacks) do Stack(i) end
    else
        local front = true
        local later = {}
        for _, c in q do
            local enh = mine[tostring(c.ID)]
            if enh then
                if front then table.insert(out, Enh(enh, tostring(c.ID))) else table.insert(later, { enh, tostring(c.ID) }) end
            elseif c.type and string.find(c.type, 'Build') then
                front = false
            end
        end
        for i = 1, table.getn(stacks) do Stack(i) end
        for _, l in later do table.insert(out, Enh(l[1], l[2])) end
    end
    return out
end

-- (for the tests) a strip's items as "U:<upgrade>" and "<count>x<id>" first to last
function StripText(items)
    local s = {}
    for _, it in items or {} do
        if it.type == 'reforgedenh' then table.insert(s, 'U:' .. tostring(it.enhancement)) else table.insert(s, (it.count or 1) .. 'x' .. tostring(it.id)) end
    end
    return table.concat(s, ' ')
end
