-- [maps-live] (ours, 2026-12-11; maps added while the game runs) This file is a hook: the program reads it after the
-- original game's /lua/ui/dialogs/mapselect.lua, which stays as it is, as one chunk with it (so it sees the original's
-- file-level locals).
-- The original makes its map list once, when this file is first loaded (its local `scenarios`, from MapUtil's
-- EnumerateSkirmishScenarios), and the program read its maps folders once, at its start: a map put in the player's maps
-- folder while the game ran was not in the lobby's Game Options until the game was started again.
-- Now, each time Game Options opens, the program first reads its maps folders again (moho64ui_RescanMaps: how many
-- files under /maps came or went). When none did, the dialog opens exactly as before. When some did, the list is made
-- again first, as at the program's start (with /lua/ui/maputil.lua's hook: a map the game can't play is left out). On
-- a program without moho64ui_RescanMaps the dialog opens as before.
do
    local SC64OriginalCreateDialog = CreateDialog
    function CreateDialog(...)
        local rescan = rawget(_G, 'moho64ui_RescanMaps')
        if type(rescan) == 'function' or type(rescan) == 'cfunction' then  -- (the program's own functions are "cfunction")
            local ok, changed = pcall(rescan)
            if ok and type(changed) == 'number' and changed > 0 then
                local made, list = pcall(MapUtil.EnumerateSkirmishScenarios)
                if made and type(list) == 'table' then
                    scenarios = list
                else
                    WARN("SupCom 64: the map list could not be made again (the earlier one is kept): " .. tostring(list))
                end
            elseif not ok then
                WARN("SupCom 64: the maps folders could not be read again: " .. tostring(changed))
            end
        end
        return SC64OriginalCreateDialog(unpack(arg))
    end
end
