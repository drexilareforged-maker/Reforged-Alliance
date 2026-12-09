-- Reforged: a frame of nine pictures round a control (ours, 2026-12-08). The original game's scripts have no such
-- control (FAF's /lua/ui/controls/ninepatch.lua is FAF's, absent on the original's scripts, which left the replay
-- timeline unbuilt there). Written here from what it must do, for both script sets:
--
--   NinePatch(parent, center, topLeft, topRight, bottomLeft, bottomRight, left, right, top, bottom)
--
-- The control's own rectangle is the frame's inside: the centre picture fills it, the four sides run along its
-- edges outside it and the four corners sit outside its corners, each picture at its own size (a side is stretched
-- along its edge only). Any picture may be nil. Surround(control, h, v) puts the inside on `control`, `h` and `v`
-- pixels in from its edges (0: the frame hugs the control from outside).
local Group = import("/lua/maui/group.lua").Group
local Bitmap = import("/lua/maui/bitmap.lua").Bitmap

NinePatch = Class(Group) {
    __init = function(self, parent, center, topLeft, topRight, bottomLeft, bottomRight, left, right, top, bottom)
        Group.__init(self, parent)
        self:DisableHitTest()
        local function piece(texture)
            if not texture then return nil end
            local b = Bitmap(self, texture)
            b:DisableHitTest()
            b.Depth:Set(function() return self.Depth() end)
            return b
        end
        self.c = piece(center)
        self.tl, self.tr, self.bl, self.br = piece(topLeft), piece(topRight), piece(bottomLeft), piece(bottomRight)
        self.l, self.r, self.t, self.b = piece(left), piece(right), piece(top), piece(bottom)
        if self.c then
            self.c.Left:Set(self.Left)
            self.c.Top:Set(self.Top)
            self.c.Right:Set(self.Right)
            self.c.Bottom:Set(self.Bottom)
            self.c.Width:Set(function() return self.Right() - self.Left() end)
            self.c.Height:Set(function() return self.Bottom() - self.Top() end)
        end
        local function corner(b, xEdge, yEdge, xOut, yOut)
            if not b then return end
            if xOut < 0 then b.Right:Set(xEdge) else b.Left:Set(xEdge) end
            if yOut < 0 then b.Bottom:Set(yEdge) else b.Top:Set(yEdge) end
        end
        corner(self.tl, self.Left, self.Top, -1, -1)
        corner(self.tr, self.Right, self.Top, 1, -1)
        corner(self.bl, self.Left, self.Bottom, -1, 1)
        corner(self.br, self.Right, self.Bottom, 1, 1)
        if self.l then
            self.l.Right:Set(self.Left)
            self.l.Top:Set(self.Top)
            self.l.Height:Set(function() return self.Bottom() - self.Top() end)
        end
        if self.r then
            self.r.Left:Set(self.Right)
            self.r.Top:Set(self.Top)
            self.r.Height:Set(function() return self.Bottom() - self.Top() end)
        end
        if self.t then
            self.t.Bottom:Set(self.Top)
            self.t.Left:Set(self.Left)
            self.t.Width:Set(function() return self.Right() - self.Left() end)
        end
        if self.b then
            self.b.Top:Set(self.Bottom)
            self.b.Left:Set(self.Left)
            self.b.Width:Set(function() return self.Right() - self.Left() end)
        end
    end,

    Surround = function(self, control, h, v)
        h, v = h or 0, v or 0
        self.Left:Set(function() return control.Left() + h end)
        self.Top:Set(function() return control.Top() + v end)
        self.Right:Set(function() return control.Right() - h end)
        self.Bottom:Set(function() return control.Bottom() - v end)
        self.Width:Set(function() return self.Right() - self.Left() end)
        self.Height:Set(function() return self.Bottom() - self.Top() end)
    end,
}

-- The game's in-game panel frame round `control` (the original's /game/panel/panel_brd_* pieces, the replay
-- timeline's look), its inside `pad` pixels beyond the control's edges, on a dark ground over the world (the panel's
-- own middle lets the world through). Both under the control's children. Returns the frame and the ground.
function PanelFrame(control, pad, ground)
    local UIUtil = import("/lua/ui/uiutil.lua")
    local LayoutHelpers = import("/lua/maui/layouthelpers.lua")
    local S = LayoutHelpers.ScaleNumber or function(n) return n end
    pad = pad or 0
    local function piece(name) return UIUtil.SkinnableFile('/game/panel/panel_brd_' .. name .. '.dds') end
    local frame = NinePatch(control, piece('m'), piece('ul'), piece('ur'), piece('ll'), piece('lr'),
        piece('vert_l'), piece('vert_r'), piece('horz_um'), piece('lm'))
    frame:Surround(control, -S(pad), -S(pad))
    frame.Depth:Set(function() return control.Depth() end)
    local back = Bitmap(control)
    back:SetSolidColor(ground or 'e0080c0e')
    back:DisableHitTest()
    back.Left:Set(function() return control.Left() - S(pad + 10) end)
    back.Right:Set(function() return control.Right() + S(pad + 10) end)
    back.Top:Set(function() return control.Top() - S(pad + 10) end)
    back.Bottom:Set(function() return control.Bottom() + S(pad + 10) end)
    back.Depth:Set(function() return control.Depth() end)
    return frame, back
end

-- A dialog's frame round `panel` (the photo mode's, the command palette's): FAF's lobby dialog where FAF's scripts
-- give it (UIUtil.CreateNinePatchStd, as these panels were first made), else PanelFrame `pad` pixels out.
function DialogFrame(panel, pad)
    local UIUtil = import("/lua/ui/uiutil.lua")
    local LayoutHelpers = import("/lua/maui/layouthelpers.lua")
    if rawget(UIUtil, 'CreateNinePatchStd') then
        local background = UIUtil.CreateNinePatchStd(panel, '/scx_menu/lan-game-lobby/dialog/background/')
        LayoutHelpers.FillParentFixedBorder(background, panel, 64)
        LayoutHelpers.DepthUnderParent(background, panel)
        return background
    end
    return PanelFrame(panel, pad or 12)
end
