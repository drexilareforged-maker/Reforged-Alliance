-- [reforged-rules] (ours, 2026-12-27; TODO 186, bug post 1586846467157663934: "Scathis have stealth field, but this is not
-- mentioned anywhere") The lines under a unit's name (Display.Abilities) say what it can do. The Reforged balance gives some
-- units a stealth field, a cloak, jamming or a way over water that the original unit did not have, without the line: each
-- gets it here, in the game's own words (so every language of the game has them). A line that is no longer true goes: jamming
-- the balance took away (the Cybran heavy gunship), personal stealth where there is a whole field now (the Monkeylord).
-- For the unit window and the build menu only: nothing in the simulation reads these lines.
local function Says(list, key)
    for _, a in list do
        if type(a) == 'string' and string.find(a, '<LOC ' .. key .. '>', 1, true) then return true end
    end
    return false
end

-- (an upgrade brings it: the upgrade's own text says so)
local function ByUpgrade(bp)
    return type(bp.Enhancements) == 'table'
end

local Lines = {
    { 'ability_stealthfield', 'Stealth Field', function(bp, i)
        return (i.RadarStealthField and (i.RadarStealthFieldRadius or 0) > 0) or (i.SonarStealthField and (i.SonarStealthFieldRadius or 0) > 0) end },
    { 'ability_personalstealth', 'Personal Stealth', function(bp, i)
        return (i.RadarStealth or i.SonarStealth) and not Says(bp.Display.Abilities, 'ability_stealthfield') end },
    { 'ability_cloak', 'Cloaking', function(bp, i) return i.Cloak or i.CloakField end },
    { 'ability_jamming', 'Jamming', function(bp, i) return i.JamRadius and i.JammerBlips and i.JammerBlips > 0 end },
    { 'ability_amphibious', 'Amphibious', function(bp, i)
        local m = bp.Physics and bp.Physics.MotionType
        return m == 'RULEUMT_Amphibious' and not Says(bp.Display.Abilities, 'ability_hover') end },
    { 'ability_hover', 'Hover', function(bp, i)
        local m = bp.Physics and bp.Physics.MotionType
        return (m == 'RULEUMT_Hover' or m == 'RULEUMT_AmphibiousFloating') and not Says(bp.Display.Abilities, 'ability_amphibious') end },
}

local function Drop(list, key)
    local had = false
    for n = table.getn(list), 1, -1 do
        if type(list[n]) == 'string' and string.find(list[n], '<LOC ' .. key .. '>', 1, true) then table.remove(list, n) had = true end
    end
    return had
end

rawget(_G, 'ReforgedBlueprintStep')('ability texts', function(bps)
    local ids, added = {}, ''
    for id, bp in (bps and bps.Unit) or {} do
        if type(id) == 'string' and type(bp) == 'table' and type(bp.Display) == 'table' and type(bp.Intel) == 'table' then table.insert(ids, id) end
    end
    table.sort(ids)
    for _, id in ids do
        local bp = bps.Unit[id]
        if not ByUpgrade(bp) then
            if type(bp.Display.Abilities) ~= 'table' then bp.Display.Abilities = {} end
            for _, l in Lines do
                if l[3](bp, bp.Intel) and not Says(bp.Display.Abilities, l[1]) then
                    table.insert(bp.Display.Abilities, '<LOC ' .. l[1] .. '>' .. l[2])
                    added = added .. ' ' .. id .. '=' .. l[1]
                end
            end
            local list, i = bp.Display.Abilities, bp.Intel
            if Says(list, 'ability_jamming') and not Lines[4][3](bp, i) and Drop(list, 'ability_jamming') then added = added .. ' ' .. id .. '-ability_jamming' end
            if Lines[1][3](bp, i) and Drop(list, 'ability_personalstealth') then added = added .. ' ' .. id .. '-ability_personalstealth' end
        end
    end
    -- (2026-12-28, TODO 213, bug post 1587056316218605578: the unit window's list of these lines as high as the screen, and broken from then
    -- on) A unit without any line has NO list, as in the original: the game's window takes an empty one for a list with a first line. Every
    -- unit, a mod's too.
    for id, bp in (bps and bps.Unit) or {} do
        if type(bp) == 'table' and type(bp.Display) == 'table' and type(bp.Display.Abilities) == 'table' and table.getn(bp.Display.Abilities) == 0 then
            bp.Display.Abilities = nil
        end
    end
    LOG('[reforged-rules] ability texts:' .. added)
end)
