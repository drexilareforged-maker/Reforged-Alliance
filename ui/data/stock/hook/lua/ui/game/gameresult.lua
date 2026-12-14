-- FA Remastered: "Watch after Defeat" (ours; the pick of 2026-11-09, the lobby's option RemasterWatchAfterDefeat,
-- on unless chosen). This file is a hook: the program reads it after the game's /lua/ui/game/gameresult.lua, which
-- stays as it is. The original game changes nothing in the view when the player's army is defeated and the game goes
-- on (read in the exe: nothing but a SetFocusArmy changes the focus army, docs/engine-answers.md, ui request 58): the
-- player looks at his dead army's fog until he clicks an army's name in the score list. With the option on, the view
-- goes free over the whole map by itself once the simulation has taken the player's seat off his army (FAF's
-- ToObserver, in the beats after the defeat: until then the request is refused, as in the original), and a line says
-- so. Only where observing is allowed (FAF's lobby allows it in every single-player game) and the game goes on; never
-- in a replay. Off: the original's way.
-- For the tests: state 'off' (nothing asked yet), 'waiting' (the defeat seen, the view asked for), 'watching' (the
-- view is free), 'kept' (it could not be freed, or the game was over first).
RemasterWatchAfterDefeat = { state = 'off' }

-- The defeat's Score button stays (found 2026-11-11 by the suite's draw_together, the first full run after this
-- option landed). FAF's tabs.lua takes every mode text away when the focus army changes before the game is over
-- (FocusArmyChanged, called by the sync that tells of the change): right for a player who clicks another army's
-- name, but our own freeing of the view comes a moment after the defeat has put the Score button up, and the player,
-- who asked for nothing, had lost his way to the score screen (for good when the game ended seconds later). So the
-- one change WE make is not passed on to that handler; every other change is, as before. (Set up before the view
-- is asked for: the sync that tells of the change may come in the same half second.)
local RemasterOwnChange = false   -- our own freeing of the view is asked for and its sync has not come yet
local RemasterTabsWrapped = false
local function RemasterKeepScoreButton()
    RemasterOwnChange = true
    if RemasterTabsWrapped then return end
    RemasterTabsWrapped = true
    local tabs = import("/lua/ui/game/tabs.lua")
    local origChanged = rawget(tabs, 'FocusArmyChanged')
    -- (the game's own tabs.lua has none: nothing then takes the mode texts away, and there is nothing to keep back)
    if type(origChanged) ~= 'function' then return end
    tabs.FocusArmyChanged = function()
        if RemasterOwnChange and GetFocusArmy() == -1 then
            RemasterOwnChange = false
            return
        end
        origChanged()
    end
end

local RemasterGameDoGameResult = DoGameResult

local function RemasterWatchOn()
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    return options.RemasterWatchAfterDefeat ~= 'off'
end

-- [watch2] (PR-65) Whether an ally of this army is still in the game (a Reforged game: until the whole team is out the
-- defeated player's view stays what his team sees, see data/fixes-stock/hook/lua/aibrain.lua 7b).
local function RemasterAllyIn(army)
    local armies = GetArmiesTable().armiesTable or {}
    for i, a in armies do
        if i ~= army and not a.civilian and not a.outOfGame and IsAlly(army, i) then return true end
    end
    return false
end

function DoGameResult(armyIndex, result)
    local mine = armyIndex == GetFocusArmy()
    RemasterGameDoGameResult(armyIndex, result)
    local word = result
    local blank = string.find(result, " ")
    if blank then word = string.sub(result, 1, blank - 1) end
    if not mine or word ~= 'defeat' or RemasterWatchAfterDefeat.state ~= 'off' then return end
    if not RemasterWatchOn() or SessionIsReplay() or not SessionIsObservingAllowed() then return end
    RemasterWatchAfterDefeat.state = 'waiting'
    RemasterKeepScoreButton()
    ForkThread(function()
        local waited = 0
        local reforged = false
        pcall(function() reforged = not import('/moho64ui/reforged/mode.lua').Vanilla() end)
        local own = GetFocusArmy()
        while waited < 15 and not SessionIsGameOver() and GetFocusArmy() ~= -1 do
            if reforged and RemasterAllyIn(own) then
                -- (allies still play: the view stays the team's; nothing is asked, the time does not count)
                RemasterWatchAfterDefeat.state = 'team'
            else
                pcall(SetFocusArmy, -1)  -- (refused, an error, while the player's seat still commands his army)
                waited = waited + 0.5
            end
            WaitSeconds(0.5)
        end
        if GetFocusArmy() == -1 and not SessionIsGameOver() then
            RemasterWatchAfterDefeat.state = 'watching'
            LOG("FA Remastered: Watch after Defeat: the view is free over the whole map")
            -- (the announcement grows out of the score panel and goes back into it: the game's own needs a control
            -- there, and with none it failed at every frame of its opening)
            local panel = import("/lua/ui/game/score.lua").controls
            local goal = panel and panel.bgTop
            local announced = goal and pcall(function()
                import("/lua/ui/game/announcement.lua").CreateAnnouncement(
                    "You now watch the whole map",
                    goal,
                    "Click an army's name in the score list to see through its eyes")
            end)
            if not announced then print("You now watch the whole map") end
        else
            RemasterWatchAfterDefeat.state = 'kept'
            if GetFocusArmy() ~= -1 then RemasterOwnChange = false end  -- (the view was not freed: nothing of ours to keep back)
        end
    end)
end

-- [ui3] (ours, 2026-12-11; Q3-ui3, ui.md F-ui-153) The end of the game, in Reforged games. When your own army gets its result, the Score
-- entry of the menu asks "Are you sure you'd like to exit?" before it opens the score screen (the game opens it at once); a
-- result that is only the game's internal score ("score ...") is ignored. The game's own announcements, sounds and entries
-- are as they were. Done by handing the game's own routine a menu-entry function that asks first.
do
    local DoGameResultBeforeScore = DoGameResult

    ReforgedScoreAsks = 0   -- (for the tests: how many Score entries were made to ask)

    function DoGameResult(armyIndex, result)
        local vanilla = true
        pcall(function() vanilla = import('/moho64ui/reforged/mode.lua').Vanilla() end)
        if vanilla then return DoGameResultBeforeScore(armyIndex, result) end
        local word = tostring(result)
        local blank = string.find(word, " ")
        if blank then word = string.sub(word, 1, blank - 1) end
        if word == 'score' then return end
        local tabs = import('/lua/ui/game/tabs.lua')
        local AddModeText = tabs.AddModeText
        tabs.AddModeText = function(text, open)
            ReforgedScoreAsks = ReforgedScoreAsks + 1
            return AddModeText(text, function()
                import('/lua/ui/uiutil.lua').QuickDialog(GetFrame(0), "Are you sure you'd like to exit?",
                    "<LOC _Yes>Yes", open, "<LOC _No>No", nil, nil, nil, true,
                    { worldCover = false, enterButton = 1, escapeButton = 2 })
            end)
        end
        local ok, why = pcall(DoGameResultBeforeScore, armyIndex, result)
        tabs.AddModeText = AddModeText
        if not ok then error(why) end
    end
end
