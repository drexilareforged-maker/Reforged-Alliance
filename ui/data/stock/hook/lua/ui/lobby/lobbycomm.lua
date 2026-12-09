-- [menu-skirmish] (ours, 2026-12-09, game ui-51) The original game's lobby ends every UpdateGame with lobbyComm:UpdateSteamLobby{...}
-- (lua/ui/lobby/lobby.lua 1061), the Steam lobby list's update, which our engine's lobby has not: the call failed and
-- cut short whatever had called UpdateGame (the host's setup in the main menu's Skirmish). Here it does nothing: there
-- is no Steam lobby list; the launcher's own lobby lists games.
-- (rawset: a class takes no new field once defined, class.lua 273)
if LobbyComm and not rawget(LobbyComm, 'UpdateSteamLobby') then
    rawset(LobbyComm, 'UpdateSteamLobby', function(self, info) end)
end
