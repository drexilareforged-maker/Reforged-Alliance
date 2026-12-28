-- (TODO 214) (ours, 2026-12-28; players' report "the T3 level includes T2 artillery, T2 mobile shields") This file is a hook: the
-- program reads it after the original game's /lua/ui/dialogs/createunitfilters.lua (the Debug Spawn window's filters), as one chunk
-- with it. The original takes the Tech Level from the fifth letter of the unit's id, and the ids do not hold to that (ual0201, the
-- Aeon light tank, is T1; ueb2303 is the T2 artillery): 83 units (Reforged) stood under a wrong level or under none. Now the unit's own
-- categories say it. Units without a level (civilian buildings, beacons) stay where the original lists them.
-- A window of the cheats only, nothing of the simulation: so in both modes.
do
    local Levels = { t1 = 'TECH1', t2 = 'TECH2', t3 = 'TECH3', t4 = 'EXPERIMENTAL' }

    local function LevelOf(id)
        for key, name in Levels do
            if EntityCategoryContains(categories[name], id) then return key end
        end
        return nil
    end

    for _, filter in Filters do
        if filter.key == 'tech' then
            for _, choice in filter.choices do
                local key, byId = choice.key, choice.sortFunc
                if Levels[key] then
                    choice.sortFunc = function(id)
                        local level = LevelOf(id)
                        if level then return level == key end
                        return byId(id)
                    end
                end
            end
        end
    end
end
