-- Reforged Interface: the writing's colours, each faction's a little lighter than the game's, to be read well on dark glass. (The fonts: look/look.txt.)
do
    local look = {
        uef = { font = "FFcfe2ff", body = "FFa9c8f5", strong = "FFffffff", edge = "FF5c9bff", dim = "FF4b6485" },
        aeon = { font = "FFcff7de", body = "FFa3e3bb", strong = "FFffffff", edge = "FF45dc80", dim = "FF476b56" },
        cybran = { font = "FFffdcd6", body = "FFf5b1a8", strong = "FFffffff", edge = "FFff6558", dim = "FF7d504b" },
        seraphim = { font = "FFffefc4", body = "FFf0d48e", strong = "FFffffff", edge = "FFffc83c", dim = "FF7a6a3e" },
    }
    look.default = look.uef
    for name, c in look do
        local s = skins[name]
        if s then
            s.fontColor, s.bodyColor = c.font, c.body
            s.fontOverColor, s.fontDownColor, s.factionFontOverColor, s.factionFontDownColor = c.strong, c.strong, c.strong, c.strong
            s.dialogCaptionColor, s.dialogColumnColor, s.dialogButtonColor = c.font, c.body, c.font
            s.highlightColor, s.disabledColor = c.edge, c.dim
            s.tooltipBorderColor, s.tooltipTitleColor, s.tooltipBackgroundColor = c.edge, "FF10233f", "F0080f1b"
        end
    end
end
