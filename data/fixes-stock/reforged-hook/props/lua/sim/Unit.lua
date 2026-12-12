-- [supcom-fork] (2026-12-11, builder fact) Small props and trees do not block construction (the clean-room notes
-- F-sim-320). A Reforged hook (package "props": the engine joins it to the end of /lua/sim/Unit.lua only in a Reforged
-- game, after the packages before it in name order). Unit becomes a class of its own made from the one it finds.
--   * A STRUCTURE that starts construction on the Land layer, built by a unit that is no structure (an upgrade is
--     built by the structure it replaces: it removes nothing), removes every small reclaimable prop under it, with no
--     resources given: a prop whose centre lies within the structure's largest mesh extent (Physics.MeshExtentsX/Y/Z;
--     its largest size when it has none) from the structure's centre.
--   * Cleared: a prop with none of the categories OBSTRUCTSBUILDING ("blocks building on its spot"; REFORGEDBLOCKSBUILD,
--     the balance's earlier name for it, counts too) and INVULNERABLE, and no wreck (the blueprint loader gives every
--     wreck that category). Props of 10 mass or more all carry it in the game's data; one that does not is kept too.
--     So single trees and small props go; tree groups, rocks that carry it, wrecks and INVULNERABLE ones stay
--     (Reader R-q3 Q13).
--   * The placement half is the blueprint rule data/fixes-stock/rules/56-small-props.lua (small props that held the
--     occupancy grid hold it no longer).
do
    local Before = Unit

    local Keep = { OBSTRUCTSBUILDING = true, REFORGEDBLOCKSBUILD = true, INVULNERABLE = true }

    local function Clearable(p)
        if not IsProp(p) or p:BeenDestroyed() or p.AssociatedBP then return false end
        local bp = p:GetBlueprint()
        if not bp then return false end
        for _, c in bp.Categories or {} do
            if Keep[c] then return false end
        end
        local mass = p.MaxMassReclaim or p.MassReclaim or (bp.Economy and bp.Economy.ReclaimMassMax) or 0
        return mass < 10
    end

    local function Reach(bp)
        local ph = bp.Physics or {}
        local r = math.max(ph.MeshExtentsX or 0, ph.MeshExtentsY or 0, ph.MeshExtentsZ or 0)
        if r <= 0 then r = math.max(bp.SizeX or 0, bp.SizeY or 0, bp.SizeZ or 0) end
        return r
    end

    Unit = Class(Before) {
        OnStartBeingBuilt = function(self, builder, layer)
            local r = Before.OnStartBeingBuilt(self, builder, layer)
            if layer == 'Land' and EntityCategoryContains(categories.STRUCTURE, self)
                and not (builder and not builder:BeenDestroyed() and EntityCategoryContains(categories.STRUCTURE, builder)) then
                local reach = Reach(self:GetBlueprint())
                if reach > 0 then
                    local p = self:GetPosition()
                    for _, e in GetReclaimablesInRect(p[1] - reach, p[3] - reach, p[1] + reach, p[3] + reach) or {} do
                        if Clearable(e) then
                            local q = e:GetPosition()
                            local dx, dz = q[1] - p[1], q[3] - p[3]
                            if dx * dx + dz * dz <= reach * reach then e:Destroy() end
                        end
                    end
                end
            end
            return r
        end,
    }
end
