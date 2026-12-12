-- FA Remastered: Colour Vision and the marker pings (this file is a hook: the program reads it after the game's
-- /lua/ui/game/ping.lua, which stays as it is). A marker ping carries its army's colour (DoPing takes it from
-- GetArmiesTable) into the simulation, which keeps it, hands it to every player and so writes it in the replay. With
-- Colour Vision on (ours, the Interface tab; ui/data/hook/lua/options/options.lua) GetArmiesTable gives the colour the
-- player sees; what goes to the simulation must stay the army's own, so that the replay and the other players' screens
-- are the same with the option on or off. So: a ping's colour going out is turned back into the army's own, and a
-- ping's colour coming in (the army's own) is shown as Colour Vision's. Any other colour is left as it is.

-- The colour the simulation should get for `data` (a ping's table: Owner, the army from 0, and Color); nil to leave it.
-- Any kind's colour for the army is turned back, not only the one chosen now: FAF's GetArmiesTable is a copy renewed
-- every few seconds (/lua/ui/override/ArmiesTable.lua), so just after a change it still holds the kind before.
function RemasterPingColorForSim(data)
    if type(data) ~= 'table' or type(data.Color) ~= 'string' or type(data.Owner) ~= 'number' or not moho64ui_ArmyColors then
        return nil
    end
    local color = string.lower(data.Color)
    for kind = 1, 4 do
        local given, seen = moho64ui_ArmyColors(data.Owner + 1, kind)
        if given and seen and given ~= seen and color == string.lower(seen) then return given end
    end
    return nil
end
-- The colour to show for a ping the simulation handed over; nil to leave it.
function RemasterPingColorShown(data)
    if type(data) ~= 'table' or type(data.Color) ~= 'string' or type(data.Owner) ~= 'number' or not moho64ui_ArmyColors then
        return nil
    end
    local given, seen = moho64ui_ArmyColors(data.Owner + 1)
    if given and seen and given ~= seen and string.lower(data.Color) == string.lower(given) then return seen end
    return nil
end

-- (The module's own SimCallback, which DoPing and UpdateMarker call: the global one, with the colour turned back.)
local RemasterSimCallback = SimCallback
SimCallback = function(callback, withUnits)
    if type(callback) == 'table' and (callback.Func == 'SpawnPing' or callback.Func == 'UpdateMarker') then
        local color = RemasterPingColorForSim(callback.Args)
        if color then
            local args = {}
            for k, v in callback.Args do args[k] = v end
            args.Color = color
            callback = { Func = callback.Func, Args = args }
        end
    end
    return RemasterSimCallback(callback, withUnits)
end

local RemasterDisplayPing = DisplayPing
function DisplayPing(data)
    for _, ping in data or {} do
        local color = RemasterPingColorShown(ping)
        if color then ping.Color = color end
    end
    return RemasterDisplayPing(data)
end

-- FA Remastered: a radial ping's meaning under it, for the allies who see it (ours; the ring /moho64ui/lua/radialping.lua
-- sends FAF's ping with an Intent): "Attack ACU", "Expand here" and so on, in the look's colour, below the ping's
-- place in each world view while the ping lasts, fading in its last second. FAF's own pings (no Intent) as before.
-- RemasterPingLabels: the labels showing, for the tests ({ text, control, ping }).
RemasterPingLabels = {}
local function RemasterPingLabel(ping)
    local radial = import("/moho64ui/lua/radialping.lua")
    local label, look
    for _, p in radial.Pings do
        if p.intent == ping.Intent then label, look = p.label, p.look end
    end
    if not label then return end
    local color = ({ attack = 'ffff7060', move = 'ff70b0ff', alert = 'ffffd860' })[look] or 'ffffffff'
    local UIUtil = import("/lua/ui/uiutil.lua")
    local LayoutHelpers = import("/lua/maui/layouthelpers.lua")
    local lifetime = ping.Lifetime or 6
    for name, each in import("/lua/ui/game/worldview.lua").GetWorldViews() or {} do
        local view = each  -- (a local of its own for the label's frame function below: Lua 5.0's loop variable is not)
        if view and name ~= 'MiniMap' and not IsDestroyed(view) then
            local text = UIUtil.CreateText(view, label, 14, UIUtil.bodyFont)
            text:SetColor(color)
            text:SetDropShadow(true)
            text:DisableHitTest()
            local entry = { text = label, control = text, ping = ping }
            table.insert(RemasterPingLabels, entry)
            local time = 0
            local function Place()
                local at = view:Project(Vector(ping.Location[1], ping.Location[2], ping.Location[3]))
                text.Left:Set(view.Left() + at.x - text.Width() / 2)
                text.Top:Set(view.Top() + at.y + LayoutHelpers.ScaleNumber(18))
            end
            Place()
            text:SetNeedsFrameUpdate(true)
            text.OnFrame = function(self, delta)
                time = time + delta
                if time >= lifetime or IsDestroyed(view) then
                    self:SetNeedsFrameUpdate(false)
                    for i, e in RemasterPingLabels do
                        if e == entry then table.remove(RemasterPingLabels, i) break end
                    end
                    self:Destroy()
                    return
                end
                if view:IsHidden() then self:Hide() else self:Show() end
                Place()
                self:SetAlpha(math.min(1, lifetime - time))
            end
        end
    end
end
local RemasterUnlabelled = DisplayPing
function DisplayPing(data)
    local result = RemasterUnlabelled(data)
    for _, ping in data or {} do
        if type(ping.Intent) == 'string' and not ping.Action and not ping.Renew and type(ping.Location) == 'table' then
            RemasterPingLabel(ping)
        end
    end
    return result
end

-- [ui3] (ours, 2026-12-11; ui.md F-ui-146) A named marker also puts a line in the chat for the player's allies and the watchers:
-- the marker's name, with a link to the camera as it is (a click on the line brings the view back). Reforged games only; the
-- ping itself is the game's.
ReforgedMarkerLines = 0   -- (for the tests)

function ReforgedMarkerLine(name)
    local ok, why = pcall(function()
        if import('/moho64ui/reforged/mode.lua').Vanilla() then return end
        if GetFocusArmy() == -1 or SessionIsReplay() or type(name) ~= 'string' or name == '' then return end
        local chat = import('/lua/ui/game/chat.lua')
        local msg = { to = 'allies', Chat = true, text = name, camera = GetCamera('WorldCamera'):SaveSettings() }
        local clients = chat.FindClients()
        for _, c in import('/moho64ui/reforged/cursors.lua').Watchers() do table.insert(clients, c) end
        -- (the player's own client is among the allies': the session hands the line back, as for the window's own lines)
        SessionSendChatMessage(clients, msg)
        ReforgedMarkerLines = ReforgedMarkerLines + 1
    end)
    if not ok then WARN("Reforged marker line: " .. tostring(why)) end
end

do
    local NamePingBeforeMarkerLine = NamePing
    function NamePing(callback, curName)
        return NamePingBeforeMarkerLine(function(name)
            callback(name)
            ReforgedMarkerLine(name)
        end, curName)
    end
end

-- [ui3] (ours, 2026-12-12; ui.md F-ui-146) After the player has been switched to another army (a cheat, or an ally's army under shared
-- control), a ping goes out for his original team only: the army he first played, which sits in the ping's Owner and Color.
-- Reforged games only; a game that never switches is not touched. ReforgedOriginalArmy: the focus army when this module was
-- loaded (the game's start), else the first one seen.
ReforgedOriginalArmy = false
do
    local function Note()
        if ReforgedOriginalArmy then return end
        local focus = GetFocusArmy()
        if focus and focus ~= -1 then ReforgedOriginalArmy = focus end
    end
    Note()

    -- the ping's data as it should go out (the same table when nothing changes)
    function ReforgedPingArgs(args)
        pcall(Note)
        local ok, result = pcall(function()
            if type(args) ~= 'table' or type(args.Owner) ~= 'number' or not ReforgedOriginalArmy then return args end
            if import('/moho64ui/reforged/mode.lua').Vanilla() then return args end
            if args.Owner + 1 == ReforgedOriginalArmy then return args end
            local copy = {}
            for k, v in args do copy[k] = v end
            copy.Owner = ReforgedOriginalArmy - 1
            if copy.Color then
                local army = GetArmiesTable().armiesTable[ReforgedOriginalArmy]
                if army and army.color then copy.Color = army.color end
            end
            return copy
        end)
        if ok then return result end
        return args
    end

    local SimCallbackBeforeTeam = SimCallback
    SimCallback = function(callback, withUnits)
        if type(callback) == 'table' and callback.Func == 'SpawnPing' then
            local args = ReforgedPingArgs(callback.Args)
            if args ~= callback.Args then callback = { Func = callback.Func, Args = args } end
        end
        return SimCallbackBeforeTeam(callback, withUnits)
    end
end
