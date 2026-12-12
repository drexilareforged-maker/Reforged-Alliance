-- [supcom-fork] (2026-12-11, builder fact) HQ and support factories, the interface's half. Only a Reforged game's
-- blueprints mark the factories (ReforgedFactory: kind 'hq' or 'support', faction, layer, tech; made by
-- data/fixes-stock/rules/20-factories.lua), so in a Vanilla game nothing here finds anything to do. The rules are the
-- sim's (our hook of /lua/sim/Unit.lua).
--   * The build panel marks an HQ's icon "HQ" (a support factory wears its HQ's picture; our hook of construction.lua).
--   * The unit view says when a support factory of the player's lacks the HQ its tech's units need: its build list then
--     holds none of them (our hook of unitview.lua).
--   * The hotbuild Upgrades key upgrades a tech 1 factory to its support factory when the army may build one (it owns
--     the HQ), otherwise to the HQ (/moho64ui/reforged/hotbuild.lua).

local LayerWords = { LAND = 'Land', AIR = 'Air', NAVAL = 'Naval' }

-- A blueprint's ReforgedFactory table, or nil.
function KindOf(id)
    local bp = type(id) == 'string' and __blueprints[id]
    return bp and bp.ReforgedFactory or nil
end

-- The upgrade for a unit (blueprint `ubp`) whose own upgrade is `to`: its support factory when `can[support]` (the
-- selection may build it now), else `to`.
function UpgradeFor(ubp, to, can)
    local k = KindOf(to)
    if not k or k.kind ~= 'hq' or not ubp then return to end
    local support = string.sub(to, 1, 5) .. '1' .. string.sub(to, 7)
    local sbp = __blueprints[support]
    if can and can[support] and sbp and sbp.General and sbp.General.UpgradesFrom == ubp.BlueprintId then return support end
    return to
end

-- For a support factory of the focus army's: the words "needs a Tech 2 Land HQ" while its build list holds none of its
-- tech's mobile units (other than engineers), else nil.
function MissingHQ(unit)
    if not unit or unit:IsDead() or unit:GetArmy() ~= GetFocusArmy() then return nil end
    local k = KindOf(unit:GetBlueprint().BlueprintId)
    if not k or k.kind ~= 'support' then return nil end
    local _, _, buildable = GetUnitCommandData({ unit })
    if not buildable then return nil end
    local own = categories.MOBILE * categories['TECH' .. k.tech] - categories.CONSTRUCTION
    if table.getn(EntityCategoryGetUnitList(buildable * own) or {}) > 0 then return nil end
    return 'needs a Tech ' .. k.tech .. ' ' .. (LayerWords[k.layer] or '') .. ' HQ'
end
