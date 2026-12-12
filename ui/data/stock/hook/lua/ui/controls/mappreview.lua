-- [mapgen] (ours, 2026-12-11) A map that hides its preview (its scenario's hidePreviewMarkers = true: the map
-- generator's blind and unexplored maps) shows no picture in the game's own screens either, as in the launcher. This
-- file is a hook: the program reads it after the original game's /lua/ui/controls/mappreview.lua, which stays as it is.
-- Every map picture of the LAN screen (/lua/ui/lobby/gameselect.lua), the lobby (/lua/ui/lobby/lobby.lua) and the
-- lobby's map dialog (/lua/ui/dialogs/mapselect.lua) is a MapPreview made after this hook and set from the map file
-- (SetTextureFromMap; a generated map names no picture of its own). For a map that hides it the picture is cleared
-- and a line says so instead: "Hidden until the battle", or "?" in a small picture (the LAN screen's list). The start
-- spots are left out too: our hooks of lobby.lua (ShowMapPositions) and maputil.lua (GetStartPositions).
--   SC64MapHidden(mapfile): whether the map of that .scmap hides its preview (asked once a map: its folder's scenario).

local SC64Hidden = {}   -- a .scmap's path in small letters -> whether its map hides its preview

function SC64MapHidden(mapfile)
    if type(mapfile) ~= 'string' or mapfile == '' then return false end
    local key = string.lower(mapfile)
    if SC64Hidden[key] ~= nil then return SC64Hidden[key] end
    local hidden = false
    local ok, why = pcall(function()
        local folder = string.gsub(key, '[^/]*$', '')
        if folder == '' then return end
        local MapUtil = import('/lua/ui/maputil.lua')
        for _, file in DiskFindFiles(folder, '*_scenario.lua') or {} do
            local s = MapUtil.LoadScenario(file)
            if type(s) == 'table' and type(s.map) == 'string' and string.lower(s.map) == key then
                hidden = s.hidePreviewMarkers == true
                break
            end
        end
    end)
    if not ok then WARN("SupCom 64: could not tell whether " .. mapfile .. " hides its preview: " .. tostring(why)) end
    SC64Hidden[key] = hidden
    return hidden
end

local SC64GameMapPreview = MapPreview
MapPreview = Class(SC64GameMapPreview) {
    -- the picture cleared and the line shown (the lobby's hook calls this for a scenario that hides its preview)
    SC64Hide = function(self)
        SC64GameMapPreview.ClearTexture(self)
        if not self.SC64Label then
            local UIUtil = import('/lua/ui/uiutil.lua')
            local small = self.Width() < 120
            self.SC64Label = UIUtil.CreateText(self, small and '?' or "Hidden until the battle", small and 40 or 16, UIUtil.bodyFont)
            import('/lua/maui/layouthelpers.lua').AtCenterIn(self.SC64Label, self)
            self.SC64Label:DisableHitTest()
        end
    end,

    -- (the line is taken away, not hidden: the screens Show the picture after setting it, which shows its children too)
    SC64Shown = function(self)
        if self.SC64Label then
            self.SC64Label:Destroy()
            self.SC64Label = nil
        end
    end,

    SetTextureFromMap = function(self, mapfile)
        if SC64MapHidden(mapfile) then
            self:SC64Hide()
            return true
        end
        self:SC64Shown()
        return SC64GameMapPreview.SetTextureFromMap(self, mapfile)
    end,

    SetTexture = function(self, texture)
        self:SC64Shown()
        return SC64GameMapPreview.SetTexture(self, texture)
    end,

    ClearTexture = function(self)
        self:SC64Shown()
        return SC64GameMapPreview.ClearTexture(self)
    end,
}
