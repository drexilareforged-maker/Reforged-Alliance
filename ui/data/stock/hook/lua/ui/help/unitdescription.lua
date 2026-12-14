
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

-- [sacu] (PR-58) The upgrades' texts: the build menu looks an enhancement's text up as <unit id>-<its icon>, so a preset
-- (own id) found none. Each preset gets its plain support commander's entries under its own id; the entries are
-- translation-tagged texts, so every language that has them shows them.
do
    local bps = rawget(_G, '__blueprints')
    local copies = {}
    for id, bp in bps or {} do
        local p = type(bp) == 'table' and bp.ReforgedPreset
        if type(p) == 'table' and type(p.Base) == 'string' then
            local prefix = p.Base .. '-'
            local n = string.len(prefix)
            for key, text in Description do
                if type(key) == 'string' and string.sub(key, 1, n) == prefix then
                    table.insert(copies, { id .. '-' .. string.sub(key, n + 1), text })
                end
            end
        end
    end
    for _, c in copies do
        if not Description[c[1]] then Description[c[1]] = c[2] end
    end
end
