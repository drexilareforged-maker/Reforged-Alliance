-- Reforged's area assist, the simulation's half (ours, 2026-12-19; PR-133 "an assist order cannot be placed on the ground so
-- engineers help everything within its radius"; written from the original game's own orders, no one's code). The
-- interface's half is /moho64ui/reforged/areaassist.lua; the order comes through the Reforged hook of /lua/SimCallbacks.lua
-- (package "orders"):
--   ReforgedAreaAssist { X, Z = the ring's middle, Radius = world units, Clear = bool }   with the selected units
-- Nothing new is made for the units to do: they get the game's own orders, the ones a click on each unit would give.
--   - the engineers of the selection (the commander too) are the helpers; other selected units are left as they are;
--   - the work in the ring is the units of the helpers' side and its allies (never an enemy's) whose centre lies in it,
--     the helpers themselves left out:
--       1. a structure still being built, a unit at work (a factory building, an engineer building or upgrading: its
--          state is Building or Upgrading): the helpers assist it (the game's Guard order, "assist");
--       2. then a finished unit that is hurt: the helpers repair it (the game's Repair order);
--     a unit being made inside a factory is not listed itself: the factory is (state Building); an engineer at work on a
--     structure that is listed itself is left out too (the helpers go to the structure);
--   - the work is listed nearest the ring's middle first (a tie: the unit's id, so every machine lists it alike), at most
--     MaxWork pieces; helper number k (in the order of the selection) takes the list from its k-th piece round to the
--     first, so a crowd of helpers spreads over the work instead of all going to the nearest piece;
--   - Clear (no Shift): the helpers' own orders are cleared first, else the new orders come after them.
-- An assist ends by itself when its unit has nothing more to build (an engineer leaves a finished building idle), so the
-- helpers go from piece to piece. Everything here depends only on the order's data and the simulation's state, so every
-- player's game and every replay does the same.

MinRadius = 4
MaxRadius = 200
MaxWork = 12

local function Alive(u)
    return type(u) == 'table' and u.BeenDestroyed and not u:BeenDestroyed() and not u.Dead
end

-- The kinds of work the helpers are given: { unit, kind = 'assist' | 'repair', d = distance to the middle }
function Collect(helpers, x, z, r)
    local out = {}
    local first = helpers[1]
    if not first then return out end
    local army = first:GetArmy()
    local brain = GetArmyBrain(army)
    if not brain then return out end
    local mine = {}
    for _, u in helpers do mine[u] = true end
    local at = { x, GetSurfaceHeight(x, z), z }
    local near = brain:GetUnitsAroundPoint(categories.ALLUNITS, at, r, 'Ally') or {}
    local seen = {}
    for _, t in near do
        if Alive(t) and IsUnit(t) and not mine[t] and not seen[t] then
            seen[t] = true
            local p = t:GetPosition()
            local dx, dz = p[1] - x, p[3] - z
            local d = math.sqrt(dx * dx + dz * dz)
            if d <= r and IsAlly(army, t:GetArmy()) then
                local kind = nil
                local done = t:GetFractionComplete() >= 1
                local state = t:IsUnitState('Building') or t:IsUnitState('Upgrading')
                if not done then
                    -- (a unit being made in a factory is helped through the factory)
                    if not EntityCategoryContains(categories.MOBILE, t) then kind = 'assist' end
                elseif state then
                    kind = 'assist'
                else
                    local maxHealth = t:GetMaxHealth()
                    if maxHealth and maxHealth > 0 and t:GetHealth() < maxHealth - 0.5 then kind = 'repair' end
                end
                if kind then table.insert(out, { unit = t, kind = kind, d = d, id = t:GetEntityId() }) end
            end
        end
    end
    -- (an engineer at work on a piece of work that is listed itself is left out: the helpers go to the work)
    local listed = {}
    for _, w in out do listed[w.unit] = true end
    local kept = {}
    for _, w in out do
        local focus = nil
        if w.kind == 'assist' and EntityCategoryContains(categories.MOBILE, w.unit) then
            local ok, f = pcall(function() return w.unit:GetFocusUnit() end)
            if ok then focus = f end
        end
        if not (focus and listed[focus]) then table.insert(kept, w) end
    end
    out = kept
    table.sort(out, function(a, b)
        if a.kind ~= b.kind then return a.kind == 'assist' end
        if a.d ~= b.d then return a.d < b.d end
        return tostring(a.id) < tostring(b.id)
    end)
    while table.getn(out) > MaxWork do table.remove(out) end
    return out
end

-- returns the number of helpers given work, the number of pieces of work in the ring (0, 0: nothing there)
function Apply(units, data)
    if type(data) ~= 'table' then return 0, 0 end
    local x, z, r = tonumber(data.X), tonumber(data.Z), tonumber(data.Radius)
    if not x or not z or not r or x ~= x or z ~= z or r ~= r or r < MinRadius or r > MaxRadius then return 0, 0 end
    local helpers = {}
    for _, u in units or {} do
        if Alive(u) and EntityCategoryContains(categories.ENGINEER, u) then table.insert(helpers, u) end
    end
    if not helpers[1] then return 0, 0 end
    local work = Collect(helpers, x, z, r)
    local n = table.getn(work)
    if n == 0 then return 0, 0 end
    if data.Clear then IssueClearCommands(helpers) end
    for k, e in helpers do
        for i = 0, n - 1 do
            local w = work[math.mod(k - 1 + i, n) + 1]
            if Alive(w.unit) then
                if w.kind == 'repair' then pcall(IssueRepair, { e }, w.unit) else pcall(IssueGuard, { e }, w.unit) end
            end
        end
    end
    return table.getn(helpers), n
end
