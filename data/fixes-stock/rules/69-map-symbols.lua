-- [reforged-rules] (ours, 2026-12-26; TODO 91, players' reports) Map symbols that tell units apart. In the original the armoured
-- tier 3 bots have the light ones' symbol, the destroyers the Cooper's (a torpedo boat), and the storages those of the tier 1
-- generator and extractor, so nobody sees from above what is coming or what a base is made of. Here each gets a symbol the
-- game has already (/textures/ui/common/game/strategicicons, in all its forms: at rest, under the mouse, selected):
--   Percival, Brick        the diamond of the heavy tier 3 tank, which the Seraphim's Othuum has in the original
--   destroyers             the tier 2 warship with the gun's cross (no unit of the original uses it); the Cooper keeps the torpedo
--   energy, mass storage   the building's mark without a tier (no unit of the original uses them): a lying wave, a box
-- The same for every faction. Only the symbol's name changes: nothing in the simulation reads it. A symbol another mod has
-- given the unit is left alone.
local Symbols = {
    icon_bot3_directfire = { to = 'icon_land3_directfire', ids = { 'xel0305', 'xrl0305' } },
    icon_ship2_antinavy = { to = 'icon_ship2_directfire', ids = { 'ues0201', 'uas0201', 'urs0201', 'xss0201' } },
    icon_structure1_energy = { to = 'icon_structure_energy', ids = { 'ueb1105', 'uab1105', 'urb1105', 'xsb1105' } },
    icon_structure1_mass = { to = 'icon_structure_mass', ids = { 'ueb1106', 'uab1106', 'urb1106', 'xsb1106' } },
}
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
    return n
end)
