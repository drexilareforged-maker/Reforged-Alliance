-- [reforged-rules] (ours, 2026-12-26; TODO 141 c, bug post 1586554130011394151: "the range of their main guns isn't properly
-- indicated, showing as WAY bigger than they truly are") The circles on the ground say how far a unit reaches.
--   * A circle belongs to a kind of weapon (RangeCategory) and is drawn for the units in that kind's OVERLAY category. The
--     Reforged balance gives some guns another kind (the Fatboy's main guns are artillery) without the category, so the gun's
--     circle was gone: every unit gets the category of each direct or indirect fire weapon it has from the start.
--   * OVERLAYMISC draws AI.StagingPlatformScanRadius: for a unit that is an air base too (the Fatboy, the Atlantis, the Czar,
--     the carriers) how far off its planes look for it, 300 against guns that reach 100. In a Reforged game this circle is
--     the build range, in gold beside the gun circles: armed units that move leave the category. (The air base buildings and
--     the engineering stations keep theirs.)
--   * (2027-01-01, bug post 1588490477634723960: no circle at the cursor while a mod's light shield or light artillery is placed.)
--     Many mods' units name no OVERLAY category at all: 31 buildings of one mod, 32 of another. What a mod adds and a
--     player can build gets the category of every gun and of the shield dome it has. Small ones (under 8: a mine, a wall's own shield) stay without.
-- Categories of the interface only: nothing in the simulation or the AIs asks for them. (An upgrade's weapon has its circle
-- once the upgrade is there: ui/user/range_rings.cpp.)
local Kinds = { UWRC_DirectFire = 'OVERLAYDIRECTFIRE', UWRC_IndirectFire = 'OVERLAYINDIRECTFIRE' }

-- every kind of gun, for the units of mods (above only the two a balance change moves a gun between)
local All = { UWRC_DirectFire = 'OVERLAYDIRECTFIRE', UWRC_IndirectFire = 'OVERLAYINDIRECTFIRE', UWRC_AntiAir = 'OVERLAYANTIAIR',
    UWRC_AntiNavy = 'OVERLAYANTINAVY', UWRC_Countermeasure = 'OVERLAYDEFENSE' }
local Least = 8

local function Has(list, cat)
    for _, c in list do if c == cat then return true end end
    return false
end

local function Buildable(list)
    for _, c in list do if type(c) == 'string' and string.sub(c, 1, 7) == 'BUILTBY' then return Has(list, 'SELECTABLE') end end
    return false
end

rawget(_G, 'ReforgedBlueprintStep')('range circles', function(bps)
    local added, left = '', ''
    local ids = {}
    for id, bp in (bps and bps.Unit) or {} do
        if type(id) == 'string' and type(bp) == 'table' and type(bp.Categories) == 'table' then table.insert(ids, id) end
    end
    table.sort(ids)
    for _, id in ids do
        local bp = bps.Unit[id]
        -- (only units that have a circle of some kind already: a mine or a civilian building has none on purpose)
        local shown = false
        for _, c in bp.Categories do if type(c) == 'string' and string.sub(c, 1, 7) == 'OVERLAY' then shown = true end end
        if shown and type(bp.Weapon) == 'table' then
            for _, w in bp.Weapon do
                local cat = type(w) == 'table' and Kinds[w.RangeCategory or '']
                if cat and not w.DummyWeapon and not w.EnabledByEnhancement and (w.MaxRadius or 0) > 0
                    and (w.Damage or 0) > 0 and w.WeaponCategory ~= 'Death' and not Has(bp.Categories, cat) then
                    table.insert(bp.Categories, cat)
                    added = added .. ' ' .. id
                end
            end
        end
        if Has(bp.Categories, 'OVERLAYMISC') and Has(bp.Categories, 'MOBILE') and not Has(bp.Categories, 'ENGINEER')
            and not Has(bp.Categories, 'COMMAND') and type(bp.Weapon) == 'table' and table.getn(bp.Weapon) > 0 then
            for i = table.getn(bp.Categories), 1, -1 do
                if bp.Categories[i] == 'OVERLAYMISC' then table.remove(bp.Categories, i) end
            end
            left = left .. ' ' .. id
        end
    end
    LOG('Reforged range circles: a gun\'s circle added:', added, '; no air base distance drawn any more:', left)
end)

ReforgedModUnitsStep('range circles', function(bps, ids)
    local given, n = '', 0
    for _, id in ids do
        local bp = bps.Unit[id]
        if type(bp.Categories) == 'table' and Buildable(bp.Categories) then
            local want, shield = {}, type(bp.Defense) == 'table' and type(bp.Defense.Shield) == 'table' and bp.Defense.Shield
            if shield and (tonumber(shield.ShieldSize) or 0) >= Least then table.insert(want, 'OVERLAYDEFENSE') end
            for _, w in (type(bp.Weapon) == 'table' and bp.Weapon) or {} do
                local cat = type(w) == 'table' and All[w.RangeCategory or '']
                if cat and not w.DummyWeapon and not w.EnabledByEnhancement and (tonumber(w.MaxRadius) or 0) >= Least
                    and (tonumber(w.Damage) or 0) > 0 and w.WeaponCategory ~= 'Death' then
                    table.insert(want, cat)
                end
            end
            for _, cat in want do
                if not Has(bp.Categories, cat) then
                    table.insert(bp.Categories, cat)
                    given = given .. ' ' .. id .. '/' .. string.sub(cat, 8)
                    n = n + 1
                end
            end
        end
    end
    LOG('Reforged range circles: ', n, ' given to the ', table.getn(ids), ' units of mods:', given)
end)
