-- [brokenmod] (ours, 2026-12-26, TODO 142) The player is told which mod was left out of the game's interface because it
-- does not work with this game (ui/user/user_state.cpp DoscriptWithMods; the names in moho64ui_brokenMods). In both modes:
-- the original does not start at all with such a mod. The log has the script, the line and the error.

local Russian = false
pcall(function() Russian = import('/moho64ui/reforged/locru.lua').Russian() end)

function Lines(names)
    local out = {}
    for i, name in names do
        if i > 5 then break end
        if Russian then
            table.insert(out, 'Мод "' .. name .. '" не работает с этой игрой, его интерфейс отключён.')
        else
            table.insert(out, 'The mod "' .. name .. '" does not work with this game: its interface was left out.')
        end
    end
    table.insert(out, Russian and 'Выключите его в списке модов, чтобы это сообщение не появлялось.'
                               or 'Turn it off in the mod list to stop seeing this message.')
    return out
end

function Tell()
    local names = rawget(_G, 'moho64ui_brokenMods')
    if not names or table.getn(names) == 0 then return end
    ForkThread(function()
        WaitSeconds(6)   -- (the start's own zoom and texts first)
        for _, text in Lines(names) do
            LOG('Broken mod notice: ' .. text)
            pcall(function()
                import('/lua/ui/game/textdisplay.lua').PrintToScreen({ text = text, size = 18, color = 'ffffd200', duration = 14,
                                                                       location = 'center' })
            end)
        end
    end)
end
