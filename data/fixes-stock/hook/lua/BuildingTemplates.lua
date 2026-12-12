
-- [cmd] Ringing ("capping") a structure with engineers (ours, 2026-12-11; task AQ item 4, built from the plain-words
-- description in the clean-room notes sim-p1.md, F-sim-021 to F-sim-025). Joined to the end of the original game's
-- /lua/BuildingTemplates.lua with the engine's script fixes (the game's templates above stay as they are; this only
-- adds a function). The interface asks for a ring with ReforgedRing { target = entity id, kind = ..., clear = bool }
-- and the selection (/moho64ui/reforged/ring.lua: an assist order on one of the player's structures, or the cap key);
-- the callback is taken in data/fixes-stock/hook/lua/SimCallbacks.lua, never in a Vanilla game.
--
-- The kinds, each a structure of the builders' faction on spots round the target's centre (world units):
--   storages      mass storages on the four sides of an extractor, 2 out (the "+" cap);
--   fabricators4  tech 2 mass fabricators on the four corners of an extractor, (+-2, +-2);
--   fabricators8  those four and four more 4 out on the sides, outside the storages;
--   power1        tech 1 power generators on the four sides of a radar, an omni sensor or a tech 2 artillery, 2 out;
--   power3        tech 3 power generators on the four sides of a tech 3 or experimental artillery, 8 out.
-- The builders: the engineers of the selection (commanders and support commanders are engineers too), by tech: tech 3,
-- tech 2, tech 1, then support commanders, experimentals and commanders last. The first of them that can build the
-- kind's structure of its own faction leads: every engineer of that faction that can build it builds every piece
-- together, the others (another faction, or a tech too low) assist the lead. None can: nothing happens.
-- A spot is used when the army may build there (CanBuildStructureAt) and it lies inside no structure's or
-- experimental's skirt near the target, so a ring ordered twice, or round a cap half destroyed, fills only the gaps;
-- a piece of the ring's structure left unfinished on its spot is finished (a repair order, as a right click on it).
-- The spots nearest a builder come first. The orders go behind what the engineers have queued already (the assist
-- order that asked for the ring stays first), or, with `clear`, after the selection's orders are cleared (the cap
-- key without Shift). The same kind is not ordered round the same structure twice within 5 ticks.
-- Everything here depends only on the simulation's state: every player's simulation and every replay does the same.
do
    local Sides2 = { { 2, 0 }, { 0, 2 }, { -2, 0 }, { 0, -2 } }
    local Corners2 = { { -2, 2 }, { 2, 2 }, { 2, -2 }, { -2, -2 } }
    local Outer4 = { { -4, 0 }, { 0, 4 }, { 4, 0 }, { 0, -4 } }
    local Sides8 = { { 0, 8 }, { 0, -8 }, { 8, 0 }, { -8, 0 } }
    local function Join(a, b)
        local out = {}
        for _, o in a do table.insert(out, o) end
        for _, o in b do table.insert(out, o) end
        return out
    end

    local function Is(u, expr) return EntityCategoryContains(expr, u) end
    local function Extractor(u) return Is(u, categories.MASSEXTRACTION * categories.STRUCTURE) end
    local function RadarOrArtillery2(u)
        return Is(u, (categories.RADAR + categories.OMNI) * categories.STRUCTURE)
            or Is(u, categories.ARTILLERY * categories.TECH2 * categories.STRUCTURE)
    end
    local function Artillery3(u)
        return Is(u, categories.ARTILLERY * categories.STRUCTURE * (categories.TECH3 + categories.EXPERIMENTAL))
    end

    ReforgedRingKinds = {
        storages = { number = '1106', offsets = Sides2, target = Extractor },
        fabricators4 = { number = '1104', offsets = Corners2, target = Extractor },
        fabricators8 = { number = '1104', offsets = Join(Corners2, Outer4), target = Extractor },
        power1 = { number = '1101', offsets = Sides2, target = RadarOrArtillery2 },
        power3 = { number = '1301', offsets = Sides8, target = Artillery3 },
    }
    -- each faction's structures: <prefix><number>
    local Prefix = { UEF = 'ueb', Aeon = 'uab', Cybran = 'urb', Seraphim = 'xsb' }

    local function Alive(u) return u and not u.Dead and not u:BeenDestroyed() end

    -- an engineer's place in the order: tech 3, tech 2, tech 1, support commanders, experimentals, commanders
    local function Rank(u)
        if Is(u, categories.COMMAND) then return 6 end
        if Is(u, categories.EXPERIMENTAL) then return 5 end
        if Is(u, categories.SUBCOMMANDER) then return 4 end
        if Is(u, categories.TECH3) then return 1 end
        if Is(u, categories.TECH2) then return 2 end
        return 3
    end

    local function StructureFor(u, kind)
        local faction = u:GetBlueprint().General and u:GetBlueprint().General.FactionName
        local prefix = Prefix[faction or '']
        local id = prefix and (prefix .. kind.number)
        if id and __blueprints[id] and u:CanBuild(id) then return id end
        return nil
    end

    -- the structures and experimentals near the target, as their skirts' rectangles { x0, z0, x1, z1 }
    local function Blocking(target, at)
        local bp = target:GetBlueprint().Physics or {}
        local reach = math.max(bp.SkirtSizeX or 1, bp.SkirtSizeZ or 1) + 10
        local out = {}
        for _, u in GetUnitsInRect(at[1] - reach, at[3] - reach, at[1] + reach, at[3] + reach) or {} do
            if Alive(u) and Is(u, categories.STRUCTURE + categories.EXPERIMENTAL) then
                local p = u:GetPosition()
                local phys = u:GetBlueprint().Physics or {}
                local hx, hz = (phys.SkirtSizeX or 1) / 2, (phys.SkirtSizeZ or 1) / 2
                table.insert(out, { p[1] - hx, p[3] - hz, p[1] + hx, p[3] + hz, u = u })
            end
        end
        return out
    end

    -- the first rectangle holding the point, or nil
    local function InsideAny(x, z, rects)
        for _, r in rects do
            if x > r[1] and x < r[3] and z > r[2] and z < r[4] then return r end
        end
        return nil
    end

    -- the last tick a kind was ordered round a structure: { [entity id] = { [kind] = tick } }
    local Recent = {}
    local CooldownTicks = 5

    -- (for the tests: the last request's outcome)
    ReforgedRingLast = nil

    -- data = { target = entity id, kind = one of Kinds, clear = bool }; units: the command's selection
    function ReforgedRing(data, units)
        if type(data) ~= 'table' then return end
        local kind = ReforgedRingKinds[data.kind or '']
        local target = data.target and GetEntityById(data.target)
        if not kind or not target or not IsUnit(target) or not Alive(target) then return end
        if not OkayToMessWithArmy(target:GetArmy()) or not kind.target(target) then return end
        local selection = {}
        for _, u in (type(units) == 'table' and units or {}) do
            if type(u) == 'table' and u.BeenDestroyed and Alive(u) and OkayToMessWithArmy(u:GetArmy()) then
                table.insert(selection, u)
            end
        end
        local tick = GetGameTick()
        local id = target:GetEntityId()
        Recent[id] = Recent[id] or {}
        local last = Recent[id][data.kind]
        if last and tick - last < CooldownTicks then
            ReforgedRingLast = { kind = data.kind, why = 'cooldown' }
            return
        end
        -- the engineers, by tech (their place in the selection after that)
        local engineers = {}
        for i, u in selection do
            if Is(u, categories.ENGINEER) then table.insert(engineers, { u = u, rank = Rank(u), i = i }) end
        end
        table.sort(engineers, function(a, b)
            if a.rank ~= b.rank then return a.rank < b.rank end
            return a.i < b.i
        end)
        local structure, faction
        for _, e in engineers do
            structure = StructureFor(e.u, kind)
            if structure then
                faction = e.u:GetBlueprint().General.FactionName
                break
            end
        end
        if not structure then
            ReforgedRingLast = { kind = data.kind, why = 'no builder' }
            return
        end
        Recent[id][data.kind] = tick
        local builders, others = {}, {}
        for _, e in engineers do
            if e.u:GetBlueprint().General.FactionName == faction and e.u:CanBuild(structure) then
                table.insert(builders, e.u)
            else
                table.insert(others, e.u)
            end
        end
        if data.clear then IssueClearCommands(selection) end
        -- the spots, nearest a builder first
        local at = target:GetPosition()
        local spots = {}
        for i, o in kind.offsets do
            local x, z = at[1] + o[1], at[3] + o[2]
            local best = nil
            for _, b in builders do
                local p = b:GetPosition()
                local d = (p[1] - x) * (p[1] - x) + (p[3] - z) * (p[3] - z)
                if not best or d < best then best = d end
            end
            table.insert(spots, { x = x, z = z, d = best or 0, i = i })
        end
        table.sort(spots, function(a, b)
            if a.d ~= b.d then return a.d < b.d end
            return a.i < b.i
        end)
        local brain = target:GetAIBrain()
        local blocking = Blocking(target, at)
        local ordered, resumed, blocked = 0, 0, {}
        for _, s in spots do
            local pos = { s.x, GetTerrainHeight(s.x, s.z), s.z }
            local inside = InsideAny(s.x, s.z, blocking)
            if inside then
                -- a piece of an earlier ring left unfinished on its spot (its builders sent elsewhere): finished now
                local u = inside.u
                if u:GetArmy() == target:GetArmy() and u:GetUnitId() == structure and u:GetFractionComplete() < 1 then
                    IssueRepair(builders, u)
                    resumed = resumed + 1
                end
            elseif brain:CanBuildStructureAt(structure, pos) then
                IssueBuildMobile(builders, pos, structure, {})
                ordered = ordered + 1
            else
                table.insert(blocked, string.format("%g,%g", s.x - at[1], s.z - at[3]))
            end
        end
        if others[1] and ordered + resumed > 0 then IssueGuard(others, builders[1]) end
        ReforgedRingLast = { kind = data.kind, structure = structure, builders = table.getn(builders), others = table.getn(others), ordered = ordered, resumed = resumed, blocked = table.getn(blocked) }
        LOG(string.format("Reforged: ring %s round %s (%s) at %g,%g: %d ordered, %d resumed, %d builders, %d assisting%s", data.kind,
            tostring(id), tostring(target:GetUnitId()), at[1], at[3], ordered, resumed, table.getn(builders), table.getn(others),
            blocked[1] and ("; no room at " .. table.concat(blocked, " ")) or ""))
    end
end
