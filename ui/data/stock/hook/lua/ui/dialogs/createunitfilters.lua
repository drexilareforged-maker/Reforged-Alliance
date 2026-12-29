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

    -- (TODO 239) (players' wish) the search does not tell capitals from small letters, the Russian ones too. The original did so for the
    -- Latin letters of the description only: an id typed in capitals, or a Russian word without its capital, found nothing.
    -- (string.lower knows only the Latin letters; UTF-8)
    local function Fold(text)
        text = string.gsub(string.lower(tostring(text or '')), '\208([\144-\175])', function(c)
            local b = string.byte(c)
            if b < 160 then return '\208' .. string.char(b + 32) end
            return '\209' .. string.char(b - 32)
        end)
        text = string.gsub(text, '\208\129', '\208\181')   -- (the two forms of ye are one)
        text = string.gsub(text, '\209\145', '\208\181')
        return text
    end

    for _, filter in Filters do
        if filter.key == 'custominput' then
            local byText = filter.sortFunc
            filter.sortFunc = function(id, text)
                local want = Fold(text)
                if byText(id, want) then return true end
                local desc = Fold(LOC(__blueprints[id].Description))
                return want ~= '' and string.sub(desc, 1, string.len(want)) == want
            end
        end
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

    -- (TODO 239) (players' wish) the units tests are made with: the Paragon, the Hive in its three levels, every commander
    local Testing = { xab1401 = true, xrb0104 = true, xrb0204 = true, xrb0304 = true }
    table.insert(Filters, { title = 'Testing', key = 'testing', choices = { { title = 'Usual', key = 'usual', sortFunc = function(id)
        return Testing[id] or EntityCategoryContains(categories.COMMAND, id)
    end } } })
end
