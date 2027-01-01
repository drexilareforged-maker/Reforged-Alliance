-- [fixes] (2026-12-11, builder bugs2) The fixes' blueprint half, Reforged games only (clean-room sim.md group F). Run
-- by the Reforged blueprint layer (reforged-hook/core/lua/system/Blueprints.lua) after the rules before it in sorted
-- order, once the game's own blueprints are loaded and before any mod's.
--   * F-sim-583: the Seraphim quantum gateway (xsb0304) has three exits: roll-off points (spin 0; X 0, Y 0, Z 3),
--     (spin -130; X -2.5, Y 0, Z -1.8) and (spin 130; X 2.5, Y 0, Z -1.8). The factory's own script already takes the
--     point nearest the rally point, so a unit now leaves by the exit on its rally point's side.
--   * F-sim-598 (the half the balance does not give): the UEF tech 3 sonar platform (ues0305), which has personal
--     stealth, is COUNTERINTELLIGENCE.
--   * F-sim-721 (seventh shift): the Cybran engineering station xrb0104 reaches xrb0204, and xrb0204 reaches xrb0304,
--     only by upgrading (General.ReforgedUpgradeOnly; the fixes package's Unit.OnStartBuild removes one begun otherwise).
--   * (2026-12-31, TODO 177, two players' reports) the Cybran tier 3 carrier (urs0303): the balance table gives its anti-air
--     guns 80 a shell, and each of the four guns fires four shells at once, twice a second: 2,560 a second, where the
--     Aeon and Seraphim carriers have 600 and 480. 17.5 a shell makes it 560. Measured with ui/tests/aa_carriers.lua on
--     one gunship, a second: Aeon 541, Seraphim 433, Cybran 1,517 before.
ReforgedBlueprintStep('fixes: the quantum gateway uses its three exits', function(bps)
    local bp = bps.Unit and bps.Unit['xsb0304']
    if not bp then return end
    bp.Physics = bp.Physics or {}
    bp.Physics.RollOffPoints = {
        { UnitSpin = 0, X = 0, Y = 0, Z = 3 },
        { UnitSpin = -130, X = -2.5, Y = 0, Z = -1.8 },
        { UnitSpin = 130, X = 2.5, Y = 0, Z = -1.8 },
    }
end)

ReforgedBlueprintStep('fixes: missing categories', function(bps)
    local bp = bps.Unit and bps.Unit['ues0305']
    if not bp then return end
    bp.Categories = bp.Categories or {}
    for _, c in bp.Categories do
        if c == 'COUNTERINTELLIGENCE' then return end
    end
    table.insert(bp.Categories, 'COUNTERINTELLIGENCE')
end)

-- F-sim-721 (seventh shift): the Cybran engineering station reaches its next tier only by upgrading (the fixes
-- package's Unit.OnStartBuild removes one begun any other way).
ReforgedBlueprintStep('fixes: upgrade-only build list entries', function(bps)
    for id, next in { xrb0104 = 'xrb0204', xrb0204 = 'xrb0304' } do
        local bp = bps.Unit and bps.Unit[id]
        if bp then
            bp.General = bp.General or {}
            bp.General.ReforgedUpgradeOnly = { next }
        end
    end
end)

-- Ninth shift (the balance table's rule rows): the slots of the air transports, and the Harbinger's personal bubble.
--   * Transport.ReforgedSmallSeats / ReforgedMediumSeats / ReforgedLargeSeats: how many small, medium and large units
--     a transport takes (clean-room sim.md F-sim-239, the three blueprint fields). Read by the "load into transports"
--     key (package unitkeys); without them it derives medium and large from the small count. What a transport can
--     carry at all stays its model's attach points (the engine's).
--   * Defense.Shield.ReforgedPersonalBubble (ual0303, F-sim-229): the shield covers only its owner (lua/shield.lua of
--     the fixes package).
ReforgedBlueprintStep('fixes: transport seats and the personal bubble', function(bps)
    local seats = {
        uaa0107 = { 6, 3, 1 }, uea0107 = { 6, 2, 1 }, ura0107 = { 6, 2, 1 }, xsa0107 = { 8, 4, 1 },
        uaa0104 = { 12, 6, 3 }, uea0104 = { 14, 6, 3 }, ura0104 = { 10, 4, 2 }, xsa0104 = { 16, 8, 4 },
        xea0306 = { 28, 12, 6 }, uea0203 = { 1, 1, 0 },
    }
    for id, n in seats do
        local bp = bps.Unit and bps.Unit[id]
        if bp then
            bp.Transport = bp.Transport or {}
            bp.Transport.ReforgedSmallSeats = n[1]
            bp.Transport.ReforgedMediumSeats = n[2]
            bp.Transport.ReforgedLargeSeats = n[3]
        end
    end
    local bp = bps.Unit and bps.Unit['ual0303']
    if bp and bp.Defense and bp.Defense.Shield then
        bp.Defense.Shield.ReforgedPersonalBubble = true
    end
end)

ReforgedBlueprintStep('fixes: the Cybran carrier\'s anti-air guns', function(bps)
    local bp = bps.Unit and bps.Unit['urs0303']
    for _, w in ipairs(bp and bp.Weapon or {}) do
        if type(w) == 'table' and w.WeaponCategory == 'Anti Air' and w.ProjectilesPerOnFire == 4 and w.Damage == 80 then
            w.Damage = 17.5
        end
    end
end)
