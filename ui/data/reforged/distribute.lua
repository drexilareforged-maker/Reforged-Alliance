-- Reforged's orders spread over a selection, the interface's half (ours, 2026-12-11; built
-- only from the clean-room notes ui-p1.md F-ui-010 and F-ui-011 and sim-p1.md F-sim-015 to
-- F-sim-017). The simulation's half, and how a queue is spread, is /moho64ui/reforged/distribute_sim.lua.
--
--   - Distribute orders (keys G and Shift-G; Shift-Z in the Hotbuild and WASD presets): the orders of the selected unit nearest
--     the mouse are spread over the whole selection, each unit's own orders cleared first.
--   - Distribute the orders of the unit under the cursor (no key at first): the same with that unit's orders (one of
--     your own).
--   - Copy the orders of the unit under the cursor (no key at first): every selected unit is given every order of
--     that unit, after its own. With the option "Ctrl-Assist Copies Orders", engineers told to assist one of your
--     engineers while Ctrl is held copy its orders instead (their own cleared first).
--   - Spread support units (no key at first, and a right click on the Assist button): the selection's mobile shields,
--     stealth fields and scouts guard the rest of it, shared out; then only the guarded units stay selected.
-- Factory structures take no part. Not in a Vanilla game (mode.lua), where the simulation takes none of these orders.

local function Vanilla() return import('/moho64ui/reforged/mode.lua').Vanilla() end

-- for the tests: the last order sent ({ Func, Args }) and what was said (false for none: a module's variable set to nil
-- is gone, and reading it is an error)
Sent = false
Said = false

local function Say(text)
    Said = text
    print(text)
end

local function Send(func, args)
    Sent = { Func = func, Args = args }
    SimCallback({ Func = func, Args = args }, true)
    return true
end

local function IsFactory(u)
    return EntityCategoryContains(categories.FACTORY * categories.STRUCTURE, u)
end

local function Selected()
    if Vanilla() then return nil end
    local units = GetSelectedUnits()
    if not units or not units[1] then return nil end
    return units
end

local function QueueLength(u)
    local ok, q = pcall(function() return u:GetCommandQueue() end)
    return ok and q and table.getn(q) or 0
end

-- the selected unit (not a factory) nearest the mouse's place on the ground
function NearestToMouse(units)
    local m = GetMouseWorldPos()
    if not m then return nil end
    local best, bestD = nil, nil
    for _, u in units or {} do
        if not IsFactory(u) then
            local p = u:GetPosition()
            local d = (p[1] - m[1]) * (p[1] - m[1]) + (p[3] - m[3]) * (p[3] - m[3])
            if not bestD or d < bestD or (d == bestD and tonumber(u:GetEntityId()) < tonumber(best:GetEntityId())) then
                best, bestD = u, d
            end
        end
    end
    return best
end

-- the unit under the cursor when it is one of the player's own
local function Hovered()
    local info = GetRolloverInfo()
    if not info or not info.entityId then return nil end
    local u = GetUnitById(info.entityId)
    if not u or u:GetArmy() ~= GetFocusArmy() then return nil end
    return u
end

-- G / Shift-G: both clear the units' orders first (the Shift key changes nothing)
function DistributeNearest(shift)
    local units = Selected()
    if not units then return false end
    local source = NearestToMouse(units)
    if not source or QueueLength(source) == 0 then
        Say("No orders to distribute")
        return false
    end
    Say("Distributing orders")
    return Send('ReforgedDistributeOrders', { Source = source:GetEntityId(), Clear = true, Fresh = true })
end

function DistributeHovered()
    local units = Selected()
    if not units then return false end
    local source = Hovered()
    if not source or IsFactory(source) or QueueLength(source) == 0 then
        Say("No orders to distribute")
        return false
    end
    Say("Distributing orders")
    return Send('ReforgedDistributeOrders', { Source = source:GetEntityId(), Clear = true, Fresh = true })
end

function CopyHovered()
    local units = Selected()
    if not units then return false end
    local source = Hovered()
    if not source or IsFactory(source) then
        Say("Can not copy orders")
        return false
    end
    Say("Copying orders")
    return Send('ReforgedCopyOrders', { Source = source:GetEntityId(), Clear = false })
end

-- the selection cut into its support units and the units they would guard (the simulation's rule, as it has it)
function Split(units)
    local cat = import('/moho64ui/reforged/distribute_sim.lua').AssisterCategory()
    local assisters, targets = {}, {}
    if not cat then return assisters, targets end
    for _, u in units or {} do
        if EntityCategoryContains(cat, u) then
            table.insert(assisters, u)
        elseif not IsFactory(u) then
            table.insert(targets, u)
        end
    end
    return assisters, targets
end

function DistributeAssisters()
    local units = Selected()
    if not units then return false end
    local assisters, targets = Split(units)
    if not assisters[1] or not targets[1] then return false end
    Say(table.getn(assisters) .. " assisters assisting " .. table.getn(targets) .. " units")
    Send('ReforgedDistributeAssisters', {})
    SelectUnits(targets)
    return true
end

-- Ctrl-Assist Copies Orders (the Options' reforged_ctrl_assist_copy: 0 off, 1 engineers, 2 engineers and the one
-- assisted added to the selection): our hook of commandmode.lua's OnCommandIssued hands each order here, after the
-- order went out; an assist on one of the player's engineers by engineers alone, with Ctrl held, is followed by the
-- copy (their queues cleared first: the assist goes too)
function OnCommandIssued(command)
    if not command or command.CommandType ~= 'Guard' or not command.Target or command.Target.Type ~= 'Entity' then return end
    if Vanilla() or not IsKeyDown('CONTROL') then return end
    local setting = 0
    pcall(function() setting = import('/lua/user/prefs.lua').GetOption('reforged_ctrl_assist_copy') or 0 end)
    if setting ~= 1 and setting ~= 2 then return end
    local target = GetUnitById(command.Target.EntityId)
    if not target or target:GetArmy() ~= GetFocusArmy() or not EntityCategoryContains(categories.ENGINEER, target) then return end
    local units = command.Units or {}
    if not units[1] then return end
    for _, u in units do
        if not EntityCategoryContains(categories.ENGINEER, u) or u == target then return end
    end
    Say("Copying orders")
    Send('ReforgedCopyOrders', { Source = target:GetEntityId(), Clear = true })
    if setting == 2 then AddSelectUnits({ target }) end
end

-- The Assist button's tip in a Reforged game: the game's own, with the right click told
local tipSet = false
function GuardTip()
    if not tipSet then
        tipSet = true
        local ok, T = pcall(import, '/lua/ui/help/tooltips.lua')
        local tips = ok and T and T.Tooltips
        if tips then
            local own = tips['assist'] or {}
            local function base(v, fallback)
                local okL, s = pcall(LOC, v or fallback)
                return okL and s or fallback
            end
            tips['reforged_assist'] = {
                title = base(own.title, 'Assist'),
                description = base(own.description, 'Assist another unit.') ..
                    ' Right click: the selected shields, stealth fields and scouts guard the rest of the selection, shared out; then only the guarded units stay selected.',
                keyID = own.keyID or 'guard',
            }
        end
    end
    return 'reforged_assist'
end
