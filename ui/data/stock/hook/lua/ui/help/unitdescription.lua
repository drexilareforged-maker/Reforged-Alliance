
-- [cmd] (2026-12-11, task AQ item 1) The build menu's text for the support commander presets (Reforged's blueprint
-- layer): the preset's own help text (what it comes fitted with), else its plain support commander's. Joined to the end
-- of the game's /lua/ui/help/unitdescription.lua; the game's own entries stay as they are.
do
    local bps = rawget(_G, '__blueprints')
    for id, bp in bps or {} do
        local p = type(bp) == 'table' and bp.ReforgedPreset
        if type(p) == 'table' and not Description[id] then
            local text = bp.Interface and bp.Interface.HelpText
            if type(text) == 'string' and text ~= '' then
                Description[id] = text
            elseif Description[p.Base] then
                Description[id] = Description[p.Base]
            end
        end
    end
end
