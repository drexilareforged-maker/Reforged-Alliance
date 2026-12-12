-- [Q3-ui2] (2026-12-11) Reforged's order keys and order rules (ui.md F-ui-030, F-ui-032, F-ui-042, F-ui-043; keys.md
-- 1b and 1c). Our own, from the clean-room notes and the original game's scripts only.
--   Stop (the game's Stop key, our Esc, the order panel's button): every selected unit's orders cleared, as the game's
--     Stop does. A missile silo that builds no units (a missile launcher, a missile submarine or ship) with a missile
--     part-built is not stopped: its orders are taken away one by one and it is paused, so the missile's progress is
--     kept (the game's Stop throws it away); one paused already stays as it is.
--   Soft stop: a factory keeps only what it is building now (one of it): the rest of its build queue goes, its other
--     orders stay. Silos as Stop; every other unit the game's Stop.
--   The order panel's Stop button: while S is the soft stop's key, a click is a soft stop and a Shift click the Stop;
--     otherwise always the Stop.
--   Dock (Shift: queued): the selected aircraft go to the nearest air staging (the game's own dock order).
--   Dock damaged (Shift: queued): only the selected aircraft below 90% health. They leave the selection; the rest
--     stay selected with the order mode they had. A line says how many went, or that none was found.
--   Hold Alt to force attack-move (an option, off at first): with Alt held and Ctrl not, units selected and no order
--     chosen, the cursor is the attack-move's and a right click is an attack-move wherever it lands, on a unit too.
--     (On the ground the program's own Alt and right click is one already: left to it, with its formation.)
--   Assist loops: factories told to assist a factory that assists them already (at once or along a chain) get no
--     assist: their orders are cleared instead (the right click is taken), so no factories end up assisting each
--     other in a ring.
-- A Vanilla game (mode.lua) keeps the game's own Stop and has none of the rest.

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and v
end

local function Alive(u) return u and not u:IsDead() end

-- for the tests: what the last call did
Last = {}

-- A line on the screen (the HUD's notices; the log too)
local function Say(text)
    local ok = pcall(function() import('/moho64ui/reforged/hud.lua').Notice(text) end)
    if not ok then print(text) end
end

-- ---- stop and soft stop ----------------------------------------------------------------------------------------

-- a silo that builds no units: a missile launcher, a missile submarine or ship (not a commander or an engineer with
-- a missile of its own, not a factory)
function IsSilo(u)
    return u:IsInCategory('SILO') and not u:IsInCategory('ENGINEER') and not u:IsInCategory('FACTORY')
end

-- its missile part-built (a silo's work progress is its missile's)
function PartBuilt(u)
    local ok, p = pcall(function() return u:GetWorkProgress() end)
    return ok and type(p) == 'number' and p > 0 and p < 1
end

-- the units split: the silos with a missile part-built, and the rest
local function SplitSilos(units)
    local silos, rest = {}, {}
    for _, u in units do
        if Alive(u) then
            if IsSilo(u) and PartBuilt(u) then table.insert(silos, u) else table.insert(rest, u) end
        end
    end
    return silos, rest
end

-- every order of these units taken away (DeleteCommand: one less of an order; a launch is one)
local function DeleteOrders(units)
    for _, u in units do
        local queue = nil
        pcall(function() queue = u:GetCommandQueue() end)
        for _, c in queue or {} do
            if c.ID then DeleteCommand(c.ID) end
        end
    end
end

-- the silos kept: their orders gone, paused (those paused already as they are)
local function KeepSilos(silos)
    DeleteOrders(silos)
    local pause = {}
    for _, u in silos do
        local paused = false
        pcall(function() paused = GetIsPaused({ u }) end)
        if not paused then table.insert(pause, u) end
    end
    if pause[1] then SetPaused(pause, true) end
end

function Stop(units)
    units = units or GetSelectedUnits()
    if not units or not units[1] then return end
    if Vanilla() then
        IssueUnitCommand(units, "Stop")
        Last = { what = 'stop', stopped = table.getn(units), silos = 0 }
        return
    end
    local silos, rest = SplitSilos(units)
    if silos[1] then KeepSilos(silos) end
    if rest[1] then IssueUnitCommand(rest, "Stop") end
    Last = { what = 'stop', stopped = table.getn(rest), silos = table.getn(silos) }
end

-- a factory's build queue, order by order, first to last ({ order = its id, id, count }), or nil
local function QueueOf(u)
    if not GetQueueOrders then return nil end
    local ok, q = pcall(GetQueueOrders, u)
    return ok and q or nil
end

function SoftStop(units)
    units = units or GetSelectedUnits()
    if not units or not units[1] then return end
    if Vanilla() then return Stop(units) end
    local silos, rest = SplitSilos(units)
    if silos[1] then KeepSilos(silos) end
    local stop, factories, dropped = {}, 0, 0
    for _, u in rest do
        local queue = u:IsInCategory('FACTORY') and QueueOf(u) or nil
        if queue then
            factories = factories + 1
            -- (the first order is the one under way: one of it stays; every later one goes whole)
            for i, o in queue do
                local drop = (i == 1) and ((o.count or 1) - 1) or (o.count or 1)
                for n = 1, drop do DeleteCommand(o.order) end
                dropped = dropped + math.max(drop, 0)
            end
        elseif u:IsInCategory('FACTORY') and GetQueueOrders then
            -- (a factory with nothing queued: its other orders stay)
            factories = factories + 1
        else
            table.insert(stop, u)
        end
    end
    if stop[1] then IssueUnitCommand(stop, "Stop") end
    Last = { what = 'soft', stopped = table.getn(stop), silos = table.getn(silos), factories = factories, dropped = dropped }
end

-- whether S is the soft stop's key now (the order panel's button then soft-stops on a plain click)
function SoftStopOnS()
    local ok, on = pcall(function()
        return import('/moho64ui/reforged/hotkeys.lua').Current().orders['S'] == 'reforged_soft_stop'
    end)
    return ok and on or false
end

-- the order panel's Stop button clicked (our orders.lua hook)
function StopButton(modifiers)
    if not Vanilla() and SoftStopOnS() and not (modifiers and modifiers.Shift) then
        SoftStop()
    else
        Stop()
    end
end

-- ---- dock --------------------------------------------------------------------------------------------------------

function Dock(queued)
    local sel = GetSelectedUnits()
    if not sel or not sel[1] then return end
    IssueDockCommand(not queued)
    Last = { what = 'dock', docked = table.getn(sel) }
end

-- an aircraft that can use air staging
local function Docks(u)
    return u:IsInCategory('AIR') and not u:IsInCategory('CANNOTUSEAIRSTAGING')
end

function DockDamaged(queued)
    local sel = GetSelectedUnits()
    if not sel or not sel[1] then return end
    local damaged, rest = {}, {}
    for _, u in sel do
        if Alive(u) then
            local hurt = false
            pcall(function() hurt = Docks(u) and u:GetHealth() < 0.9 * u:GetMaxHealth() end)
            if hurt then table.insert(damaged, u) else table.insert(rest, u) end
        end
    end
    if not damaged[1] then
        Last = { what = 'dock damaged', docked = 0 }
        Say("No aircraft below 90% health to dock")
        return
    end
    local CM = import('/lua/ui/game/commandmode.lua')
    local before = CM.GetCommandMode() or {}
    local mode, data = before[1], before[2]
    SelectUnits(damaged)
    IssueDockCommand(not queued)
    if rest[1] then SelectUnits(rest) else SelectUnits(nil) end
    -- (the rest keep the order mode they had: the dock order and the selection's change end it)
    if mode and rest[1] then
        local now = CM.GetCommandMode() or {}
        if now[1] ~= mode or now[2] ~= data then pcall(CM.StartCommandMode, mode, data) end
    end
    Last = { what = 'dock damaged', docked = table.getn(damaged) }
    Say("Docking " .. table.getn(damaged) .. " units <90% HP")
end

-- ---- hold Alt to force attack-move -----------------------------------------------------------------------------

function AltOption()
    local ok, v = pcall(function() return import('/lua/user/prefs.lua').GetOption('reforged_alt_attack_move') end)
    return ok and (v == 1 or v == true)
end

-- whether the rule holds: the option on, units selected and no order mode (Alt and Ctrl as the caller read them)
local function AltRule(alt, ctrl)
    if not alt or ctrl or not AltOption() or Vanilla() then return false end
    local sel = GetSelectedUnits()
    if not sel or not sel[1] then return false end
    local m = import('/lua/ui/game/commandmode.lua').GetCommandMode()
    if m and m[1] then return false end
    return true
end

-- whether the world view shows the attack-move cursor now (its OnUpdateCursor, every frame: our worldview.lua hook)
function AltCursor()
    if not AltOption() then return false end
    local alt, ctrl = false, false
    pcall(function() alt, ctrl = IsKeyDown('MENU'), IsKeyDown('CONTROL') end)
    return AltRule(alt, ctrl)
end

-- A right press in a world view: an attack-move where it lands when the rule holds and the program would give some
-- other order there (true: the press is taken)
function AltRightPress(view, event)
    local mods = event.Modifiers or {}
    if not AltRule(mods.Alt, mods.Ctrl) then return false end
    local order = nil
    pcall(function() order = view:GetRightMouseButtonOrder() end)
    if order == nil or order == 'RULEUCC_Move' then return false end
    local at = GetMouseWorldPos()
    if not at then return false end
    SimCallback({ Func = 'ReforgedAttackMove', Args = { Location = { at[1], at[2] or 0, at[3] }, Clear = not mods.Shift } }, true)
    pcall(function() import('/lua/ui/game/commandmode.lua').AddCommandFeedbackByType({ at[1], at[2] or 0, at[3] }, 'Attack') end)
    Last = { what = 'alt attack-move', over = order, at = { at[1], at[2] or 0, at[3] } }
    return true
end

-- ---- assist loops ------------------------------------------------------------------------------------------------
-- (A factory told to assist a factory gets the Guard in its rally queue: what it builds assists the other. Which
-- factory a factory assists is kept here as the orders are given, and holds while a Guard is left in that rally
-- queue; a unit's own guard, GetGuardedEntity, too.)

local assists = {}   -- a factory's entity id -> the entity id of the factory it was told to assist

-- the factory a unit assists now, by its entity id, or nil
local function AssistOf(id)
    local u = GetUnitById(id)
    if not Alive(u) then
        assists[id] = nil
        return nil
    end
    local t = assists[id]
    if t then
        local guarding = false
        for _, c in u:GetCommandQueue() or {} do
            if c.type == 'Guard' then guarding = true end
        end
        if guarding then return t end
        assists[id] = nil
    end
    local g = nil
    pcall(function() g = u:GetGuardedEntity() end)
    return Alive(g) and g:GetEntityId() or nil
end

-- of these units, the factories that an assist of `target` would put in a loop (along the assists from the target,
-- back at the factory)
local function LoopFor(units, target)
    local loop = {}
    if not Alive(target) or not target:IsInCategory('FACTORY') then return loop end
    for _, u in units or {} do
        if Alive(u) and u:IsInCategory('FACTORY') then
            local id = u:GetEntityId()
            local t, steps = target:GetEntityId(), 0
            while t and steps < 64 do
                if t == id then
                    table.insert(loop, u)
                    break
                end
                t = AssistOf(t)
                steps = steps + 1
            end
        end
    end
    return loop
end

local function Cleared(loop)
    IssueUnitCommand(loop, "Stop")
    Last = { what = 'assist loop', cleared = table.getn(loop) }
    Say("Factories cannot assist each other in a ring: the orders of " .. table.getn(loop) .. " were cleared")
end

-- A right press in a world view (our worldview.lua hook): selected factories about to assist a factory that assists
-- them already have their orders cleared instead, and the press is taken (no assist is given: no loop)
function GuardRightPress(view, event)
    if Vanilla() then return false end
    local sel = GetSelectedUnits()
    if not sel or not sel[1] then return false end
    local m = import('/lua/ui/game/commandmode.lua').GetCommandMode()
    if m and m[1] then return false end
    local order = nil
    pcall(function() order = view:GetRightMouseButtonOrder() end)
    if order ~= 'RULEUCC_Guard' then return false end
    local info = GetRolloverInfo()
    local loop = LoopFor(sel, info and info.userUnit)
    if not loop[1] then return false end
    Cleared(loop)
    return true
end

-- An order given (our commandmode.lua hook's OnCommandIssued): factories' assists of a factory noted; one that makes a
-- loop all the same (given some other way than a right click) has the factories' orders cleared
function OnCommandIssued(command)
    if type(command) ~= 'table' or command.CommandType ~= 'Guard' then return end
    if Vanilla() then return end
    local target = command.Target
    if type(target) ~= 'table' or target.Type ~= 'Entity' or not target.EntityId then return end
    local t0 = GetUnitById(target.EntityId)
    if not Alive(t0) or not t0:IsInCategory('FACTORY') then return end
    local loop = LoopFor(command.Units, t0)
    local tid = t0:GetEntityId()
    for _, u in command.Units or {} do
        if Alive(u) and u:IsInCategory('FACTORY') then assists[u:GetEntityId()] = tid end
    end
    if loop[1] then
        for _, u in loop do assists[u:GetEntityId()] = nil end
        Cleared(loop)
    end
end
