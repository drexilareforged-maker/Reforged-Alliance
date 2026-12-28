-- [ui5] The coverage ring of a radar, sonar or omni sensor being placed, easy to see (ours, 2026-12-19; players' report PR-130 "a
-- radar should show its coverage radius when it is being placed"). The engine already draws it, as the original does (range_RenderBuild
-- in ui/user/range_rings.cpp: while a building is placed, the ring of each range overlay whose categories hold it, at the cursor,
-- measured on the blueprint), but in the overlay's own colour, which for Radar, Sonar and Omni is a dark teal, green or red at a
-- hair's thickness (rangeoverlayparams.lua): on the ground it is all but invisible. In a Reforged game, from the moment the
-- placing mode starts with a blueprint that has a radar, sonar or omni radius until it ends, the three overlays are given a bright
-- colour of their own hue and a thicker line (SetOverlayFilter again, as multifunction.lua sets them), then the game's values go back.
-- Interface only; a Vanilla game keeps the original's colours.
--
-- [ui8cmd] (2026-12-19; the players' 16.12 "radars are built one by one, so it's right to block the possibility in this way, to spread it
-- out", PR-134, read as: do not stack radars on each other) Three more things in the same placing mode, a Reforged game only:
--   1. Radar Spread Warning (Options, on at first): while a radar, sonar or omni is placed the engine also draws that filter's rings of
--      what the player already has (standing, half built, and ordered and not begun: range_RenderBuildCovered, range_rings.cpp
--      pass 1b), dim, in the filter's select colour; and the ring at the cursor turns yellow when over half of it lies inside one
--      of them, red when nearly all of it does. The building can still be placed. Checked five times a second from the rings the
--      program says it draws (moho64ui_RangeRings('scene')).
--   2. Spread Radars in a Row (Options, on at first): a row of radars, sonars or omnis dragged out stands as far apart as the coverage is
--      wide, the rings just touching (ui_SensorRowSpread 1, the build row of maui/worldview.cpp), in place of side by side.
--   3. Show Build Range When Placing (Options, on at first): the build range ring of the selected builders is drawn while any
--      building is placed, also with the Selection overlay off (range_RenderBuilderReach, pass 1c).
Active = false   -- (for the tests) the overlays are bright now
Last = {}        -- (for the tests) { name = { normal, outerNear, outerFar } } as sent last
local Bright = { Radar = 'ff30e0ff', Sonar = 'ff70ff30', Omni = 'ffff5050' }   -- (first byte: the glow, as the game's own: left 0 below)
local Kinds = { 'Radar', 'Sonar', 'Omni' }
-- (the colour of the rings of what is already there, RRGGBB: dim, of the hue of the kind; the cursor's ring is Bright)
local Dim = { Radar = '147a8a', Sonar = '3c8a1a', Omni = '8a2a2a' }
local Warn = { yellow = 'ffe020', red = 'ff2020' }
-- (the share of the new ring that lies inside one ring already there: yellow from, red from)
YellowFrom = 0.5
RedFrom = 0.85

local Prefs = import('/lua/user/prefs.lua')
local function Option(key)
    local ok, v = pcall(function() return Prefs.GetOption(key) end)
    if not ok or v == nil then return true end
    return v ~= 0 and v ~= false
end
function SpreadWarningOn() return Option('reforged_radar_spread_warning') end
function RowSpreadOn() return Option('reforged_radar_row_spread') end
function BuildRangeOn() return Option('reforged_build_range_placing') end

-- for the tests: what the watcher saw last: { cursor = n (rings at the cursor), covered = n, share = 0 to 1, level = 'none'|'yellow'|'red' }
Watched = { cursor = 0, covered = 0, share = 0, level = 'none' }
local colourLevel = {}   -- kind -> the level its cursor ring has now
local watching = 0       -- the watcher's own mark: a newer placing (or the end) stops an older one
ReachOn = false          -- (for the tests) the builders' reach ring is asked for
SpreadOn = false         -- (for the tests) the row spacing is asked for

local function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

-- whether a blueprint senses by radar, sonar or omni
function Senses(bp)
    local i = bp and bp.Intel
    if type(i) ~= 'table' then return false end
    return (tonumber(i.RadarRadius) or 0) > 0 or (tonumber(i.SonarRadius) or 0) > 0 or (tonumber(i.OmniRadius) or 0) > 0
end

-- (TODO 214) whether a row of it is spread out: what is made for sensing (radar, sonar, omni) only, a building or a sonar that
-- moves (the Seraphim's). Torpedo launchers and the experimentals have a sonar or a radar of their own beside their guns:
-- their row stands side by side.
function Spreads(bp)
    if not Senses(bp) then return false end
    local has = {}
    for _, c in bp.Categories or {} do has[c] = true end
    if not has.INTELLIGENCE then return false end
    return has.STRUCTURE or ((has.SONAR or has.MOBILESONAR) and not has.EXPERIMENTAL) or false
end

local function Send(name, normal, outerScale, select)
    local params = import('/lua/ui/game/rangeoverlayparams.lua').RangeOverlayParams
    local info = params and params[name]
    if not info or not SetOverlayFilter then return end
    SetOverlayFilter(name, info.Categories, normal or info.NormalColor, select or info.SelectColor, info.RolloverColor,
        info.Inner[1], info.Inner[2], info.Outer[1] * (outerScale or 1), info.Outer[2] * (outerScale or 1))

    Last[name] = { normal or info.NormalColor, info.Outer[1] * (outerScale or 1), info.Outer[2] * (outerScale or 1), select or info.SelectColor }
end

-- the area of the lens two circles of the radii a and b, their centres d apart, share
function LensArea(a, b, d)
    if a <= 0 or b <= 0 then return 0 end
    if d >= a + b then return 0 end
    if d <= math.abs(a - b) then
        local r = math.min(a, b)
        return math.pi * r * r
    end
    local x = math.acos(math.max(-1, math.min(1, (d * d + a * a - b * b) / (2 * d * a))))
    local y = math.acos(math.max(-1, math.min(1, (d * d + b * b - a * a) / (2 * d * b))))
    local c = 0.5 * math.sqrt(math.max(0, (-d + a + b) * (d + a - b) * (d - a + b) * (d + a + b)))
    return a * a * x + b * b * y - c
end

-- the share (0 to 1) of the circle { x, z, radius } that lies inside the most covering one of `rings`
function ShareCovered(ring, rings)
    local full = math.pi * ring.radius * ring.radius
    if full <= 0 then return 0 end
    local best = 0
    for _, other in rings do
        local dx, dz = other.x - ring.x, other.z - ring.z
        best = math.max(best, LensArea(ring.radius, other.radius, math.sqrt(dx * dx + dz * dz)) / full)
    end
    return math.min(1, best)
end

function LevelOf(share)
    if share >= RedFrom then return 'red' end
    if share >= YellowFrom then return 'yellow' end
    return 'none'
end

-- one look at the rings the program draws now: the colour of each kind's cursor ring by how much of it is already covered
function Check()
    if not Active or not moho64ui_RangeRings then return end
    local rings = moho64ui_RangeRings('scene')
    local cursor, covered, worst, count = {}, {}, 0, 0
    for _, r in rings or {} do
        if r.pass == 'build' and r.filter and not cursor[r.filter] then cursor[r.filter] = r end
        if r.pass == 'covered' and r.filter then
            covered[r.filter] = covered[r.filter] or {}
            table.insert(covered[r.filter], r)
            count = count + 1
        end
    end
    local seen = 0
    for _, name in Kinds do
        local ring = cursor[name]
        if ring then
            seen = seen + 1
            local share = ShareCovered(ring, covered[name] or {})
            worst = math.max(worst, share)
            local level = LevelOf(share)
            if colourLevel[name] ~= level then
                colourLevel[name] = level
                local info = import('/lua/ui/game/rangeoverlayparams.lua').RangeOverlayParams[name]
                local glow = info and string.sub(info.NormalColor, 1, 2) or '00'
                local rgb = level == 'none' and Bright[name] or Warn[level]
                Send(name, glow .. string.sub(rgb, level == 'none' and 3 or 1), 4, Last[name] and Last[name][4])
            end
        end
    end
    Watched = { cursor = seen, covered = count, share = worst, level = LevelOf(worst) }
end

local function Watch(mine)
    while Active and watching == mine do
        local ok, why = pcall(Check)
        if not ok then WARN("Reforged radar spread: " .. tostring(why)) end
        WaitSeconds(0.2)
    end
end

function Start(mode, data)
    if (mode ~= 'build' and mode ~= 'buildanchored') or type(data) ~= 'table' or not Reforged() then return end
    -- (ui8cmd, Show Build Range When Placing: the selected builders' reach, with any building)
    if BuildRangeOn() then
        ReachOn = true
        ConExecute("range_RenderBuilderReach true")
    end
    local bp = data.name and __blueprints[data.name]
    if not Senses(bp) then return end
    for _, name in Kinds do
        -- (the first byte is the glow amount: the game's own colour keeps its, the RRGGBB is ours)
        local info = import('/lua/ui/game/rangeoverlayparams.lua').RangeOverlayParams[name]
        local glow = info and string.sub(info.NormalColor, 1, 2) or '00'
        local covered = SpreadWarningOn()
        Send(name, glow .. string.sub(Bright[name], 3), 4, covered and (glow .. Dim[name]) or nil)
    end
    colourLevel = {}
    Active = true
    -- (ui8cmd: the rings of what is there already, the warning, and the row's spacing)
    if SpreadWarningOn() then
        ConExecute("range_RenderBuildCovered true")
        watching = watching + 1
        local mine = watching
        ForkThread(function() Watch(mine) end)
    end
    if RowSpreadOn() and Spreads(bp) then
        SpreadOn = true
        ConExecute("ui_SensorRowSpread 1")
    end
end

function End()
    watching = watching + 1
    if ReachOn then
        ReachOn = false
        ConExecute("range_RenderBuilderReach false")
    end
    if not Active then return end
    Active = false
    colourLevel = {}
    Watched = { cursor = 0, covered = 0, share = 0, level = 'none' }
    ConExecute("range_RenderBuildCovered false")
    if SpreadOn then
        SpreadOn = false
        ConExecute("ui_SensorRowSpread 0")
    end
    for _, name in Kinds do Send(name, nil, 1) end
end

-- [ui8cmd] The program keeps its console variables from one game to the next, so each game's start puts ours as that game has them: in
-- a Vanilla game the original's (all off), in a Reforged one the Options' "Order Lines Without Shift"; the placing rings' and the row's
-- are only on while a building is placed. (Called from our hook of /lua/ui/game/gamemain.lua, OnFirstUpdate.)
function SessionStart()
    local lines = 0
    if Reforged() then
        local ok, v = pcall(function() return Prefs.GetOption('reforged_order_lines') end)
        lines = ok and tonumber(v) or 0
        if lines ~= 1 and lines ~= 2 then lines = 0 end
    end
    ConExecute("ui_OrderLinesAlways " .. lines)
    ConExecute("ui_SensorRowSpread 0")
    ConExecute("range_RenderBuildCovered false")
    ConExecute("range_RenderBuilderReach false")
    return lines
end
