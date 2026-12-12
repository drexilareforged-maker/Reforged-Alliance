-- [ui3] (ours, 2026-12-11; Q3-ui3, ui.md F-ui-082) Show all weapon ranges and show all intel ranges (this file is a hook: the program
-- reads it after the game's /lua/ui/game/multifunction.lua, which stays as it is; the two are one chunk, so the game's own
-- `activeFilters` and SetActiveOverlays are in reach). One key turns a whole set of the filters of the military/intel panel on
-- or off: if any filter of the set is on, all of the set go off (with the set's combining switch); if none is, all of them
-- go on. The weapon set: countermeasure, anti-naval, build range, anti-air, direct fire, indirect fire; the intel set:
-- counter-intelligence, omni, radar, sonar. The choices are kept in the profile as the panel keeps them. Reforged games only
-- (the key actions reforged_weapon_ranges_all and reforged_intel_ranges_all, no key at first).
do
    local sets = {
        weapon = { 'defense', 'antinavy', 'miscellaneous', 'antiair', 'directfire', 'indirectfire' },
        intel = { 'counterintel', 'omni', 'radar', 'sonar' },
    }
    local combos = { weapon = 'allmilitary', intel = 'allintel' }

    -- what a press did, for the tests: 'on', 'off' or nothing yet
    ReforgedRangesLast = false

    function ReforgedRanges(kind)
        local vanilla = true
        pcall(function() vanilla = import('/moho64ui/reforged/mode.lua').Vanilla() end)
        local set = sets[kind]
        if vanilla or not set then return end
        local any = false
        for _, key in set do
            if activeFilters[key] then any = true end
        end
        for _, key in set do
            activeFilters[key] = (not any) and true or nil
        end
        if any then activeFilters[combos[kind]] = nil end
        ReforgedRangesLast = any and 'off' or 'on'
        local ok, why = pcall(SetActiveOverlays)
        if not ok then WARN("Reforged range filters: " .. tostring(why)) end
    end
end
