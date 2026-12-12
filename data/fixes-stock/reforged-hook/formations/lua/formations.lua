-- [cmd] Reforged formations (ours, 2026-12-11; task Q3-sim area "Formations", built from the plain-words descriptions
-- in the clean-room notes sim.md F-sim-120 to F-sim-128, with the class rules of F-sim-633 and F-sim-733). A Reforged
-- hook (package "formations"): the engine joins it to the end of the original game's /lua/formations.lua only in a
-- Reforged game, so AttackFormation, GrowthFormation and GuardFormation below replace the game's there. A Vanilla game
-- never reads this file and keeps the game's own formations. The pickers and the formation lists above are the game's.
--
-- The engine (src/sim/formation.cpp) calls a layout with the units of one group (every unit that does not fly, or every
-- flyer) as a list from 0, and multiplies each slot it gets back by (L + 2) world units, L the largest footprint of the
-- formation (a flyer's: (SizeX + SizeZ) / 2, any other unit's: the larger side). Each slot then takes the nearest unit
-- its filter allows. So every distance below is worked out in world units and divided by (L + 2), L as the engine
-- counts it for the units of this call.
--
-- How a layout is made:
--   - each unit goes into one layer (submarine, ship, land, air, in that order of tests) and one role group of it, and
--     the groups into buckets by footprint; a bucket's filter takes exactly the unit types in it, so a slot planned
--     for one size of unit is never taken by another;
--   - per family (land; air; ships and submarines together) the grid g (world units from cell to cell) comes from
--     the median footprint m: the larger of m x a and m + b (land 2.75 and 2, air 1.3 and 2, sea 1.75 and 4); a unit of
--     footprint f covers ceil(f x k / g) cells a side (land 2.25, air 1, sea 1.15);
--   - land, ships and submarines fill blocks of rows from the centre outwards, the block chosen by the area the units
--     cover (cells, not units), large units over several cells and rows, a last short row centred (FillBlock);
--   - aircraft fill chevrons of five, one role per chevron, rows of chevrons growing wider (FillAir); in the second
--     layout tech 3 bombers first fly in a wide file of their own (F-sim-126);
--   - guards stand in rings round what they guard, mobile shields spread through the rings (GuardFormation).
-- An aircraft's footprint here is set by its type (F-sim-128: bombers 4, gunships 3, the rest 2, at most 2 at tech 1
-- and 3 at tech 2), for the spacing only: the blueprints keep theirs, since the engine also lands and parks aircraft
-- by their footprint. Everything depends only on the units given, walked in a fixed order: every player's game and
-- every replay gets the same slots.
do
    local floor, ceil, sqrt, sin, cos, mod = math.floor, math.ceil, math.sqrt, math.sin, math.cos, math.mod
    local getn, insert = table.getn, table.insert
    local Has = EntityCategoryContains
    -- the game's categories; a name the game's data lacks (a mod's change) reads as an empty category, never nil
    local NONE = categories.ALLUNITS - categories.ALLUNITS
    local C = setmetatable({}, { __index = function(t, k)
        local ok, c = pcall(function() return categories[k] end)
        if not ok or not c then c = NONE end
        rawset(t, k, c)
        return c
    end })
    -- a unit type's own category (every blueprint id is one), or nil
    local function IdCategory(id)
        local ok, c = pcall(function() return categories[id] end)
        return ok and c or nil
    end
    local H = sqrt(3) / 2

    local SHIELDS = { uel0307 = true, ual0307 = true, xsl0307 = true }
    -- long-range precision units: their own land role (artillery slots), never front-line ones
    local PRECISION = {
        ual0111 = true, uel0111 = true, url0111 = true, xsl0111 = true,   -- tech 2 mobile missile launchers
        ual0304 = true, uel0304 = true, url0304 = true, xsl0304 = true,   -- tech 3 mobile artillery
        xal0305 = true, xsl0305 = true, xel0306 = true, xrl0403 = true,   -- sniper bots, the UEF mobile missile platform, the Megalith
    }
    -- a unit whose direct-fire weapon is too weak to put it in the front line (F-sim-633)
    local WEAKGUN = { url0104 = true }

    local function Tech(u)
        if Has(C.TECH1, u) then return '1' end
        if Has(C.TECH2, u) then return '2' end
        if Has(C.TECH3, u) then return '3' end
        if Has(C.EXPERIMENTAL, u) then return 'E' end
        return nil
    end

    -- ---- what a unit is ---------------------------------------------------------------------------------------

    local function Footprints(u, bp, air)
        -- (the engine fills a missing Footprint from the unit's size, rounded up, before the game starts)
        local fp = bp.Footprint or {}
        local sx = (fp.SizeX and fp.SizeX > 0) and fp.SizeX or ceil(bp.SizeX or 1)
        local sz = (fp.SizeZ and fp.SizeZ > 0) and fp.SizeZ or ceil(bp.SizeZ or 1)
        if sx < 1 then sx = 1 end
        if sz < 1 then sz = 1 end
        local big = sx > sz and sx or sz
        -- the engine's own count for the scale (formation.cpp FormFootprint)
        local engine = air and floor((sx + sz) / 2) or big
        local f = big
        if Has(C.AIR, u) and not Has(C.EXPERIMENTAL, u) and not Has(C.STRUCTURE, u) and not Has(C.POD, u) then
            local gunship = Has(C.GROUNDATTACK, u) and not Has(C.BOMBER, u)
            if gunship or not Has(C.TRANSPORTATION, u) then
                if Has(C.BOMBER, u) then f = 4 elseif gunship then f = 3 else f = 2 end
                if Has(C.TECH1, u) then f = math.min(f, 2) elseif Has(C.TECH2, u) then f = math.min(f, 3)
                elseif Has(C.TECH3, u) then f = math.min(f, 4) end
            end
        end
        if f < 1 then f = 1 end
        return f, engine
    end

    local function LandGroup(u, id)
        if SHIELDS[id] then return 'Shields' end
        local t = Tech(u)
        local precise = PRECISION[id] and not Has(C.SCOUT, u)
        if Has(C.DIRECTFIRE, u) and not Has(C.CONSTRUCTION, u) and not PRECISION[id] and not WEAKGUN[id]
            and not Has(C.SCOUT, u) and t then
            return (Has(C.BOT, u) and 'Bot' or 'Tank') .. t
        end
        if precise and t then return 'Snip' .. t end
        local art = not PRECISION[id] and (Has(C.ARTILLERY, u) or Has(C.INDIRECTFIRE, u))
        if art and t then return 'Art' .. t end
        if Has(C.ANTIAIR, u) and not Has(C.EXPERIMENTAL, u) and not art and not precise and (t == '1' or t == '2' or t == '3') then
            return 'AA' .. t
        end
        if Has(C.COMMAND, u) or Has(C.CONSTRUCTION, u) or Has(C.ENGINEER, u) then
            if t == '1' or t == '2' or t == 'E' then return 'Com' .. t end
            return 'Com3'
        end
        local util = ((Has(C.RADAR, u) or Has(C.COUNTERINTELLIGENCE, u)) and not Has(C.DIRECTFIRE, u)) or Has(C.SCOUT, u)
        if util and t then return 'Util' .. t end
        if Has(C.OPERATION, u) then return 'Util1' end
        return 'Rest'
    end

    local function SubLayer(u)
        return Has(C.T1SUBMARINE, u) or Has(C.T2SUBMARINE, u) or (Has(C.TECH3, u) and Has(C.SUBMERSIBLE, u)
            and Has(C.ANTINAVY, u) and Has(C.NAVAL, u) and not Has(C.NUKE, u))
    end

    local function ShipGroup(u)
        if Has(C.FRIGATE, u) then return 'Frig' end
        if Has(C.LIGHTBOAT, u) then return 'Light' end
        if Has(C.DESTROYER, u) then return 'Dest' end
        if Has(C.CRUISER, u) then return 'Cru' end
        if Has(C.BATTLESHIP, u) then return 'Bship' end
        if Has(C.NAVALCARRIER, u) then return 'Carr' end
        if Has(C.NUKESUB, u) then return 'NSub' end
        if Has(C.MOBILESONAR, u) or Has(C.DEFENSIVEBOAT, u) then return 'Sonar' end
        return 'Rest'
    end

    -- anti-air before bombers and anti-navy before bombers: fighter-bombers fly with fighters, torpedo bombers with
    -- torpedo bombers
    local function AirGroup(u)
        local t = Tech(u)
        local t13 = (t == '1' or t == '2' or t == '3') and t or nil
        if t13 and Has(C.ANTIAIR, u) then return 'AA' .. t13, 1 end
        if Has(C.EXPERIMENTAL, u) then return 'Exp', 2 end
        if t13 and Has(C.ANTINAVY, u) then return 'AN' .. t13, 3 end
        if t13 and Has(C.GROUNDATTACK, u) and not Has(C.ANTIAIR, u) then return 'GA' .. t13, 4 end
        if t13 and Has(C.BOMBER, u) then return 'Bomb' .. t13, 5 end
        if t13 and (Has(C.SCOUT, u) or Has(C.RADAR, u)) then return 'Intel' .. t13, 6 end
        if t13 and Has(C.TRANSPORTATION, u) and not Has(C.GROUNDATTACK, u) then return 'Trans' .. t13, 7 end
        if Has(C.ENGINEER, u) then return 'Eng', 8 end
        return 'Rest', 9
    end

    -- ---- the layers ---------------------------------------------------------------------------------------------

    local function NewLayer() return { groups = {}, count = 0, sizes = {} } end

    local function Add(layer, key, id, f)
        local g = layer.groups[key]
        if not g then
            g = { buckets = {} }
            layer.groups[key] = g
        end
        local b
        for i = 1, getn(g.buckets) do
            if g.buckets[i].f == f then b = g.buckets[i] end
        end
        if not b then
            b = { f = f, n = 0, ids = {}, list = {} }
            -- smallest footprint first
            local at = getn(g.buckets) + 1
            for i = 1, getn(g.buckets) do
                if g.buckets[i].f > f then at = i break end
            end
            insert(g.buckets, at, b)
        end
        b.n = b.n + 1
        if not b.ids[id] then
            b.ids[id] = true
            insert(b.list, id)
        end
        layer.count = layer.count + 1
        insert(layer.sizes, f)
    end

    local function Filter(list)
        local cat
        for i = 1, getn(list) do
            local c = IdCategory(list[i])
            if not c then
                WARN('Reforged formations: no category for unit ' .. tostring(list[i]))
                return C.ALLUNITS
            end
            cat = cat and (cat + c) or c
        end
        return cat or C.ALLUNITS
    end

    -- Sorts the units of one call. Returns the four layers and L, the engine's largest footprint (at least 1).
    local function Sort(units)
        local land, ships, subs, air = NewLayer(), NewLayer(), NewLayer(), NewLayer()
        local L = 1
        for i = 0, getn(units) - 1 do
            local u = units[i]
            if u and not u:IsDead() then
                local bp = u:GetBlueprint()
                local id = string.lower(bp.BlueprintId or u:GetUnitId())
                local flyer = bp.Physics and bp.Physics.MotionType == 'RULEUMT_Air'
                local f, e = Footprints(u, bp, flyer)
                if e > L then L = e end
                if Has(C.NAVAL, u) and SubLayer(u) then
                    Add(subs, 'Sub', id, f)
                elseif Has(C.NAVAL, u) then
                    Add(ships, ShipGroup(u), id, f)
                elseif Has(C.LAND, u) then
                    Add(land, LandGroup(u, id), id, f)
                elseif Has(C.AIR, u) then
                    local key, role = AirGroup(u)
                    Add(air, key, id, f)
                    air.groups[key].role = role
                else
                    WARN('Reforged formations: unit ' .. id .. ' fits no layer; left out')
                end
            end
        end
        return land, ships, subs, air, L
    end

    -- The grid of a family (world units from cell to cell) from its median footprint.
    local function Grid(layers, a, b)
        local sizes = {}
        for i = 1, getn(layers) do
            for j = 1, getn(layers[i].sizes) do insert(sizes, layers[i].sizes[j]) end
        end
        local n = getn(sizes)
        if n == 0 then return 1 end
        table.sort(sizes)
        local m = sizes[n]
        local run = 0
        for i = 1, n do
            run = run + 1
            if run >= n / 2 and (i == n or sizes[i + 1] ~= sizes[i]) then
                m = sizes[i]
                break
            end
        end
        if m < 1 then m = 1 end
        local g = m * a
        if m + b > g then g = m + b end
        return g
    end

    -- Cells a side for each bucket, the layer's area and the cells its units need side by side.
    local function Cells(layer, g, k)
        local area, side = 0, 0
        for key, grp in layer.groups do
            for i = 1, getn(grp.buckets) do
                local b = grp.buckets[i]
                b.c = ceil(b.f * k / g)
                if b.c < 1 then b.c = 1 end
                b.filter = Filter(b.list)
                area = area + b.c * b.c * b.n
                side = side + b.c * b.n
            end
        end
        layer.area, layer.side, layer.left = area, side, layer.count
        return area
    end

    -- ---- blocks of rows (land, ships, submarines) ----------------------------------------------------------------

    -- A row from its left half (one letter a cell, from the end inwards) and its middle cell (odd widths).
    local function Row(half, mid)
        local r = {}
        for i = 1, string.len(half) do insert(r, string.sub(half, i, i)) end
        if mid then insert(r, mid) end
        for i = string.len(half), 1, -1 do insert(r, string.sub(half, i, i)) end
        return r
    end
    local function Block(rows)
        local b = { rows = {} }
        for i = 1, getn(rows) do insert(b.rows, Row(rows[i][1], rows[i][2])) end
        b.w = getn(b.rows[1])
        return b
    end

    -- D front line (direct fire), S shield, A anti-air, R artillery, L light artillery, U utility
    local ATTACK = {
        { 16, Block { { 'DDDD' }, { 'AUSR' } } },
        { 30, Block { { 'DDDDD' }, { 'AUSSD' }, { 'DARRA' } } },
        { 48, Block { { 'DDDDDD' }, { 'DUSDSD' }, { 'DDADDA' }, { 'ADSRSR' } } },
        { 70, Block { { 'DDDDDDD' }, { 'UUSSDSD' }, { 'DDADADD' }, { 'ADSDSSA' }, { 'RRARARR' } } },
        { 96, Block { { 'DDDDDDDD' }, { 'UUSDSDSD' }, { 'DDADDADA' }, { 'AASDASAD' }, { 'DUDSDADA' }, { 'ARRARARR' } } },
        { 126, Block { { 'DDDDDDDDD' }, { 'UUSDSSDSD' }, { 'DDADDADDA' }, { 'DSDSADSDD' }, { 'UDADADADD' },
            { 'DUSDSASDA' }, { 'RRARARARR' } } },
        { false, Block { { 'DDDDDDDDDD' }, { 'DUUSSDSDSD' }, { 'DDADDADADD' }, { 'DSASDSASDD' }, { 'DDADDADADA' },
            { 'UUSRSRSRSA' }, { 'DDARARARRR' }, { 'ASASRSASRR' } } },
    }
    local GROWTH = {
        { 3, Block { { 'D', 'D' } } },
        { 12, Block { { 'DD' }, { 'US' }, { 'AR' } } },
        { 20, Block { { 'DD', 'D' }, { 'DS', 'D' }, { 'US', 'D' }, { 'AD', 'R' } } },
        { 30, Block { { 'DDD' }, { 'DSD' }, { 'UAD' }, { 'ASR' }, { 'DAR' } } },
        { 42, Block { { 'DDD', 'D' }, { 'DSD', 'S' }, { 'DUA', 'D' }, { 'DSA', 'L' }, { 'DLA', 'S' }, { 'RUR', 'A' } } },
        { false, Block { { 'DDDD' }, { 'DSDS' }, { 'DUAD' }, { 'DSLA' }, { 'DALL' }, { 'DUSS' }, { 'DARR' } } },
    }
    -- f frigate, d destroyer, c cruiser, G large gun, g small gun, X large anti-air, x small anti-air, o sonar; b submarine
    local function Subs(w, h)
        local rows = {}
        for i = 1, h do insert(rows, { string.rep('b', w / 2) }) end
        return Block(rows)
    end
    local NAVAL_ATTACK = {
        { 10, 8, Block { { 'ff', 'f' }, { 'dG', 'c' } }, Subs(4, 2) },
        { 21, 18, Block { { 'fff', 'f' }, { 'dGo', 'd' }, { 'gxg', 'c' } }, Subs(6, 3) },
        { 36, 32, Block { { 'ffff', 'f' }, { 'dGoG', 'd' }, { 'gxdx', 'o' }, { 'dgXc', 'c' } }, Subs(8, 4) },
        { false, false, Block { { 'fffff', 'f' }, { 'ddGgG', 'd' }, { 'gxdxx', 'o' }, { 'dxGoX', 'c' } }, Subs(10, 4) },
    }
    local NAVAL_GROWTH = {
        { 9, 12, Block { { 'f', 'f' }, { 'G', 'o' }, { 'd', 'c' } }, Subs(4, 2) },
        { 25, 20, Block { { 'ff', 'f' }, { 'fG', 'd' }, { 'dg', 'o' }, { 'dX', 'c' }, { 'dx', 'c' } }, Subs(4, 2) },
        { 49, 42, Block { { 'fff', 'f' }, { 'fgd', 'd' }, { 'ddG', 'o' }, { 'dxx', 'c' }, { 'dXc', 'd' }, { 'dxx', 'o' },
            { 'dGc', 'c' } }, Subs(6, 3) },
        { false, false, Block { { 'ffff', 'f' }, { 'fGoG', 'd' }, { 'gxdx', 'o' }, { 'dXcX', 'c' }, { 'ddxx', 'c' } },
            Subs(8, 4) },
    }

    -- the role lists (groups in order) and each slot kind's preference over them
    local FRONT = { 'TankE', 'BotE', 'Tank3', 'Bot3', 'Tank2', 'Bot2', 'Tank1', 'Bot1' }
    local HEAVYART = { 'ArtE', 'SnipE', 'Art3', 'Snip3', 'Art2', 'Snip2', 'Art1', 'Snip1' }
    local LIGHTART = { 'Snip1', 'Art1', 'Snip2', 'Art2', 'Snip3', 'Art3', 'SnipE', 'ArtE' }
    local ANTIAIR = { 'AA3', 'AA2', 'AA1' }
    local UTILITY = { 'UtilE', 'Util3', 'Util2', 'Util1' }
    local BUILDERS = { 'ComE', 'Com3', 'Com2', 'Com1' }
    local SHIELD = { 'Shields' }
    local REST = { 'Rest' }
    local LAND_PREFS = {
        D = { FRONT, LIGHTART, ANTIAIR, SHIELD, BUILDERS, UTILITY, REST },
        S = { SHIELD, ANTIAIR, FRONT, LIGHTART, BUILDERS, UTILITY, REST },
        A = { ANTIAIR, FRONT, LIGHTART, SHIELD, BUILDERS, UTILITY, REST },
        R = { HEAVYART, FRONT, ANTIAIR, SHIELD, BUILDERS, UTILITY, REST },
        L = { LIGHTART, FRONT, ANTIAIR, SHIELD, BUILDERS, UTILITY, REST },
        U = { UTILITY, ANTIAIR, SHIELD, FRONT, LIGHTART, BUILDERS, REST },
    }
    local FRIG, DEST, CRU, BSHIP = { 'Frig', 'Light' }, { 'Dest' }, { 'Cru' }, { 'Bship' }
    local CARR, NSUB, SONAR, SUBS = { 'Carr' }, { 'NSub' }, { 'Sonar' }, { 'Sub' }
    local SEA_PREFS = {
        f = { FRIG, DEST, BSHIP, CRU, CARR, NSUB, SONAR, REST },
        d = { DEST, FRIG, BSHIP, CRU, CARR, NSUB, SONAR, REST },
        c = { CRU, CARR, BSHIP, DEST, FRIG, NSUB, SONAR, REST },
        G = { BSHIP, CARR, DEST, CRU, FRIG, NSUB, SONAR, REST },
        g = { FRIG, DEST, CRU, SONAR, BSHIP, CARR, NSUB, REST },
        X = { CARR, BSHIP, CRU, DEST, FRIG, NSUB, SONAR, REST },
        x = { CRU, FRIG, DEST, SONAR, CARR, BSHIP, NSUB, REST },
        o = { SONAR, CARR, CRU, BSHIP, DEST, FRIG, NSUB, REST },
        b = { SUBS },
    }

    -- x of fill index i in a row of width w (cells from the centre): centre outwards, right first
    local function XOf(w, i)
        if mod(w, 2) == 1 then
            local k = floor(i / 2)
            return mod(i, 2) == 0 and k or -k
        end
        local k = ceil(i / 2) - 0.5
        return mod(i, 2) == 0 and k or -k
    end

    -- Fills one layer with a block's rows: centre outwards, large units over several cells and rows, a last short row
    -- centred (F-sim-122). Appends the slots to out.
    local function FillBlock(layer, block, prefs, scale, gap, out)
        if not layer.left or layer.left <= 0 then return end
        local w = block.w
        local taken = {}   -- the large units placed: { r0, r1, x0, x1 }
        local function Covered(row, x)
            for i = 1, getn(taken) do
                local t = taken[i]
                if row >= t[1] and row <= t[2] and x > t[3] and x < t[4] then return true end
            end
            return false
        end
        local function RowCovered(row)
            for i = 1, getn(taken) do
                if row >= taken[i][1] and row <= taken[i][2] then return true end
            end
            return false
        end
        -- where a bucket of c cells a side would go at fill index i of a row of width W; nil when refused
        local function Fit(c, i, W, row)
            if c <= 1 then return XOf(W, i), nil end
            local odd = mod(W, 2) == 1
            if i == 1 and odd and mod(c, 2) == 0 and layer.left > 1 then return nil end
            if i > W - 2 * floor(c / 2) and c <= floor(W / 2) then return nil end
            local xs = {}
            local x
            if i == 1 and (mod(W, 2) == mod(c, 2) or odd) then
                for j = 1, c do insert(xs, XOf(W, j)) end
                x = 0
            else
                for j = 0, c - 1 do insert(xs, XOf(W, i + 2 * j)) end
                local x1 = XOf(W, i)
                x = x1 + (x1 < 0 and -1 or 1) * (c - 1) / 2
            end
            for r = row, row + c - 1 do
                for j = 1, getn(xs) do
                    if Covered(r, xs[j]) then return nil end
                end
            end
            return x, xs
        end
        local row, br, depth, idle = 0, 1, 0, 0
        while layer.left > 0 and idle < 64 do
            local cells = block.rows[br]
            local W, skip = w, 0
            if not RowCovered(row) and layer.left < w and mod(layer.left, 2) ~= mod(w, 2) and layer.side < w then
                W, skip = w - 1, 1
            end
            local placed = 0
            for i = 1, W do
                if layer.left <= 0 then break end
                local x0 = XOf(W, i)
                if not Covered(row, x0) then
                    local kind = cells[XOf(w, i + skip) + (w + 1) / 2]
                    local chosen, cx, cxs
                    for p = 1, getn(prefs[kind]) do
                        local list = prefs[kind][p]
                        for q = 1, getn(list) do
                            local g = layer.groups[list[q]]
                            if g then
                                for k = 1, getn(g.buckets) do
                                    local b = g.buckets[k]
                                    if b.n > 0 then
                                        local x, xs = Fit(b.c, i, W, row)
                                        if x then chosen, cx, cxs = b, x, xs break end
                                    end
                                end
                            end
                            if chosen then break end
                        end
                        if chosen then break end
                    end
                    if chosen then
                        local c = chosen.c
                        local back = 0
                        if c > 1 then
                            back = (c - 1) / 2 * (1 + gap)
                            insert(taken, { row, row + c - 1, cx - c / 2, cx + c / 2 })
                        end
                        insert(out, { cx * scale, -(depth + back) * scale, chosen.filter, depth, true })
                        chosen.n = chosen.n - 1
                        layer.left = layer.left - 1
                        layer.side = layer.side - c
                        placed = placed + 1
                    end
                end
            end
            idle = placed > 0 and 0 or idle + 1
            row = row + 1
            depth = depth + 1 + gap
            br = br + 1
            if br > getn(block.rows) then br = 1 end
        end
    end

    local function Choose(tiers, area)
        for i = 1, getn(tiers) do
            if not tiers[i][1] or area <= tiers[i][1] then return tiers[i][2] end
        end
    end

    -- ---- aircraft -----------------------------------------------------------------------------------------------

    local AIR_ROLES = {
        { 'AA3', 'AA2', 'AA1' }, { 'Exp' }, { 'AN3', 'AN2', 'AN1' }, { 'GA3', 'GA2', 'GA1' }, { 'Bomb3', 'Bomb2', 'Bomb1' },
        { 'Intel3', 'Intel2', 'Intel1' }, { 'Trans3', 'Trans2', 'Trans1' }, { 'Eng' }, { 'Rest' },
    }
    -- chevrons a row (rows from 0)
    local function Chevrons(growth, r)
        if growth then
            if r < 2 then return 1 elseif r < 6 then return 3 elseif r < 12 then return 5 elseif r < 20 then return 7 end
            return 9
        end
        if r < 1 then return 1 elseif r < 3 then return 3 elseif r < 7 then return 5 elseif r < 13 then return 7
        elseif r < 21 then return 9 end
        return 11
    end
    -- cell position of place p (1 to 5) of chevron column j in row r
    local function ChevronAt(r, j, p)
        local k = floor(p / 2)
        local x = 0.5 * k
        if mod(p, 2) == 0 then x = -x end
        local y = -H * k
        local s = floor(j / 2)
        local cx = 2.5 * s
        if mod(j, 2) == 1 then cx = -cx end
        return x + cx, y + H * s * s - 2 * H * r
    end

    -- Tech 3 bombers of the second layout in a wide file of their own (F-sim-126); taken out of the layer.
    local function FillBombers(layer, scale, out)
        local g = layer.groups['Bomb3']
        if not g then return end
        local n, list = 0, {}
        for i = 1, getn(g.buckets) do
            n = n + g.buckets[i].n
            for j = 1, getn(g.buckets[i].list) do insert(list, g.buckets[i].list[j]) end
        end
        if n <= 0 then return end
        local filter = Filter(list)
        local s = 1.2 * scale
        insert(out, { 0, 0, filter, 0, true })
        local cols = n > 20 and 3 or 2
        local xs = { 0, 2.5, -2.5 }
        local left, row, col = n - 1, 1, 1
        while left > 0 do
            local y = -2 * H * row + (col > 1 and H or 0)
            insert(out, { xs[col] * s, y * s, filter, 0, true })
            left = left - 1
            col = col + 1
            if col > cols or (left == 1 and mod(col, 2) == 1) then
                row = row + 1
                col = 1
            end
        end
        for i = 1, getn(g.buckets) do
            local b = g.buckets[i]
            layer.left = layer.left - b.n
            b.n = 0
        end
    end

    -- Chevrons of five, one role a chevron, the last chevrons centred (F-sim-125).
    local function FillAir(layer, growth, scale, out)
        if not layer.left or layer.left <= 0 then return end
        local function Start(left) return (left < 5 and mod(left, 2) == 0) and 2 or 1 end
        local r, j, p = 0, 1, Start(layer.left)
        local role
        local guard = 0
        while layer.left > 0 and guard < 100000 do
            guard = guard + 1
            if p > 5 then
                role = nil
                local left = layer.left
                if j >= Chevrons(growth, r) or left < 5 or (left < 10 and mod(j, 2) == 1) then
                    r = r + 1
                    j = 1
                else
                    j = j + 1
                end
                p = Start(left)
            end
            local chosen, chosenRole
            for q = (role or 1), (role or getn(AIR_ROLES)) do
                local list = AIR_ROLES[q]
                for k = 1, getn(list) do
                    local g = layer.groups[list[k]]
                    if g then
                        for m = 1, getn(g.buckets) do
                            if g.buckets[m].n > 0 then chosen, chosenRole = g.buckets[m], q break end
                        end
                    end
                    if chosen then break end
                end
                if chosen then break end
            end
            if chosen then
                local x, y = ChevronAt(r, j, p)
                insert(out, { x * scale, y * scale, chosen.filter, 0, true })
                chosen.n = chosen.n - 1
                layer.left = layer.left - 1
                role = role or chosenRole
            end
            p = p + 1
        end
    end

    -- ---- the two layouts ----------------------------------------------------------------------------------------

    local function Layout(units, growth)
        local out = {}
        local land, ships, subs, air, L = Sort(units)
        local unit = L + 2
        if land.count > 0 then
            local g = Grid({ land }, 2.75, 2)
            local area = Cells(land, g, 2.25)
            FillBlock(land, Choose(growth and GROWTH or ATTACK, area), LAND_PREFS, g / unit, 0, out)
        end
        if ships.count > 0 or subs.count > 0 then
            local g = Grid({ ships, subs }, 1.75, 4)
            local N, U = Cells(ships, g, 1.15), Cells(subs, g, 1.15)
            local tiers = growth and NAVAL_GROWTH or NAVAL_ATTACK
            local shipBlock, subBlock
            for i = 1, getn(tiers) do
                local t = tiers[i]
                if not t[1] or (N <= t[1] and U <= t[2]) then
                    shipBlock, subBlock = t[3], t[4]
                    break
                end
            end
            FillBlock(ships, shipBlock, SEA_PREFS, g / unit, 0.5, out)
            FillBlock(subs, subBlock, SEA_PREFS, g / unit, 0.5, out)
        end
        if air.count > 0 then
            local g = Grid({ air }, 1.3, 2)
            Cells(air, g, 1)
            if growth then FillBombers(air, g / unit, out) end
            FillAir(air, growth, g / unit, out)
        end
        return out
    end

    function AttackFormation(formationUnits)
        return Layout(formationUnits, false)
    end

    function GrowthFormation(formationUnits)
        return Layout(formationUnits, true)
    end

    -- Guards in rings round the guarded unit, the mobile shields spread through them (F-sim-127).
    function GuardFormation(formationUnits)
        local out = {}
        local n, L = 0, 1
        local counts, sizes, shields = {}, {}, 0
        for i = 0, getn(formationUnits) - 1 do
            local u = formationUnits[i]
            if u and not u:IsDead() then
                local bp = u:GetBlueprint()
                local id = string.lower(bp.BlueprintId or u:GetUnitId())
                local flyer = bp.Physics and bp.Physics.MotionType == 'RULEUMT_Air'
                local f, e = Footprints(u, bp, flyer)
                if e > L then L = e end
                if not counts[f] then
                    counts[f] = 0
                    insert(sizes, f)
                end
                counts[f] = counts[f] + 1
                n = n + 1
                if SHIELDS[id] then shields = shields + 1 end
            end
        end
        if n == 0 then return out end
        table.sort(sizes)
        local s = sizes[1]
        for i = 1, getn(sizes) do
            if counts[sizes[i]] >= n / getn(sizes) then
                s = sizes[i]
                break
            end
        end
        local shieldCat = Filter({ 'uel0307', 'ual0307', 'xsl0307' })
        local otherCat = C.ALLUNITS - shieldCat
        local unit = L + 2
        local left, S, k = n, shields, 2
        while left > 0 do
            local ring = 6 * k
            if left <= 7 * k then ring = left end
            local r = k * (s + 2) / unit
            local q = 0
            if k == 2 or S >= 0.19 * (left + ring + 6) then q = floor(ring / 2)
            elseif S >= 0.13 * (left + ring + 6) then q = floor(ring / 3) end
            if q > S then q = S end
            if q < S - (left - ring) then q = S - (left - ring) end
            -- q shield places, every ring / q places, the first at ring / q (less 0.01, so rounding cannot lose one)
            local step = q > 0 and ring / q or 0
            local nextShield = step - 0.01
            for j = 1, ring do
                local a = 2 * math.pi * j / ring
                local filter = otherCat
                if q > 0 and j >= nextShield then
                    filter = shieldCat
                    q = q - 1
                    S = S - 1
                    nextShield = nextShield + step
                end
                insert(out, { r * sin(a), -r * cos(a), filter, 0, false })
            end
            left = left - ring
            k = k + 1
        end
        return out
    end
end
