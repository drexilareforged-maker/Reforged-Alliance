-- Reforged's engineer keys (ours, 2026-12-11; task Q3-sim area "Orders", from the plain-words descriptions in the
-- clean-room notes sim.md F-sim-105 and F-sim-106 and keys.md). No key at first: the player picks one in Key Bindings.
--   - Best engineer leads (key actions 'reforged_engineers_lead' and its Shift twin 'reforged_engineers_lead_queued'):
--     from the selection the leading group is picked, the first of:
--       1. tech 3 engineers and support commanders, 2. tech 2 engineers (in both, field engineers and commanders left
--       out), 3. field engineers (commanders left out), 4. tech 1 engineers;
--     of that group only the units of its most numerous faction stay (a tie: UEF, Aeon, Cybran, Seraphim, then other
--     factions as met). The first of them leads: every other selected unit but commanders assists it (the simulation's
--     ReforgedLeadAssist; the plain key clears their orders first, the Shift twin adds the assist behind them), and the
--     selection becomes the leading group. No engineer selected: nothing.
--   - Stop engineer pathing (key action 'reforged_stop_pathing'): the simulation's ReforgedStopPathing for the
--     selection: engineers and commanders not on patrol or attack-move stop their walk, and their assisters look
--     again. The player is told how many stopped (or why none).
-- The simulation's halves are in the Reforged hook of /lua/SimCallbacks.lua (package "orders"). A Vanilla game has
-- none of this (mode.lua).

local function Vanilla()
    return import('/moho64ui/reforged/mode.lua').Vanilla()
end

-- (for the tests) what the last press did: { leader = entity id, group = n, units = n } or a reason it did nothing
Last = nil

local FactionOrder = { UEF = 1, Aeon = 2, Cybran = 3, Seraphim = 4 }

local function Is(cat, u) return EntityCategoryContains(cat, u) end

-- the tier of an engineer for leading: 1 best .. 4, nil for others (commanders never lead)
local function Tier(u)
    if Is(categories.COMMAND, u) then return nil end
    local field = Is(categories.FIELDENGINEER, u)
    if not field and (Is(categories.SUBCOMMANDER, u) or Is(categories.ENGINEER * categories.TECH3, u)) then return 1 end
    if not field and Is(categories.ENGINEER * categories.TECH2, u) then return 2 end
    if field then return 3 end
    if Is(categories.ENGINEER * categories.TECH1, u) then return 4 end
    return nil
end

local function FactionOf(u)
    local bp = u:GetBlueprint()
    return (bp and bp.General and bp.General.FactionName) or '?'
end

-- the leading group of `units` (in their order), or nil
function LeadingGroup(units)
    local best, byTier = nil, {}
    for _, u in units or {} do
        local t = Tier(u)
        if t then
            byTier[t] = byTier[t] or {}
            table.insert(byTier[t], u)
            if not best or t < best then best = t end
        end
    end
    if not best then return nil end
    local count, seen, order = {}, {}, {}
    for _, u in byTier[best] do
        local f = FactionOf(u)
        count[f] = (count[f] or 0) + 1
        if not seen[f] then
            seen[f] = true
            table.insert(order, f)
        end
    end
    -- (other factions rank after the four, in the order they were met)
    local pick, pickRank
    for i, f in order do
        local r = FactionOrder[f] or (10 + i)
        if not pick or count[f] > count[pick] or (count[f] == count[pick] and r < pickRank) then
            pick, pickRank = f, r
        end
    end
    local group = {}
    for _, u in byTier[best] do
        if FactionOf(u) == pick then table.insert(group, u) end
    end
    return group
end

function Lead(queued)
    if Vanilla() then
        Last = 'vanilla'
        return
    end
    local selection = GetSelectedUnits()
    if not selection or not selection[1] then
        Last = 'nothing selected'
        return
    end
    local group = LeadingGroup(selection)
    if not group or not group[1] then
        Last = 'no engineer'
        return
    end
    local leader = group[1]
    SimCallback({ Func = 'ReforgedLeadAssist', Args = { Leader = leader:GetEntityId(), Clear = not queued } }, true)
    Last = { leader = leader:GetEntityId(), group = table.getn(group), units = table.getn(selection) }
    SelectUnits(group)
end

function StopPathing()
    if Vanilla() then
        Last = 'vanilla'
        return
    end
    local selection = GetSelectedUnits()
    if not selection or not selection[1] then
        print("Unable to interrupt path finding")
        Last = 'nothing selected'
        return
    end
    SimCallback({ Func = 'ReforgedStopPathing', Args = {} }, true)
    Last = { units = table.getn(selection) }
end
