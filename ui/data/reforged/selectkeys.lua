-- [Q3-ui2] (2026-12-11) Reforged's selection keys (ui.md F-ui-023 to F-ui-028; keys.md 5c and 6b). Our own, from the
-- clean-room notes and the original game's scripts only. The key actions are made from `Actions` below by our
-- keyactions.lua hook, under "Selection"; none is on a key at first except where a preset puts one (hotkeys.lua:
-- Alt-Period the nearest idle tech 1 engineer, Ctrl-Q the fighters). A Vanilla game has none of them and keeps the
-- game's own commander keys.
--   Commander (F-ui-025): Go to commander (Comma) and Select commander (Alt-Comma) take every commander of the
--     player's, and one inside a transport by its transport; two more select, or add to the selection, and move the
--     camera only at a second press within a second.
--   Idle builders (F-ui-026): the idle tech 1 engineer nearest the mouse; the idle engineer nearest it that is not a
--     commander; idle engineers one by one into the selection (the nearest not taken yet; a selection holding
--     anything else starts afresh); the idle factories one after the other (tech 3 first, then 2, then 1; land, air,
--     then naval), from the first again when something else was selected between; the next land, air or naval
--     factory, idle or not (the camera stays); idle air scouts, all or the nearest; idle engineers on the screen.
--   Roles (F-ui-027): the player's units of a role across the map (or on the screen where the name says so), and
--     every unit of the first selected one's kind with the same upgrades.
--   Extractors and consumers (F-ui-028): all extractors, those upgrading, idle ones on the screen, the nearest idle
--     one of the lowest tech on the screen; engineers, or units (factories, silos, units that repair), that ask for
--     mass or energy now, across the map or on the screen.
--   Splits (F-ui-024): the selection in parts, the first part selected; "next part" the next, then the whole again.
--     By the line from the mouse through the selection's middle, across it, the long or short axis of its spread,
--     layer, tech, engineer tech; or groups of 1, 2, 4, 8 or 16 of those not taken yet nearest the mouse at each
--     press. A selection changed by hand ends a split.
-- With nothing found nothing happens: the selection stays.

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and v
end

local function Alive(u) return u and not u:IsDead() end

-- for the tests: what the last key did ({ key, found = how many it selected })
Last = {}

local function Has(u, names)
    for _, n in names do
        if u:IsInCategory(n) then return true end
    end
    return false
end

local function Selected() return GetSelectedUnits() or {} end

local function Same(a, b)
    if table.getn(a) ~= table.getn(b) then return false end
    local ids = {}
    for _, u in a do ids[u:GetEntityId()] = true end
    for _, u in b do
        if not ids[u:GetEntityId()] then return false end
    end
    return true
end

local function Mouse()
    local p = GetMouseWorldPos()
    return p and { p[1], p[2], p[3] } or { 0, 0, 0 }
end

local function Distance2(u, p)
    local q = u:GetPosition()
    local dx, dz = q[1] - p[1], q[3] - p[3]
    return dx * dx + dz * dz
end

local function NearestOf(list, p)
    local best, bestD = nil, nil
    for _, u in list do
        local d = Distance2(u, p)
        if not bestD or d < bestD then best, bestD = u, d end
    end
    return best
end

-- The player's units of a category expression (the game's UISelectionByCategory: a comma is "or", a space "and"),
-- kept by `keep` (or all): they become the selection, or with none the selection stays as it was. Returns them.
local function SelectBy(expr, keep, inView, idle, nearest)
    local before = Selected()
    UISelectionByCategory(expr, false, inView and true or false, nearest and true or false, idle and true or false)
    local found = Selected()
    local out = {}
    for _, u in found do
        if Alive(u) and (not keep or keep(u)) then table.insert(out, u) end
    end
    if not out[1] then
        if found[1] or before[1] then SelectUnits(before[1] and before or nil) end
        return out
    end
    if table.getn(out) ~= table.getn(found) then SelectUnits(out) end
    return out
end

-- ---- commander (F-ui-025) ----------------------------------------------------------------------------------------

local function Commanders()
    local list = {}
    for _, u in GetArmyAvatars() or {} do
        if Alive(u) then table.insert(list, u) end
    end
    return list
end

-- the camera to the selection (one unit: the game's zoom to a unit; several: to all of them)
local function Show()
    local sel = Selected()
    if table.getn(sel) == 1 then UISelectAndZoomTo(sel[1]) elseif sel[1] then UIZoomTo(sel) end
end

-- every commander (one in a transport: its transport, SelectUnits takes the transport for it); `add`: to the selection
local function TakeCommanders(add)
    local cdrs = Commanders()
    if not cdrs[1] then return false end
    if add then
        local sel = Selected()
        for _, u in cdrs do table.insert(sel, u) end
        SelectUnits(sel)
    else
        SelectUnits(cdrs)
    end
    Last = { key = 'commander', found = table.getn(Selected()) }
    return true
end

function GotoCommander()
    if Vanilla() then return ConExecute('UI_SelectByCategory +nearest +goto COMMAND') end
    if TakeCommanders(false) then Show() end
end

function SelectCommander()
    if Vanilla() then return ConExecute('UI_SelectByCategory +nearest COMMAND') end
    TakeCommanders(false)
end

local tap = { key = nil, at = -100 }
-- select (or add) the commanders; the camera only at a second press within a second
function CommanderTap(add)
    if Vanilla() then return end
    local key = add and 'add' or 'select'
    local now = GetSystemTimeSeconds()
    local again = tap.key == key and now - tap.at <= 1
    tap.key, tap.at = key, now
    if TakeCommanders(add) and again then
        tap.key = nil
        Show()
        Last.camera = true
    end
end

-- ---- idle builders (F-ui-026) ------------------------------------------------------------------------------------

local function IdleEngineers(keep)
    local out = {}
    for _, u in GetIdleEngineers() or {} do
        if Alive(u) and not u:IsInCategory('POD') and (not keep or keep(u)) then table.insert(out, u) end
    end
    return out
end

local function Pick(list, key)
    local best = NearestOf(list, Mouse())
    if best then SelectUnits({ best }) end
    Last = { key = key, found = best and 1 or 0, unit = best }
    return best
end

function SelectIdleT1Engineer()
    Pick(IdleEngineers(function(u) return u:IsInCategory('TECH1') and not Has(u, { 'COMMAND', 'SUBCOMMANDER' }) end), 'idle t1 engineer')
end

function SelectIdleEngineer()
    Pick(IdleEngineers(function(u) return not u:IsInCategory('COMMAND') end), 'idle engineer')
end

function AddIdleEngineer()
    local idle = IdleEngineers(function(u) return not u:IsInCategory('COMMAND') end)
    local isIdle = {}
    for _, u in idle do isIdle[u:GetEntityId()] = true end
    local sel = Selected()
    for _, u in sel do
        if not isIdle[u:GetEntityId()] then
            sel = {}
            break
        end
    end
    local taken = {}
    for _, u in sel do taken[u:GetEntityId()] = true end
    local rest = {}
    for _, u in idle do
        if not taken[u:GetEntityId()] then table.insert(rest, u) end
    end
    local best = NearestOf(rest, Mouse())
    if not best then
        Last = { key = 'add idle engineer', found = 0 }
        return
    end
    table.insert(sel, best)
    SelectUnits(sel)
    Last = { key = 'add idle engineer', found = table.getn(sel), unit = best }
end

-- (a factory's place in the cycle: tech 3 first, then 2, then 1; land, air, then naval)
local function FactoryRank(u)
    local tech = u:IsInCategory('TECH3') and 0 or u:IsInCategory('TECH2') and 1 or 2
    local layer = u:IsInCategory('LAND') and 0 or u:IsInCategory('AIR') and 1 or 2
    return tech * 3 + layer
end

local cycle = { list = nil, i = 0, picked = nil }
function CycleIdleFactories()
    local sel = Selected()
    if not (cycle.picked and table.getn(sel) == 1 and sel[1] == cycle.picked) then
        local list = {}
        for _, u in GetIdleFactories() or {} do
            if Alive(u) and u:IsInCategory('STRUCTURE') then table.insert(list, u) end
        end
        table.sort(list, function(a, b)
            local ra, rb = FactoryRank(a), FactoryRank(b)
            if ra ~= rb then return ra < rb end
            return tonumber(a:GetEntityId()) < tonumber(b:GetEntityId())
        end)
        cycle.list, cycle.i = list, 0
    end
    local n = table.getn(cycle.list or {})
    for step = 1, n do
        cycle.i = math.mod(cycle.i, n) + 1
        local u = cycle.list[cycle.i]
        if Alive(u) and u:IsIdle() then
            SelectUnits({ u })
            cycle.picked = u
            Last = { key = 'idle factory', found = 1, unit = u }
            return
        end
    end
    Last = { key = 'idle factory', found = 0 }
end

local nextFactory = {}
-- the next factory of a layer (idle or not) after the one selected now, by entity id; the camera stays
function NextFactory(layer)
    local sel = Selected()
    local current = (table.getn(sel) == 1 and sel[1]:IsInCategory('FACTORY')) and tonumber(sel[1]:GetEntityId()) or nil
    local all = SelectBy('STRUCTURE FACTORY ' .. layer)
    if not all[1] then
        Last = { key = 'next factory', found = 0 }
        return
    end
    table.sort(all, function(a, b) return tonumber(a:GetEntityId()) < tonumber(b:GetEntityId()) end)
    local pick = all[1]
    local from = current or nextFactory[layer]
    if from then
        for _, u in all do
            if tonumber(u:GetEntityId()) > from then
                pick = u
                break
            end
        end
    end
    SelectUnits({ pick })
    nextFactory[layer] = tonumber(pick:GetEntityId())
    Last = { key = 'next factory', found = 1, unit = pick }
end

-- ---- roles, extractors and consumers (F-ui-027, F-ui-028) --------------------------------------------------------

local function Not(names) return function(u) return not Has(u, names) end end

-- the selected units' kind and upgrades: every unit of the first one's kind with the same set of upgrades
function SameUpgrades()
    local first = Selected()[1]
    if not first then return end
    local EC = import('/lua/enhancementcommon.lua')
    local function Set(u)
        local list = {}
        for _, e in EC.GetEnhancements(u:GetEntityId()) or {} do table.insert(list, tostring(e)) end
        table.sort(list)
        return table.concat(list, ',')
    end
    local want = Set(first)
    local found = SelectBy(first:GetBlueprint().BlueprintId, function(u) return Set(u) == want end)
    Last = { key = 'same upgrades', found = table.getn(found) }
end

-- whether a unit asks for mass or energy now
local function Asking(u)
    local ok, e = pcall(function() return u:GetEconData() end)
    return ok and e and ((e.massRequested or 0) > 0 or (e.energyRequested or 0) > 0) or false
end

-- an extractor upgrading (building its next tier)
local function Upgrading(u)
    local f = nil
    pcall(function() f = u:GetFocus() end)
    return Alive(f)
end

function LowestIdleExtractor()
    local before = Selected()
    for _, tech in { 'TECH1', 'TECH2', 'TECH3' } do
        UISelectionByCategory('STRUCTURE MASSEXTRACTION ' .. tech, false, true, true, true)
        if Selected()[1] then
            Last = { key = 'lowest idle extractor', found = 1, unit = Selected()[1] }
            return
        end
    end
    SelectUnits(before[1] and before or nil)
    Last = { key = 'lowest idle extractor', found = 0 }
end

-- the key actions: name, what Key Bindings says, what it does
Actions = {}
local function Role(name, text, expr, keep, inView, idle, nearest)
    table.insert(Actions, { name = name, text = text, run = function()
        local found = SelectBy(expr, keep, inView, idle, nearest)
        Last = { key = name, found = table.getn(found) }
    end })
end
local function Call(name, text, f) table.insert(Actions, { name = name, text = text, run = f }) end

Call('reforged_select_commander_tap', 'Select your commanders (a second press within a second: the camera to them)', function() CommanderTap(false) end)
Call('reforged_add_commander_tap', 'Add your commanders to the selection (a second press within a second: the camera to them)', function() CommanderTap(true) end)
Call('reforged_select_idle_t1_engineer', 'Select the idle tech 1 engineer nearest the mouse', SelectIdleT1Engineer)
Call('reforged_select_idle_engineer', 'Select the idle engineer nearest the mouse, not a commander', SelectIdleEngineer)
Call('reforged_add_idle_engineer', 'Add the next idle engineer nearest the mouse to the selection', AddIdleEngineer)
Call('reforged_cycle_idle_factories', 'Select the idle factories one after the other (tech 3 first)', CycleIdleFactories)
Call('reforged_next_land_factory', 'Select the next land factory', function() NextFactory('LAND') end)
Call('reforged_next_air_factory', 'Select the next air factory', function() NextFactory('AIR') end)
Call('reforged_next_naval_factory', 'Select the next naval factory', function() NextFactory('NAVAL') end)
Role('reforged_select_idle_air_scouts', 'Select the idle air scouts', 'AIR SCOUT MOBILE', nil, false, true)
Role('reforged_select_idle_air_scout', 'Select the idle air scout nearest the mouse', 'AIR SCOUT MOBILE', nil, false, true, true)
Role('reforged_select_idle_engineers_onscreen', 'Select the idle engineers on the screen', 'ENGINEER', Not({ 'COMMAND', 'POD' }), true, true)
Role('reforged_select_fighters', 'Select all fighters', 'AIR MOBILE ANTIAIR', Not({ 'BOMBER', 'GROUNDATTACK', 'EXPERIMENTAL', 'TRANSPORTATION', 'ANTINAVY', 'POD' }))
Role('reforged_select_air_no_transports', 'Select all air units but transports', 'AIR MOBILE', Not({ 'TRANSPORTATION', 'POD' }))
Role('reforged_select_air_transports', 'Select all air transports', 'AIR MOBILE TRANSPORTATION')
Role('reforged_select_bombers', 'Select all bombers (torpedo bombers too)', 'AIR MOBILE BOMBER,AIR MOBILE ANTINAVY', Not({ 'EXPERIMENTAL' }))
Role('reforged_select_normal_bombers', 'Select all bombers but torpedo bombers', 'AIR MOBILE BOMBER', Not({ 'ANTINAVY', 'EXPERIMENTAL' }))
Role('reforged_select_torpedo_bombers', 'Select all torpedo bombers', 'AIR MOBILE ANTINAVY', Not({ 'EXPERIMENTAL' }))
Role('reforged_select_gunships', 'Select all gunships', 'AIR MOBILE GROUNDATTACK', Not({ 'EXPERIMENTAL' }))
Role('reforged_select_air_experimentals', 'Select all air experimentals', 'AIR MOBILE EXPERIMENTAL')
Role('reforged_select_land_directfire', 'Select all direct-fire land units', 'LAND MOBILE DIRECTFIRE', Not({ 'ENGINEER', 'COMMAND', 'EXPERIMENTAL' }))
Role('reforged_select_land_indirectfire', 'Select all indirect-fire land units', 'LAND MOBILE INDIRECTFIRE', Not({ 'ENGINEER', 'COMMAND', 'EXPERIMENTAL' }))
Role('reforged_select_land_experimentals', 'Select all land experimentals', 'LAND MOBILE EXPERIMENTAL')
Role('reforged_select_subs_antinavy', 'Select all attack submarines', 'NAVAL MOBILE SUBMERSIBLE ANTINAVY', Not({ 'NUKE', 'EXPERIMENTAL' }))
Role('reforged_select_battleships', 'Select all battleships', 'NAVAL MOBILE BATTLESHIP')
Role('reforged_select_naval_no_sonar', 'Select all naval units but mobile sonars', 'NAVAL MOBILE', Not({ 'MOBILESONAR' }))
Role('reforged_select_t1_engineers', 'Select all tech 1 engineers', 'ENGINEER TECH1', Not({ 'POD', 'COMMAND', 'SUBCOMMANDER' }))
Role('reforged_select_drones', 'Select all engineering drones', 'POD')
Role('reforged_select_engineer_stations', 'Select all engineering stations', 'ENGINEERSTATION')
Role('reforged_select_mobile_factory', 'Select the mobile factory nearest the mouse', 'MOBILE FACTORY', nil, false, false, true)
Role('reforged_select_mobile_factories_onscreen', 'Select the mobile factories on the screen', 'MOBILE FACTORY', nil, true)
Role('reforged_select_land_factories', 'Select all land factories', 'STRUCTURE FACTORY LAND')
Role('reforged_select_air_factories', 'Select all air factories', 'STRUCTURE FACTORY AIR')
Role('reforged_select_naval_factories', 'Select all naval factories', 'STRUCTURE FACTORY NAVAL')
Role('reforged_select_tmls', 'Select all tactical missile launchers', 'STRUCTURE TACTICALMISSILEPLATFORM')
Role('reforged_select_radars', 'Select all radars', 'STRUCTURE RADAR,STRUCTURE OMNI')
Role('reforged_select_air_onscreen', 'Select the air units on the screen', 'AIR MOBILE', Not({ 'POD' }), true)
Role('reforged_select_land_onscreen', 'Select the land units on the screen (not engineers)', 'LAND MOBILE', Not({ 'ENGINEER', 'COMMAND' }), true)
Role('reforged_select_naval_onscreen', 'Select the naval units on the screen', 'NAVAL MOBILE', nil, true)
Call('reforged_select_same_upgrades', 'Select every unit of the selected kind with the same upgrades', SameUpgrades)
Role('reforged_select_extractors', 'Select all mass extractors', 'STRUCTURE MASSEXTRACTION')
Role('reforged_select_extractors_upgrading', 'Select the mass extractors that are upgrading', 'STRUCTURE MASSEXTRACTION', Upgrading)
Role('reforged_select_extractors_idle_onscreen', 'Select the idle mass extractors on the screen', 'STRUCTURE MASSEXTRACTION', nil, true, true)
Call('reforged_select_extractor_lowest', 'Select the idle mass extractor of the lowest tech nearest the mouse, on the screen', LowestIdleExtractor)
Role('reforged_select_engineers_asking', 'Select the engineers that want mass or energy now', 'ENGINEER', Asking)
Role('reforged_select_engineers_asking_onscreen', 'Select the engineers on the screen that want mass or energy now', 'ENGINEER', Asking, true)
Role('reforged_select_units_asking', 'Select the factories, silos and repairing units that want mass or energy now', 'FACTORY,SILO,REPAIR,ENGINEER,MASSEXTRACTION', Asking)
Role('reforged_select_units_asking_onscreen', 'Select the factories, silos and repairing units on the screen that want mass or energy now', 'FACTORY,SILO,REPAIR,ENGINEER,MASSEXTRACTION', Asking, true)

-- ---- splits (F-ui-024) -------------------------------------------------------------------------------------------

local split = nil   -- { whole, parts, i, shown, peel = n (groups of n: the parts made at each press) }

local function Centre(units)
    local x, z = 0, 0
    for _, u in units do
        local p = u:GetPosition()
        x, z = x + p[1], z + p[3]
    end
    local n = math.max(table.getn(units), 1)
    return x / n, z / n
end

-- two parts by the sign of a projection (the units in a line along `d`: those before the middle, then the rest)
local function Halves(units, dx, dz, bySign)
    local cx, cz = Centre(units)
    local list = {}
    for _, u in units do
        local p = u:GetPosition()
        table.insert(list, { u = u, s = (p[1] - cx) * dx + (p[3] - cz) * dz })
    end
    local a, b = {}, {}
    if bySign then
        for _, e in list do table.insert(e.s < 0 and a or b, e.u) end
    else
        table.sort(list, function(x, y) return x.s < y.s end)
        local half = math.ceil(table.getn(list) / 2)
        for i, e in list do table.insert(i <= half and a or b, e.u) end
    end
    return { a, b }
end

-- the main direction of the units' spread (the long axis), as a unit vector
local function LongAxis(units)
    local cx, cz = Centre(units)
    local sxx, szz, sxz = 0, 0, 0
    for _, u in units do
        local p = u:GetPosition()
        local x, z = p[1] - cx, p[3] - cz
        sxx, szz, sxz = sxx + x * x, szz + z * z, sxz + x * z
    end
    local angle = 0.5 * math.atan2(2 * sxz, sxx - szz)
    return math.cos(angle), math.sin(angle)
end

local function ByCategories(units, lists)
    local parts = {}
    for _, names in lists do
        local part = {}
        for _, u in units do
            if Has(u, names) then table.insert(part, u) end
        end
        table.insert(parts, part)
    end
    return parts
end

local function PartsOf(kind, units)
    if kind == 'cursor' or kind == 'across' then
        local m = Mouse()
        local cx, cz = Centre(units)
        local dx, dz = cx - m[1], cz - m[3]
        local len = math.sqrt(dx * dx + dz * dz)
        if len < 0.001 then dx, dz, len = 1, 0, 1 end
        dx, dz = dx / len, dz / len
        -- (the cursor line: the sides of the line from the mouse through the middle; across: before and after the
        -- middle along it)
        if kind == 'cursor' then return Halves(units, -dz, dx, true) end
        return Halves(units, dx, dz, true)
    elseif kind == 'long' or kind == 'short' then
        local ax, az = LongAxis(units)
        if kind == 'short' then ax, az = -az, ax end
        return Halves(units, ax, az, false)
    elseif kind == 'layer' then
        return ByCategories(units, { { 'LAND' }, { 'NAVAL' }, { 'AIR' } })
    elseif kind == 'tech' then
        local parts = ByCategories(units, { { 'EXPERIMENTAL' }, { 'SUBCOMMANDER' }, { 'TECH3' }, { 'TECH2' }, { 'TECH1' } })
        -- (a unit in two of them, a tech 3 experimental's like: only the first)
        local seen = {}
        for _, part in parts do
            for i = table.getn(part), 1, -1 do
                local id = part[i]:GetEntityId()
                if seen[id] then table.remove(part, i) else seen[id] = true end
            end
        end
        return parts
    elseif kind == 'engineer' then
        local engineers = {}
        for _, u in units do
            if u:IsInCategory('ENGINEER') and not u:IsInCategory('COMMAND') then table.insert(engineers, u) end
        end
        return ByCategories(engineers, { { 'SUBCOMMANDER' }, { 'TECH3' }, { 'TECH2' }, { 'TECH1' } })
    end
    return {}
end

local function ShowPart()
    while split.i <= table.getn(split.parts) and not split.parts[split.i][1] do split.i = split.i + 1 end
    if split.i > table.getn(split.parts) then
        -- (past the last part: the whole again, and the split is over)
        local whole = ValidateUnitsList(split.whole)
        split = nil
        if whole[1] then SelectUnits(whole) end
        Last = { key = 'split', found = table.getn(whole), whole = true }
        return
    end
    local part = ValidateUnitsList(split.parts[split.i])
    SelectUnits(part)
    split.shown = Selected()
    Last = { key = 'split', found = table.getn(part), part = split.i }
end

-- a split going on still: the selection is the part it showed
local function Going()
    return split and split.shown and Same(Selected(), split.shown)
end

-- groups of n: the n of those not taken yet nearest the mouse now
local function Peel()
    local m = Mouse()
    local rest = ValidateUnitsList(split.rest)
    if not rest[1] then
        split.parts, split.i = {}, 1
        return ShowPart()
    end
    table.sort(rest, function(a, b) return Distance2(a, m) < Distance2(b, m) end)
    local part, left = {}, {}
    for i, u in rest do table.insert(i <= split.peel and part or left, u) end
    split.rest = left
    SelectUnits(part)
    split.shown = Selected()
    Last = { key = 'split', found = table.getn(part) }
end

function Split(kind)
    local units = Selected()
    if not units[1] then return end
    if type(kind) == 'number' then
        if not (Going() and split.peel == kind) then split = { whole = units, rest = units, peel = kind } end
        return Peel()
    end
    split = { whole = units, parts = PartsOf(kind, units), i = 1 }
    ShowPart()
end

function SplitNext()
    if not Going() then
        split = nil
        return
    end
    if split.peel then return Peel() end
    split.i = split.i + 1
    ShowPart()
end

for _, s in {
    { 'cursor', 'the line from the mouse through its middle' }, { 'across', 'across the line from the mouse' },
    { 'long', 'its long axis' }, { 'short', 'its short axis' }, { 'layer', 'land, naval, air' },
    { 'tech', 'experimentals, support commanders, tech 3, 2, 1' }, { 'engineer', 'engineers by tech' },
} do
    local kind = s[1]
    Call('reforged_split_' .. kind, 'Split the selection: ' .. s[2] .. ' (the first part selected)', function() Split(kind) end)
end
for _, n in { 1, 2, 4, 8, 16 } do
    local count = n
    Call('reforged_split_' .. n, 'Split the selection: the ' .. n .. ' nearest the mouse, at each press', function() Split(count) end)
end
Call('reforged_split_next', 'Split the selection: the next part (after the last, the whole selection)', SplitNext)

-- ---- control groups (F-ui-023: /lua/ui/game/selection.lua, our hook) ----------------------------------------------

for n = 0, 9 do
    local name = tostring(n)
    Call('reforged_group_add_' .. name, 'Add the selection to group ' .. name .. ' (the selection stays)',
        function() import('/lua/ui/game/selection.lua').ReforgedAddToGroup(name) end)
    Call('reforged_group_merge_' .. name, 'Merge the selection into group ' .. name .. ' and select the group',
        function() import('/lua/ui/game/selection.lua').ReforgedMergeGroup(name) end)
end
Call('reforged_group_undo', 'Undo the last group recall (the selection before it)', function() import('/lua/ui/game/selection.lua').ReforgedUndoRecall() end)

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
    if not ok then WARN("Reforged selection keys: " .. name .. ": " .. tostring(why)) end
end
