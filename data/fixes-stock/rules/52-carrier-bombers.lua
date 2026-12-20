-- [rules1] (2026-12-19, players' 15.12 #26) Reforged games only. The Aeon, Cybran and Seraphim carriers (uas0303,
-- urs0303, xss0303) build, by the original's blueprints, AIR ANTINAVY (the tech 2 torpedo bomber), INTELLIGENCE and
-- ANTIAIR, and the Reforged balance table adds AIR GROUNDATTACK (gunships); the tech 1 and tech 3 bombers, which
-- the carriers can hold as well as the torpedo bomber (hangar class 3 and under: every bomber is class 2 or 3), were
-- missing. They get AIR BOMBER (the tech 1 bomber, the tech 2 bombers and the strategic bomber of their faction).
-- Transports stay out (they cannot dock: class 10). The UEF Atlantis builds every air unit already. Runs before
-- 53-mobile-factories.lua, which copies a carrier's list to its factory module.
ReforgedBlueprintStep('rules1: carriers build every bomber they can hold', function(bps)
    for id, faction in { uas0303 = 'AEON', urs0303 = 'CYBRAN', xss0303 = 'SERAPHIM' } do
        local bp = bps.Unit and bps.Unit[id]
        if bp then
            bp.Economy = bp.Economy or {}
            local list = bp.Economy.BuildableCategory or {}
            local want = 'BUILTBYTIER3FACTORY ' .. faction .. ' MOBILE AIR BOMBER'
            local have = false
            for _, c in list do
                if c == want then have = true end
            end
            if not have then table.insert(list, want) end
            bp.Economy.BuildableCategory = list
        end
    end
end)
