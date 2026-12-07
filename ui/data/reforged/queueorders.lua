-- Reforged's orders for a factory's queued units (ours, 2026-12-03; the user: "when you have something queued in a
-- factory you can select that queued item and give it commands different than the factory itself. If something
-- individual wasn't selected for a queued item then it just follows the orders the factory has"). The interface's
-- half; the simulation's is our hook of /lua/SimCallbacks.lua (ReforgedQueueOrders).
--
-- With one factory selected, Alt and a left click on an item of its build queue (the row under the build icons)
-- chooses that item: every unit of it (its count) gets the orders given next, in place of the factory's. The game is
-- then in an order mode of its own kind for abilities (RULEUCC_Script, as the attack-move button's): a left click on
-- the ground is a move there, with Ctrl held an attack-move; Shift held adds the click after the ones before (a path)
-- and keeps the mode on until Shift is let go; without Shift the mode ends after the click. Escape or a right click
-- leaves it. The click is not an order of the factory's: VerifyScriptCommand answers UserValidated false, so only our
-- sim callback goes out. A queued item without orders of its own follows the factory's, as before.
local CM = import('/lua/ui/game/commandmode.lua')

TaskName = 'ReforgedQueueOrders'

local chosen = nil   -- { factory = entity id, offset = units ahead of it in the queue, count, id = blueprint, name }

function IsOurs(mode, data)
    return mode == 'order' and type(data) == 'table' and data.TaskName == TaskName
end

function IsActive()
    local m = CM.GetCommandMode()
    return IsOurs(m[1], m[2])
end

local function Say(text)
    print(text)
end

local watching = false
local function EndWhenShiftLetGo()
    if watching then return end
    watching = true
    ForkThread(function()
        while IsActive() and IsKeyDown('SHIFT') do
            WaitSeconds(0.05)
        end
        watching = false
        if IsActive() then CM.EndCommandMode(true) end
    end)
end

local function NameOf(id)
    local bp = __blueprints and __blueprints[id]
    local name = bp and bp.Description or id
    if type(name) == 'string' then name = LOC(name) end
    return name or id
end

-- (2026-12-03, the user: "if you hit alt and right click something in queue it now adds that item twice in queue, so
-- not make it so the number goes up but actually adds it again. Example would be engineer, tank, engineer. This allows
-- me to give different directions to different engineers being built in the queue") Alt and a right click on a queue
-- item puts one more of it at the queue's end as an entry of its own: the panel shows it apart even beside an entry of
-- the same unit (its order, by the engine's command id, is marked here), so Alt and a left click can give it orders of
-- its own. The marks are this interface's only; the simulation's queue is the game's own.
local Separate = {}   -- factory entity id -> { [order id] = true }

-- the queue as the panel shows it with the marks: { {id, count, position (the engine's entry, for its own clicks),
-- offset (units ahead of it)}, ... }; .split is true when a mark keeps two entries apart
function Entries(factory)
    local orders = GetQueueOrders and GetQueueOrders(factory) or nil
    local fid = factory:GetEntityId()
    local marks = Separate[fid] or {}
    local out, live = {}, {}   -- (out's entries 1 to n; out.split besides: walk it by index)
    local stack, last, offset = 0, nil, 0
    for _, o in (orders or {}) do
        live[o.order] = true
        if o.id ~= last then stack = stack + 1 end
        local e = out[table.getn(out)]
        if e and e.id == o.id and not marks[o.order] then
            e.count = e.count + (o.count or 1)
        else
            if e and e.id == o.id then out.split = true end
            table.insert(out, { id = o.id, count = o.count or 1, position = stack, offset = offset })
        end
        offset = offset + (o.count or 1)
        last = o.id
    end
    -- (orders done or gone: their marks go)
    for k in marks do
        if not live[k] then marks[k] = nil end
    end
    Separate[fid] = marks
    return out
end

-- Alt and a right click: one more at the end, kept apart
function Append(factory, id)
    if not factory or type(id) ~= 'string' or not GetQueueOrders then return false end
    local fid = factory:GetEntityId()
    local before = {}
    for _, o in (GetQueueOrders(factory) or {}) do before[o.order] = true end
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", id, 1)
    ForkThread(function()
        for i = 1, 40 do
            WaitSeconds(0.1)
            if factory:IsDead() then return end
            local found
            for _, o in (GetQueueOrders(factory) or {}) do
                if not before[o.order] and o.id == id then found = o.order end
            end
            if found then
                Separate[fid] = Separate[fid] or {}
                Separate[fid][found] = true
                pcall(function() import('/lua/ui/game/construction.lua').ReforgedQueueRefresh() end)
                return
            end
        end
    end)
    Say(string.format("One more %s at the end of the queue, an entry of its own (Alt and a left click on it to give it orders)", NameOf(id)))
    return true
end

-- Alt and a left click on a queue item (the construction panel's hook calls this): `queue` is the factory's queue as
-- the panel shows it ({ {id, count}, ... }, the unit under way in the first), `position` the item's place in it; or,
-- for an entry the marks keep apart, its own offset and count
function Choose(factory, queue, position, offset0, count0, id0)
    local offset, count, iid
    if offset0 then
        offset, count, iid = offset0, count0 or 1, id0
    else
        if not factory or type(queue) ~= 'table' or not queue[position] then return false end
        offset = 0
        for i = 1, position - 1 do offset = offset + (queue[i].count or 1) end
        count, iid = queue[position].count or 1, queue[position].id
    end
    if not factory or not iid then return false end
    chosen = { factory = factory:GetEntityId(), offset = offset, count = count, id = iid, name = NameOf(iid) }
    CM.StartCommandMode('order', {
        name = 'RULEUCC_Script',
        AbilityName = TaskName,
        TaskName = TaskName,
        UserVerifyScript = '/moho64ui/reforged/queueorders.lua',
    })
    Say(string.format("Orders for the queued %s (%d): click the ground to send them there (Ctrl: attack-move, Shift: more points)", chosen.name, chosen.count))
    return true
end

-- The game's VerifyScriptCommand calls this with the click (data: CommandType, Clear, Units, Target) and its own answer
function VerifyScriptCommand(data, result)
    result.UserValidated = false
    local at = type(data) == 'table' and type(data.Target) == 'table' and data.Target.Position
    if not chosen or type(at) ~= 'table' or type(at[1]) ~= 'number' or type(at[3]) ~= 'number' then return end
    -- (the chosen factory must still be the one selected)
    local same = false
    for _, u in (data.Units or {}) do
        if u.GetEntityId and tostring(u:GetEntityId()) == tostring(chosen.factory) then same = true end
    end
    if not same then
        chosen = nil
        CM.EndCommandMode(true)
        return
    end
    local attack = IsKeyDown('CONTROL') and true or false
    local add = (not data.Clear) and chosen.given and true or false
    SimCallback({ Func = 'ReforgedQueueOrders', Args = {
        Factory = chosen.factory, Offset = chosen.offset, Count = chosen.count, Id = chosen.id,
        Location = { at[1], at[2] or 0, at[3] }, Kind = attack and 'attackmove' or 'move', Add = add,
    } }, true)
    chosen.given = true
    pcall(CM.AddCommandFeedbackByType, { at[1], at[2] or 0, at[3] }, attack and 'Attack' or 'Move')
    if data.Clear then
        CM.EndCommandMode(true)
        chosen = nil
    else
        EndWhenShiftLetGo()
    end
end
