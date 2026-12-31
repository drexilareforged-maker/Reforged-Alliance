-- [ui3] The Team kill window (ours, 2026-12-11; Q3-ui3, ui.md F-ui-155). When an ally's unit or shot destroys your commander, a
-- window "Team kill detected" opens for you with two buttons: Forgive, which closes it, and Report, which is held back for
-- 10 seconds (its label counts down) and then sends the kill to the server's admins as a report on the killer, the way the
-- chat command /report does (an online game; offline there is no one to send it to, and the window says so). The kill is
-- written to the game's log on every client; the others in the game get a line of text (a note in the notices). Told by the
-- simulation (our fixes' sim/Unit.lua, Sync.ReforgedTeamKill): to the victim and their allies while the game goes on, to every
-- watcher and in a replay to all. Reforged games only. The window is the player's own: a replay or a watcher gets the line only.
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap

local ReportWait = 10

-- for the tests: what came, the open window, the lines said
State = { kills = 0, notes = {}, reported = 0 }
dialog = false

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return not ok or v
end

local function Nickname(army)
    local a = GetArmiesTable().armiesTable[army]
    return a and a.nickname or ('Army ' .. tostring(army))
end

local function Clock(t)
    t = math.floor(t or 0)
    return string.format('%d:%02d', math.floor(t / 60), math.mod(t, 60))
end

local function Text(parent, label, size, color)
    local t = UIUtil.CreateText(parent, label, size or 14, UIUtil.bodyFont)
    t:SetColor(color or 'ffe8eef2')
    t:DisableHitTest()
    return t
end

local function Panel(parent, color)
    local b = Bitmap(parent)
    b:SetSolidColor(color)
    return b
end

local function Button(parent, label, width, f)
    local b = Panel(parent, 'ff2c3a48')
    b.Width:Set(width)
    b.Height:Set(26)
    b.label = Text(b, label, 14)
    LayoutHelpers.AtCenterIn(b.label, b)
    b.enabled = true
    b.HandleEvent = function(self, event)
        if not self.enabled then return true end
        if event.Type == 'MouseEnter' then self:SetSolidColor('ff3f5468') return true end
        if event.Type == 'MouseExit' then self:SetSolidColor('ff2c3a48') return true end
        if event.Type == 'ButtonPress' then f() return true end
        return false
    end
    b.Enable = function(self, on)
        self.enabled = on and true or false
        self:SetSolidColor(on and 'ff2c3a48' or 'ff1c242c')
        self.label:SetColor(on and 'ffe8eef2' or 'ff6a7680')
    end
    return b
end

local function Online()
    return rawget(_G, 'GpgNetActive') and GpgNetActive() and true or false
end

function Close()
    if dialog then
        local d = dialog
        dialog = false
        d.group:Destroy()
    end
end

-- what Report does: the kill goes to the server's admins as a report on the killer, an online game's
function Report(d)
    local what = string.format("team kill at %s: %s destroyed the commander of %s", Clock(d.time), d.killerName, d.victimName)
    State.reported = State.reported + 1
    State.lastReport = { name = d.killerName, what = what }
    if Online() then
        GpgNetSend('ReforgedReport', d.killerName, what)
        State.reportNote = "Your report on " .. d.killerName .. " goes to the admins"
    else
        State.reportNote = "Reports go to the server from online games"
    end
    local ok = pcall(function() import('/moho64ui/reforged/hud.lua').Notice(State.reportNote, 'ffb8d8e8', 8) end)
    Close()
end

function Open(t)
    if dialog then Close() end
    local root = GetFrame(0)
    local g = Group(root)
    g.Depth:Set(GetFrame(root:GetTargetHead()):GetTopmostDepth() + 1)
    g.Width:Set(520)
    g.Height:Set(190)
    LayoutHelpers.AtCenterIn(g, root)
    local back = Panel(g, 'f0101820')
    LayoutHelpers.FillParent(back, g)
    back.ReforgedKeysPass = true  -- (the battle goes on: the keys go on working while it asks: keymap.cpp)
    -- [notify2] (PR-48) the controls are children of the background, so above it; Escape closes the window
    back.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' or event.Type == 'ButtonDClick' then
            pcall(function() self:AcquireKeyboardFocus(false) end)
            return true
        end
        if event.Type == 'KeyDown' and event.KeyCode == 27 then
            Close()
            return true
        end
        return false
    end
    local d = { group = g, time = t.time, killerName = Nickname(t.killer), victimName = Nickname(t.victim) }
    dialog = d
    local title = Text(back, "Team kill detected", 20, 'ffffe08a')
    LayoutHelpers.AtLeftTopIn(title, g, 20, 14)
    d.lines = {
        Text(back, d.killerName .. " destroyed your commander.", 15),
        Text(back, "If it was a slip, Forgive. If it was on purpose, Report it:", 14, 'ffb8c8d4'),
        Text(back, "the admins get the time, the killer and you.", 14, 'ffb8c8d4'),
    }
    for i, l in d.lines do LayoutHelpers.AtLeftTopIn(l, g, 20, 56 + (i - 1) * 24) end
    d.forgive = Button(back, "Forgive", 130, Close)
    LayoutHelpers.AtLeftTopIn(d.forgive, g, 250, 144)
    d.report = Button(back, "Report", 130, function() Report(d) end)
    LayoutHelpers.AtLeftTopIn(d.report, g, 390, 144)
    d.report:Enable(false)
    pcall(function() back:AcquireKeyboardFocus(false) end)
    d.left = ReportWait
    d.report.label:SetText(string.format("Report (%d)", d.left))
    ForkThread(function()
        while dialog == d and d.left > 0 do
            WaitSeconds(1)
            if dialog ~= d then return end
            d.left = d.left - 1
            if d.left > 0 then
                d.report.label:SetText(string.format("Report (%d)", d.left))
            end
        end
        if dialog == d then
            d.report.label:SetText("Report")
            d.report:Enable(true)
        end
    end)
end

-- Sync.ReforgedTeamKill of a beat
function Received(list)
    if Vanilla() or type(list) ~= 'table' then return end
    local focus = GetFocusArmy()
    for _, t in list do
        State.kills = State.kills + 1
        LOG(string.format("Reforged: team kill at %s: %s destroyed the commander of %s", Clock(t.time), Nickname(t.killer), Nickname(t.victim)))
        if t.victim == focus and not SessionIsReplay() then
            Open(t)
        else
            local line = string.format("%s destroyed the commander of %s", Nickname(t.killer), Nickname(t.victim))
            table.insert(State.notes, line)
            pcall(function() import('/moho64ui/reforged/hud.lua').Notice("Team kill: " .. line, 'ffffd070', 10) end)
        end
    end
end

function IsOpen() return dialog and true or false end
