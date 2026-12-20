-- [Q3-ui2] (2026-12-11) Reforged's order keys for the whole selection (ui.md F-ui-029, F-ui-031; keys.md 1c). Our own,
-- from the clean-room notes and the original game's scripts only. The key actions are made from `Actions` below by our
-- keyactions.lua hook, under the game's own "Orders" heading, Reforged games only (`reforgedOnly`); none is on a key.
--   Ability switches (F-ui-031): one key per switch of the order panel (shield, weapon, jamming, intel, production,
--     stealth, generic, special, cloak) that turns that switch over on every selected unit that has it (on a mix of on
--     and off, each one turns over); all the switches the selection has; intel and shield together; stealth, cloak and
--     jamming together (counter-intelligence).
--   Dive all, surface all (F-ui-031): every selected submarine given the one state, not each turned over: only those
--     in the other state get the dive order (it joins their orders; Shift's twin does the same, a dive being an order
--     of its own).
--   Pause all, unpause all: every unit of the selection paused, or unpaused, not each turned over.
--   Discharge shields (F-ui-035): every selected unit with a shield has it dropped to zero at once, so it recharges (the
--     simulation's ReforgedDischargeShields). Load into transports (F-ui-033): the selected land units fitted into the
--     selected transports by their seats (ReforgedLoadTransports); one version adds the loads to the orders, the other
--     ('now') clears the orders first.
--   Teleport: the teleport order mode, for a selection with a unit that has the teleport upgrade.
--   Hard move (F-ui-029): a switch. While it is on the cursor is the move cursor and a right click over a unit gives
--     a plain move to that place (hard move's own order, the simulation's ReforgedHardMove: no attack, assist, reclaim
--     or load), Shift queues it; the order mode there was is ended and comes back when it is switched off; it switches
--     itself off when the selection is empty.
-- A Vanilla game (mode.lua) has none of it.

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and v
end

local function Alive(u) return u and not u:IsDead() end

-- A line on the screen (the HUD's notices; the log too)
local function Say(text)
    local ok = pcall(function() import('/moho64ui/reforged/hud.lua').Notice(text) end)
    if not ok then print(text) end
end

-- for the tests: what the last call did
Last = {}

local function Selected()
    local out = {}
    for _, u in GetSelectedUnits() or {} do
        if Alive(u) then table.insert(out, u) end
    end
    return out
end

-- ---- ability switches --------------------------------------------------------------------------------------------

-- the switches' script bits, in the original's order (the units' RULEUTC_... toggles)
Bits = { shield = 0, weapon = 1, jamming = 2, intel = 3, production = 4, stealth = 5, generic = 6, special = 7, cloak = 8 }

-- these bits turned over on every selected unit that has them, each unit by itself (the order's `now` list holds the
-- units whose bit is on, the other those whose bit is off: the game's ToggleScriptBit turns over the units whose bit is
-- the state it is told). Returns how many (unit, switch) pairs were turned.
function Flip(bits, units)
    units = units or Selected()
    local turned = 0
    for _, bit in bits do
        local on, off = {}, {}
        for _, u in units do
            if GetScriptBit({ u }, bit) then table.insert(on, u) else table.insert(off, u) end
        end
        if on[1] then ToggleScriptBit(on, bit, true) end
        if off[1] then ToggleScriptBit(off, bit, false) end
        turned = turned + table.getn(on) + table.getn(off)
    end
    Last = { what = 'flip', bits = bits, units = table.getn(units) }
    return turned
end

function FlipNamed(names)
    local bits = {}
    for _, n in names do table.insert(bits, Bits[n]) end
    return Flip(bits)
end

-- ---- dive and pause ----------------------------------------------------------------------------------------------

-- a submarine: a unit with the dive order (the original's dive button's)
local function Dives(u) return u:IsInCategory('SUBMERSIBLE') end

-- every selected submarine in the other state given the dive order; returns how many
function DiveAll(down)
    local moved = {}
    for _, u in Selected() do
        if Dives(u) then
            local submerged = GetIsSubmerged({ u }) == -1
            if submerged ~= down then table.insert(moved, u) end
        end
    end
    if moved[1] then
        -- (a submarine on the move too: the order acts at once and its orders go on; a Vanilla game keeps the queued order)
        local ids = {}
        for _, u in moved do table.insert(ids, u:GetEntityId()) end
        if import('/moho64ui/reforged/mode.lua').Vanilla() then IssueUnitCommand(moved, "Dive")
        else SimCallback({ Func = 'ReforgedDiveNow', Args = { Ids = ids } }) end
    end
    Last = { what = down and 'dive' or 'surface', units = table.getn(moved) }
    return table.getn(moved)
end

-- every selected unit that works (a builder with something to build, a silo...) paused, or unpaused; returns how many
-- changed
function PauseAll(pause)
    local change = {}
    for _, u in Selected() do
        local paused = false
        pcall(function() paused = GetIsPaused({ u }) and true or false end)
        if paused ~= pause then table.insert(change, u) end
    end
    if change[1] then SetPaused(change, pause) end
    Last = { what = pause and 'pause' or 'unpause', units = table.getn(change) }
    return table.getn(change)
end

-- ---- teleport ----------------------------------------------------------------------------------------------------

function Teleport()
    local sel = Selected()
    if not sel[1] then return end
    local orders = GetUnitCommandData(sel)
    local has = false
    for _, o in orders or {} do
        if o == 'RULEUCC_Teleport' then has = true end
    end
    if not has then
        Say("No selected unit can teleport")
        Last = { what = 'teleport', started = false }
        return
    end
    import('/lua/ui/game/commandmode.lua').StartCommandMode('order', { name = 'RULEUCC_Teleport' })
    Last = { what = 'teleport', started = true }
end

-- ---- hard move ---------------------------------------------------------------------------------------------------

local hard = false
local before = nil        -- the order mode there was when hard move came on: { mode, data }
local watching = false

function IsHardMove() return hard end

local function Watch()
    if watching then return end
    watching = true
    ForkThread(function()
        while hard do
            WaitSeconds(0.2)
            if hard and not Selected()[1] then
                Last = { what = 'hard move', off = 'empty selection' }
                SetHardMove(false)
            end
        end
        watching = false
    end)
end

-- the selection tolerance follows hard move (selectthreshold.lua: no click picks a unit while it is on)
function TakeToleranceOff()
    pcall(function() import('/moho64ui/reforged/selectthreshold.lua').Apply() end)
end

function SetHardMove(on)
    on = on and true or false
    if on == hard then return end
    local CM = import('/lua/ui/game/commandmode.lua')
    if on then
        local m = CM.GetCommandMode()
        before = nil
        if m and m[1] then
            before = { m[1], m[2] }
            CM.EndCommandMode(true)
        end
        hard = true
        TakeToleranceOff()
        Watch()
        Say("Hard move on: right clicks give plain moves")
    else
        hard = false
        TakeToleranceOff()
        if before and Selected()[1] then pcall(CM.StartCommandMode, before[1], before[2]) end
        before = nil
        Say("Hard move off")
    end
end

function ToggleHardMove()
    if Vanilla() then return end
    SetHardMove(not hard)
end

-- whether the world view shows the move cursor now (its OnUpdateCursor, every frame: our worldview.lua hook)
function HardCursor()
    if not hard then return false end
    local m = import('/lua/ui/game/commandmode.lua').GetCommandMode()
    return not (m and m[1])
end

-- A right press in a world view: a plain move where it lands when the program would give some other order there
-- (true: the press is taken). A move on the ground is left to the program's own (with its formation).
function RightPress(view, event)
    if not hard or Vanilla() then return false end
    local mods = event.Modifiers or {}
    local sel = Selected()
    if not sel[1] then return false end
    local m = import('/lua/ui/game/commandmode.lua').GetCommandMode()
    if m and m[1] then return false end
    local order = nil
    pcall(function() order = view:GetRightMouseButtonOrder() end)
    if order == nil or order == 'RULEUCC_Move' then return false end
    local at = GetMouseWorldPos()
    if not at then return false end
    SimCallback({ Func = 'ReforgedHardMove', Args = { Location = { at[1], at[2] or 0, at[3] }, Clear = not mods.Shift } }, true)
    pcall(function() import('/lua/ui/game/commandmode.lua').AddCommandFeedbackByType({ at[1], at[2] or 0, at[3] }, 'Move') end)
    Last = { what = 'hard move', over = order, at = { at[1], at[2] or 0, at[3] } }
    return true
end

-- ---- discharge shields and load into transports (the simulation's: data/fixes-stock/reforged-hook/unitkeys) -----------

-- Last.sent: what was sent, for the tests
local function Send(func, args)
    local sel = Selected()
    if not sel[1] then return false end
    Last = { what = func, sent = true, args = args }
    SimCallback({ Func = func, Args = args }, true)
    return true
end

function DischargeShields() return Send('ReforgedDischargeShields', {}) end

-- clear: the orders of units and transports cleared first, the load given at once; else it joins their orders
function LoadTransports(clear) return Send('ReforgedLoadTransports', { Clear = clear and true or false }) end

-- ---- quick template (F-ui-037) ------------------------------------------------------------------------------------
-- One template slot kept in the profile: buildings selected, the key saves them as it (centred for placing); builders
-- selected, the key starts placing it when every one of them can build every part of it. (The cheat spawn of a template
-- with nothing selected is not made.)

local QUICK = 'reforged_quick_template'

local function Prefs() return import('/lua/user/prefs.lua') end

-- the saved template, or nil: { width, height, { blueprint, order, x, z }, ... }
function QuickTemplate()
    local t = Prefs().GetFromCurrentProfile(QUICK)
    if type(t) == 'table' and type(t[3]) == 'table' and type(t[3][1]) == 'string' then return t end
    return nil
end

local function Pieces(t) return table.getn(t) - 2 end

function QuickSave(units)
    local from = {}
    for _, u in units do
        if Alive(u) and u:IsInCategory('STRUCTURE') then table.insert(from, u) end
    end
    if not from[1] then return false end
    GenerateBuildTemplateFromSelection()
    local t = GetActiveBuildTemplate()
    ClearBuildTemplates()
    if type(t) ~= 'table' or not t[3] then return false end
    Prefs().SetToCurrentProfile(QUICK, t)
    Last = { what = 'quick template saved', pieces = Pieces(t) }
    Say("Quick template: " .. Pieces(t) .. " structures saved")
    return true
end

function QuickPlace(units)
    local t = QuickTemplate()
    if not t then
        Say("No quick template saved")
        Last = { what = 'quick template', started = false, why = 'none saved' }
        return false
    end
    for _, u in units do
        if not Alive(u) or not u:IsInCategory('MOBILE') then
            Last = { what = 'quick template', started = false, why = 'not builders' }
            return false
        end
    end
    local _, _, buildable = GetUnitCommandData(units)
    local can = {}
    for _, id in (buildable and EntityCategoryGetUnitList(buildable)) or {} do can[id] = true end
    for i = 3, table.getn(t) do
        if not can[t[i][1]] then
            Say("These builders cannot build all of the quick template")
            Last = { what = 'quick template', started = false, why = 'cannot build ' .. tostring(t[i][1]) }
            return false
        end
    end
    ClearBuildTemplates()
    import('/lua/ui/game/commandmode.lua').StartCommandMode('build', { name = t[3][1] })
    SetActiveBuildTemplate(t)
    Last = { what = 'quick template', started = true, pieces = Pieces(t) }
    return true
end

-- the key: buildings in the selection are saved; otherwise builders start placing it
function Quick()
    local sel = Selected()
    if not sel[1] then return end
    for _, u in sel do
        if u:IsInCategory('STRUCTURE') then return QuickSave(sel) end
    end
    return QuickPlace(sel)
end

-- ---- cycle unit types in the selection (keys.md 5c) -----------------------------------------------------------------
-- Each press narrows the selection to one kind: land (the commander in, engineers out), then naval, then air, then round
-- again. Kinds the selection has none of are passed over. It starts afresh when the selection is not what the last
-- press left.

local typeCycle = { base = nil, stage = 0, ids = nil }

local TypeKinds = {
    function(u) return u:IsInCategory('LAND') and (u:IsInCategory('COMMAND') or not u:IsInCategory('ENGINEER')) end,
    function(u) return u:IsInCategory('NAVAL') end,
    function(u) return u:IsInCategory('AIR') end,
}

local function IdKey(list)
    local ids = {}
    for _, u in list do table.insert(ids, tostring(u:GetEntityId())) end
    table.sort(ids)
    return table.concat(ids, ',')
end

function CycleUnitTypes()
    local sel = Selected()
    if not sel[1] then return 0 end
    if not (typeCycle.ids and typeCycle.ids == IdKey(sel)) then
        typeCycle = { base = sel, stage = 0, ids = nil }
    end
    for step = 1, 3 do
        local stage = math.mod(typeCycle.stage + step - 1, 3) + 1
        local pick = {}
        for _, u in typeCycle.base do
            if Alive(u) and TypeKinds[stage](u) then table.insert(pick, u) end
        end
        if pick[1] then
            typeCycle.stage = stage
            typeCycle.ids = IdKey(pick)
            SelectUnits(pick)
            Last = { what = 'cycle types', stage = stage, units = table.getn(pick) }
            return table.getn(pick)
        end
    end
    return 0
end

-- ---- the key actions ---------------------------------------------------------------------------------------------

Actions = {}
local function Call(name, text, f, category) table.insert(Actions, { name = name, category = category or 'orders', text = text, run = f }) end

local labels = {
    shield = 'shield', weapon = 'weapon', jamming = 'jamming', intel = 'intel', production = 'production',
    stealth = 'stealth', generic = 'generic', special = 'special', cloak = 'cloak',
}
for _, name in { 'shield', 'weapon', 'jamming', 'intel', 'production', 'stealth', 'generic', 'special', 'cloak' } do
    local n = name
    Call('reforged_toggle_' .. n, 'Switch the ' .. labels[n] .. ' ability on / off (every selected unit that has it)',
        function() FlipNamed({ n }) end)
end
Call('reforged_toggle_all_abilities', 'Switch every ability of the selection on / off',
    function() Flip({ 0, 1, 2, 3, 4, 5, 6, 7, 8 }) end)
Call('reforged_toggle_intel_shield', 'Switch intel and shield on / off together', function() FlipNamed({ 'intel', 'shield' }) end)
Call('reforged_toggle_counter_intel', 'Switch counter-intelligence (stealth, cloak, jamming) on / off together',
    function() FlipNamed({ 'stealth', 'cloak', 'jamming' }) end)
-- (the Shift twins do the same: a dive joins the units' orders either way, and a pause is not an order)
Call('reforged_dive_all', 'Dive all (every selected submarine)', function() DiveAll(true) end)
Call('shift_reforged_dive_all', 'Dive all, queued (every selected submarine)', function() DiveAll(true) end)
Call('reforged_surface_all', 'Surface all (every selected submarine)', function() DiveAll(false) end)
Call('shift_reforged_surface_all', 'Surface all, queued (every selected submarine)', function() DiveAll(false) end)
Call('reforged_pause_all', 'Pause all (every selected unit)', function() PauseAll(true) end)
Call('shift_reforged_pause_all', 'Pause all, queued (every selected unit)', function() PauseAll(true) end)
Call('reforged_unpause_all', 'Unpause all (every selected unit)', function() PauseAll(false) end)
Call('reforged_discharge_shields', 'Discharge shields (every selected unit with a shield: down to zero, then it recharges)',
    DischargeShields)
Call('shift_reforged_discharge_shields', 'Discharge shields, queued (every selected unit with a shield)', DischargeShields)
Call('reforged_load_transports', 'Load the selected land units into the selected transports (added to their orders)',
    function() LoadTransports(false) end)
Call('shift_reforged_load_transports', 'Load the selected land units into the selected transports, queued',
    function() LoadTransports(false) end)
Call('reforged_load_transports_now', 'Load the selected land units into the selected transports now (orders cleared first)',
    function() LoadTransports(true) end)
Call('shift_reforged_load_transports_now', 'Load the selected land units into the selected transports now, queued',
    function() LoadTransports(true) end)
Call('reforged_cycle_unit_types', 'Narrow the selection to one kind of unit, each press the next (land, naval, air)', CycleUnitTypes, 'selection')
Call('reforged_quick_template', 'Quick template (buildings selected: save them; builders selected: place it)', Quick)
Call('reforged_teleport','Teleport (order mode, units with the teleport upgrade)', Teleport)
Call('reforged_hard_move', 'Hard move on / off (right clicks are plain moves, whatever is under the cursor)', ToggleHardMove)

local byName = {}
for i, a in Actions do
    a.order = i
    byName[a.name] = a
end

-- A key action of ours pressed (our keyactions.lua hook makes each one call this)
function Run(name)
    if Vanilla() then return end
    local a = byName[name]
    if not a then return end
    local ok, why = pcall(a.run)
    if not ok then WARN("Reforged unit keys: " .. name .. ": " .. tostring(why)) end
end
