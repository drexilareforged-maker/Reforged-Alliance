-- [U3] Revealed start positions (builder bugs1, 2026-12-11; F-ui-125, our own build from the clean-room notes). With a
-- revealed spawn value of the launcher's lobby (Random, Balanced, Balanced mirrored or Balanced with tolerance,
-- "revealed"), the launcher draws the starts before the launch and gives the game ReforgedReveal = 'on'
-- (launcher/ui/api.js). Then, in a Reforged game, every army's name is written over its start in the world view, in the
-- army's colour, for the battle's first minute (game time), so that everyone knows who starts where. Interface only:
-- the start markers of the map's own file (as the game's /lua/ui/maputil.lua reads them) and the army table; nothing of
-- the game is changed or sent. Called by our gamemain.lua hook once the game's interface is up.
local UIUtil = import('/lua/ui/uiutil.lua')
local Group = import('/lua/maui/group.lua').Group
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')

local Seconds = 60   -- shown until this much game time has gone
local layer = nil

-- Every army's start: { name, color, pos = {x, y, z} }, civilians left out
function Starts()
    local info = SessionGetScenarioInfo() or {}
    if type(info.save) ~= 'string' then return {} end
    local data = {}
    doscript('/lua/dataInit.lua', data)
    doscript(info.save, data)
    local chain = data.Scenario and data.Scenario.MasterChain and data.Scenario.MasterChain['_MASTERCHAIN_']
    local markers = chain and chain.Markers or {}
    local out = {}
    for i, a in (GetArmiesTable() or {}).armiesTable or {} do
        local m = a.name and markers[a.name]
        if m and m.position and not a.civilian then
            table.insert(out, { army = i, name = a.nickname or a.name, color = a.color, pos = { m.position[1], m.position[2], m.position[3] } })
        end
    end
    return out
end

-- Whether this game's starts are to be shown: revealed, and a Reforged game
function Wanted()
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    return options.ReforgedReveal == 'on' and options.ReforgedMode ~= 'vanilla'
end

function Shown() return layer ~= nil end
function Labels() return layer and table.getn(layer.labels or {}) or 0 end

function Hide()
    if layer then
        layer:SetNeedsFrameUpdate(false)
        layer:Destroy()
        layer = nil
    end
end

function Show()
    if layer or not Wanted() then return end
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    if not view then return end
    -- (TODO 214) not the player's own: the game itself writes their name under their commander, which stands there
    local starts, own = {}, GetFocusArmy()
    for _, s in Starts() do if s.army ~= own then table.insert(starts, s) end end
    if not starts[1] then return end
    layer = Group(view)
    LayoutHelpers.FillParent(layer, view)
    layer:DisableHitTest()
    local labels = {}
    for i, s in starts do
        local t = UIUtil.CreateText(layer, s.name, 16, UIUtil.bodyFont)
        if type(s.color) == 'string' then t:SetColor(s.color) end
        t:SetDropShadow(true)
        t:DisableHitTest()
        t.Left:Set(0)
        t.Top:Set(0)
        labels[i] = { text = t, pos = s.pos }
    end
    layer.labels = labels
    layer.OnFrame = function(self, delta)
        if GetGameTimeSeconds() > Seconds then return Hide() end
        for _, l in labels do
            local at = view:Project(Vector(l.pos[1], l.pos[2], l.pos[3]))
            l.text.Left:Set(view.Left() + at.x - l.text.Width() / 2)
            l.text.Top:Set(view.Top() + at.y - l.text.Height() - 6)
        end
    end
    layer:SetNeedsFrameUpdate(true)
end
