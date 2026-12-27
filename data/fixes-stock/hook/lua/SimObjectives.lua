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

-- [coop] (2026-12-27) a mission with partners (/moho64ui/reforged/coop_sim.lua): an objective that counts the player's units in an
-- area, or a number of the player's army, counts the partners' too. Without the game option ReforgedCoop nothing changes.
do
    local function Partners()
        if not (ScenarioInfo.Options and ScenarioInfo.Options.ReforgedCoop == 'on') then return nil end
        local list = import('/moho64ui/reforged/coop_sim.lua').Partners()
        return table.getn(list) > 0 and list or nil
    end

    local CategoriesInAreaBeforeCoop = CategoriesInArea
    function CategoriesInArea(Type, Complete, Title, Description, Action, Target)
        local objective = CategoriesInAreaBeforeCoop(Type, Complete, Title, Description, Action, Target)
        local partners = Partners()
        if partners and Target.Requirements then
            for _, r in Target.Requirements do
                if r.ArmyIndex == 1 and r.CompareFunc and r.Rect then
                    local need, compare = r, r.CompareFunc
                    need.CompareFunc = function(count, value)
                        for _, u in GetUnitsInRect(need.Rect) or {} do
                            if not u:IsDead() and not u:IsBeingBuilt() and EntityCategoryContains(need.Category, u) then
                                local army = u:GetArmy()
                                for _, i in partners do if i == army then count = count + 1 break end end
                            end
                        end
                        return compare(count, value)
                    end
                end
            end
        end
        return objective
    end

    local ArmyStatCompareBeforeCoop = ArmyStatCompare
    local GetCompareFuncBeforeCoop = GetCompareFunc
    local counted = nil  -- (while an objective of the player's army is made: what the partners add to its number)
    function GetCompareFunc(op)
        local compare = GetCompareFuncBeforeCoop(op)
        if not counted or not compare then return compare end
        local add = counted
        return function(value, wanted) return compare(value + add(), wanted) end
    end
    function ArmyStatCompare(Type, Complete, Title, Description, Action, Target)
        local partners = Partners()
        if partners and (Target.Army == 1 or Target.Army == ListArmies()[1]) then
            counted = function()
                local n = 0
                for _, i in partners do
                    local b = ArmyBrains[i]
                    n = n + (Target.Category and b:GetBlueprintStat(Target.StatName, Target.Category) or b:GetArmyStat(Target.StatName, 0).Value)
                end
                return n
            end
        end
        local objective = ArmyStatCompareBeforeCoop(Type, Complete, Title, Description, Action, Target)
        counted = nil
        return objective
    end
end
