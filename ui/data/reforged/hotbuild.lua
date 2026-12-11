-- Reforged's hotbuild keys (ours, 2026-12-02; the QoL list's "Hotbuild keys" and "keys on the build icons"; requested: the
-- mass marker and build-icon key items). One key per family of buildings: with builders selected, the key starts placing the
-- family's lowest tier they can build; pressed again within two seconds, the next tier, and so on round. With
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
-- preset gives them (hotkeys.lua; Alt and a letter, as at first). The order a press takes them in: the lowest tier
-- first, a unit family's heaviest of a tier first; `ordered`: the pieces' order before the tier; `high`: the highest
-- tier first; `ids`: their order within a tier. `noUpgrade`: the family never upgrades the selected buildings (its key
-- passes to the unit family or the order instead).
Families = {
    { action = 'reforged_hotbuild_land', key = 'Alt-F', kind = 'build', name = 'Land factory', cat = 'STRUCTURE FACTORY LAND' },
    { action = 'reforged_hotbuild_air', key = 'Alt-G', kind = 'build', name = 'Air factory', cat = 'STRUCTURE FACTORY AIR' },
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
      cat = { { 'STRUCTURE FACTORY LAND' }, { 'STRUCTURE FACTORY AIR' }, { 'STRUCTURE FACTORY NAVAL' }, { 'STRUCTURE GATE' } } },
    { action = 'reforged_hb_intel', kind = 'build', group = 'layout', noUpgrade = true, high = true,
      name = 'Radar, sonar, omni and optics (the highest tier first)',
      cat = 'STRUCTURE RADAR,STRUCTURE SONAR,STRUCTURE OMNI,STRUCTURE OPTICS,MOBILESONAR' },
    { action = 'reforged_hb_shield', kind = 'build', group = 'layout', noUpgrade = true, ordered = true, high = true,
      name = 'Shield generator (the highest tier first), then stealth field generator',
      cat = { { 'STRUCTURE SHIELD' }, { 'STRUCTURE COUNTERINTELLIGENCE' } } },
    { action = 'reforged_hb_antimissile', kind = 'build', group = 'layout', noUpgrade = true,
      name = 'Missile defense: tactical, then strategic', cat = 'STRUCTURE ANTIMISSILE' },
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
    -- factory builds its own faction's; pressed again within two seconds, the next the factory can build)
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
    { action = 'reforged_hu_t3_transport', kind = 'unit', group = 'layout', name = 'Tech 3 heavy air transport or torpedo bomber',
      ids = { 'xea0306', 'xaa0306' } },
}

-- for the tests: the last press's family, what it started, whether it was an upgrade, how many presses there were
State = { family = nil, built = nil, upgrade = false, count = 0, presses = 0 }

local byAction = {}
for _, f in Families do byAction[f.action] = f end

function Family(action) return byAction[action] end

local last = { action = nil, at = -100, index = 0 }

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
        if to and to ~= '' and to ~= 'none' and can[to] then
            if not groups[to] then groups[to] = {}; n = n + 1 end
            table.insert(groups[to], u)
        end
    end
    return groups, n
end

function IsUpgrade(id, selection) return UpgradeOf(id, selection) end

-- [hotbuild layout] The player's saved build templates the selection can build, in their saved order: as the game's
-- own build panel offers them (its templates tab): every selected unit mobile, every blueprint of the template one the
-- selection can build.
local function Templates(selection)
    local list = {}
    local saved = nil
    pcall(function() saved = import('/lua/ui/game/build_templates.lua').GetTemplates() end)
    if type(saved) ~= 'table' then return list end
    for _, u in selection do
        if not u or u:IsDead() or not u:IsInCategory('MOBILE') then return list end
    end
    local _, _, buildable = GetUnitCommandData(selection)
    local can = {}
    for _, id in (buildable and EntityCategoryGetUnitList(buildable)) or {} do can[id] = true end
    for i = 1, table.getn(saved) do
        local t = saved[i]
        local ok = type(t) == 'table' and type(t.templateData) == 'table' and type(t.templateData[3]) == 'table'
        if ok then
            for _, entry in t.templateData do
                if type(entry) == 'table' and not can[entry[1]] then ok = false; break end
            end
        end
        if ok then table.insert(list, t) end
    end
    return list
end

-- what the selection can build of a family, lowest tier first (a unit family: the heaviest of a tier first, which
-- is the tier's main unit; a building family: by blueprint, as at first); [hotbuild layout] `ordered`, `high`, `ids`
-- and `noUpgrade` as the families' list says. A template family: the templates (tables), not blueprints.
function Choices(f, selection)
    if not f or not selection or not selection[1] then return {} end
    if f.kind == 'upgrade' then
        local groups = Upgrades(selection)
        local list = {}
        for to in groups do table.insert(list, to) end
        table.sort(list)
        return list
    end
    if f.kind == 'template' then return Templates(selection) end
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
        if f.ordered then
            local pa, pb = PieceOf(f, a), PieceOf(f, b)
            if pa ~= pb then return pa < pb end
        end
        local ta, tb = Tier(a), Tier(b)
        if ta ~= tb then
            if f.high then return ta > tb end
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
    if f.kind == 'upgrade' or f.kind == 'template' then return Choices(f, selection)[1] ~= nil end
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

-- The selected units' upgrades started (grouped by what they upgrade to; the selection put back after)
local function StartUpgrades(selection)
    local groups, n = Upgrades(selection)
    if n == 0 then return nil end
    local first
    if n == 1 then
        for to in groups do first = to; IssueBlueprintCommand("UNITCOMMAND_Upgrade", to, 1, false) end
    else
        for to, units in groups do
            first = first or to
            SelectUnits(units)
            IssueBlueprintCommand("UNITCOMMAND_Upgrade", to, 1, false)
        end
        SelectUnits(selection)
    end
    return first
end

-- A family's key pressed with this selection: true when it did something (placing, queueing or upgrading), false
-- when the selection can build nothing of the family (nothing is done then: the caller gives the key's order, or the
-- error sound). `shift`: the key was pressed with Shift (a factory queues 5).
function Try(action, selection, shift)
    local f = byAction[action]
    if not f then return false end
    if f.kind == 'upgrade' then
        local to = StartUpgrades(selection)
        if not to then return false end
        State.presses = State.presses + 1
        State.family, State.built, State.upgrade, State.count = action, to, true, 1
        last.action, last.at, last.index = action, CurrentTime(), 1
        return true
    end
    local list = Choices(f, selection)
    if not list[1] then return false end
    State.presses = State.presses + 1
    State.family = action
    local now = CurrentTime()
    local index = 1
    if last.action == action and now - last.at < 2 then index = math.mod(last.index, table.getn(list)) + 1 end
    last.action, last.at, last.index = action, now, index
    if f.kind == 'template' then
        -- [hotbuild layout] the template on the cursor, as a click on its icon in the build panel's templates tab
        local t = list[index]
        local first = t.templateData[3][1]
        State.built, State.upgrade, State.count, State.template = first, false, 1, t.name
        ClearBuildTemplates()
        import('/lua/ui/game/commandmode.lua').StartCommandMode("build", { name = first })
        SetActiveBuildTemplate(t.templateData)
        return true
    end
    local id = list[index]
    State.built, State.upgrade, State.count, State.template = id, false, 1, nil
    if UpgradeOf(id, selection) then
        State.upgrade = true
        IssueBlueprintCommand("UNITCOMMAND_Upgrade", id, 1, false)
    elseif NeedsPlacing(id) then
        import('/lua/ui/game/commandmode.lua').StartCommandMode("build", { name = id })
    else
        local count = (shift and 5) or 1
        State.count = count
        IssueBlueprintCommand("UNITCOMMAND_BuildFactory", id, count)
    end
    return true
end

-- The key action of a family pressed (Alt and a letter at first; the tests call it too): the family's next blueprint,
-- or the error sound when the selection can build none of it.
function Press(action)
    if not Active() then return end
    if not byAction[action] then return end
    local shift = false
    pcall(function() shift = IsKeyDown('SHIFT') end)
    if not Try(action, GetSelectedUnits(), shift) then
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
