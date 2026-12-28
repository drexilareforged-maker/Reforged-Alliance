-- LOUD AI for Reforged: the formation shapes its groups are ordered into. The code is written for this project (MIT); the rows of
-- the two block shapes (which kind of unit stands where) and their distances are the LOUD project's (credit in CREDITS).
-- /moho64ui/loud/formations.lua. The engine asks this file instead of /lua/formations.lua for the units of a LOUD army
-- (src/sim/formation.cpp), so players and the other AIs keep the game's own two shapes. LOUD's game has six names; the
-- original game knows AttackFormation and GrowthFormation only and moves a group with any other name as a loose crowd.
-- All six are worked out here to the same places as in LOUD's game: two blocks in rows (attack: wide, tanks first; growth:
-- narrow), a square, rings, and two kinds of circles. (work/loudmon/orders/shapes3.lua compares them place by place.)
-- A shape gives one entry a unit: { x, z, which units, row, turn with the group }. The units come numbered from 0.

local categories = import('/moho64ui/loud/cats.lua').View() -- the units' labels as LOUD's AI knows them

SurfaceFormations = { 'AttackFormation', 'GrowthFormation', 'ScatterFormation', 'BlockFormation', 'LOUDClusterFormation', 'DMSCircleFormation' }
AirFormations = { 'AttackFormation', 'GrowthFormation', 'ScatterFormation', 'BlockFormation', 'LOUDClusterFormation', 'DMSCircleFormation' }
ComboFormations = { 'AttackFormation', 'GrowthFormation', 'ScatterFormation', 'BlockFormation', 'DMSCircleFormation' }

-- on the way: planes the first shape of the list at once, the others the second; at the end the shape they came in
function PickBestTravelFormationIndex(typeName, distance)
    if typeName == 'AirFormations' then return 0 end
    return 1
end
function PickBestFinalFormationIndex(typeName, distance) return -1 end

local TURN = 6.28 -- (a full turn as LOUD's game counts it)
local getn, floor, ceil, mod, sin, cos, max = table.getn, math.floor, math.ceil, math.mod, math.sin, math.cos, math.max

local function Count(units)
    local n = 0
    for _ in units do n = n + 1 end
    return n
end

local function OnCircle(places, radius, part)
    local a = TURN * part
    table.insert(places, { radius * sin(a), radius * cos(a), categories.ALLUNITS, 0, false })
end

-- ---- the two blocks in rows ----------------------------------------------------------------------------------------
-- A block is a list of rows; a letter is a place and says which units are wanted there first (Wants). A row is filled from
-- the middle outwards, right before left; a place nobody is left for stays empty; after the last row the block starts again.

-- the kinds of land units (a unit counts for the first one it fits)
local LAND = categories.LAND
local Direct = (categories.DIRECTFIRE - categories.CONSTRUCTION) * LAND
local Guns = (categories.ARTILLERY + categories.INDIRECTFIRE - categories.ANTIAIR) * LAND
local Builders = (categories.COMMAND + categories.CONSTRUCTION + categories.ENGINEER) * LAND - categories.EXPERIMENTAL
local Flak = (categories.ANTIAIR - (categories.EXPERIMENTAL + categories.DIRECTFIRE)) * LAND
local Eyes = ((categories.RADAR + categories.COUNTERINTELLIGENCE) - categories.DIRECTFIRE + categories.SCOUT) * LAND
local AntiMissile2, AntiMissile3 = categories.ANTIMISSILE * categories.TECH2, categories.ANTIMISSILE * categories.TECH3
local Bots, Tanks = Direct * categories.BOT - categories.SCOUT, Direct - categories.BOT - categories.SCOUT
local LandKinds = {
    { 'exp', Direct * categories.EXPERIMENTAL },
    { 'tank3', Tanks * categories.TECH3 }, { 'bot3', Bots * categories.TECH3 },
    { 'tank2', Tanks * categories.TECH2 }, { 'bot2', Bots * categories.TECH2 },
    { 'tank1', Tanks * categories.TECH1 }, { 'bot1', Bots * categories.TECH1 },
    { 'gun1', Guns * categories.TECH1 }, { 'gun2', Guns * categories.TECH2 }, { 'gun3', Guns * (categories.TECH3 + categories.EXPERIMENTAL) },
    { 'flak', Flak }, { 'shield', categories.SHIELD * LAND }, { 'build', Builders }, { 'eyes', Eyes },
    { 'tmd', AntiMissile2 * LAND }, { 'smd', AntiMissile3 * LAND },
    { 'rest', LAND - (Direct + Builders + Guns + Flak + Eyes + categories.SHIELD + AntiMissile3) },
}
local ShipKinds = {
    { 'light', categories.LIGHTBOAT }, { 'frigate', categories.FRIGATE }, { 'cruiser', categories.CRUISER }, { 'destroyer', categories.DESTROYER },
    { 'battleship', categories.BATTLESHIP }, { 'carrier', categories.CARRIER }, { 'sonar', categories.MOBILESONAR + categories.DEFENSIVEBOAT },
    { 'rest', categories.NAVAL - (categories.LIGHTBOAT + categories.FRIGATE + categories.SUBMARINE + categories.DESTROYER + categories.CRUISER
        + categories.BATTLESHIP + categories.CARRIER + categories.DEFENSIVEBOAT + categories.MOBILESONAR) },
}
local SubKinds = { { 'sub', categories.SUBMARINE } }
local Lifters = categories.AIR * categories.TRANSPORTFOCUS
local LiftKinds = { { 't1', Lifters * categories.TECH1 }, { 't2', Lifters * categories.TECH2 }, { 't3', Lifters * categories.TECH3 }, { 't4', Lifters * categories.EXPERIMENTAL } }
local PlaneKinds = { { 'plane', categories.AIR - categories.EXPERIMENTAL - categories.TRANSPORTFOCUS + categories.uea0203 }, { 'big', categories.AIR * categories.EXPERIMENTAL - categories.TRANSPORTFOCUS } }

local function List(...)
    local out = {}
    for i = 1, arg.n do for w in string.gfind(arg[i], '%w+') do table.insert(out, w) end end
    return out
end
local direct, guns, eyes, shields = 'tank3 bot3 tank2 bot2 tank1 bot1', 'gun1 gun2 gun3', 'eyes tmd smd', 'shield tmd'
local LandWants = {
    D = List('exp', direct, guns, 'flak', shields, 'build', eyes, 'rest'),
    S = List(shields, 'flak', guns, direct, eyes, 'build', 'rest'),
    A = List('flak', direct, guns, shields, eyes, 'build', 'rest'),
    R = List(guns, 'flak', direct, shields, eyes, 'build', 'rest'),
    U = List(eyes, 'flak', direct, guns, shields, 'build', 'rest'),
}
local SeaWants = {
    ['.'] = {},
    f = List('frigate light'),
    F = List('frigate light destroyer rest'),
    D = List('destroyer cruiser rest'),
    C = List('cruiser destroyer battleship sonar rest'),
    B = List('battleship cruiser destroyer carrier sonar frigate light rest'),
    K = List('carrier battleship cruiser destroyer sonar rest'),
    o = List('sonar rest'),
    O = List('sonar frigate light destroyer cruiser battleship carrier rest'),
    s = List('sub'),
}
local LiftWants = { T = List('t1 t2 t3 t4') }

-- { up to so many units, distance from unit to unit, rows }
local LandAttack = {
    { 16, 1.2, { 'DDDDDDDD', 'UASRRSAU' } },
    { 27, 1.2, { 'RDRDRDRDR', 'ASDRURDSA' } },
    { 30, 1.1, { 'DDDDDDDDDD', 'DSUDSADUSD', 'DARRARRRAD', 'DSUDSADUSD' } },
    { 48, 1.02, { 'DDDDDDDDDDDD', 'DSUDSDDSDUSD', 'DADDAUDADDAD', 'ASARSRUSRASA' } },
    { 70, 0.96, { 'DDDDDDDDDDDDDD', 'DSDUSDSDDSUDSD', 'DADADUDDDDADAD', 'ADSDUDSDDUDASA', 'RARRARRRRARRAR' } },
    { 96, 0.92, { 'DDDDDDDDDDDDDDDD', 'DSDUSDSDDSUDSD', 'DADDADDDADDADDAD', 'DSUASASDSADSAUSD', 'DADDUDDDADDUDDAD', 'ARRARRARRARRARRA' } },
    { 126, 0.90, { 'DDDDDDDDDDDDDDDDDD', 'USDDSDDSDDSDDSDDSU', 'DADDADDADDADDADDAD', 'ASDASDASDASDASDASD', 'UADDADDADDADDADDAU', 'ASDASDASDASDASDASD', 'RARRARRARRARARRARR' } },
    { 160, 0.84, { 'DDDDDDDDDDDDDDDDDDDD', 'USDDSDDSDSDDSDDSDDSU', 'DADDADDADDADDADDADDA', 'ASDASDASDSADSADSADSA', 'UADDADDADDADDADDADAU', 'ASDASDASDSADSADSADSA', 'DADDARRARRARRARRADDD', 'ASRASRASRSARSARSARSA' } },
}
LandAttack[9] = { false, 0.82, LandAttack[8][3] }
local LandGrowth = {
    { 6, 0.8, { 'DDD', 'DDD' } },
    { 16, 0.8, { 'DDDD', 'USSU', 'USSU', 'ARRA' } },
    { 25, 0.8, { 'DDDDD', 'DSUSD', 'USDSU', 'DSUSD', 'ARDRA' } },
    { 36, 0.8, { 'DDDDDD', 'DSUDSD', 'UADDAU', 'ASRRSA', 'DSUDSD', 'DARRAD' } },
    { 42, 0.8, { 'DDDDDDD', 'DSDDDSD', 'UADDADU', 'ASARSAD', 'DARRARD', 'URRARRU' } },
    { 56, 0.8, { 'DDDDDDDD', 'DDSDDSDD', 'DUADDAUD', 'DASDDSAD', 'DRARRARD', 'UASRRSAU', 'DRARRARD' } },
    { false, 0.8, { 'DDDDUDDDD', 'DDSDADSDD', 'DUADSDAUD', 'DASDUDSAD', 'DRARSRARD', 'UASRURSAU', 'DRARSRARD', 'DRARSRARD' } },
}
local SeaAttack = {
    { 12, 0.9, { '.f.f.', 'F.F.F', '.D.D.', 'DOKOD', '.B.B.' }, 0.35 },
    { 28, 0.9, { 'f..f..f', '.DoD.D.', 'FOCOCOF', '.B.B.B.', 'F.K.B.F', '.DODOD.' }, 0.3 },
    { false, 0.9, { '.', 'f...f...f', '.DOC.COD.', 'f.C.B.C.f', 'oDoB.BoDo', 'F.D.K.D.F', 'OCOB.BOCO', 'FoB.B.BoF', 'OBOKOKOBO' }, 0.28 },
}
local SeaGrowth = {
    { 12, 0.9, { 'f', 'fof', 'F.D.F', 'fOC.COf', 'D.B.C' }, 0.3 },
    { 24, 0.9, SeaAttack[2][3], 0.3 },
    SeaAttack[3],
}
local SubAttack = {
    { 3, 0.7, { 's.s', '.s.' }, 0.25 }, { 6, 0.7, { 's.s.s', '.s.s.' }, 0.25 },
    { false, 0.7, { 'sssssssss', 'sssssssss' }, 0.5 },
}
local SubGrowth = {
    SubAttack[1], SubAttack[2],
    { 10, 0.7, { '.s.s.s.', 's.s.s.s', '.s.s.s.' }, 0.25 },
    { false, 0.7, { '.s.s.s.', 's.s.s.s', '.s.s.s.', 's.s.s.s' }, 0.25 },
}
local Lift = {
    { 4, 0.8, { 'TT', 'TT' }, 1 }, { 9, 0.8, { 'TTT', 'TTT', 'TTT' }, 1 }, { 16, 0.8, { 'TTTT', 'TTTT', 'TTTT', 'TTTT' }, 1 },
    { false, 0.8, { 'TTTTT', 'TTTTT', 'TTTTT', 'TTTTT', 'TTTTT' }, 1 },
}

local function Sort(units, kinds)
    local n = { total = 0 }
    for _, k in kinds do n[k[1]] = 0 end
    for _, u in units do
        if not u.Dead then
            for _, k in kinds do
                if EntityCategoryContains(k[2], u) then
                    n[k[1]] = n[k[1]] + 1
                    n.total = n.total + 1
                    break
                end
            end
        end
    end
    return n
end

-- `size`: the number the block is chosen by
local function Fill(places, units, kinds, wants, blocks, size)
    if units.total <= 0 then return end
    local block
    for _, b in blocks do
        block = b
        if b[1] and size <= b[1] then break end
    end
    local wide, rows, gap = block[2], block[3], block[4] or 0
    local what = {}
    for _, k in kinds do what[k[1]] = k[2] end
    local left, depth, row, idle = units.total, 0, 1, 0
    while left > 0 and idle <= getn(rows) do
        local line = rows[row]
        local len = string.len(line)
        local middle, before = ceil(len / 2), left
        for col = 1, len do
            local side = floor(col / 2)
            local right = mod(col, 2) == 0
            local at = right and middle + side or middle - side
            for _, kind in wants[string.sub(line, at, at)] do
                if units[kind] > 0 then
                    local x = side
                    if mod(len, 2) == 0 then x = ceil(col / 2) - 0.5 end
                    if not right then x = -x end
                    units[kind] = units[kind] - 1
                    left = left - 1
                    table.insert(places, { x * wide, -depth, what[kind], row - 1, true })
                    break
                end
            end
            if left == 0 then return end
        end
        idle = left == before and idle + 1 or 0
        row = row + 1
        depth = depth + 1 + gap
        if row > getn(rows) then
            row = 1
            depth = depth - gap
        end
    end
end

-- planes: wedges of five, three wedges beside each other, then two, then three ...; experimentals the same from the front again
local function Wedges(places, n, what)
    local depth, wide, col, k = 0, 3, 1, 0
    for i = 1, n do
        if k == 5 then
            k = 0
            col = col + 1
            if col > wide then
                col, wide, depth = 1, 5 - wide, depth + 1.5
            end
        end
        k = k + 1
        local off = floor(k / 2) * 0.375
        local x = mod(k, 2) == 0 and -off or off
        local block = floor(col / 2) * 2
        if mod(col, 2) == 1 then block = -block end
        table.insert(places, { (x + block - (wide == 3 and 1 or 2)) * 1.15, (-off - depth) * 1.15, what, 0, true })
    end
end

local function Rows(units, growth)
    local places = {}
    local land, ships, subs = Sort(units, LandKinds), Sort(units, ShipKinds), Sort(units, SubKinds)
    local planes, lifters = Sort(units, PlaneKinds), Sort(units, LiftKinds)
    Fill(places, land, LandKinds, LandWants, growth and LandGrowth or LandAttack, land.total)
    local below = subs.total
    Fill(places, subs, SubKinds, SeaWants, growth and SubGrowth or SubAttack, below)
    Fill(places, ships, ShipKinds, SeaWants, growth and SeaGrowth or SeaAttack, growth and ships.total or ships.total + below)
    for _, k in PlaneKinds do Wedges(places, planes[k[1]], k[2]) end
    Fill(places, lifters, LiftKinds, LiftWants, Lift, lifters.total)
    return places
end

function AttackFormation(units) return Rows(units, false) end
function GrowthFormation(units) return Rows(units, true) end

-- ---- the four others ---------------------------------------------------------------------------------------------------

-- a square, 1.5 from unit to unit, row after row, the biggest units (wider than 2.75) in the last ones; it turns with the
-- group. (Places are given in the order of the units' numbers as the table has them, as LOUD's does: the order counts.)
function BlockFormation(units)
    local places, few, big, s, b = {}, {}, {}, 0, 0
    for _, u in units do
        if u:GetFootPrintSize() > 2.75 then big[b] = true b = b + 1 else few[s] = true s = s + 1 end
    end
    local n = s + b
    local wide = ceil(math.sqrt(n))
    local left, front = floor(wide * 0.5), floor(n / wide * 0.5)
    local function Place(i)
        local row = floor(i / wide)
        table.insert(places, { (mod(i, wide) - left) * 1.5 + 1, (front - row) * 1.5, categories.ALLUNITS, row, true })
    end
    for i in few do Place(i) end
    for i in big do Place(s + i) end
    return places
end

-- one circle, wider with more units
function DMSCircleFormation(units)
    local places, n = {}, Count(units)
    for i in units do OnCircle(places, max(1.0, n * 0.2), i / n) end
    return places
end

-- one unit in the middle, rings of 6, 12, 18 ... around it; the last ring spreads what is left
function LOUDClusterFormation(units)
    local places, n = {}, Count(units)
    local left, ring, inRing, radius, k = n, 0, 1, 0, 0
    for i = 1, n do
        OnCircle(places, radius, k / inRing)
        k = k + 1
        if k == inRing then
            left = left - inRing
            ring = ring + 1
            inRing = ring * 6
            radius = inRing * 0.14
            if inRing > left then inRing = left end
            k = 0
        end
    end
    return places
end

-- wide open rings, 3 apart (ships 8)
function ScatterFormation(units)
    local places, step = {}, 3
    for _, u in units do
        if not u.Dead and EntityCategoryContains(categories.NAVAL * categories.MOBILE, u) then step = 8 break end
    end
    local radius, inRing, k = step, 5, 1
    for _ in units do
        if k == inRing then inRing = inRing + 5 radius = radius + step k = 1 end
        OnCircle(places, radius, k / inRing)
        k = k + 1
    end
    return places
end

-- a group's guards (the engine's own call, for those who guard one of its units): the same rings, 10 to the side; the engine
-- takes the places' mean away again
function GuardFormation(units)
    local places = ScatterFormation(units)
    for _, p in places do p[1] = p[1] - 10 end
    return places
end
