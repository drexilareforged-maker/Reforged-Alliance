-- [focusarmy] (fix-online2, 2026-12-22, TODO 28; since 2026-12-26 in Vanilla games too: their replays of scripted maps
-- went another way than the game) This script of the game asks GetFocusArmy for an
-- army to act for. GetFocusArmy is the army THIS PC's screen looks through: -1 for a watcher and in a replay, another
-- army on every PC of a game with several players. What it asks for here changes the simulation (a vision marker, an
-- intel trigger, a blip, a list of an army's units), so two PCs of one game, or a game and its replay, would do
-- different things and part ways. Within this script the question is now answered the same everywhere: the first
-- human army (the player's own in a game with one; the same army on every PC and in the replay), and in a game with
-- none (computer armies alone, a watcher's view) the first army that is not a civilian one. Other scripts keep GetFocusArmy as it is (what their Sync tables show each
-- player is for that player's screen alone, and the sim does not read it back).
do
    local ScreensFocusArmy = GetFocusArmy
    function GetFocusArmy()
        for index, brain in ArmyBrains do
            if brain.BrainType == 'Human' then return index end
        end
        for index in ArmyBrains do
            if not ArmyIsCivilian(index) then return index end
        end
        return ScreensFocusArmy()
    end
end

-- [coop] (2026-12-27) a mission with partners (/moho64ui/reforged/coop_sim.lua): the units in an area asked for as the player's
-- are the partners' as well. Without the game option ReforgedCoop nothing changes.
do
    local NumCatUnitsInAreaBeforeCoop = NumCatUnitsInArea
    local GetCatUnitsInAreaBeforeCoop = GetCatUnitsInArea
    local function Team(brain)
        if not (ScenarioInfo.Options and ScenarioInfo.Options.ReforgedCoop == 'on') then return nil end
        return import('/moho64ui/reforged/coop_sim.lua').TeamOf(brain)
    end
    function NumCatUnitsInArea(cat, area, brain)
        local team = Team(brain)
        if not team then return NumCatUnitsInAreaBeforeCoop(cat, area, brain) end
        local n = 0
        for _, b in team do n = n + NumCatUnitsInAreaBeforeCoop(cat, area, b) end
        return n
    end
    function GetCatUnitsInArea(cat, area, brain)
        local team = Team(brain)
        if not team then return GetCatUnitsInAreaBeforeCoop(cat, area, brain) end
        local all = {}
        for _, b in team do
            for _, u in GetCatUnitsInAreaBeforeCoop(cat, area, b) do table.insert(all, u) end
        end
        return all
    end
end
