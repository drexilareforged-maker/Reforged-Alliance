-- Reforged's hotbuild keys (ours, 2026-12-02; the QoL list's "Hotbuild keys" and "keys on the build icons"; requested: the
-- mass marker and build-icon key items). One key per family of buildings: with builders selected, the key starts placing the
-- family's highest tier they can build; pressed again soon (the cycle's reset time), the next tier down, and so on round. With
-- factories selected, a unit family's key queues the family's lowest tier unit (5 with Shift), and pressed again the
-- next. Every build icon shows its family's key in its corner (our hook of /lua/ui/game/construction.lua), as the
-- order buttons show theirs.
--
-- 2026-12-09 (a long-time player: "the system you've implemented using the ALT key isn't quite as convenient as simply
-- pressing a single key"): which key is a family's is no longer here but in /moho64ui/reforged/hotkeys.lua, the
-- presets (Original, Reforged (Alt), Reforged (single key)) and the player's own keys. This file says what a family
-- is and what pressing it does: the families of buildings, the families of units a factory makes (one family for each
-- role on every layer: the anti-air family is mobile flak on land, fighters in the air, anti-air boats at sea), and
-- the upgrade of a selected building. A building family's key with a building selected that upgrades into that
-- family (a tech 1 extractor and the extractor key) upgrades it, as a click on the upgrade's icon does.
--
-- The keys are key actions of the game's own key map (our hooks of /lua/keymap/keyactions.lua, keydescriptions.lua and
-- keymapper.lua). The game's own Build Mode (B, then a letter) stays as it is.
--
-- Our own; nothing of FAF's hotbuild was read.
--
-- [hotbuild layout] (2026-12-10) also the families of the classic hotbuild keyboard, the preset "Hotbuild" in
-- hotkeys.lua (`group = 'layout'`, under headings of their own in Key Bindings): read from that layout's published
-- keyboard picture (each letter's buildings, and the units a factory makes on it, the keyboard's rows tech 1, 2 and 3)
-- and built as our own families. Nothing of any hotbuild mod's code was read.

-- The families: their key action, their kind ('build': placed by builders; 'unit': queued by factories; 'upgrade';
-- 'template': the player's saved build templates), their name, what is in them (categories, worked out when first
-- asked: the interface's categories exist only once the game is up: pieces joined by ',', each piece's names all held;
-- `no` takes out what holds any of its names; and/or `ids`, blueprints by name), and `key`, the key the Reforged (Alt)
-- preset gives them (hotkeys.lua; Alt and a letter, as at first). The order a press takes them in: a building
-- family's highest tier first (2026-12-12), a unit family's lowest tier first, its heaviest of a tier first; `ordered`: the pieces' order before the tier; `high`: the highest
-- tier first; `ids`: their order within a tier. `noUpgrade`: the family never upgrades the selected buildings (its key
-- passes to the unit family or the order instead).
Families = {
    { action = 'reforged_hotbuild_land', key = 'Alt-F', kind = 'build', name = 'Land factory', cat = 'STRUCTURE FACTORY LAND' },
    { action = 'reforged_hotbuild_air', key = 'Alt-G', kind = 'build', name = 'Air factory', cat = { { 'STRUCTURE FACTORY AIR', no = 'EXPERIMENTAL' } } },
    { action = 'reforged_hotbuild_naval', key = 'Alt-H', kind = 'build', name = 'Naval factory', cat = 'STRUCTURE FACTORY NAVAL' },
    { action = 'reforged_hotbuild_extractor', key = 'Alt-E', kind = 'build', name = 'Mass extractor', cat = 'STRUCTURE MASSEXTRACTION' },
    { action = 'reforged_hotbuild_power', key = 'Alt-R', kind = 'build', name = 'Power generator (and hydrocarbon)', cat = 'STRUCTURE ENERGYPRODUCTION' },
    { action = 'reforged_hotbuild_storage', key = 'Alt-C', kind = 'build', name = 'Mass and energy storage', cat = 'STRUCTURE MASSSTORAGE,STRUCTURE ENERGYSTORAGE' },
    { action = 'reforged_hotbuild_fabricator', key = 'Alt-V', kind = 'build', name = 'Mass fabricator', cat = 'STRUCTURE MASSFABRICATION' },
    { action = 'reforged_hotbuild_defense', key = 'Alt-D', kind = 'build', name = 'Point defense', cat = 'STRUCTURE DEFENSE DIRECTFIRE' },
    { action = 'reforged_hotbuild_antiair', key = 'Alt-S', kind = 'build', name = 'Anti-air defense', cat = 'STRUCTURE DEFENSE ANTIAIR' },
    { action = 'reforged_hotbuild_torpedo', key = 'Alt-N', kind = 'build', name = 'Torpedo defense', cat = 'STRUCTURE DEFENSE ANTINAVY' },
    { action = 'reforged_hotbuild_shield', key = 'Alt-X', kind = 'build', name = 'Shield generator', cat = 'STRUCTURE SHIELD' },
    { action = 'reforged_hotbuild_intel', key = 'Alt-Z', kind = 'build', name = 'Radar, sonar and omni', cat = 'STRUCTURE RADAR,STRUCTURE SONAR,STRUCTURE OMNI' },
    { action = 'reforged_hotbuild_artillery', key = 'Alt-B', kind = 'build', name = 'Artillery', cat = 'STRUCTURE ARTILLERY' },
    { action = 'reforged_hotbuild_missile', key = 'Alt-M', kind = 'build', name = 'Missiles and missile defense', cat = 'STRUCTURE TACTICALMISSILEPLATFORM,STRUCTURE NUKE,STRUCTURE ANTIMISSILE' },
    { action = 'reforged_hotbuild_experimental', key = 'Alt-I', kind = 'build', name = 'Experimental', cat = 'EXPERIMENTAL' },
    -- (a selected building's upgrade, whatever it is: an extractor's, a factory's, a radar's, a shield's)
    { action = 'reforged_hotbuild_upgrade', key = 'Alt-U', kind = 'upgrade', name = 'Upgrade the selected buildings' },
    -- the factories' families (their key the same as the building family of that role where it can be: the factories
    -- never build buildings, so one key serves both)
    { action = 'reforged_hotbuild_engineer', key = 'Alt-Q', kind = 'unit', name = 'Engineer', cat = 'MOBILE ENGINEER' },
    { action = 'reforged_hotunit_direct', key = 'Alt-D', kind = 'unit', name = 'Tank, gunship or warship',
      cat = { { 'MOBILE LAND DIRECTFIRE', no = 'SCOUT,ENGINEER,COMMAND,EXPERIMENTAL' }, { 'MOBILE AIR GROUNDATTACK', no = 'EXPERIMENTAL' },
              { 'MOBILE NAVAL FRIGATE,MOBILE NAVAL DESTROYER,MOBILE NAVAL BATTLESHIP', no = 'EXPERIMENTAL' } } },
    { action = 'reforged_hotunit_antiair', key = 'Alt-S', kind = 'unit', name = 'Anti-air: flak, fighter or anti-air boat',
      cat = { { 'MOBILE LAND ANTIAIR', no = 'DIRECTFIRE,EXPERIMENTAL' }, { 'MOBILE AIR ANTIAIR', no = 'BOMBER,GROUNDATTACK,EXPERIMENTAL' },
              { 'MOBILE NAVAL CRUISER,MOBILE NAVAL LIGHTBOAT', no = 'EXPERIMENTAL' } } },
    { action = 'reforged_hotunit_artillery', key = 'Alt-B', kind = 'unit', name = 'Artillery, missile launcher or bomber',
      cat = { { 'MOBILE LAND INDIRECTFIRE', no = 'EXPERIMENTAL' }, { 'MOBILE AIR BOMBER', no = 'ANTINAVY,EXPERIMENTAL' } } },
    { action = 'reforged_hotunit_antinavy', key = 'Alt-N', kind = 'unit', name = 'Torpedo bomber or submarine',
      cat = { { 'MOBILE AIR ANTINAVY,MOBILE NAVAL SUBMERSIBLE', no = 'EXPERIMENTAL' } } },
    { action = 'reforged_hotunit_support', key = 'Alt-X', kind = 'unit', name = 'Shield, stealth or carrier support',
      cat = { { 'MOBILE LAND SHIELD,MOBILE LAND COUNTERINTELLIGENCE', no = 'DIRECTFIRE,INDIRECTFIRE,ANTIAIR,SCOUT,EXPERIMENTAL' },
              { 'MOBILE NAVAL DEFENSIVEBOAT,MOBILE NAVAL CARRIER', no = 'EXPERIMENTAL' } } },
    { action = 'reforged_hotunit_scout', key = 'Alt-Z', kind = 'unit', name = 'Scout or spy plane',
      cat = { { 'MOBILE LAND SCOUT,MOBILE AIR SCOUT,MOBILE AIR INTELLIGENCE TECH3', no = 'EXPERIMENTAL,BOMBER,ANTIAIR' } } },
    { action = 'reforged_hotunit_transport', key = 'Alt-F', kind = 'unit', name = 'Air transport',
      cat = { { 'MOBILE AIR TRANSPORTATION', no = 'GROUNDATTACK,EXPERIMENTAL' } } },

    -- [hotbuild layout] (2026-12-10) the classic hotbuild keyboard's families (the preset's keys in hotkeys.lua). Its
    -- buildings never upgrade the selection (M is that keyboard's upgrade key, and W with a factory selected queues an
    -- engineer). The highest tier first where the picture says so ("Pgen = T3, T2, T1"): power, mass fabricators,
    -- shields, intel; the rest in the picture's order, its lowest tier first. A piece the picture does not show is
    -- marked (added): it has the same icon on the picture, or no key there at all.
    { action = 'reforged_hb_factory', kind = 'build', group = 'layout', noUpgrade = true, ordered = true,
      name = 'Factory: land, air, naval (added: then the quantum gateway)',
      cat = { { 'STRUCTURE FACTORY LAND' }, { 'STRUCTURE FACTORY AIR', no = 'EXPERIMENTAL' }, { 'STRUCTURE FACTORY NAVAL' }, { 'STRUCTURE GATE' } } },
    { action = 'reforged_hb_intel', kind = 'build', group = 'layout', noUpgrade = true, high = true,
      name = 'Radar, sonar, omni and optics (the highest tier first)',
      cat = 'STRUCTURE RADAR,STRUCTURE SONAR,STRUCTURE OMNI,STRUCTURE OPTICS,MOBILESONAR' },
    { action = 'reforged_hb_shield', kind = 'build', group = 'layout', noUpgrade = true, ordered = true, high = true,
      name = 'Shield generator (the highest tier first), then stealth field generator',
      cat = { { 'STRUCTURE SHIELD' }, { 'STRUCTURE COUNTERINTELLIGENCE' } } },
    { action = 'reforged_hb_antimissile', kind = 'build', group = 'layout', noUpgrade = true,
      name = 'Missile defense: strategic, then tactical', cat = 'STRUCTURE ANTIMISSILE' },
    { action = 'reforged_hb_extractor', kind = 'build', group = 'layout', noUpgrade = true, ordered = true,
      name = 'Mass extractor (added: then mass storage)', cat = { { 'STRUCTURE MASSEXTRACTION' }, { 'STRUCTURE MASSSTORAGE' } } },
    { action = 'reforged_hb_fabricator', kind = 'build', group = 'layout', noUpgrade = true, high = true,
      name = 'Mass fabricator (the highest tier first)', cat = { { 'STRUCTURE MASSFABRICATION', no = 'EXPERIMENTAL' } } },
    { action = 'reforged_hb_power', kind = 'build', group = 'layout', noUpgrade = true, ordered = true, high = true,
      name = 'Power generator (the highest tier first; added: then hydrocarbon, energy storage)',
      cat = { { 'STRUCTURE ENERGYPRODUCTION', no = 'EXPERIMENTAL,HYDROCARBON' }, { 'STRUCTURE HYDROCARBON' }, { 'STRUCTURE ENERGYSTORAGE' } } },
    { action = 'reforged_hb_template', kind = 'template', group = 'layout',
      name = 'Build template (your saved templates the selection can build, one after another)' },
    { action = 'reforged_hb_station', kind = 'build', group = 'layout', noUpgrade = true,
      name = 'Engineering station', cat = 'STRUCTURE ENGINEERSTATION' },
    { action = 'reforged_hb_defense', kind = 'build', group = 'layout', noUpgrade = true, ordered = true,
      name = 'Point defense, then wall', cat = { { 'STRUCTURE DEFENSE DIRECTFIRE' }, { 'STRUCTURE WALL' } } },
    { action = 'reforged_hb_antiair', kind = 'build', group = 'layout', noUpgrade = true, ordered = true,
      name = 'Anti-air defense, then air staging', cat = { { 'STRUCTURE DEFENSE ANTIAIR' }, { 'STRUCTURE AIRSTAGINGPLATFORM' } } },
    { action = 'reforged_hb_torpedo', kind = 'build', group = 'layout', noUpgrade = true,
      name = 'Torpedo defense', cat = 'STRUCTURE DEFENSE ANTINAVY' },
    { action = 'reforged_hb_artillery', kind = 'build', group = 'layout', noUpgrade = true,
      name = 'Artillery installation', cat = { { 'STRUCTURE ARTILLERY', no = 'EXPERIMENTAL' } } },
    { action = 'reforged_hb_missile', kind = 'build', group = 'layout', noUpgrade = true, ordered = true,
      name = 'Missile launcher: tactical, then strategic',
      cat = { { 'STRUCTURE TACTICALMISSILEPLATFORM' }, { 'STRUCTURE NUKE', no = 'EXPERIMENTAL' } } },
    -- (a factory's units: one tech level a key, as the picture's rows; each faction's counterparts side by side, one
    -- factory builds its own faction's; pressed again within the reset time, the next the factory can build)
    { action = 'reforged_hu_t1_engineer', kind = 'unit', group = 'layout', name = 'Tech 1 engineer (at a quantum gateway: support commander)',
      ids = { 'uel0105', 'ual0105', 'url0105', 'xsl0105', 'uel0301', 'ual0301', 'url0301', 'xsl0301' } },
    -- ([Q3-keys] 2026-12-11) the factories' units on E, R, D and F as the community's hotbuild preset has them: the
    -- attack submarine on E, not R; on D the tech 2 bots (the Seraphim assault bot too), fighters and the submarine
    -- hunters and torpedo boat; on F the heavy tanks, torpedo bombers and destroyers)
    { action = 'reforged_hu_t1_scout', kind = 'unit', group = 'layout', name = 'Tech 1 land scout, air scout, attack submarine',
      ids = { 'uel0101', 'ual0101', 'url0101', 'xsl0101', 'uea0101', 'uaa0101', 'ura0101', 'xsa0101',
              'ues0203', 'uas0203', 'urs0203', 'xss0203' } },
    { action = 'reforged_hu_t1_assault', kind = 'unit', group = 'layout', name = 'Tech 1 light assault bot, interceptor, frigate',
      ids = { 'uel0106', 'ual0106', 'url0106', 'uea0102', 'uaa0102', 'ura0102', 'xsa0102',
              'ues0103', 'uas0103', 'urs0103', 'xss0103' } },
    { action = 'reforged_hu_t1_tank', kind = 'unit', group = 'layout', name = 'Tech 1 tank, attack bomber, anti-air boat',
      ids = { 'uel0201', 'ual0201', 'url0107', 'xsl0201', 'uea0103', 'uaa0103', 'ura0103', 'xsa0103', 'uas0102' } },
    { action = 'reforged_hu_t1_antiair', kind = 'unit', group = 'layout', name = 'Tech 1 mobile anti-air, light air transport',
      ids = { 'uel0104', 'ual0104', 'url0104', 'xsl0104', 'uea0107', 'uaa0107', 'ura0107', 'xsa0107' } },
    { action = 'reforged_hu_t1_artillery', kind = 'unit', group = 'layout', name = 'Tech 1 mobile artillery, light gunship',
      ids = { 'uel0103', 'ual0103', 'url0103', 'xsl0103', 'xra0105' } },
    { action = 'reforged_hu_t2_engineer', kind = 'unit', group = 'layout', name = 'Tech 2 engineer',
      ids = { 'uel0208', 'ual0208', 'url0208', 'xsl0208' } },
    { action = 'reforged_hu_t2_bot', kind = 'unit', group = 'layout', name = 'Tech 2 gatling, rocket or assault bot, fighter/bomber or combat fighter, submarine hunter or torpedo boat',
      ids = { 'del0204', 'drl0204', 'xsl0202', 'dea0202', 'dra0202', 'xsa0202', 'xaa0202',
              'xas0204', 'xes0102', 'xrs0204' } },
    { action = 'reforged_hu_t2_tank', kind = 'unit', group = 'layout', name = 'Tech 2 heavy tank, torpedo bomber, destroyer',
      ids = { 'uel0202', 'ual0202', 'url0202', 'uea0204', 'uaa0204', 'ura0204', 'xsa0204',
              'ues0201', 'uas0201', 'urs0201', 'xss0201' } },
    { action = 'reforged_hu_t2_amphibious', kind = 'unit', group = 'layout', name = 'Tech 2 amphibious or hover tank, gunship, cruiser',
      ids = { 'uel0203', 'url0203', 'xal0203', 'xsl0203', 'uea0203', 'uaa0203', 'ura0203', 'xsa0203',
              'ues0202', 'uas0202', 'urs0202', 'xss0202' } },
    { action = 'reforged_hu_t2_antiair', kind = 'unit', group = 'layout', name = 'Tech 2 mobile flak, air transport, shield or counter-intelligence boat',
      ids = { 'uel0205', 'ual0205', 'url0205', 'xsl0205', 'uea0104', 'uaa0104', 'ura0104', 'xsa0104', 'xes0205', 'xrs0205' } },
    { action = 'reforged_hu_t2_missile', kind = 'unit', group = 'layout', name = 'Tech 2 mobile missile launcher (added: again, mobile bomb), guided missile',
      ids = { 'uel0111', 'ual0111', 'url0111', 'xsl0111', 'xrl0302', 'daa0206' } },
    { action = 'reforged_hu_t2_shield', kind = 'unit', group = 'layout', name = 'Tech 2 mobile shield or stealth generator',
      ids = { 'uel0307', 'ual0307', 'url0306' } },
    { action = 'reforged_hu_t2_field', kind = 'unit', group = 'layout', name = 'Field engineer', ids = { 'xel0209' } },
    { action = 'reforged_hu_t3_engineer', kind = 'unit', group = 'layout', name = 'Tech 3 engineer',
      ids = { 'uel0309', 'ual0309', 'url0309', 'xsl0309' } },
    { action = 'reforged_hu_t3_sniper', kind = 'unit', group = 'layout', name = 'Tech 3 siege or sniper bot, spy plane, missile or hunter submarine',
      ids = { 'uel0303', 'url0303', 'xal0305', 'xsl0305', 'uea0302', 'uaa0302', 'ura0302', 'xsa0302',
              'ues0304', 'uas0304', 'urs0304', 'xss0304' } },
    { action = 'reforged_hu_t3_heavy', kind = 'unit', group = 'layout', name = 'Tech 3 heavy assault bot, air-superiority fighter, battleship',
      ids = { 'xel0305', 'xrl0305', 'ual0303', 'xsl0303', 'uea0303', 'uaa0303', 'ura0303', 'xsa0303',
              'ues0302', 'uas0302', 'urs0302', 'xss0302' } },
    { action = 'reforged_hu_t3_artillery', kind = 'unit', group = 'layout', name = 'Tech 3 mobile heavy artillery, strategic bomber, battlecruiser or carrier',
      ids = { 'uel0304', 'ual0304', 'url0304', 'xsl0304', 'uea0304', 'uaa0304', 'ura0304', 'xsa0304',
              'xes0307', 'uas0303', 'urs0303', 'xss0303' } },
    { action = 'reforged_hu_t3_special', kind = 'unit', group = 'layout', name = 'Tech 3 missile platform, shield disruptor or mobile shield; heavy or anti-air gunship; missile ship',
      ids = { 'xel0306', 'dal0310', 'xsl0307', 'uea0305', 'xra0305', 'xaa0305', 'xas0306' } },
    { action = 'reforged_hu_t3_transport', kind = 'unit', group = 'layout', name = 'Tech 3 mobile anti-air, heavy air transport or torpedo bomber',
      ids = { 'rel0311', 'ral0311', 'rrl0311', 'rsl0311', 'xea0306', 'xaa0306' } },

    -- [Q3-ui2] (2026-12-11) the community's alternative hotbuild preset (keys.md column A; the preset "Alternative
    -- hotbuild" in hotkeys.lua, `group = 'altlayout'`). Where its letter holds what a Hotbuild family above holds, that
    -- family serves (Z factories, U missile defense, N experimentals, C power, A templates, M engineering station, D
    -- anti-air, F torpedo, S artillery, Y missile launchers). Its own: the families below. `upgrades`: with buildings
    -- selected that can upgrade, the key upgrades them (the highest step it can queue: UpgradeChain), and builds only
    -- when none can. `idOrder`: the units in the order of `ids` (the highest tier first, as the preset lists them).
    { action = 'reforged_ha_radar', kind = 'build', group = 'altlayout', noUpgrade = true, high = true,
      name = 'Radar, omni and optics (the highest tier first)', cat = 'STRUCTURE RADAR,STRUCTURE OMNI,STRUCTURE OPTICS' },
    { action = 'reforged_ha_sonar', kind = 'build', group = 'altlayout', noUpgrade = true, high = true,
      name = 'Sonar (the highest tier first)', cat = 'STRUCTURE SONAR,MOBILESONAR' },
    { action = 'reforged_ha_stealth', kind = 'build', group = 'altlayout', noUpgrade = true,
      name = 'Stealth field generator', cat = 'STRUCTURE COUNTERINTELLIGENCE' },
    { action = 'reforged_ha_shield', kind = 'build', group = 'altlayout', noUpgrade = true, high = true,
      name = 'Shield generator (the highest tier first)', cat = 'STRUCTURE SHIELD' },
    { action = 'reforged_ha_mass', kind = 'build', group = 'altlayout', noUpgrade = true, ordered = true,
      name = 'Mass extractor, then mass fabricator',
      cat = { { 'STRUCTURE MASSEXTRACTION' }, { 'STRUCTURE MASSFABRICATION', no = 'EXPERIMENTAL' } } },
    { action = 'reforged_ha_defense', kind = 'build', group = 'altlayout', noUpgrade = true, ordered = true, upgrades = true,
      name = 'Point defense, then wall; with buildings selected: their upgrade',
      cat = { { 'STRUCTURE DEFENSE DIRECTFIRE' }, { 'STRUCTURE WALL' } } },
    { action = 'reforged_hau_builders', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Support commander (at a quantum gateway), then tech 3, 2 and 1 engineer',
      ids = { 'uel0301', 'ual0301', 'url0301', 'xsl0301', 'uel0309', 'ual0309', 'url0309', 'xsl0309',
              'uel0208', 'ual0208', 'url0208', 'xsl0208', 'uel0105', 'ual0105', 'url0105', 'xsl0105' } },
    { action = 'reforged_hau_scouts', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Land scout or combat scout, air scout, spy plane',
      ids = { 'uel0101', 'ual0101', 'url0101', 'xsl0101', 'uea0101', 'uaa0101', 'ura0101', 'xsa0101',
              'uea0302', 'uaa0302', 'ura0302', 'xsa0302' } },
    { action = 'reforged_hau_hover', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Tech 2 hover, assault or amphibious tank; air transports',
      ids = { 'uel0203', 'url0203', 'xal0203', 'xsl0203', 'xea0306', 'uea0104', 'uaa0104', 'ura0104', 'xsa0104',
              'uea0107', 'uaa0107', 'ura0107', 'xsa0107' } },
    { action = 'reforged_hau_stealth', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Mobile stealth field, counter-intelligence boat', ids = { 'url0306', 'xrs0205' } },
    { action = 'reforged_hau_shields', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Shield disruptor, mobile shields, heavy air transport, shield boat',
      ids = { 'dal0310', 'xsl0307', 'uel0307', 'ual0307', 'xea0306', 'xes0205' } },
    { action = 'reforged_hau_bomb', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Mobile bomb, guided missile', ids = { 'xrl0302', 'daa0206' } },
    { action = 'reforged_hau_main', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Tanks and assault bots, bombers, battleships to frigates (the highest tier first)',
      ids = { 'xel0305', 'xrl0305', 'ual0303', 'xsl0303', 'uel0202', 'ual0202', 'url0202', 'xsl0202',
              'uel0201', 'ual0201', 'url0107', 'xsl0201',
              'uea0304', 'uaa0304', 'ura0304', 'xsa0304', 'dea0202', 'dra0202', 'xsa0202', 'uea0103', 'uaa0103', 'ura0103', 'xsa0103',
              'ues0302', 'uas0302', 'urs0302', 'xss0302', 'xes0307', 'ues0201', 'uas0201', 'urs0201', 'xss0201',
              'ues0103', 'uas0103', 'urs0103', 'xss0103' } },
    { action = 'reforged_hau_bots', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Sniper and siege bots, gatling and rocket bots, light assault bots; gunships',
      ids = { 'xal0305', 'xsl0305', 'uel0303', 'url0303', 'del0204', 'drl0204', 'uel0106', 'ual0106', 'url0106',
              'uea0305', 'xra0305', 'xaa0305', 'uea0203', 'uaa0203', 'ura0203', 'xsa0203', 'xra0105' } },
    { action = 'reforged_hau_field', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Field engineer', ids = { 'xel0209' } },
    { action = 'reforged_hau_antiair', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Mobile anti-air, fighters, carriers, cruisers, anti-air boat (the highest tier first)',
      ids = { 'rel0311', 'ral0311', 'rrl0311', 'rsl0311', 'uel0205', 'ual0205', 'url0205', 'xsl0205', 'uel0104', 'ual0104', 'url0104', 'xsl0104',
              'uea0303', 'uaa0303', 'ura0303', 'xsa0303', 'xaa0202', 'uea0102', 'uaa0102', 'ura0102', 'xsa0102',
              'uas0303', 'urs0303', 'xss0303', 'ues0202', 'uas0202', 'urs0202', 'xss0202', 'uas0102' } },
    { action = 'reforged_hau_navy', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Torpedo bombers, submarines, submarine hunters, torpedo boat',
      ids = { 'xaa0306', 'uea0204', 'uaa0204', 'ura0204', 'xsa0204', 'ues0304', 'uas0304', 'urs0304',
              'xss0304', 'xas0204', 'xrs0204', 'xes0102', 'ues0203', 'uas0203', 'urs0203', 'xss0203' } },
    { action = 'reforged_hau_artillery', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Mobile heavy artillery, mobile light artillery',
      ids = { 'uel0304', 'ual0304', 'url0304', 'xsl0304', 'uel0103', 'ual0103', 'url0103', 'xsl0103' } },
    { action = 'reforged_hau_missiles', kind = 'unit', group = 'altlayout', idOrder = true,
      name = 'Mobile missile platform and launchers, missile submarine, missile ship',
      ids = { 'xel0306', 'uel0111', 'ual0111', 'url0111', 'xsl0111', 'ues0304', 'uas0304', 'urs0304', 'xas0306' } },
    -- ([Q3-ui2] 2026-12-11, ui.md F-ui-020) the saved factory queue templates (queuetemplates.lua) on factories: each
    -- press gives the next one to every selected factory (the option "Factory build queue templates" on)
    { action = 'reforged_hau_templates', kind = 'queuetemplate', group = 'altlayout',
      name = 'Factory queue templates (your saved queues the factories can build, one after another)' },
}

-- [Q3-ui2] (2026-12-11) One building or one unit role each (ui.md F-ui-021, keys.md 9c): `group = 'single'`, on no key
-- in any preset (the player gives them one in Key Bindings, under headings of their own). Each holds that role's
-- blueprints for every faction, so builders of one faction have one choice and it is placed (a factory: queued) at
-- once; a role the game has in several tiers (extractor, power, radar...) takes them as a family does, the lowest
-- first, pressed again the next. The roles of the community's list that the game has no unit for (the support
-- factories, a tech 3 mobile anti-air) are left out.
do
    local singles = {
        -- buildings (engineers and commanders)
        { 'build', 'land_factory', 'Land factory', 'ueb0101 uab0101 urb0101 xsb0101' },
        { 'build', 'air_factory', 'Air factory', 'ueb0102 uab0102 urb0102 xsb0102' },
        { 'build', 'naval_factory', 'Naval factory', 'ueb0103 uab0103 urb0103 xsb0103' },
        { 'build', 'quantum_gateway', 'Quantum gateway', 'ueb0304 uab0304 urb0304 xsb0304' },
        { 'build', 'gate_beacon', 'Quantum gate beacon', 'ueb5103 uab5103 urb5103' },
        { 'build', 'mass_extractor', 'Mass extractor', 'ueb1103 uab1103 urb1103 xsb1103 ueb1202 uab1202 urb1202 xsb1202 ueb1302 uab1302 urb1302 xsb1302' },
        { 'build', 'mass_fabricator', 'Mass fabricator', 'ueb1104 uab1104 urb1104 xsb1104 ueb1303 uab1303 urb1303 xsb1303' },
        { 'build', 'mass_storage', 'Mass storage', 'ueb1106 uab1106 urb1106 xsb1106' },
        { 'build', 'power', 'Power generator', 'ueb1101 uab1101 urb1101 xsb1101 ueb1201 uab1201 urb1201 xsb1201 ueb1301 uab1301 urb1301 xsb1301' },
        { 'build', 'hydrocarbon', 'Hydrocarbon power plant', 'ueb1102 uab1102 urb1102 xsb1102' },
        { 'build', 'energy_storage', 'Energy storage', 'ueb1105 uab1105 urb1105 xsb1105' },
        { 'build', 'radar', 'Radar', 'ueb3101 uab3101 urb3101 xsb3101 ueb3201 uab3201 urb3201 xsb3201' },
        { 'build', 'omni', 'Omni sensor', 'ueb3104 uab3104 urb3104 xsb3104' },
        { 'build', 'sonar', 'Sonar', 'ueb3102 uab3102 urb3102 xsb3102 ueb3202 uab3202 urb3202 xsb3202' },
        { 'build', 'sonar_platform', 'Sonar platform', 'ues0305 uas0305 urs0305' },
        { 'build', 'perimeter_monitor', 'Perimeter monitoring system', 'xrb3301' },
        { 'build', 'optics', 'Quantum optics facility', 'xab3301' },
        { 'build', 'stealth_field', 'Stealth field generator', 'ueb4203 uab4203 urb4203 xsb4203' },
        { 'build', 'point_defense', 'Point defense', 'ueb2101 uab2101 urb2101 xsb2101 ueb2301 uab2301 urb2301 xsb2301' },
        { 'build', 'heavy_point_defense', 'Heavy point defense', 'xeb2306' },
        { 'build', 'antiair', 'Anti-air defense', 'ueb2104 uab2104 urb2104 xsb2104 ueb2204 uab2204 urb2204 xsb2204 ueb2304 uab2304 urb2304 xsb2304' },
        { 'build', 'wall', 'Wall', 'ueb5101 uab5101 urb5101 xsb5101' },
        { 'build', 'shield', 'Shield generator', 'ueb4202 uab4202 urb4202 xsb4202' },
        { 'build', 'heavy_shield', 'Heavy shield generator', 'ueb4301 uab4301 xsb4301' },
        { 'build', 'tactical_missile_defense', 'Tactical missile defense', 'ueb4201 uab4201 urb4201 xsb4201' },
        { 'build', 'strategic_missile_defense', 'Strategic missile defense', 'ueb4302 uab4302 urb4302 xsb4302' },
        { 'build', 'torpedo', 'Torpedo launcher', 'ueb2109 uab2109 urb2109 xsb2109 ueb2205 uab2205 urb2205 xsb2205' },
        { 'build', 'torpedo_ambush', 'Torpedo ambushing system', 'xrb2308' },
        { 'build', 'artillery', 'Artillery installation', 'ueb2303 uab2303 urb2303 xsb2303' },
        { 'build', 'heavy_artillery', 'Heavy artillery installation', 'ueb2302 uab2302 urb2302 xsb2302' },
        { 'build', 'rapid_artillery', 'Rapid-fire artillery installation', 'xab2307' },
        { 'build', 'tactical_missile_launcher', 'Tactical missile launcher', 'ueb2108 uab2108 urb2108 xsb2108' },
        { 'build', 'strategic_missile_launcher', 'Strategic missile launcher', 'ueb2305 uab2305 urb2305 xsb2305' },
        { 'build', 'air_staging', 'Air staging', 'ueb5202 uab5202 urb5202 xsb5202' },
        { 'build', 'engineering_station', 'Engineering station', 'xeb0104 xrb0104' },
        { 'build', 'experimental', 'Experimental (each in turn)', nil, 'EXPERIMENTAL' },
        -- tech 1 units (factories)
        { 'unit', 't1_engineer', 'Tech 1 engineer', 'uel0105 ual0105 url0105 xsl0105' },
        { 'unit', 't1_land_scout', 'Tech 1 land scout', 'uel0101 ual0101 url0101' },
        { 'unit', 't1_combat_scout', 'Tech 1 combat scout', 'xsl0101' },
        { 'unit', 't1_light_assault_bot', 'Tech 1 light assault bot', 'uel0106 ual0106 url0106' },
        { 'unit', 't1_tank', 'Tech 1 tank', 'uel0201 ual0201 xsl0201' },
        { 'unit', 't1_assault_bot', 'Tech 1 assault bot', 'url0107' },
        { 'unit', 't1_artillery', 'Tech 1 mobile light artillery', 'uel0103 ual0103 url0103 xsl0103' },
        { 'unit', 't1_antiair', 'Tech 1 mobile anti-air', 'uel0104 ual0104 url0104 xsl0104' },
        { 'unit', 't1_air_scout', 'Tech 1 air scout', 'uea0101 uaa0101 ura0101 xsa0101' },
        { 'unit', 't1_interceptor', 'Tech 1 interceptor', 'uea0102 uaa0102 ura0102 xsa0102' },
        { 'unit', 't1_bomber', 'Tech 1 attack bomber', 'uea0103 uaa0103 ura0103 xsa0103' },
        { 'unit', 't1_gunship', 'Tech 1 light gunship', 'xra0105' },
        { 'unit', 't1_transport', 'Tech 1 light air transport', 'uea0107 uaa0107 ura0107 xsa0107' },
        { 'unit', 't1_frigate', 'Tech 1 frigate', 'ues0103 uas0103 urs0103 xss0103' },
        { 'unit', 't1_attack_boat', 'Tech 1 attack boat', 'uas0102' },
        { 'unit', 't1_submarine', 'Tech 1 attack submarine', 'ues0203 uas0203 urs0203 xss0203' },
        -- tech 2 units
        { 'unit', 't2_engineer', 'Tech 2 engineer', 'uel0208 ual0208 url0208 xsl0208' },
        { 'unit', 't2_field_engineer', 'Tech 2 field engineer', 'xel0209' },
        { 'unit', 't2_heavy_tank', 'Tech 2 heavy tank', 'uel0202 ual0202 url0202' },
        { 'unit', 't2_hover_tank', 'Tech 2 hover tank', 'xsl0203' },
        { 'unit', 't2_assault_tank', 'Tech 2 assault tank', 'xal0203' },
        { 'unit', 't2_amphibious_tank', 'Tech 2 amphibious tank', 'uel0203 url0203' },
        { 'unit', 't2_gatling_bot', 'Tech 2 gatling bot', 'del0204' },
        { 'unit', 't2_rocket_bot', 'Tech 2 rocket bot', 'drl0204' },
        { 'unit', 't2_assault_bot', 'Tech 2 assault bot', 'xsl0202' },
        { 'unit', 't2_missile_launcher', 'Tech 2 mobile missile launcher', 'uel0111 ual0111 url0111 xsl0111' },
        { 'unit', 't2_mobile_shield', 'Tech 2 mobile shield', 'uel0307 ual0307' },
        { 'unit', 't2_mobile_stealth', 'Tech 2 mobile stealth field', 'url0306' },
        { 'unit', 't2_flak', 'Tech 2 mobile anti-air (flak or cannon)', 'uel0205 ual0205 url0205 xsl0205' },
        { 'unit', 't2_mobile_bomb', 'Tech 2 mobile bomb', 'xrl0302' },
        { 'unit', 't2_fighter_bomber', 'Tech 2 fighter/bomber', 'dea0202 dra0202 xsa0202' },
        { 'unit', 't2_combat_fighter', 'Tech 2 combat fighter', 'xaa0202' },
        { 'unit', 't2_gunship', 'Tech 2 gunship', 'uea0203 uaa0203 ura0203 xsa0203' },
        { 'unit', 't2_torpedo_bomber', 'Tech 2 torpedo bomber', 'uea0204 uaa0204 ura0204 xsa0204' },
        { 'unit', 't2_transport', 'Tech 2 air transport', 'uea0104 uaa0104 ura0104 xsa0104' },
        { 'unit', 't2_guided_missile', 'Tech 2 guided missile', 'daa0206' },
        { 'unit', 't2_destroyer', 'Tech 2 destroyer', 'ues0201 uas0201 urs0201 xss0201' },
        { 'unit', 't2_cruiser', 'Tech 2 cruiser', 'ues0202 uas0202 urs0202 xss0202' },
        { 'unit', 't2_sub_hunter', 'Tech 2 submarine hunter', 'xas0204' },
        { 'unit', 't2_torpedo_boat', 'Tech 2 torpedo boat', 'xes0102' },
        { 'unit', 't2_sub_killer', 'Tech 2 submarine killer', 'xrs0204' },
        { 'unit', 't2_shield_boat', 'Tech 2 shield boat', 'xes0205' },
        { 'unit', 't2_counter_intel_boat', 'Tech 2 counter-intelligence boat', 'xrs0205' },
        -- tech 3 units
        { 'unit', 't3_engineer', 'Tech 3 engineer', 'uel0309 ual0309 url0309 xsl0309' },
        { 'unit', 't3_heavy_assault_bot', 'Tech 3 heavy assault bot', 'uel0303 ual0303' },
        { 'unit', 't3_siege_tank', 'Tech 3 siege tank', 'xsl0303' },
        { 'unit', 't3_armored_assault_bot', 'Tech 3 armored assault bot', 'xel0305 xrl0305' },
        { 'unit', 't3_siege_bot', 'Tech 3 siege assault bot', 'url0303' },
        { 'unit', 't3_sniper_bot', 'Tech 3 sniper bot', 'xal0305 xsl0305' },
        { 'unit', 't3_artillery', 'Tech 3 mobile heavy artillery', 'uel0304 ual0304 url0304 xsl0304' },
        { 'unit', 't3_antiair', 'Tech 3 mobile anti-air', 'rel0311 ral0311 rrl0311 rsl0311' },
        { 'unit', 't3_missile_platform', 'Tech 3 mobile missile platform', 'xel0306' },
        { 'unit', 't3_mobile_shield', 'Tech 3 mobile shield', 'xsl0307' },
        { 'unit', 't3_shield_disruptor', 'Tech 3 shield disruptor', 'dal0310' },
        { 'unit', 't3_spy_plane', 'Tech 3 spy plane', 'uea0302 uaa0302 ura0302 xsa0302' },
        { 'unit', 't3_air_superiority', 'Tech 3 air superiority fighter', 'uea0303 uaa0303 ura0303 xsa0303' },
        { 'unit', 't3_strategic_bomber', 'Tech 3 strategic bomber', 'uea0304 uaa0304 ura0304 xsa0304' },
        { 'unit', 't3_heavy_gunship', 'Tech 3 heavy gunship', 'uea0305 xra0305' },
        { 'unit', 't3_aa_gunship', 'Tech 3 anti-air gunship', 'xaa0305' },
        { 'unit', 't3_torpedo_bomber', 'Tech 3 torpedo bomber', 'xaa0306' },
        { 'unit', 't3_transport', 'Tech 3 heavy air transport', 'xea0306' },
        { 'unit', 't3_battleship', 'Tech 3 battleship', 'ues0302 uas0302 urs0302 xss0302' },
        { 'unit', 't3_battlecruiser', 'Tech 3 battlecruiser', 'xes0307' },
        { 'unit', 't3_carrier', 'Tech 3 aircraft carrier', 'uas0303 urs0303 xss0303' },
        { 'unit', 't3_missile_ship', 'Tech 3 missile ship', 'xas0306' },
        { 'unit', 't3_missile_sub', 'Tech 3 strategic missile submarine', 'ues0304 uas0304 urs0304' },
        { 'unit', 't3_sub_hunter', 'Tech 3 submarine hunter', 'xss0304' },
    }
    -- (the roles in several tiers or kinds: pressed again, the next)
    local several = { mass_extractor = true, mass_fabricator = true, power = true, radar = true, sonar = true,
                      point_defense = true, antiair = true, torpedo = true, experimental = true }
    for _, s in singles do
        local f = { action = 'reforged_one_' .. s[2], kind = s[1], group = 'single', noUpgrade = true, name = s[3],
                    several = several[s[2]] }
        if s[4] then
            f.ids = {}
            for id in string.gfind(s[4], '%S+') do table.insert(f.ids, id) end
        else
            f.cat = s[5]
        end
        table.insert(Families, f)
    end
end

-- for the tests: the last press's family, what it started, whether it was an upgrade, how many presses there were
State = { family = nil, built = nil, upgrade = false, count = 0, presses = 0 }

local byAction = {}
for _, f in Families do byAction[f.action] = f end

function Family(action) return byAction[action] end

-- the cycle: the last press's family, when, its pick, the first selected unit's id and how many choices there were
local last = { action = nil, at = -100, index = 0 }

-- [Q3-ui2] (2026-12-11) The cycle's reset time (the Options' "Cycle Reset Time (ms)", 1,100 at first; until Q3-ui2 a
-- fixed two seconds): a press within it after a press of the same key picks the next choice, later the first again.
function CycleSeconds()
    local ok, v = pcall(function() return import('/lua/user/prefs.lua').GetOption('reforged_hotbuild_cycle_ms') end)
    v = ok and tonumber(v) or nil
    if not v or v < 100 then v = 1100 end
    return v / 1000
end

-- [Q3-ui2] The cycle starts again at the first choice: a building placed (our commandmode.lua hook's OnCommandIssued),
-- the placing ended (placed, or cancelled with a right click: the command mode's end behaviour below), another family's
-- key, another first selected unit, or the reset time gone.
function ResetCycle()
    last.action, last.index = nil, 0
end
local starting = false   -- (our own placing started anew: the old one's end is no reset)
local hooked = false
local function HookCommandMode()
    if hooked then return end
    hooked = true
    pcall(function()
        import('/lua/ui/game/commandmode.lua').AddEndBehavior(function(mode, data)
            if not starting and mode == 'build' then ResetCycle() end
        end)
    end)
end

local function Preview() return import('/moho64ui/reforged/hbpreview.lua') end

-- a family's category pieces, made once: { { inc = category, no = category or nil }, ... }, or false
local function Pieces(f)
    if f.pieces == nil then
        f.pieces = false
        local list = type(f.cat) == 'table' and f.cat or (f.cat and { { f.cat } }) or {}
        local made = {}
        local ok, why = pcall(function()
            for _, p in list do
                table.insert(made, { inc = ParseEntityCategory(p[1]), no = p.no and ParseEntityCategory(p.no) or nil })
            end
        end)
        if ok and made[1] then f.pieces = made
        elseif not ok then WARN("Reforged hotbuild: " .. f.action .. ": " .. tostring(why)) end
    end
    return f.pieces
end

-- [hotbuild layout] a family's blueprints by name, made once: { [id] = its place in `ids` }
local function IdIndex(f)
    if not f.idIndex then
        f.idIndex = {}
        for i, id in f.ids or {} do f.idIndex[string.lower(id)] = i end
    end
    return f.idIndex
end

-- whether a blueprint is in a family
function Holds(f, id)
    if not f or not id then return false end
    if f.ids and IdIndex(f)[string.lower(id)] then return true end
    local pieces = Pieces(f)
    if not pieces then return false end
    for _, p in pieces do
        if EntityCategoryContains(p.inc, id) and not (p.no and EntityCategoryContains(p.no, id)) then return true end
    end
    return false
end

-- [hotbuild layout] the first of a family's pieces holding a blueprint (`ordered` families: their pieces' order)
local function PieceOf(f, id)
    for i, p in Pieces(f) or {} do
        if EntityCategoryContains(p.inc, id) and not (p.no and EntityCategoryContains(p.no, id)) then return i end
    end
    return 1000
end

local function Tier(id)
    local c = categories
    if c.EXPERIMENTAL and EntityCategoryContains(c.EXPERIMENTAL, id) then return 4 end
    if c.TECH3 and EntityCategoryContains(c.TECH3, id) then return 3 end
    if c.TECH2 and EntityCategoryContains(c.TECH2, id) then return 2 end
    return 1
end

local function Mass(id)
    local bp = __blueprints[id]
    return (bp and bp.Economy and bp.Economy.BuildCostMass) or 0
end

-- The upgrade a blueprint is for one of the selected units, or nil (as the build panel's own click decides: the
-- blueprint upgrades from the unit, or is what the unit upgrades to)
local function UpgradeOf(id, selection)
    local bp = __blueprints[id]
    local from = bp and bp.General and bp.General.UpgradesFrom
    for _, u in selection or {} do
        local ubp = u and not u:IsDead() and u:GetBlueprint()
        if ubp then
            if (from and from ~= '' and from ~= 'none' and from == ubp.BlueprintId) or (ubp.General and ubp.General.UpgradesTo == id) then
                return true
            end
        end
    end
    return false
end

-- The upgrades the selection can start: { [blueprint it upgrades to] = { units } }, and how many there are
local function Upgrades(selection)
    local _, _, buildable = GetUnitCommandData(selection)
    local can = {}
    for _, id in (buildable and EntityCategoryGetUnitList(buildable)) or {} do can[id] = true end
    local groups, n = {}, 0
    for _, u in selection or {} do
        local ubp = u and not u:IsDead() and u:GetBlueprint()
        local to = ubp and ubp.General and ubp.General.UpgradesTo
        -- [supcom-fork] (2026-12-11, builder fact) a tech 1 factory: its support factory when the army may build one
        to = import('/moho64ui/reforged/factories_ui.lua').UpgradeFor(ubp, to, can)
        if to and to ~= '' and to ~= 'none' and can[to] then
            if not groups[to] then groups[to] = {}; n = n + 1 end
            table.insert(groups[to], u)
        end
    end
    return groups, n
end

function IsUpgrade(id, selection) return UpgradeOf(id, selection) end

-- ([Q3-ui2]) Whether any selected building can upgrade now (a family with `upgrades`)
function CanUpgrade(selection)
    local _, n = Upgrades(selection)
    if n > 0 then return true end
    -- (a building that upgrades already: the chain's next step)
    local ok, to = pcall(UpgradeChain, selection, true)
    return ok and to ~= nil
end

-- [hotbuild layout] The player's saved build templates the selection can build, in their saved order: as the game's
-- own build panel offers them (its templates tab): every selected unit mobile, every blueprint of the template one the
-- selection can build.
local function Templates(selection)
    local list = {}
    for _, u in selection do
        if not u or u:IsDead() or not u:IsInCategory('MOBILE') then return list end
    end
    local _, _, buildable = GetUnitCommandData(selection)
    local ids = (buildable and EntityCategoryGetUnitList(buildable)) or {}
    -- ([Q3-ui2] buildtemplates.lua: with "All faction templates" on, another faction's templates converted to the builder's)
    local ok, got = pcall(function() return import('/moho64ui/reforged/buildtemplates.lua').ForBuilders(selection, ids) end)
    if ok then return got end
    WARN("Reforged hotbuild: the templates: " .. tostring(got))
    return list
end

-- [Q3-ui2] (2026-12-11) The saved factory queue templates the selected factories can build in full (queuetemplates.lua;
-- the option "Factory build queue templates" on, every selected unit a factory): the family of kind 'queuetemplate'.
local function QueueTemplates(selection)
    local QT = import('/moho64ui/reforged/queuetemplates.lua')
    if not QT.Enabled() or not QT.AllFactories(selection) then return {} end
    local _, _, buildable = GetUnitCommandData(selection)
    return QT.ForBuildable((buildable and EntityCategoryGetUnitList(buildable)) or {})
end

-- what the selection can build of a family, lowest tier first (a unit family: the heaviest of a tier first, which
-- is the tier's main unit; a building family: the highest tier first, by blueprint within a tier); [hotbuild layout] `ordered`, `high`, `ids`
-- and `noUpgrade` as the families' list says. A template family: the templates (tables), not blueprints.
function Choices(f, selection)
    if not f or not selection or not selection[1] then return {} end
    if f.kind == 'upgrade' then
        local groups = Upgrades(selection)
        local list = {}
        for to in groups do table.insert(list, to) end
        table.sort(list)
        -- ([Q3-ui2] a building upgrading already: the chain's next step)
        if not list[1] then
            local ok, to = pcall(UpgradeChain, selection, true)
            if ok and to then list[1] = to end
        end
        return list
    end
    if f.kind == 'template' then return Templates(selection) end
    if f.kind == 'queuetemplate' then
        local ok, list = pcall(QueueTemplates, selection)
        if ok then return list end
        WARN("Reforged hotbuild: the factory templates: " .. tostring(list))
        return {}
    end
    if not Pieces(f) and not f.ids then return {} end
    local _, _, buildable = GetUnitCommandData(selection)
    if not buildable then return {} end
    local list = {}
    for _, id in EntityCategoryGetUnitList(buildable) or {} do
        if Holds(f, id) and not (f.noUpgrade and UpgradeOf(id, selection)) then table.insert(list, id) end
    end
    local unit = f.kind == 'unit'
    local index = f.ids and IdIndex(f) or nil
    table.sort(list, function(a, b)
        -- ([Q3-ui2] `idOrder`: the order of `ids` alone)
        if f.idOrder and index then
            local ia, ib = index[a] or 1000, index[b] or 1000
            if ia ~= ib then return ia < ib end
        end
        if f.ordered then
            local pa, pb = PieceOf(f, a), PieceOf(f, b)
            if pa ~= pb then return pa < pb end
        end
        local ta, tb = Tier(a), Tier(b)
        if ta ~= tb then
            -- ([Q3-ui2] 2026-12-12, players' report PR-09) a structure family starts at the highest tier the builder can
            -- build and the next press goes down (a tech 3 engineer's anti-air key: tech 3, then 2, then 1)
            if f.high or f.kind == 'build' then return ta > tb end
            return ta < tb
        end
        if index then
            local ia, ib = index[a] or 1000, index[b] or 1000
            if ia ~= ib then return ia < ib end
        elseif unit then
            local ma, mb = Mass(a), Mass(b)
            if ma ~= mb then return ma > mb end
        end
        return a < b
    end)
    return list
end

-- [hotbuild layout] Whether the selection can build something of a family now, `can` its buildable blueprints (the
-- current key map's labels ask this for every key: hotkeys.lua MergedMap)
function CanBuild(f, selection, can)
    if not f then return false end
    if f.kind == 'upgrade' or f.kind == 'template' or f.kind == 'queuetemplate' then return Choices(f, selection)[1] ~= nil end
    if f.upgrades and CanUpgrade(selection) then return true end
    for _, id in can or {} do
        if Holds(f, id) and not (f.noUpgrade and UpgradeOf(id, selection)) then return true end
    end
    return false
end

local function NeedsPlacing(id)
    local bp = __blueprints[id]
    return (bp and bp.Physics and bp.Physics.MotionType == 'RULEUMT_None')
        or (categories.NEEDMOBILEBUILD and EntityCategoryContains(categories.NEEDMOBILEBUILD, id))
end

function Refuse()
    PlaySound(Sound({ Cue = 'UI_Menu_Error_01', Bank = 'Interface' }))
end

-- Whether this game takes our keys at all: not a Vanilla game (mode.lua), not an observer, not a replay. (A key whose
-- family does nothing then gives its order, as the game's own key would: hotkeys.lua.)
function Active()
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return false end
    local ok, watching = pcall(function() return SessionIsReplay() or GetFocusArmy() == -1 end)
    return not (ok and watching)
end

-- [Q3-ui2] (2026-12-11; ui.md F-ui-019) The upgrade chain: for each selected building the highest step it can queue
-- now. A building upgrading (or with an upgrade queued by this key) gets the step after that one queued behind it, so
-- one press per tier queues a whole chain (a tech 1 extractor upgrading to tech 2: its tech 3 upgrade; the engine hands
-- the queued order to the upgraded building, sim/commands.cpp NotifyUpgrade). Where a building has more than one
-- upgrade, a support factory's is preferred (an HQ factory's), else its blueprint's own UpgradesTo. Each building is
-- ordered on its own; the selection is put back after.
local chain = {}   -- entity id -> { to = the blueprint its last queued step makes, at = when }

local function Valid(id) return id and id ~= '' and id ~= 'none' and __blueprints[id] ~= nil end

-- what a building becomes when what it is doing now is done: its last queued step (while it still has orders), the
-- upgrade under way (the unit it is building), or itself
local function EndOf(u)
    local id = u:GetEntityId()
    local queue = nil
    pcall(function() queue = u:GetCommandQueue() end)
    local busy = queue and queue[1] ~= nil
    local c = chain[id]
    if c and busy then return c.to end
    chain[id] = nil
    local focus = nil
    pcall(function() focus = u:GetFocus() end)
    if busy and focus and not focus:IsDead() then
        local fbp = focus:GetBlueprint()
        if fbp and fbp.General and string.lower(fbp.General.UpgradesFrom or '') == string.lower(u:GetBlueprint().BlueprintId) then
            return fbp.BlueprintId
        end
    end
    return nil
end

-- the step after `from` (nil: the building itself, whose choices are `can`)
local function StepAfter(u, from, can)
    local own = u:GetBlueprint()
    if not from then
        local list = {}
        for id in can do
            local bp = __blueprints[id]
            local f = bp and bp.General and bp.General.UpgradesFrom
            if (f and string.lower(f) == string.lower(own.BlueprintId)) or (own.General and own.General.UpgradesTo == id) then
                table.insert(list, id)
            end
        end
        table.sort(list)
        local support = categories.SUPPORTFACTORY
        if support then
            for _, id in list do
                if EntityCategoryContains(support, id) then return id end
            end
        end
        if own.General and Valid(own.General.UpgradesTo) and can[own.General.UpgradesTo] then return own.General.UpgradesTo end
        return list[1]
    end
    local bp = __blueprints[from]
    local to = bp and bp.General and bp.General.UpgradesTo
    if Valid(to) then return to end
    return nil
end

-- The selected buildings' next steps queued (`dry`: only worked out); returns the first step and how many were ordered
function UpgradeChain(selection, dry)
    local _, _, buildable = GetUnitCommandData(selection)
    local can = {}
    for _, id in (buildable and EntityCategoryGetUnitList(buildable)) or {} do can[id] = true end
    local steps = {}
    for _, u in selection or {} do
        if u and not u:IsDead() and u:IsInCategory('STRUCTURE') then
            local from = EndOf(u)
            local to = StepAfter(u, from, can)
            if to then table.insert(steps, { unit = u, to = to }) end
        end
    end
    if dry or not steps[1] then return steps[1] and steps[1].to or nil, table.getn(steps) end
    for _, s in steps do
        SelectUnits({ s.unit })
        IssueBlueprintCommand("UNITCOMMAND_Upgrade", s.to, 1, false)
        chain[s.unit:GetEntityId()] = { to = s.to, at = CurrentTime() }
    end
    SelectUnits(selection)
    return steps[1].to, table.getn(steps)
end

-- The selected units' upgrades started ([Q3-ui2] the chain's next steps)
local function StartUpgrades(selection)
    local to = UpgradeChain(selection)
    return to
end

-- A family's key pressed with this selection: true when it did something (placing, queueing or upgrading), false
-- when the selection can build nothing of the family (nothing is done then: the caller gives the key's order, or the
-- error sound). `shift`: the key was pressed with Shift (a factory queues 5).
-- [Q3-ui2] (2026-12-11; ui.md F-ui-018) A factory's choosing: a family of the hotbuild presets (`group`) holding more
-- than one unit the selected factories can build. The strip stays up (hbpreview.lua, no fading); each press of the key
-- picks the next (Alt and the key, the one before); each left click on the map queues the pick at the factories (1, or
-- 5 with Shift held at the click: our worldview.lua hook's ChooseClick) and the choosing stays open for more; a right
-- click, another family's key or another selection ends it. A family with one such unit queues it at once.
Choose = { open = false }

function CloseChoose()
    if not Choose.open then return end
    Choose = { open = false }
    pcall(function() Preview().Hide() end)
end

local function FirstId(selection)
    local u = selection and selection[1]
    return u and not u:IsDead() and u:GetEntityId() or nil
end

local function OpenChoose(action, list, index, selection)
    CloseChoose()
    Choose = { open = true, action = action, list = list, index = index, first = FirstId(selection), queued = 0 }
    pcall(function() Preview().Show(list, index, nil) end)
    local mine = Choose
    -- (another selection ends it, the strip with it)
    ForkThread(function()
        while Choose == mine and mine.open do
            WaitSeconds(0.2)
            if Choose == mine and FirstId(GetSelectedUnits()) ~= mine.first then CloseChoose() end
        end
    end)
end

-- A left click on the map while choosing: the pick queued (true), or false when the choosing is over
function ChooseClick(shift)
    if not Choose.open then return false end
    local sel = GetSelectedUnits()
    if FirstId(sel) ~= Choose.first then CloseChoose() return false end
    local id = Choose.list[Choose.index]
    local count = shift and 5 or 1
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", id, count)
    Choose.queued = Choose.queued + count
    State.built, State.count, State.upgrade = id, count, false
    return true
end

-- A family's key pressed with this selection: true when it did something (placing, queueing, choosing or upgrading),
-- false when the selection can build nothing of the family (nothing is done then: the caller gives the key's order, or
-- the error sound). `shift`: the key was pressed with Shift (a factory queues 5). `backwards` ([Q3-ui2]): Alt and the
-- key, the previous choice.
function Try(action, selection, shift, backwards)
    local f = byAction[action]
    if not f then return false end
    HookCommandMode()
    if Choose.open and Choose.action ~= action then CloseChoose() end
    local now = CurrentTime()
    local first = FirstId(selection)
    if f.kind == 'upgrade' then
        local to = StartUpgrades(selection)
        if not to then return false end
        State.presses = State.presses + 1
        State.family, State.built, State.upgrade, State.count, State.choosing = action, to, true, 1, false
        last.action, last.at, last.index, last.first = action, now, 1, first
        return true
    end
    -- ([Q3-ui2] a family with `upgrades`: the selected buildings' upgrade first, as the upgrade family's key does)
    if f.upgrades then
        local to = StartUpgrades(selection)
        if to then
            State.presses = State.presses + 1
            State.family, State.built, State.upgrade, State.count, State.template, State.choosing = action, to, true, 1, nil, false
            last.action, last.at, last.index, last.first = action, now, 1, first
            return true
        end
    end
    -- ([Q3-ui2] choosing at a factory: the next pick)
    if Choose.open and Choose.action == action and Choose.first == first then
        local n = table.getn(Choose.list)
        if backwards then Choose.index = math.mod(Choose.index - 2 + n, n) + 1 else Choose.index = math.mod(Choose.index, n) + 1 end
        State.presses = State.presses + 1
        State.family, State.built, State.count, State.choosing = action, Choose.list[Choose.index], 0, true
        pcall(function() Preview().Show(Choose.list, Choose.index, nil) end)
        return true
    end
    local list = Choices(f, selection)
    if not list[1] then return false end
    State.presses = State.presses + 1
    State.family = action
    State.choosing = false
    local n = table.getn(list)
    local index = backwards and n or 1
    if last.action == action and now - last.at < CycleSeconds() and last.first == first and last.n == n then
        if backwards then index = math.mod(last.index - 2 + n, n) + 1 else index = math.mod(last.index, n) + 1 end
    end
    last.action, last.at, last.index, last.first, last.n = action, now, index, first, n
    local function Placing(name)
        starting = true
        pcall(function() import('/lua/ui/game/commandmode.lua').StartCommandMode("build", { name = name }) end)
        starting = false
    end
    if f.kind == 'queuetemplate' then
        -- ([Q3-ui2] a factory queue template: given to every selected factory, as a click in the build menu's tab does)
        local t = list[index]
        State.built, State.upgrade, State.count, State.template = t.templateData[1][1], false, 1, t.name
        pcall(function() import('/moho64ui/reforged/queuetemplates.lua').Apply(t, selection) end)
        pcall(function() Preview().Show(list, index, CycleSeconds()) end)
        return true
    end
    if f.kind == 'template' then
        -- [hotbuild layout] the template on the cursor, as a click on its icon in the build panel's templates tab
        local t = list[index]
        local firstBp = t.templateData[3][1]
        State.built, State.upgrade, State.count, State.template = firstBp, false, 1, t.name
        ClearBuildTemplates()
        Placing(firstBp)
        SetActiveBuildTemplate(t.templateData)
        pcall(function() Preview().Show(list, index, CycleSeconds()) end)
        return true
    end
    local id = list[index]
    State.built, State.upgrade, State.count, State.template = id, false, 1, nil
    if UpgradeOf(id, selection) then
        State.upgrade = true
        IssueBlueprintCommand("UNITCOMMAND_Upgrade", id, 1, false)
    elseif NeedsPlacing(id) then
        Placing(id)
    elseif f.kind == 'unit' and f.group and n > 1 then
        -- ([Q3-ui2] several units to pick from: the choosing)
        State.count, State.choosing = 0, true
        OpenChoose(action, list, index, selection)
        return true
    else
        local count = (shift and 5) or 1
        State.count = count
        IssueBlueprintCommand("UNITCOMMAND_BuildFactory", id, count)
    end
    pcall(function() Preview().Show(list, index, CycleSeconds()) end)
    return true
end

-- The key action of a family pressed (Alt and a letter at first; the tests call it too): the family's next blueprint,
-- or the error sound when the selection can build none of it. ([Q3-ui2] `backwards`: the previous choice)
function Press(action, backwards)
    if not Active() then return end
    if not byAction[action] then return end
    local shift = false
    pcall(function() shift = IsKeyDown('SHIFT') end)
    if not Try(action, GetSelectedUnits(), shift, backwards) then
        State.presses = State.presses + 1
        State.family, State.built = action, nil
        Refuse()
    end
end

-- The key on an icon: the key of the family holding a blueprint, in the active preset ("A+E", "E"), or nil
function KeyFor(id)
    if not id then return nil end
    local ok, text = pcall(function() return import('/moho64ui/reforged/hotkeys.lua').LabelFor(id) end)
    if ok then return text end
    WARN("Reforged hotbuild: the icon's key: " .. tostring(text))
    return nil
end
