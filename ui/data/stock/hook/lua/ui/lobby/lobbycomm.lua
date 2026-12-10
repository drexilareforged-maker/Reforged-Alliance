-- [menu-skirmish] (ours, 2026-12-09, game ui-51) The original game's lobby ends every UpdateGame with lobbyComm:UpdateSteamLobby{...}
-- (lua/ui/lobby/lobby.lua 1061), the Steam lobby list's update, which our engine's lobby has not: the call failed and
-- cut short whatever had called UpdateGame (the host's setup in the main menu's Skirmish). Here it does nothing: there
-- is no Steam lobby list; the launcher's own lobby lists games.
-- (rawset: a class takes no new field once defined, class.lua 273)
if LobbyComm and not rawget(LobbyComm, 'UpdateSteamLobby') then
    rawset(LobbyComm, 'UpdateSteamLobby', function(self, info) end)
end

-- [lan] (ours, 2026-12-10, game ui-54) A LAN game hosted or joined on a port another program holds (Create LAN Game
-- with Auto Port unticked, as the launcher's LAN page suggests for friends who join by address): the engine cannot
-- open it and CreateLobbyComm is nil, so the original's lobby stops in InitLobbyComm ("Failed to create lobby using
-- port") behind its "Connecting..." box, and the player never learns why. The game's lobby goes on as before (Abort
-- Connect takes the player back to the menu); a box over it says which port and what to do.
local SC64GameCreateLobbyComm = CreateLobbyComm
function CreateLobbyComm(protocol, localport, localPlayerName, localPlayerUID, natTraversalProvider)
    local comm = SC64GameCreateLobbyComm(protocol, localport, localPlayerName, localPlayerUID, natTraversalProvider)
    if not comm and protocol ~= 'None' then
        WARN("SupCom 64: the game's port " .. tostring(localport) .. " could not be opened (" .. tostring(protocol) .. ")")
        pcall(function()
            import('/moho64ui/lua/lanscreen.lua').Box(GetFrame(0),
                "Port " .. tostring(localport) .. " is in use by another program or another copy of the game.\n\n" ..
                "Press Abort Connect, then host again with Auto Port ticked.")
        end)
    end
    return comm
end
