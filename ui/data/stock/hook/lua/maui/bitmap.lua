
-- [cmd] (2026-12-11, task AQ item 1) A support commander preset's picture: the interface asks for
-- "/icons/units/<id>_icon.dds" by the unit's id in many places (the build menu, the unit's panel, control groups...);
-- a preset (Reforged's blueprint layer) has no picture of its own, so its plain support commander's is shown
-- (/moho64ui/reforged/presets.lua IconPath; the install's own picture, nothing copied). Every other path is as it was.
-- This hook is joined to the game's /lua/maui/bitmap.lua before any control class is made from Bitmap, so they all
-- have it; DiskGetFileInfo, which the interface asks before it sets a unit's picture, answers for the plain one's too.
do
    local function Mapped(path)
        if type(path) ~= 'string' or not string.find(path, '/icons/units/', 1, true) then return path end
        local ok, out = pcall(function() return import('/moho64ui/reforged/presets.lua').IconPath(path) end)
        if ok and out then return out end
        return path
    end

    -- [modpictures] (TODO 162) a picture the game does not have, from the folders of the mods that are on (/moho64ui/reforged/modpictures.lua)
    local FileInfo = rawget(_G, 'ReforgedFileInfoOfGame') or rawget(_G, 'DiskGetFileInfo')
    rawset(_G, 'ReforgedFileInfoOfGame', FileInfo)
    local MappedToGame = Mapped
    local Pictures = false
    Mapped = function(path)
        path = MappedToGame(path)
        if type(path) ~= 'string' or not FileInfo then return path end
        if not Pictures then
            local ok, m = pcall(import, '/moho64ui/reforged/modpictures.lua')
            if not ok then return path end
            Pictures = m
        end
        local ok, out = pcall(Pictures.Path, path, FileInfo)
        return ok and out or path
    end

    local BitmapBeforePresets = Bitmap
    Bitmap = Class(BitmapBeforePresets) {
        SetTexture = function(self, texture, border)
            return BitmapBeforePresets.SetTexture(self, Mapped(texture), border)
        end,
    }

    local DiskGetFileInfoBeforePresets = rawget(_G, 'DiskGetFileInfo')
    if DiskGetFileInfoBeforePresets and not rawget(_G, 'ReforgedPresetFileInfo') then
        rawset(_G, 'ReforgedPresetFileInfo', true)
        rawset(_G, 'DiskGetFileInfo', function(path, a, b)
            return DiskGetFileInfoBeforePresets(Mapped(path), a, b)
        end)
    end
end
