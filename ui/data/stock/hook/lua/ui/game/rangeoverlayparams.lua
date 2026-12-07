-- [supcom-fork] The build range of commanders and engineers as a ring on the ground (ours, 2026-12-01; the user: "I no
-- longer see the commanders influence range for building things"). This file is a hook: the program reads it after
-- the game's /lua/ui/game/rangeoverlayparams.lua, which stays as it is, and before multifunction.lua hands each overlay
-- to the engine (SetOverlayFilter).
--
-- The engine draws the "Miscellaneous" overlay of a unit (ui/user/range_rings.cpp) at its blueprint's
-- AI.StagingPlatformScanRadius, for the units the overlay's categories hold: on the original game's scripts that is
-- OVERLAYMISC alone (staging platforms, carriers, the Fatboy), so no builder had a ring. Here, in the interface only:
--   - the overlay's categories also take the mobile builders that walk (commanders, sub-commanders, engineers; not the
--     UEF commander's flying drones);
--   - each such builder's interface blueprint is given the radius it builds within: Economy.MaxBuildDistance plus its
--     own footprint plus 1. That is the engine's build check (sim/build.cpp InBuildRange: the gap between the builder
--     and the site, less the builder's footprint and the building's skirt, within MaxBuildDistance) for the smallest
--     building there is; a bigger building's middle may lie further out by its skirt. The UEF commander: 10 + 1 + 1 = 12.
-- Nothing of the simulation changes: its blueprints are not these, and the simulation never reads this radius of a
-- unit that walks (it is the radius in which an aircraft looks for a staging platform).
do
    local function Builders()
        local c = categories
        if not c or not c.MOBILE then return nil end
        local walkers = c.MOBILE - (c.AIR or (c.MOBILE - c.MOBILE))
        local builders = (c.COMMAND or (c.MOBILE - c.MOBILE)) + (c.ENGINEER or (c.MOBILE - c.MOBILE))
        if c.SUBCOMMANDER then builders = builders + c.SUBCOMMANDER end
        return builders * walkers
    end

    -- the build radius of one blueprint table, or nil when it is no walking builder
    local function BuildRadius(bp)
        if type(bp) ~= 'table' or type(bp.Economy) ~= 'table' then return nil end
        local reach = bp.Economy.MaxBuildDistance
        if type(reach) ~= 'number' or reach <= 0 then return nil end
        local builder, flies = false, false
        for _, cat in (type(bp.Categories) == 'table' and bp.Categories or {}) do
            if cat == 'COMMAND' or cat == 'ENGINEER' or cat == 'SUBCOMMANDER' then builder = true end
            if cat == 'AIR' then flies = true end
        end
        if not builder or flies then return nil end
        -- (the footprint as the engine derives it: the blueprint's, else its size rounded up, 1 at least)
        local f = type(bp.Footprint) == 'table' and bp.Footprint or {}
        local sx = type(f.SizeX) == 'number' and f.SizeX or math.ceil(type(bp.SizeX) == 'number' and bp.SizeX or 1)
        local sz = type(f.SizeZ) == 'number' and f.SizeZ or math.ceil(type(bp.SizeZ) == 'number' and bp.SizeZ or 1)
        return reach + math.max(1, sx, sz) + 1
    end

    BuildRangeSet = 0   -- (the number of blueprints given a radius: for the tests)
    local ok, err = pcall(function()
        local misc = RangeOverlayParams and RangeOverlayParams.Miscellaneous
        local builders = Builders()
        if not misc or not builders or type(__blueprints) ~= 'table' then return end
        misc.Categories = misc.Categories and (misc.Categories + builders) or builders
        for _, bp in __blueprints do
            local r = BuildRadius(bp)
            if r then
                if type(bp.AI) ~= 'table' then bp.AI = {} end
                bp.AI.StagingPlatformScanRadius = r
                BuildRangeSet = BuildRangeSet + 1
            end
        end
    end)
    if not ok then WARN("Reforged build range: " .. tostring(err)) end
end
