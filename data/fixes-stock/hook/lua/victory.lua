-- [supcom-fork] Decapitation (ours, 2026-12-01; the QoL list's "Decapitation victory", the most asked-for game rule on
-- FAF's tracker, rebuilt here as our own). Joined to the end of /lua/victory.lua with the engine's script fixes; the
-- game's simInit starts CheckVictory in a thread of its own, and finds this one.
--
-- With the lobby's Victory Condition 'decapitation', a team plays on until every commander on it is dead: an army
-- whose commander dies stays in the game while an ally still has one; when the last commander of a team falls, every
-- army of that team is defeated together. An army with no allies (a free-for-all) is defeated when its commander
-- dies, as in Assassination. Winning, a draw and allied victory work as in the game's other conditions: the armies
-- left are all allied and ask for an allied victory (15 seconds of it), or they all offer a draw, or nobody is left.
-- Every other condition is the game's own CheckVictory, unchanged. Only the simulation's state decides, so every
-- player's game and every replay ends the same way.
do
    local CheckVictoryBeforeDecapitation = CheckVictory

    local function Playing()
        local list = {}
        for _, brain in ArmyBrains do
            if not brain:IsDefeated() and not ArmyIsCivilian(brain:GetArmyIndex()) then
                table.insert(list, brain)
            end
        end
        return list
    end

    -- whether two lists hold the same brains
    local function Same(a, b)
        if not a or not b or table.getn(a) ~= table.getn(b) then return false end
        local seen = {}
        for _, x in a do seen[x] = true end
        for _, x in b do
            if not seen[x] then return false end
        end
        return true
    end

    local function Decapitation()
        local commanders = categories.COMMAND
        local winners, winAt = nil, nil
        while true do
            local playing = Playing()
            local leads = {}
            for _, brain in playing do
                leads[brain] = brain:GetCurrentUnits(commanders) > 0
            end
            -- the armies whose team has no commander left
            local out = {}
            for _, brain in playing do
                if not leads[brain] then
                    local me, teamLeads = brain:GetArmyIndex(), false
                    for _, other in playing do
                        if other ~= brain and leads[other] and IsAlly(me, other:GetArmyIndex()) then
                            teamLeads = true
                            break
                        end
                    end
                    if not teamLeads then table.insert(out, brain) end
                end
            end
            if out[1] then
                -- (marked first, so that none of them is handed another's units by Share on Defeat on the way out)
                for _, brain in out do brain.ReforgedTeamOut = true end
                for _, brain in out do
                    LOG(string.format("Reforged: decapitation: army %d (%s) is out at tick %d: its team has no commander left",
                        brain:GetArmyIndex(), tostring(brain.Nickname), GetGameTick()))
                    brain:OnDefeat()
                end
                CallEndGame(false, true)
                playing = Playing()
            end

            if not playing[1] then  -- (nobody left: a draw)
                CallEndGame(true, false)
                return
            end
            local allied, draw = true, true
            for _, brain in playing do
                if not brain.OfferingDraw then draw = false end
                for _, other in playing do
                    if other ~= brain and (not brain.RequestingAlliedVictory or not IsAlly(brain:GetArmyIndex(), other:GetArmyIndex())) then
                        allied = false
                    end
                end
            end
            if allied then
                if Same(playing, winners) then
                    if GetGameTimeSeconds() > winAt then
                        for _, brain in playing do brain:OnVictory() end
                        CallEndGame(true, true)
                        return
                    end
                else
                    winners, winAt = playing, GetGameTimeSeconds() + 15
                end
            elseif draw then
                for _, brain in playing do brain:OnDraw() end
                CallEndGame(true, true)
                return
            else
                winners, winAt = nil, nil
            end
            WaitSeconds(3.0)
        end
    end

    function CheckVictory(scenarioInfo)
        local options = scenarioInfo and scenarioInfo.Options or {}
        if options.Victory ~= 'decapitation' or options.ReforgedMode == 'vanilla' then
            return CheckVictoryBeforeDecapitation(scenarioInfo)
        end
        LOG("Reforged: the victory condition is decapitation: a team plays on until every commander on it is dead")
        return Decapitation()
    end
end
