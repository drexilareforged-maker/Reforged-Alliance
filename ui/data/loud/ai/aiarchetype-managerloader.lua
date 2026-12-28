categories = import('/moho64ui/loud/cats.lua').View() -- [ferry] the units' labels as LOUD's AI knows them
-- The start of every LOUD AI army (our own file for the LOUD AI folder, 2026; written from what LOUD's version does).
-- brain.lua forks ExecutePlan when an army's brain is made.

local Sorian = import('/moho64ui/loud/ai/sorianutilities.lua')

-- Picks the base layout that suits the start position best: every layout carries a FirstBaseFunction that scores the
-- start; the highest score above 10 wins. Returns the layout's key, its score and the personality name it brings.
function GetBestBasePlan(aiBrain)
    local bestKey, bestScore, bestType = false, 10, false
    for key, layout in LoudBaseBuilderTemplates do
        if layout.FirstBaseFunction then
            local score, kind = layout.FirstBaseFunction(aiBrain)
            if score > bestScore then
                bestKey, bestScore, bestType = key, score, kind
            end
        end
    end
    LoudDebug("*AI DEBUG " .. aiBrain.Nickname .. " Selected " .. repr(bestKey))
    return bestKey, bestScore, bestType
end

function EvaluatePlan(aiBrain)
    local _, score = GetBestBasePlan(aiBrain)
    return score
end

-- Chooses and installs the main base. Without a usable layout the army gives up: it says so and blows its units up.
function SetupMainBase(aiBrain)
    local key, _, kind = GetBestBasePlan(aiBrain)
    if not key then
        -- (LOUD's AI gives up where every layout is too close to the map's edge; some of this game's maps start there)
        aiBrain.LoudNearEdge = true
        key, _, kind = GetBestBasePlan(aiBrain)
    end
    if not key then
        WARN("LOUD AI: " .. aiBrain.Nickname .. " cannot select a base for this start position - AI disabled")
        ForkThread(Sorian.AISendChat, 'enemies', aiBrain.Nickname, " I cannot play this position - Self Destruct ")
        ForkThread(Sorian.AISendChat, 'allies', aiBrain.Nickname, " Sorry - I can't play this position - Self Destruct ")
        for _, u in aiBrain:GetListOfUnits(categories.ALLUNITS, false, false) do
            u:Kill()
        end
        return false
    end
    ScenarioInfo.ArmySetup[aiBrain.Name].AIPersonality = kind
    import('/moho64ui/loud/ai/aiaddbuildertable.lua').AddGlobalBaseTemplate(aiBrain, 'MAIN', key)
    for _, manager in aiBrain.BuilderManagers do
        manager.EngineerManager:SortBuilderList('Any')
    end
    return key
end

-- Entry point: set up the base, hand the army's starting units to the main base's managers, and start the cap watcher.
function ExecutePlan(aiBrain)
    WaitTicks(5)
    if not SetupMainBase(aiBrain) then return end

    local main = aiBrain.BuilderManagers.MAIN
    local pool = aiBrain:GetPlatoonUniquelyNamed('ArmyPool')
    for _, u in pool:GetPlatoonUnits() do
        if EntityCategoryContains(categories.ENGINEER, u) then
            main.EngineerManager:AddEngineerUnit(u)
        elseif EntityCategoryContains(categories.FACTORY * categories.STRUCTURE, u) then
            main.FactoryManager:AddFactory(u, aiBrain)
        end
    end
    if not aiBrain.IgnoreArmyCaps then
        aiBrain:ForkThread(UnitCapWatchThread)
    end
end

-- Late in a long game (from minute 50, every 3 minutes) an army whose units cost more than 600 in all thins out its
-- oldest cheap things in turn: up to 40 tier-1 land units, then up to 40 tier-1 air units, then its tier-1 point defences.
local THINNING = {
    { cat = categories.TECH1 * categories.MOBILE * categories.LAND - categories.ENGINEER - categories.SCOUT, limit = 40 },
    { cat = categories.TECH1 * categories.MOBILE * categories.AIR - categories.SCOUT - categories.TRANSPORTFOCUS, limit = 40 },
    { cat = categories.TECH1 * categories.DEFENSE * categories.DIRECTFIRE * categories.STRUCTURE, limit = false },
}
function UnitCapWatchThread(aiBrain)
    WaitSeconds(3000)
    local list = aiBrain.GetListOfUnits
    local army = aiBrain.ArmyIndex
    local turn = 1
    while not aiBrain:IsDefeated() do
        WaitSeconds(180)
        if GetArmyUnitCostTotal(army) > 600 then
            local step = THINNING[turn]
            local killed = 0
            for _, u in list(aiBrain, step.cat, false) do
                u:Kill()
                killed = killed + 1
                if step.limit and killed >= step.limit then break end
            end
            turn = math.mod(turn, 3) + 1
        end
    end
end
