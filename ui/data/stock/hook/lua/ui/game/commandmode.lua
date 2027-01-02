-- [supcom-fork] Area reclaim's Stop (this file is a hook: the program reads it after the game's
-- /lua/ui/game/commandmode.lua, which stays as it is). A hunt for reclaim (/moho64ui/lua/areareclaim.lua) ends by
-- itself when an engineer is given any other order, which takes the hunt's order out of its queue; a Stop empties
-- the queue just as a finished or failed reclaim does, so the simulation is told: RemasterReclaimAreaStop for the
-- units stopped (the selection). It goes behind the Stop in the command stream, before the hunt looks again.
do
    local OnCommandIssuedUnfixed = OnCommandIssued
    function OnCommandIssued(command)
        if command and command.CommandType == 'Stop' and command.Units and command.Units[1] then
            SimCallback({ Func = 'RemasterReclaimAreaStop', Args = {} }, true)
        end
        return OnCommandIssuedUnfixed(command)
    end
end

-- (TODO 239) The mode stays while Shift is held and ends when it is let go, as after an order given with Shift (the game's own
-- OnCommandModeBeat; issuedOneCommand is the game file's local). For the area reclaim's small boxes, which are no engine order.
function ReforgedKeepWithShift()
    if commandMode then issuedOneCommand = true end
end

-- [cmd] (2026-12-11, task AQ item 4) Assist to cap: an assist order on one of the player's structures may be followed
-- by a ring of structures round it (/moho64ui/reforged/ring.lua; never in a Vanilla game).
do
    local OnCommandIssuedBeforeRing = OnCommandIssued
    function OnCommandIssued(command)
        local ok, why = pcall(function() import('/moho64ui/reforged/ring.lua').OnAssist(command) end)
        if not ok then WARN("Reforged ring-building: " .. tostring(why)) end
        return OnCommandIssuedBeforeRing(command)
    end
end

-- [Q3-ui2] (2026-12-11) A building placed: the hotbuild cycle starts again at its first choice
-- (/moho64ui/reforged/hotbuild.lua ResetCycle; ui.md F-ui-017).
do
    local OnCommandIssuedBeforeHotbuild = OnCommandIssued
    function OnCommandIssued(command)
        -- (first: the game's own handler ends the placing mode on a click, which forgets the list)
        if command and command.CommandType == 'BuildMobile' then
            pcall(function() import('/moho64ui/reforged/hotbuild.lua').ResetCycle() end)
        end
        return OnCommandIssuedBeforeHotbuild(command)
    end
end

-- [Q3-ui2] (2026-12-11) An assist of factories that would make a loop (two factories assisting each other, at once or
-- along a chain): the factories told have their orders cleared (/moho64ui/reforged/orderkeys.lua; ui.md F-ui-043).
do
    local OnCommandIssuedBeforeLoops = OnCommandIssued
    function OnCommandIssued(command)
        local r = OnCommandIssuedBeforeLoops(command)
        if command and command.CommandType == 'Guard' then
            local ok, why = pcall(function() import('/moho64ui/reforged/orderkeys.lua').OnCommandIssued(command) end)
            if not ok then WARN("Reforged assist loops: " .. tostring(why)) end
        end
        return r
    end
end

-- [supcom-fork] Reforged's Ctrl-Assist Copies Orders (ours, 2026-12-11; /moho64ui/reforged/distribute.lua
-- OnCommandIssued): engineers told to assist one of the player's engineers while Ctrl is held copy its orders instead,
-- when the Options say so. The order has gone out already; the copy follows it in the command stream.
do
    local OnCommandIssuedBeforeCopy = OnCommandIssued
    function OnCommandIssued(command)
        local ok, why = pcall(function() import('/moho64ui/reforged/distribute.lua').OnCommandIssued(command) end)
        if not ok then WARN("Reforged copy orders: " .. tostring(why)) end
        return OnCommandIssuedBeforeCopy(command)
    end
end

-- [cmd] (2026-12-11, task Q3 "Teleport") The teleport order's cost tag by the mouse while its cursor is on
-- (/moho64ui/reforged/teleportcost.lua; never in a Vanilla game).
do
    AddStartBehavior(function(mode, data)
        if mode == 'order' and type(data) == 'table' and data.name == 'RULEUCC_Teleport' then
            local ok, why = pcall(function() import('/moho64ui/reforged/teleportcost.lua').Start() end)
            if not ok then WARN("Reforged teleport cost: " .. tostring(why)) end
        end
    end)
    AddEndBehavior(function(mode, data)
        local ok, why = pcall(function() import('/moho64ui/reforged/teleportcost.lua').Stop() end)
        if not ok then WARN("Reforged teleport cost: " .. tostring(why)) end
    end)
end
-- [cmd] (2026-12-11, task Q3 "Orders", F-sim-102 and F-sim-103) Two orders the simulation is told more of (Reforged
-- hook of /lua/SimCallbacks.lua; never in a Vanilla game):
--   - the Cybran engineering stations' upgrade to tech 2 or 3 given without Shift: ReforgedStationsUpgrade (it starts
--     at once instead of behind the stations' work);
--   - factories told to assist a unit: ReforgedFactoryLoop (a loop of factories assisting each other is broken).
do
    local Stations = { xrb0204 = true, xrb0304 = true }
    local OnCommandIssuedBeforeStations = OnCommandIssued
    function OnCommandIssued(command)
        local ok, why = pcall(function()
            if type(command) ~= 'table' or not (command.Units and command.Units[1]) then return end
            local kind = command.CommandType
            if kind ~= 'Upgrade' and kind ~= 'Guard' then return end
            if import('/moho64ui/reforged/mode.lua').Vanilla() then return end
            if kind == 'Upgrade' then
                local bp = type(command.Blueprint) == 'string' and string.lower(command.Blueprint)
                if bp and Stations[bp] and not IsKeyDown('Shift') then
                    SimCallback({ Func = 'ReforgedStationsUpgrade', Args = { Target = bp } }, true)
                end
            else
                local target = command.Target
                if type(target) ~= 'table' or target.Type ~= 'Entity' or not target.EntityId then return end
                local factories = false
                for _, u in command.Units do
                    if EntityCategoryContains(categories.FACTORY, u) then factories = true break end
                end
                if factories then
                    SimCallback({ Func = 'ReforgedFactoryLoop', Args = { Target = target.EntityId } }, true)
                end
            end
        end)
        if not ok then WARN("Reforged orders: " .. tostring(why)) end
        return OnCommandIssuedBeforeStations(command)
    end
end

-- [ui5] (2026-12-19, PR-143) Debug Spawn by a click on the map (/moho64ui/reforged/spawnclick.lua): the building order with no unit
-- that the placing mode sends makes the picked units at that place; the mode's end forgets them. Reforged games only (the module
-- does nothing unless the spawn window started the mode).
do
    local OnCommandIssuedBeforeSpawn = OnCommandIssued
    -- (our part runs first: the game's own handler ends the placing mode on a click, and the end forgets the list)
    function OnCommandIssued(command)
        if command and command.CommandType == 'BuildMobile' then
            local ok, why = pcall(function() import('/moho64ui/reforged/spawnclick.lua').OnCommand(command) end)
            if not ok then WARN("Reforged spawn by click: " .. tostring(why)) end
        end
        return OnCommandIssuedBeforeSpawn(command)
    end
    AddEndBehavior(function(mode, data)
        pcall(function()
            local S = import('/moho64ui/reforged/spawnclick.lua')
            if S.Mode then S.End() end
        end)
    end)
end

-- [ui5] (2026-12-19, PR-130) The coverage ring of a radar, sonar or omni being placed in a bright colour while the placing mode lasts
-- (/moho64ui/reforged/placerings.lua; Reforged games only).
do
    AddStartBehavior(function(mode, data)
        local ok, why = pcall(function() import('/moho64ui/reforged/placerings.lua').Start(mode, data) end)
        if not ok then WARN("Reforged placing rings: " .. tostring(why)) end
    end)
    AddEndBehavior(function(mode, data)
        pcall(function() import('/moho64ui/reforged/placerings.lua').End() end)
    end)
end

-- [ui8sacu] (2026-12-19, PR-71) Engineers told to assist an extractor that is upgrading are remembered; once it is finished
-- and they are idle, a button offers storages round it (/moho64ui/reforged/capprompt.lua; Reforged games only).
do
    local OnCommandIssuedBeforeCapPrompt = OnCommandIssued
    function OnCommandIssued(command)
        if command and command.CommandType == 'Guard' then
            local ok, why = pcall(function() import('/moho64ui/reforged/capprompt.lua').OnAssist(command) end)
            if not ok then WARN("Reforged storages offer: " .. tostring(why)) end
        end
        return OnCommandIssuedBeforeCapPrompt(command)
    end
end

-- [autoex] (TODO 351) An order the interface gives by itself (hud.lua RunAutoUpgrades) is none of the player's: what they are
-- just placing or aiming stays at the cursor, which the game's own handler ends with every order. The last of these hooks.
do
    local quiet = false
    local OnCommandIssuedBeforeQuiet = OnCommandIssued
    function OnCommandIssued(command)
        if quiet then return end
        return OnCommandIssuedBeforeQuiet(command)
    end
    function ReforgedQuietly(give)
        quiet = true
        local ok, why = pcall(give)
        quiet = false
        if not ok then WARN("Reforged order by itself: " .. tostring(why)) end
    end
end
