-- [lan] (ours, 2026-12-10, game ui-54) The LAN screen (LAN/IP Connect) on the original game's scripts. This file is a
-- hook: the program reads it after the original game's /lua/ui/lobby/gameselect.lua, which stays as it is.
-- - The Steam edition's CreateUI ends with InternalStartSteamDiscoveryService(), Steam's own list of games, which
--   our engine has not (our LAN list is the engine's discovery, lobbyComm's CreateDiscoveryService): the screen was
--   made and then stopped with "access to nonexistent global variable" in the log each time it opened. Here it does
--   nothing, as UpdateSteamLobby in our lobbycomm.lua hook.
-- - Its nickname field is the profile's NetName or Name; a profile with neither (a damaged one, or one another
--   program wrote) stopped the screen half made (SetText of nil, line 243), its Create button doing nothing. While
--   the screen is made such a profile reads as an empty name, which the player types in (IsNameOK asks for one).
-- - The screen is made in the main menu's MenuHide callback, after the menu has gone. When making it fails, the
--   player was left before the menu's background alone (a player's report). Now what it had made is taken away (its
--   panel and its discovery service, CreateUI's own locals, read in the error's handler while its frame is still
--   there), the menu comes back (the screen's exitBehavior, the main menu's MenuShow) and a box says what went wrong
--   (/moho64ui/lua/lanscreen.lua).
if not rawget(_G, 'InternalStartSteamDiscoveryService') then
    function InternalStartSteamDiscoveryService() end
end

local SC64GameSelectCreateUI = CreateUI
function CreateUI(over, exitBehavior, useSteam)
    local Prefs = import('/lua/user/prefs.lua')
    local get = Prefs.GetFromCurrentProfile
    Prefs.GetFromCurrentProfile = function(key)
        local value = get(key)
        if key == 'Name' and value == nil then return "" end
        return value
    end
    local made = {}
    local function Caught(why)
        local dbg = rawget(_G, 'debug')
        if dbg and dbg.getinfo and dbg.getlocal then
            pcall(function()
                for level = 2, 40 do
                    local info = dbg.getinfo(level, 'f')
                    if not info then break end
                    if info.func == SC64GameSelectCreateUI then
                        for i = 1, 250 do
                            local name, value = dbg.getlocal(level, i)
                            if not name then break end
                            if name == 'panel' or name == 'discovery' then made[name] = value end
                        end
                        break
                    end
                end
            end)
        end
        return why
    end
    local ok, why = xpcall(function() return SC64GameSelectCreateUI(over, exitBehavior, useSteam) end, Caught)
    Prefs.GetFromCurrentProfile = get
    if ok then return end
    if made.panel then pcall(function() made.panel:Destroy() end) end
    if made.discovery then pcall(function() made.discovery:Destroy() end) end
    if exitBehavior then pcall(exitBehavior) end
    import('/moho64ui/lua/lanscreen.lua').Failed(why)
end
