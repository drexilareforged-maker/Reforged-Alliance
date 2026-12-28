-- LOUD AI for Reforged: the units' labels (categories) as LOUD's AI knows them.
-- /moho64ui/loud/cats.lua
--
-- LOUD gives the game's own units other categories than the game does, and its AI chooses, counts and targets units by
-- them. 709 of the 1,296 unit filters in its files matched other units here than in LOUD, 31 matched none: no submarines,
-- no amphibious groups, no bombardment ships; an air pad is tech 2 there and tech 1 here, so its engineers went on building
-- pads for ever, and a transport low on fuel (it may use pads above tech 1 only) waited for good. So the AI's files get this
-- table as their 'categories': a name below is the game's category with LOUD's differences for the units both games have;
-- every other name is the game's. The blueprints and every other script keep the game's categories.
-- The lists are facts read from LOUD 8.26 running on this engine (work/loudmon; credit in CREDITS).

-- { name, units LOUD adds, units LOUD leaves out }
local Differences = {
    { 'AIR', [[ura0001]], [[]] },
    { 'AMPHIBIOUS', [[
        dal0310 ual0101 ual0201 ual0205 ual0307 ual0401 uel0203 uel0401 url0203 url0402 xal0203 xel0305 xrl0305 xrl0403 xsl0103
        xsl0203 xsl0205 xsl0303 xsl0307 xsl0401 xsl0402]], [[]] },
    { 'ANTIAIR', [[]], [[
        uaa0310 uas0202 uas0303 ues0202 ues0401 urs0103 urs0202 urs0303 xaa0305 xsa0402 xss0202 xss0303 xss0304]] },
    { 'ANTIARTILLERY', [[uab5103]], [[]] },
    { 'ANTIMISSILE', [[]], [[
        uas0202 uas0302 uas0303 ues0202 ues0302 url0303 urs0202 urs0302 urs0303 xas0306 xes0307 xss0202 xss0302 xss0303]] },
    { 'ANTINAVY', [[]], [[
        uas0201 uas0203 uas0401 ues0201 ues0203 ues0401 url0203 urs0201 urs0203 urs0304 xas0204 xes0307 xrl0305 xrs0204
        xsl0303 xss0201 xss0203 xss0304]] },
    { 'ANTITELEPORT', [[ual0001 uel0001 url0001 xsl0001]], [[]] },
    { 'ARTILLERY', [[]], [[uel0401]] },
    { 'BATTLESHIP', [[]], [[uas0401 xas0306 xes0307]] },
    { 'BOMBARDMENT', [[uas0302 ues0302 urs0302 xas0306 xss0302]], [[]] },
    { 'BOMBER', [[]], [[dea0202 uaa0204 uea0204 ura0204 xaa0306 xsa0204]] },
    { 'CANNOTUSEAIRSTAGING', [[daa0206 xsa0402]], [[]] },
    { 'CARRIER', [[]], [[uas0401]] },
    { 'CONSTRUCTION', [[]], [[uel0401]] },
    { 'COUNTERINTELLIGENCE', [[]], [[ues0103 ues0305 ura0302 ura0303 ura0304 ura0401 url0402 xra0305 xrb2308 xrs0205 xsl0101]] },
    { 'CRUISER', [[xas0306 xes0307]], [[]] },
    { 'DEFENSE', [[]], [[uab5101 ual0307 ueb5101 uel0307 urb5101 xes0205 xsb5101 xsl0307]] },
    { 'DEFENSIVEBOAT', [[uas0102]], [[]] },
    { 'DIRECTFIRE', [[]], [[
        dal0310 uaa0310 ual0001 ual0101 uas0103 uas0201 uas0202 uas0401 uel0001 uel0101 ues0202 ues0203 url0001 urs0203 xsl0001
        xsl0101 xsl0401 xss0103 xss0201 xss0203]] },
    { 'DRAGBUILD', [[uab3101 uab4203 ueb4203 urb4203 xsb4203]], [[
        uab0201 uab0202 uab0203 uab0301 uab0302 uab0303 uab1103 uab1202 uab1302 ueb0201 ueb0202 ueb0203 ueb0301 ueb0302
        ueb0303 ueb1103 ueb1202 ueb1302 urb0201 urb0202 urb0203 urb0301 urb0302 urb0303 urb1103 urb1202 urb1302 xab1401
        xeb0204 xrb0204 xrb0304 xsb0201 xsb0202 xsb0203 xsb0301 xsb0302 xsb0303 xsb1103 xsb1202 xsb1302 xsb2401]] },
    { 'ECONOMIC', [[]], [[ual0001 uel0001 url0001 xsl0001]] },
    { 'ENERGYPRODUCTION', [[]], [[ual0001 ual0301 uel0001 uel0301 url0001 url0301 xsl0001 xsl0301]] },
    { 'EXPERIMENTAL', [[]], [[xea0002]] },
    { 'FACTORY', [[uaa0310 uas0303 uas0401 uel0401 ues0401 urs0303 xss0303]], [[xrl0002 xrl0003 xrl0004 xrl0005]] },
    { 'HIGHALTAIR', [[]], [[xea0002]] },
    { 'INDIRECTFIRE', [[xsl0401]], [[ueb2401 url0401 xsl0305 xss0202 xss0303]] },
    { 'INSIGNIFICANTUNIT', [[uab5102 uab5103 urb5102 urb5103 xea3204 xrl0002 xrl0003 xrl0004 xrl0005 xsb5102]], [[]] },
    { 'INTELLIGENCE', [[]], [[
        uab4203 ual0101 uas0103 uas0401 ueb4203 uel0101 uel0103 ues0103 ues0401 urb4203 url0101 url0306 url0402 urs0103
        urs0303 xsb4203 xsl0101 xss0103]] },
    { 'LIGHTBOAT', [[]], [[uas0102]] },
    { 'MASSFABRICATION', [[xab1401]], [[]] },
    { 'MASSPRODUCTION', [[]], [[ual0001 ual0301 uel0001 uel0301 url0001 url0301 xsl0001 xsl0301]] },
    { 'MOBILE', [[]], [[uas0305 ues0305 urs0305 xsb3202]] },
    { 'NAVAL', [[]], [[uas0305 ues0305 urs0305 xsb3202]] },
    { 'OVERLAYRADAR', [[uaa0303 uas0305 uea0303 ues0305 ura0303 ura0401 urs0305 xaa0202 xrl0403 xsa0303 xsa0402]], [[xea0002 xrs0205]] },
    { 'OVERLAYSONAR', [[xel0209]], [[
        uaa0101 uas0202 uas0302 uas0303 uea0101 ues0202 ues0302 ura0101 urb2205 urs0202 urs0303 xea0002 xrs0205 xsa0101
        xss0202 xss0302]] },
    { 'RADAR', [[]], [[uaa0302 uas0103 uea0302 uel0101 ues0103 ues0401 ura0302 url0101 urs0103 xsa0302 xsl0101 xss0103]] },
    { 'REPAIR', [[urs0202 urs0303 xeb0104 xeb0204]], [[xrl0403]] },
    { 'SHIELD', [[]], [[uel0401 xea0306]] },
    { 'SILO', [[]], [[ual0111 uel0111 ues0202 url0111 xel0306 xsl0001 xsl0111 xss0202 xss0303]] },
    { 'SNIPER', [[xal0305 xsl0305]], [[]] },
    { 'SONAR', [[]], [[uas0103 ues0103 ura0302 url0402 urs0103 xea0002 xrl0403 xss0103]] },
    { 'SORTSTRATEGIC', [[
        uab4201 uab4202 uab4301 uab4302 ueb4201 ueb4202 ueb4301 ueb4302 urb4201 urb4202 urb4204 urb4206 urb4302 xsb4201
        xsb4202 xsb4301 xsb4302]], [[uab0304 uab2302 uab2303 ueb0304 ueb2302 ueb2303 urb0304 urb2302 urb2303 xsb0304 xsb2302 xsb2303]] },
    { 'STRATEGIC', [[]], [[uab2303 ueb2303 urb2303 url0401 xab1401 xsb2303]] },
    { 'STRUCTURE', [[uas0305 ues0305 urs0305 xsb3202]], [[]] },
    { 'SUBMARINE', [[uas0203 uas0401 ues0203 urs0203 xas0204 xrs0204 xss0203 xss0304]], [[]] },
    { 'SUBMERSIBLE', [[url0203 xel0305 xrl0305 xsl0303 xsl0401]], [[xrb2308 xsb3202]] },
    { 'TECH1', [[uea0003 ura0001 xea3204]], [[uab5202 ueb5202 urb5202 xsb5202]] },
    { 'TECH2', [[uab5202 ueb5202 urb4206 urb5202 xsb5202]], [[xea3204 xrb0304]] },
    { 'TECH3', [[xea0002 xrb0304]], [[uea0003 urb4206]] },
    { 'TORPEDOBOMBER', [[uaa0204 uea0204 ura0204 xaa0306 xsa0204]], [[]] },
}

local function Units(list)
    local sum
    for id in string.gfind(list, '%S+') do
        local c = categories[id]
        if c then sum = sum and (sum + c) or c end
    end
    return sum
end

-- Units LOUD does not have (Reforged's own, a mod's) that cross water on the ground: AMPHIBIOUS too, but not the builders
-- and commanders, which LOUD leaves out.
local function OtherAmphibious(known)
    local sum
    local fighters = categories.LAND * categories.MOBILE - categories.ENGINEER - categories.COMMAND - categories.SUBCOMMANDER
    local ids = EntityCategoryGetUnitList(fighters)
    table.sort(ids)
    for _, id in ids do
        local motion = __blueprints[id].Physics and __blueprints[id].Physics.MotionType
        if (motion == 'RULEUMT_Hover' or motion == 'RULEUMT_Amphibious' or motion == 'RULEUMT_AmphibiousFloating')
            and not string.find(known, id, 1, true) then
            sum = sum and (sum + categories[id]) or categories[id]
        end
    end
    return sum
end

local view
local parsed = {}

-- The table the AI's files use as 'categories'
function View()
    if view then return view end
    view = {}
    local none = categories.ALLUNITS - categories.ALLUNITS
    for _, d in Differences do
        local name, more, less = d[1], Units(d[2]), Units(d[3])
        local c = categories[name] or none
        if name == 'AMPHIBIOUS' then
            local other = OtherAmphibious(d[2])
            if other then c = c + other end
        end
        if more then c = c + more end
        if less then c = c - less end
        view[name] = c
    end
    setmetatable(view, { __index = categories })
    return view
end

-- The AI's files use this as 'ParseEntityCategory': categories written as text ('ECONOMIC', 'STRUCTURE -ECONOMIC, NAVAL MOBILE'),
-- which its lists of targets are. The engine's own reads the game's labels, where a commander is ECONOMIC and a wall is DEFENSE.
-- Read as the engine reads them: names between commas are cut with each other, the pieces are added, a name nobody knows is skipped.
function Parse(text)
    if parsed[text] then return parsed[text] end
    local known, sum = View(), nil
    for piece in string.gfind(text, '[^,]+') do
        local part
        for name in string.gfind(piece, '[^ ]+') do
            local c = known[name]
            if c then part = part and (part * c) or c end
        end
        if part then sum = sum and (sum + part) or part end
    end
    parsed[text] = sum or (categories.ALLUNITS - categories.ALLUNITS)
    return parsed[text]
end
