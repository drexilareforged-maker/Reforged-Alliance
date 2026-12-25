-- [supcom-fork] Our fixes of the original game's own scripts (step 9, 2026-12-24): joined to the end of
-- /lua/system/utils.lua when Sim::fixes is on (see trashbag.lua beside this file).
--
-- table.deepcopy and the tables the collector empties. A weak table (a metatable with __mode: every TrashBag) loses
-- an entry when the collector finds that nothing else holds its object, so what such a table holds at a given moment
-- depends on when the collector last ran, and that moment is not the same in every copy of a game (it goes by the
-- bytes the scripts have used, which differ with the folder names in the files' names and with the program's
-- version). A deep copy that walks into one makes more or fewer tables accordingly, every table made takes the next
-- number of the game's Lua objects, and the objects made after it are then numbered differently in two copies of the
-- same game: the order in which tables keyed by objects are walked can differ from there on. Seen in the 10 LOUD
-- game: a UEF engineering station that hands its drone to its upgrade (TPodTowerUnit.PodTransfer) deep-copies the
-- drone's entry with the drone unit in it, and so the unit's trash bags; at beat 23,954 the copy made two tables
-- fewer where the collector had already cleared a bag's entry.
-- Here the copy of a weak table is an empty table: what the copy holds, and how many tables it makes, no longer
-- depends on the collector. (The copy of a bag never was a bag: a deep copy has no metatables.) Every other table
-- is copied by the game's own function as before.
do
    local Before = table.deepcopy
    local type, getmetatable, rawget = type, getmetatable, rawget

    table.deepcopy = function(t, backrefs)
        if type(t) == 'table' then
            local meta = getmetatable(t)
            if type(meta) == 'table' and rawget(meta, '__mode') then
                -- (as the game's function does it: the list of copies first, when this is the outermost call)
                if backrefs == nil then backrefs = {} end
                local r = backrefs[t]
                if not r then
                    r = {}
                    backrefs[t] = r
                end
                return r
            end
        end
        return Before(t, backrefs)
    end
end
