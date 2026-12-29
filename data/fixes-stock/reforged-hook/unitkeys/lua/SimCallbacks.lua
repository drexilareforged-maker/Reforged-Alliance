-- [Q3-ui2] (2026-12-11, builder keybind) Reforged's order keys that need the simulation (ours, built from the clean-room
-- notes ui.md F-ui-029, F-ui-033, F-ui-035 and sim.md F-sim-234, F-sim-239 only). A Reforged hook (package "unitkeys":
-- joined to the end of the game's own /lua/SimCallbacks.lua in a Reforged game only; a Vanilla game never reads it). Each
-- takes the sender's selected units (every one checked on its own: a living unit of an army the sender may command) and
-- changes nothing else; only the order's data and the simulation's state decide, so every player's game and every
-- replay does the same.
--
-- ReforgedHardMove { Location = {x, y, z}, Clear = bool }: hard move's right click (the interface's hard move switch).
--   Every mobile unit among the selection is given a plain move there, after its other orders unless Clear. Structures
--   are left out.
-- ReforgedDischargeShields {}: every selected unit that has a shield turns it on when it is off, then the shield takes
--   all its health at once from a damage type of our own that no armour changes (no attacker, no spill), so it falls and
--   recharges as a shield does that was shot down. The sender is told how many. Once per sender per 5 beats.
-- ReforgedLoadTransports { Clear = bool }: the selected land cargo (units with a tech level, not aircraft, ships or
--   transports) are fitted into the selected transports. A transport has small, medium and large seats; a unit of
--   transport class 1 needs a small one, class 2 a medium one or two small, class 3 and up a large one, two medium or
--   four small. The cargo nearest the transports' middle first; the transports with most small seats first; each takes
--   tech 3 units first, then tech 2, then tech 1, and no more of a tier once its seats run out. Each tier gets a load
--   order to that transport; when tiers share a transport, the smaller ones are first sent to points of a circle round
--   their middle, so they do not block the large ones. With Clear the orders of both are cleared first. The sender is
--   told how many units go into how many transports.
--   (bugs2, 2026-12-12: the seat counts are the blueprint's Transport.ReforgedSmallSeats / ReforgedMediumSeats /
--   ReforgedLargeSeats when it has them: the fixes rules give them to the ten carriers.)
do
    local function Number(v) return type(v) == 'number' and v == v and v > -1e6 and v < 1e6 end

    local function Alive(u)
        return type(u) == 'table' and u.BeenDestroyed and not u:BeenDestroyed() and not u.Dead
    end

    local function Owned(units)
        local out = {}
        for _, u in (type(units) == 'table' and units or {}) do
            if Alive(u) and IsUnit(u) and OkayToMessWithArmy(u:GetArmy()) then
                table.insert(out, u)
            end
        end
        return out
    end

    local function Tell(army, text)
        if army and GetFocusArmy() == army then print(text) end
    end

    local function Cat(name) return rawget(categories, name) end

    -- hard move ------------------------------------------------------------------------------------------------------
    local function HardMove(data, units)
        if type(data) ~= 'table' or type(data.Location) ~= 'table' then return end
        local p = data.Location
        if not (Number(p[1]) and Number(p[2]) and Number(p[3])) then return end
        local movers = {}
        for _, u in Owned(units) do
            if EntityCategoryContains(categories.MOBILE, u) then table.insert(movers, u) end
        end
        if not movers[1] then return end
        if data.Clear then IssueClearCommands(movers) end
        IssueMove(movers, { p[1], p[2], p[3] })
    end

    -- discharge shields ----------------------------------------------------------------------------------------------
    local lastDischarge = {}

    local function Discharge(data, units)
        local sender = GetCurrentCommandSource()
        local now = GetGameTick()
        if sender and lastDischarge[sender] and now - lastDischarge[sender] < 5 then
            Tell(sender, "Unable to discharge")
            return
        end
        local count = 0
        for _, u in Owned(units) do
            local shield = u.MyShield
            if shield and not shield.Dead and shield.GetHealth then
                if not u:ShieldIsOn() then
                    pcall(function() u:EnableShield() end)
                end
                local tries = 0
                -- (a type no armour row names counts 1.0; the loop is only for a handicap that makes it less)
                while shield:GetHealth() > 0 and tries < 4 do
                    local h = shield:GetHealth()
                    shield:OnDamage(nil, h, nil, 'ReforgedDischarge')
                    tries = tries + 1
                end
                pcall(function()
                    CreateLightParticle(u, -1, u:GetArmy(), 4, 12, 'glow_03', 'ramp_blue_16')
                end)
                count = count + 1
            end
        end
        if sender then lastDischarge[sender] = now end
        if count > 0 then Tell(sender, "Discharged " .. count .. " shield(s)") end
    end

    -- load into transports -------------------------------------------------------------------------------------------
    -- the small seats of the transports (their blueprint's own count when it has one, else this table's)
    local SmallSeats = {
        uaa0107 = 6, uea0107 = 6, ura0107 = 6, xsa0107 = 8,
        uaa0104 = 12, uea0104 = 14, ura0104 = 10, xsa0104 = 16,
        xea0306 = 28, uea0203 = 1, urs0202 = 1,
    }

    local function SeatsOf(t)
        local bp = t:GetBlueprint()
        local tr = bp and bp.Transport or {}
        local small = tr.ReforgedSmallSeats or SmallSeats[string.lower(bp.BlueprintId or '')]
        if not small or small < 1 then return nil end
        local c2 = tr.Class2AttachSize or 2
        local c3 = tr.Class3AttachSize or 4
        -- (the medium and large counts the blueprint gives, rules/63-fixes.lua; else derived from the small count)
        local m, l = tr.ReforgedMediumSeats, tr.ReforgedLargeSeats
        if type(m) ~= 'number' or m < 0 then m = math.floor(small / c2) end
        if type(l) ~= 'number' or l < 0 then l = math.floor(small / c3) end
        return { s = small, m = m, l = l }
    end

    local function ClassOf(u)
        local bp = u:GetBlueprint()
        return bp and bp.Transport and bp.Transport.TransportClass or 1
    end

    -- the unit takes its seat(s) of the transport's `seats` when it fits; true when it does
    local function Seat(seats, class)
        if class >= 3 then
            if seats.l > 0 then
                seats.l = seats.l - 1
                seats.m = math.max(0, seats.m - 2)
                seats.s = math.max(0, seats.s - 4)
                return true
            elseif seats.m >= 2 then
                seats.m = seats.m - 2
                seats.s = math.max(0, seats.s - 4)
                seats.l = math.min(seats.l, math.floor(seats.m / 2))
                return true
            elseif seats.s >= 4 then
                seats.s = seats.s - 4
                seats.m = math.min(seats.m, math.floor(seats.s / 2))
                seats.l = math.min(seats.l, math.floor(seats.s / 4))
                return true
            end
        elseif class == 2 then
            if seats.m > 0 then
                seats.m = seats.m - 1
                seats.s = math.max(0, seats.s - 2)
                seats.l = math.min(seats.l, math.floor(seats.m / 2))
                return true
            elseif seats.s >= 2 then
                seats.s = seats.s - 2
                seats.m = math.min(seats.m, math.floor(seats.s / 2))
                seats.l = math.min(seats.l, math.floor(seats.s / 4))
                return true
            end
        else
            if seats.s >= 1 then
                seats.s = seats.s - 1
                seats.m = math.min(seats.m, math.floor(seats.s / 2))
                seats.l = math.min(seats.l, math.floor(seats.s / 4))
                return true
            end
        end
        return false
    end

    local function Middle(list)
        local x, z, n = 0, 0, 0
        for _, u in list do
            local p = u:GetPosition()
            x, z, n = x + p[1], z + p[3], n + 1
        end
        if n == 0 then return { 0, 0 } end
        return { x / n, z / n }
    end

    local function LoadTransports(data, units)
        local sender = GetCurrentCommandSource()
        local carrier, air = Cat('TRANSPORTATION'), Cat('AIR')
        local tiers = { Cat('TECH3'), Cat('TECH2'), Cat('TECH1') }
        if not (carrier and air and tiers[1] and tiers[2] and tiers[3]) then return end
        local transports, cargo = {}, {}
        for _, u in Owned(units) do
            if EntityCategoryContains(carrier, u) then
                local seats = SeatsOf(u)
                if seats then table.insert(transports, { unit = u, seats = seats, small = seats.s, groups = { {}, {}, {} } }) end
            elseif not EntityCategoryContains(air, u) and not EntityCategoryContains(categories.NAVAL, u) and EntityCategoryContains(categories.MOBILE, u) then
                for tier = 1, 3 do
                    if EntityCategoryContains(tiers[tier], u) then
                        table.insert(cargo, { unit = u, tier = tier })
                        break
                    end
                end
            end
        end
        if not transports[1] or not cargo[1] then
            Tell(sender, "Nothing to load")
            return
        end
        if data and data.Clear then
            local all = {}
            for _, t in transports do table.insert(all, t.unit) end
            for _, c in cargo do table.insert(all, c.unit) end
            IssueClearCommands(all)
        end
        -- (the nearest cargo first, the roomiest transports first; the ties broken by entity id, the same on every PC)
        local tu = {}
        for _, t in transports do table.insert(tu, t.unit) end
        local mid = Middle(tu)
        for _, c in cargo do
            local p = c.unit:GetPosition()
            c.d = (p[1] - mid[1]) * (p[1] - mid[1]) + (p[3] - mid[2]) * (p[3] - mid[2])
            c.id = tostring(c.unit:GetEntityId())
        end
        table.sort(cargo, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.id < b.id end)
        for _, t in transports do t.id = tostring(t.unit:GetEntityId()) end
        table.sort(transports, function(a, b) if a.small ~= b.small then return a.small > b.small end return a.id < b.id end)
        local seated, used = 0, 0
        for _, t in transports do
            local s = t.seats
            local took = false
            for tier = 1, 3 do
                for _, c in cargo do
                    if not c.taken and c.tier == tier then
                        local stop
                        if tier == 1 then stop = s.s <= 0 or s.m <= 0 or s.l <= 0
                        elseif tier == 2 then stop = s.s <= 0 or s.m <= 0
                        else stop = s.s <= 0 end
                        if stop then break end
                        if Seat(s, ClassOf(c.unit)) then
                            c.taken = true
                            table.insert(t.groups[tier], c.unit)
                            seated = seated + 1
                            took = true
                        end
                    end
                end
            end
            if took then used = used + 1 end
        end
        for _, t in transports do
            local mixed = 0
            for tier = 1, 3 do
                if t.groups[tier][1] then mixed = mixed + 1 end
            end
            for tier = 1, 3 do
                local g = t.groups[tier]
                if g[1] then
                    if mixed > 1 and tier > 1 then
                        -- (the smaller units step aside first: a circle round their own middle)
                        local m = Middle(g)
                        local n = table.getn(g)
                        local r = (tier == 2) and (n + 1) or (n + 5)
                        for i, u in g do
                            local a = (i - 1) / n * 2 * math.pi
                            local x, z = m[1] + r * math.cos(a), m[2] + r * math.sin(a)
                            IssueMove({ u }, { x, GetTerrainHeight(x, z), z })
                        end
                    end
                    IssueTransportLoad(g, t.unit)
                end
            end
        end
        if seated > 0 then
            Tell(sender, "Loading " .. seated .. " units into " .. used .. " transports")
        else
            Tell(sender, "Nothing fits")
        end
    end

    local DoCallbackBeforeUnitKeys = DoCallback
    function DoCallback(name, data, units)
        if name == 'ReforgedHardMove' then return HardMove(data, units) end
        if name == 'ReforgedDischargeShields' then return Discharge(data, units) end
        if name == 'ReforgedLoadTransports' then return LoadTransports(data, units) end
        return DoCallbackBeforeUnitKeys(name, data, units)
    end
end

-- ReforgedLaunch { Location = {x, y, z}, Kind = 'Tactical' | 'Nuke', Clear = bool }: the launch rule's click (the interface's
-- "Launch commands ignore units"): every selected launcher of the sender's of that kind is given a launch at the ground
-- point, after its other orders unless Clear. One whose silo is empty keeps the order until its missile is ready, as in
-- the original (2026-12-29, TODO 119's rest: it was left out and the click was lost without a word). Only the order's data
-- and the simulation's state decide, so every player's game and every replay does the same.
do
    local function Number(v) return type(v) == 'number' and v == v and v > -1e6 and v < 1e6 end

    -- the enhancements that give a commander the order (the game's scripts add the command cap with them; TestCommandCaps
    -- knows only the blueprint's, and IssueTactical / IssueNuke leave out a unit without the cap themselves)
    local Enhancements = { Tactical = { 'TacticalMissile', 'Missile' }, Nuke = { 'TacticalNukeMissile' } }

    local function Launches(u, kind)
        local ammo = kind == 'Tactical' and u:GetTacticalSiloAmmoCount() or kind == 'Nuke' and u:GetNukeSiloAmmoCount() or 0
        if ammo > 0 or u:TestCommandCaps('RULEUCC_' .. kind) then return true end
        for _, e in Enhancements[kind] do
            if u:HasEnhancement(e) then return true end
        end
        return false
    end

    local function Launch(data, units)
        if type(data) ~= 'table' or type(data.Location) ~= 'table' then return end
        local p = data.Location
        if not (Number(p[1]) and Number(p[2]) and Number(p[3])) then return end
        if data.Kind ~= 'Tactical' and data.Kind ~= 'Nuke' then return end
        local list = {}
        for _, u in (type(units) == 'table' and units or {}) do
            if type(u) == 'table' and u.BeenDestroyed and not u:BeenDestroyed() and not u.Dead and IsUnit(u)
                and OkayToMessWithArmy(u:GetArmy()) then
                if Launches(u, data.Kind) then table.insert(list, u) end
            end
        end
        if not list[1] then return end
        if data.Clear then IssueClearCommands(list) end
        if data.Kind == 'Tactical' then IssueTactical(list, { p[1], p[2], p[3] }) else IssueNuke(list, { p[1], p[2], p[3] }) end
    end

    local DoCallbackBeforeLaunch = DoCallback
    function DoCallback(name, data, units)
        if name == 'ReforgedLaunch' then return Launch(data, units) end
        return DoCallbackBeforeLaunch(name, data, units)
    end
end
