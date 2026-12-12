-- Support commander presets in the interface (ours, 2026-12-11; task AQ item 1, from the plain-words description in
-- the clean-room notes ui-p1.md F-ui-006). The presets are blueprints of the Reforged blueprint layer
-- (data/fixes-stock/rules/30-presets.lua, Reforged games only), each with ReforgedPreset = { Base, Key, Name,
-- Enhancements }. The game's interface finds a unit's picture by its id ("/icons/units/<id>_icon.dds", in the player's
-- install); a preset has no picture of its own, so it shows its plain support commander's: IconPath turns a preset's
-- picture path into its plain one's, for our hooks of /lua/maui/bitmap.lua (every picture set) and of the
-- DiskGetFileInfo the interface asks first. Nothing is copied: the picture is the install's own.

-- the preset blueprint of an id, or nil
function PresetOf(id)
    local bps = rawget(_G, '__blueprints')
    local bp = bps and type(id) == 'string' and bps[id]
    local p = bp and bp.ReforgedPreset
    if type(p) == 'table' and type(p.Base) == 'string' then return p end
    return nil
end

-- a picture path with a preset's id in it turned into its plain support commander's; any other path as it is
function IconPath(path)
    if type(path) ~= 'string' or not string.find(path, '/icons/units/', 1, true) then return path end
    local _, _, id = string.find(path, '/icons/units/([^/]+)_icon%.dds$')
    local p = id and PresetOf(id)
    if not p then return path end
    return (string.gsub(path, '/icons/units/[^/]+_icon%.dds$', '/icons/units/' .. p.Base .. '_icon.dds'))
end
