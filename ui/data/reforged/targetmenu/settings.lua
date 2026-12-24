-- The options, presets and keys of Target Priority Menu.
local Opts = import('/moho64ui/reforged/targetmenu/opts.lua')

Rows = {
    { key = 'tpm_panel', title = 'Target Priority Menu', default = 1,
      tip = "The small button with the present target priority while units that can shoot are selected. Click it for the menu, drag it with the middle mouse button. Reforged games only." },
}

-- What a preset shoots first, in this order; a unit's own list follows. An entry: every word must fit, a word with a
-- minus must not. After the presets of Advanced Target Priorities.
Presets = {
    { id = 'ACU', name = 'Commander', list = { 'COMMAND' } },
    { id = 'SACU', name = 'Support Cmd', list = { 'SUBCOMMANDER' } },
    { id = 'Units', name = 'Units', list = { 'MOBILE DIRECTFIRE TECH3 -ENGINEER', 'MOBILE DIRECTFIRE TECH2 -ENGINEER', 'MOBILE TECH1 -ENGINEER -ANTIAIR' } },
    { id = 'EXP', name = 'Experimental', list = { 'EXPERIMENTAL' } },
    { id = 'MArty', name = 'Artillery', list = { 'xal0305', 'xsl0305', 'dal0310', 'MOBILE ARTILLERY TECH3', 'MOBILE INDIRECTFIRE SILO TECH3', 'MOBILE INDIRECTFIRE SILO TECH2', 'MOBILE ARTILLERY' } },
    { id = 'Engies', name = 'Engineers', list = { 'ENGINEER MOBILE TECH3 -COMMAND', 'ENGINEER MOBILE TECH2', 'ENGINEER MOBILE TECH1', 'ENGINEERSTATION' } },
    { id = 'PD', name = 'Point Def.', list = { 'TECH3 DEFENSE DIRECTFIRE STRUCTURE', 'DEFENSE DIRECTFIRE STRUCTURE', 'DEFENSE ANTINAVY TECH3', 'DEFENSE ANTINAVY TECH2', 'DEFENSE ANTINAVY' } },
    { id = 'Shields', name = 'Shields', list = { 'SHIELD' } },
    { id = 'MslDef', name = 'Missile Def.', list = { 'TECH3 STRUCTURE ANTIMISSILE', 'STRUCTURE ANTIMISSILE' } },
    { id = 'Mass', name = 'Mass', list = { 'MASSFABRICATION STRUCTURE TECH2', 'MASSEXTRACTION STRUCTURE TECH3', 'MASSFABRICATION STRUCTURE TECH3', 'MASSEXTRACTION STRUCTURE TECH2', 'MASSEXTRACTION' } },
    { id = 'Volatile', name = 'Power', list = { 'MASSFABRICATION STRUCTURE', 'ENERGYPRODUCTION STRUCTURE TECH3', 'ENERGYPRODUCTION STRUCTURE TECH2', 'ENERGYSTORAGE', 'ENERGYPRODUCTION STRUCTURE' } },
    { id = 'Factory', name = 'Factories', list = { 'TECH3 STRUCTURE FACTORY', 'TECH2 STRUCTURE FACTORY', 'TECH1 STRUCTURE FACTORY' } },
    { id = 'AAFighter', name = 'Anti-air', list = { 'AIR ANTIAIR -GROUNDATTACK -EXPERIMENTAL', 'AIR ANTIAIR', 'MOBILE ANTIAIR LAND', 'STRUCTURE DEFENSE ANTIAIR' } },
    { id = 'BmbrGS', name = 'Bombers', list = { 'AIR BOMBER TECH3', 'AIR BOMBER', 'AIR GROUNDATTACK -EXPERIMENTAL', 'AIR EXPERIMENTAL' } },
    { id = 'NavalSup', name = 'Naval Support', list = { 'xes0205', 'xrs0205', 'xss0201', 'SONAR MOBILE TECH3', 'uas0102', 'ues0201', 'NAVAL ANTIAIR' } },
    { id = 'Bships', name = 'Battleships', list = { 'BATTLESHIP' } },
    { id = 'Destros', name = 'Destroyers', list = { 'DESTROYER' } },
    { id = 'Cruiser', name = 'Cruisers', list = { 'CRUISER', 'CARRIER NAVAL' } },
}

Keys = {
    { name = 'tpm_menu', call = 'ToggleMenu()', text = 'Target Priority Menu: open or close' },
    { name = 'tpm_default', call = 'Default()', text = 'Target priority: default' },
}
for _, p in Presets do
    table.insert(Keys, { name = 'tpm_' .. p.id, call = 'Use("' .. p.id .. '")', text = 'Target priority: ' .. p.name .. ' first' })
end
for i = 1, 6 do
    table.insert(Keys, { name = 'tpm_own' .. i, call = 'UseOwn(' .. i .. ')', text = 'Target priority: own preset ' .. i })
end
for _, k in Keys do k.category = 'orders' end
Module = '/moho64ui/reforged/targetmenu/main.lua'
Opts.Declare(Rows)
