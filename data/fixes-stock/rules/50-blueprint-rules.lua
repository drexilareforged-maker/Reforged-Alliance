-- [supcom-fork] (2026-12-11, builder fact) Blueprint-wide rules of the Reforged mode (clean-room notes F-sim-335). A
-- Reforged rules file: the engine runs it only in a Reforged game, after the rules files with lower numbers (the
-- balance's 10 to 12), so its step comes after theirs.
--   * The guard scan radius (AI.GuardScanRadius: how far a unit reaches for targets on attack-move and patrol), for
--     every unit that is not an engineer (ENGINEER: engineers, commanders, support commanders, drones keep theirs)
--     and whose blueprint leaves it unset (a value the balance's load-time rule put there, marked
--     bp.Reforged.GuardScanByRule, counts as unset, and on an engineer it is taken away again; a value the blueprint
--     sets itself is kept):
--       - structures and dummy units (STRUCTURE, DUMMYUNIT): 0;
--       - other units read only the first weapon in their list: 0 when there is none, or when it is a dummy weapon,
--         a death weapon (WeaponCategory Death), a crash impact (Label DeathImpact, DisplayName Air Crash), even if a
--         real weapon comes later;
--       - else 0.8 x its MaxRadius (0 when it has none) for a LAND unit whose first weapon is anti-air (range
--         category UWRC_AntiAir), 1.1 x for every other unit, capped by tier (tech 1 not naval 40; tech 1 naval or
--         tech 2 not naval 80; tech 2 naval or tech 3 not naval 120; tech 3 naval or experimental 160; no tech
--         category: no cap), then rounded down (range 26: 28.6, so 28).
ReforgedBlueprintStep('guard scan radius', function(bps)
    local function Cats(bp)
        local s = {}
        for _, c in ipairs(bp.Categories or {}) do s[c] = true end
        return s
    end
    -- a first weapon that gives no radius: a dummy, a death weapon or a crash impact
    local function NoRadius(w)
        return w.DummyWeapon == true or w.WeaponCategory == 'Death' or w.Label == 'DeathImpact'
            or w.DisplayName == 'Air Crash'
    end
    local set = 0
    for id, bp in pairs(bps.Unit) do
        local c = Cats(bp)
        local own = bp.AI and bp.AI.GuardScanRadius
        local byRule = bp.Reforged and bp.Reforged.GuardScanByRule
        if c.ENGINEER and byRule then
            -- (an engineer is left alone: a value an earlier rule put there goes, so it has its own or the default)
            bp.AI.GuardScanRadius = nil
            bp.Reforged.GuardScanByRule = nil
        elseif not c.ENGINEER and (own == nil or byRule) then
            local value
            local first = bp.Weapon and bp.Weapon[1]
            if c.STRUCTURE or c.DUMMYUNIT or not first or NoRadius(first) then
                value = 0
            else
                local cap = nil
                if c.EXPERIMENTAL then cap = 160
                elseif c.TECH3 then cap = c.NAVAL and 160 or 120
                elseif c.TECH2 then cap = c.NAVAL and 120 or 80
                elseif c.TECH1 then cap = c.NAVAL and 80 or 40 end
                local share = (c.LAND and first.RangeCategory == 'UWRC_AntiAir') and 0.8 or 1.1
                value = share * (first.MaxRadius or 0)
                if cap and value > cap then value = cap end
                value = math.floor(value + 1e-6)
            end
            bp.AI = bp.AI or {}
            bp.AI.GuardScanRadius = value
            set = set + 1
        end
    end
    LOG('Reforged blueprint rules: guard scan radius set on ', set, ' unit(s)')
end)
