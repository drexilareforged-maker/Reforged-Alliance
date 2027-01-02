-- Reforged Battlefield: the rings where a shot will land, and a ping's sign on the ground.
do
    local Folder = '/mods/Reforged-Battlefield/textures/'
    local Landing = {
        ['/textures/ui/common/game/areatargetdecal/weapon_icon_small.dds'] = Folder .. 'landing/attack.dds',
        ['/textures/ui/common/game/areatargetdecal/nuke_icon_small.dds'] = Folder .. 'landing/nuke.dds',
    }
    for name, before in DecalFunctions do
        local original = before
        DecalFunctions[name] = function()
            local invalid, texture, scale = original()
            return invalid, type(texture) == 'string' and Landing[string.lower(texture)] or texture, scale
        end
    end

    -- A ping seen from near: its sign, and corners running outward from it in place of the game's solid figure (from far the game draws a growing ring, which
    -- has our picture: uiutil.lua). What goes out to the other players is the game's own ping, untouched.
    -- (by the figure it is sent with: the program leaves these three figures out while the look is on, as the sign stands there)
    local Signs = { alert_marker = 'alert', move = 'move', attack_marker = 'attack' }
    local function Near(view)
        local camera = GetCamera(view._cameraName)
        return camera:GetTargetZoom() <= (camera:GetMaxZoom() - camera:GetMinZoom()) * .4
    end
    local function Show(view, ping)
        local kind = Signs[ping.Mesh]
        if not kind then return end
        local place = { ping.Location[1], ping.Location[2], ping.Location[3] }
        local lifetime = ping.Lifetime or 6
        local sign = Bitmap(view, Folder .. 'pings/sign_' .. kind .. '.dds')
        sign.rings = { Bitmap(sign, Folder .. 'pings/ring_' .. kind .. '.dds'), Bitmap(sign, Folder .. 'pings/ring_' .. kind .. '.dds') }
        for _, control in { sign, sign.rings[1], sign.rings[2] } do
            control:DisableHitTest()
            control:SetRenderPass(UIUtil.UIRP_PostGlow)
        end
        sign.time = 0
        local function At(control, x, y, size)
            control.Width:Set(size) control.Height:Set(size)
            control.Left:Set(view.Left() + x - size / 2) control.Top:Set(view.Top() + y - size / 2)
        end
        sign.OnFrame = function(self, seconds)
            self.time = self.time + seconds
            if self.time > lifetime then self:Destroy() return end
            local shown = Near(view) and not view:IsHidden()
            local middle = view:Project(Vector(place[1], place[2], place[3]))
            local beside = view:Project(Vector(place[1] + 1, place[2], place[3]))
            local unit = math.min(math.max(math.abs(beside.x - middle.x), 9), 60)
            shown = shown and middle.x > 0 and middle.y > 0 and middle.x < view.Width() and middle.y < view.Height()
            local left = math.min((lifetime - self.time) / 0.6, 1)
            At(self, middle.x, middle.y, math.floor(math.max(unit * 1.5, 26) + 0.5))
            self:SetAlpha(shown and left or 0)
            for i, ring in self.rings do
                local share = math.mod(self.time * 0.8 + (i - 1) * 0.5, 1)
                At(ring, middle.x, middle.y, math.max(unit, 16) * (2 + 2.6 * share))
                ring:SetAlpha(shown and left * (1 - share) or 0)
            end
        end
        sign:SetNeedsFrameUpdate(true)
        sign.OnFrame(sign, 0)
        return sign
    end

    local DisplayPingBeforeReforgedBattlefield = WorldView.DisplayPing
    WorldView.DisplayPing = function(self, pingData)
        DisplayPingBeforeReforgedBattlefield(self, pingData)
        local ok, why = pcall(function()
            if type(pingData.Location) == 'table' and not pingData.Renew and not pingData.Marker and not pingData.Action and not self:IsHidden() then
                self.ReforgedBattlefieldPing = Show(self, pingData)
            end
        end)
        if not ok then WARN("Reforged Battlefield: a ping: " .. tostring(why)) end
    end
end
