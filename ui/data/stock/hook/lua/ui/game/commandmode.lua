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
