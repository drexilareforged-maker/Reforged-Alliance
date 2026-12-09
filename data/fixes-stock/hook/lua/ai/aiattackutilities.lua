-- [r17-2a] (round 17 step 2a, item 2) Joined to the end of
-- /lua/ai/aiattackutilities.lua with the engine's script fixes. The classic AI's own fault: an engineer of its keeps the
-- handle of its platoon (unit.PlatoonHandle) after that platoon is gone, and its build loop (platoon.lua
-- ProcessBuildCommand, line 2959) asks EngineerMoveWithSafePath (aiutilities.lua 1679) to move it far; that hands the
-- gone platoon to SendPlatoonWithTransports, whose first step (GetMostRestrictiveLayer, line 952) writes to it:
-- "Attempt to set attribute 'MovementLayer' on nil", and the engineer's thread dies. Matrices r17-perf 12, r17-2a2 25,
-- r17-2a3 6, every one from that stack. Here a platoon that no longer exists gets no transports (false, the function's
-- own answer for "could not use transports"), so the move goes on by land and the build loop's own check after it
-- (PlatoonExists, line 2960) ends the thread as the game meant to. A platoon that exists goes through unchanged.
do
    local raw = SendPlatoonWithTransports
    function SendPlatoonWithTransports(aiBrain, platoon, destination, bRequired, bSkipLastMove)
        if not (aiBrain and platoon and aiBrain:PlatoonExists(platoon)) then return false end
        return raw(aiBrain, platoon, destination, bRequired, bSkipLastMove)
    end
end
