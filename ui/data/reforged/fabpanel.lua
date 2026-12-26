-- [ui3] The mass fabricator panel (ours, 2026-12-11; Q3-ui3, ui.md F-ui-062). A small panel at the top of the screen while the
-- player (the army shown) has a mass fabricator: how many of them run and how many are switched off, the energy a second
-- they would all draw, what the running ones draw now and the mass a second they make. The figures are the simulation's
-- (our fixes' simInit.lua, Sync.ReforgedFabs every second: the player's own army's and its allies' while playing, every
-- army's for a watcher, in a replay and after the game); this file only shows them. Reforged games only.
--   - the arrow tab under the panel hides it (it slides up, with a click sound) and shows it again;
--   - a middle-button drag moves it along the top edge; its place and the arrow's state are kept in the profile;
--   - the key action `reforged_fabricator_panel` (no key at first) and the Options row Fabricator Panel turn it off and on;
--   - no panel for an observer without an army shown, or when the last fabricator is gone.
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Dragger = import('/lua/maui/dragger.lua').Dragger
local Prefs = import('/lua/user/prefs.lua')

local Width, Height = 470, 20
local DefaultLeft = 500
local SlideSpeed = 140   -- pixels a second

-- for the tests: the panel's last figures and what shows
State = { armies = {}, figures = nil, created = false, shown = false, text = '', collapsed = false, left = DefaultLeft, received = 0 }

local panel = nil

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return not ok or v
end

function Enabled()
    local v = Prefs.GetOption('reforged_fabricator_panel')
    return v == nil or v == 1 or v == true or v == 'on'
end

local function Saved()
    local t = Prefs.GetFromCurrentProfile('ReforgedFabPanel')
    if type(t) ~= 'table' then t = {} end
    return t
end

function Keep()
    Prefs.SetToCurrentProfile('ReforgedFabPanel', { left = State.left, collapsed = State.collapsed })
    SavePreferences()
end

-- (2026-12-26) the panel's first place: right of the menu buttons in the middle of the top edge, which hid half of it where it
-- was put before (500 pixels from the left at every size of window). A place the player gave it stays.
local function FirstPlace()
    local ok, right = pcall(function() return import('/lua/ui/game/tabs.lua').controls.bgTop.Right() end)
    if not ok or type(right) ~= 'number' or right <= 0 then right = GetFrame(0).Width() / 2 + 90 end
    return math.floor(right + 8)
end

local function Clamp(x)
    local frame = GetFrame(0)
    local most = math.max(0, frame.Width() - Width)
    if x < 0 then x = 0 end
    if x > most then x = most end
    return x
end

function Text(c)
    return string.format(LOC("<LOC reforged_fab_line>Fabricators   %d on   %d off   needs %d energy/s   using %d   making %.1f mass/s"),
        c.on or 0, c.off or 0, math.floor((c.need or 0) + 0.5), math.floor((c.use or 0) + 0.5), c.mass or 0)
end

-- the panel moved along the top edge by dx pixels (a middle-button drag; for the tests too)
function MoveBy(dx)
    State.left = Clamp(State.left + dx)
    if panel then panel.Left:Set(State.left) end
end

local FabDragger = Class(Dragger) {
    __init = function(self, x)
        Dragger.__init(self)
        self.Last = x
        PostDragger(GetFrame(0), 'MBUTTON', self)
    end,
    OnMove = function(self, x, y)
        MoveBy(x - self.Last)
        self.Last = x
    end,
    OnRelease = function(self, x, y)
        Keep()
        self:Destroy()
    end,
    OnCancel = function(self)
        self:Destroy()
    end,
}

local function Make()
    local saved = Saved()
    State.left = Clamp(type(saved.left) == 'number' and saved.left ~= DefaultLeft and saved.left or FirstPlace())
    State.collapsed = saved.collapsed and true or false
    local frame = GetFrame(0)
    local g = Group(frame)
    g.Depth:Set(function() return frame.Depth() + 60 end)
    g.Width:Set(function() return g.text and math.max(300, g.text.Width() + 18) or Width end)
    g.Height:Set(Height)
    g.Left:Set(State.left)
    g.slide = State.collapsed and -Height or 0
    g.Top:Set(g.slide)
    g.back = Bitmap(g)
    g.back:SetSolidColor('cc081014')
    LayoutHelpers.FillParent(g.back, g)
    g.text = UIUtil.CreateText(g, '', 12, UIUtil.bodyFont)
    g.text:SetColor('ffb8e0c8')
    g.text:DisableHitTest()
    LayoutHelpers.AtLeftIn(g.text, g, 8)
    LayoutHelpers.AtVerticalCenterIn(g.text, g)
    g.tab = Bitmap(g)
    g.tab:SetSolidColor('cc1c2a33')
    g.tab.Width:Set(46)
    g.tab.Height:Set(12)
    LayoutHelpers.AtRightIn(g.tab, g, 20)
    g.tab.Top:Set(function() return g.Bottom() end)
    g.tab.label = UIUtil.CreateText(g.tab, '', 10, UIUtil.bodyFont)
    g.tab.label:SetColor('ffb8e0c8')
    g.tab.label:DisableHitTest()
    LayoutHelpers.AtCenterIn(g.tab.label, g.tab)
    g.tab.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            self:SetSolidColor('ee2e4757')
        elseif event.Type == 'MouseExit' then
            self:SetSolidColor('cc1c2a33')
        elseif event.Type == 'ButtonPress' and not (event.Modifiers and event.Modifiers.Middle) then
            PlaySound(Sound({ Cue = 'UI_Economy_Click', Bank = 'Interface' }))
            ToggleCollapsed()
            return true
        end
        return false
    end
    g.back.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers and event.Modifiers.Middle then
            FabDragger(event.MouseX or 0)
            return true
        end
        return false
    end
    g.OnFrame = function(self, delta)
        local want = State.collapsed and -Height or 0
        local y = self.slide
        if y < want then y = math.min(want, y + SlideSpeed * delta) else y = math.max(want, y - SlideSpeed * delta) end
        self.slide = y
        self.Top:Set(y)
        if y == want then self:SetNeedsFrameUpdate(false) end
    end
    local Tooltip = import('/lua/ui/game/tooltip.lua')
    Tooltip.AddControlTooltip(g.tab, { text = "Fabricator panel", body = "Hides or shows the panel. Drag the panel with the middle mouse button to move it along the top." })
    g.tab.label:SetText(State.collapsed and 'v' or '^')
    g:Hide()
    panel = g
    State.created = true
end

-- the arrow: slide the panel away or back
function ToggleCollapsed()
    State.collapsed = not State.collapsed
    if panel then
        panel.tab.label:SetText(State.collapsed and 'v' or '^')
        panel:SetNeedsFrameUpdate(true)
    end
    Keep()
end

-- what the panel shows now (for the tests too): hidden without a figure, an army shown, a fabricator or the option on
local function Refresh()
    local c = State.figures
    local show = not Vanilla() and Enabled() and GetFocusArmy() ~= -1 and c ~= nil and ((c.on or 0) + (c.off or 0)) > 0
    if show and not panel then Make() end
    State.shown = show and true or false
    if not panel then return end
    if show then
        State.text = Text(c)
        panel.text:SetText(State.text)
        panel:Show()
    else
        panel:Hide()
    end
end

-- Sync.ReforgedFabs of a beat: every army's figures that this client may see
function Received(all)
    if type(all) ~= 'table' or Vanilla() then return end
    State.received = State.received + 1
    State.armies = {}
    for index, _ in all do table.insert(State.armies, index) end
    table.sort(State.armies)
    local focus = GetFocusArmy()
    State.figures = focus ~= -1 and all[focus] or nil
    Refresh()
end

-- the key action: the panel off and on
function Toggle()
    if Vanilla() then return end
    Prefs.SetOption('reforged_fabricator_panel', Enabled() and 0 or 1)
    Refresh()
end

-- the panel's control, for the tests
function Panel() return panel end

Actions = {
    { name = 'reforged_fabricator_panel', category = 'ui', text = "Show or hide the mass fabricator panel: how many fabricators run, what they draw and what they make" },
}
