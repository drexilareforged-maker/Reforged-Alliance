-- (ours, 2026-12-29; TODO 250: "The ACU should be named as the player") The simulation names every commander after its army's player,
-- as the original does, and the program shows it under the unit and in the unit panel. With the Options' "Show Player Names: Allies
-- Only" (chat.lua ShownName) an enemy's commander is "Player <n>" there too. Alliances, the army looked through and the option
-- change during a game, so this is looked at again every second. Started by our hook of /lua/ui/game/gamemain.lua.
Told = {}  -- (by army: the text told to the program last)

function Apply()
    if not rawget(_G, 'moho64ui_ShowArmyAs') then return end
    local Chat = import('/moho64ui/reforged/chat.lua')
    for army, info in GetArmiesTable().armiesTable do
        local shown = Chat.ShownName(army, info.nickname)
        if shown == info.nickname then shown = nil end
        if Told[army] ~= shown then
            Told[army] = shown
            moho64ui_ShowArmyAs(army, shown)
        end
    end
end

function Start()
    ForkThread(function()
        while true do
            local ok, why = pcall(Apply)
            if not ok then WARN("Reforged army names: " .. tostring(why)) return end
            WaitSeconds(1)
        end
    end)
end
