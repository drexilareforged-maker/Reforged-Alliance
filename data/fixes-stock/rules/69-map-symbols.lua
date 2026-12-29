-- [reforged-rules] (ours, 2026-12-26; TODO 91, players' reports) Map symbols that tell units apart. In the original the armoured
-- tier 3 bots have the light ones' symbol, the destroyers the Cooper's (a torpedo boat), and the storages those of the tier 1
-- generator and extractor, so nobody sees from above what is coming or what a base is made of. Here each gets a symbol the
-- game has already (/textures/ui/common/game/strategicicons, in all its forms: at rest, under the mouse, selected):
--   destroyers             the tier 2 warship with the gun's cross (no unit of the original uses it); the Cooper keeps the torpedo
--   the Mantis (TODO 239)  the tier 1 tank's, as the other factions' main tier 1 unit has; the Hunter keeps the light bot's
--   energy, mass storage   the building's mark without a tier (no unit of the original uses them): a lying wave, a box
-- [mapicons] (ours, 2026-12-27; wishes 181, 188) And symbols of our own (ui/data/mapicons, drawn by our script, found by the
-- interface at the game's place for symbols): the Percival and the Brick keep the bots' frame, with a sign each (with the tank's
-- diamond players took them for the Othuum); every experimental keeps the experimentals' circle and shows inside which one it is
-- (all seventeen were one empty circle); the Salvation keeps the tier 3 building's square, with three shells for its one.
-- The same for every faction. Only the symbol's name changes: nothing in the simulation reads it. A symbol another mod has
-- given the unit is left alone.
local Symbols = {
    icon_bot1_directfire = { to = 'icon_land1_directfire', ids = { 'url0107' } },
    icon_ship2_antinavy = { to = 'icon_ship2_directfire', ids = { 'ues0201', 'uas0201', 'urs0201', 'xss0201' } },
    icon_structure1_energy = { to = 'icon_structure_energy', ids = { 'ueb1105', 'uab1105', 'urb1105', 'xsb1105' } },
    icon_structure1_mass = { to = 'icon_structure_mass', ids = { 'ueb1106', 'uab1106', 'urb1106', 'xsb1106' } },
}
-- [mapicons] our own: { the original's symbol, ours }
local Own = {
    xel0305 = { 'icon_bot3_directfire', 'icon_bot3_reforged_percival' },
    xrl0305 = { 'icon_bot3_directfire', 'icon_bot3_reforged_brick' },
    xab2307 = { 'icon_structure3_artillery', 'icon_structure3_reforged_salvation' },
}
for id, name in {
    xab1401 = 'paragon', xsb2401 = 'yolona', ueb2401 = 'mavor', url0401 = 'scathis', xeb2402 = 'novax', xea0002 = 'satellite',
    uaa0310 = 'czar', xsa0402 = 'ahwassa', ura0401 = 'ripper', uel0401 = 'fatboy', url0402 = 'monkeylord', xrl0403 = 'megalith',
    ual0401 = 'colossus', xsl0401 = 'ythotha', xsl0402 = 'othuy', ues0401 = 'atlantis', uas0401 = 'tempest',
} do
    Own[id] = { 'icon_experimental_generic', 'icon_experimental_reforged_' .. name }
end
rawget(_G, 'ReforgedBlueprintStep')('map symbols', function(bps)
    local units = (bps and bps.Unit) or {}
    local n = 0
    for was, new in Symbols do
        for _, id in new.ids do
            local bp = units[id]
            if type(bp) == 'table' and type(bp.StrategicIconName) == 'string' and string.lower(bp.StrategicIconName) == was then
                bp.StrategicIconName = new.to
                n = n + 1
            end
        end
    end
    for id, name in Own do
        local bp = units[id]
        if type(bp) == 'table' and type(bp.StrategicIconName) == 'string' and string.lower(bp.StrategicIconName) == name[1] then
            bp.StrategicIconName = name[2]
            n = n + 1
        end
    end
    return n
end)
