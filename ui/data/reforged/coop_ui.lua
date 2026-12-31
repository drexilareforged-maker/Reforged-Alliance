-- [coop] (ours, 2026-12-27) A campaign mission with partners: what the interface does differently (the armies and their rules:
-- coop_sim.lua; the setup: coop_setup.lua). The mission asks its player for the faction; a partner chose theirs in the lobby, so
-- their game says who is choosing instead of asking too. The end screen offers no Restart: a game of several players starts from its lobby.

waiting = false  -- (the line shown to a partner)
local on = nil
local leader = 1   -- (whose PC answers the mission's questions: a command source from 1, as the simulation told, coop_sim.lua)

function On()
    if on == nil then
        local ok, info = pcall(SessionGetScenarioInfo)
        if not ok or not info then return false end
        local how = info.Options and info.Options.ReforgedCoop
        on = how == 'on' or how == 'shared'
    end
    return on
end

-- (the campaign's player first; when they leave, the next: coop_sim.lua. A replay asks nobody)
function IsLeader()
    return not SessionIsReplay() and SessionGetLocalCommandSource() == leader
end

-- (whether this PC asks for everybody: a player alone, or the leader)
function Leads()
    return not On() or IsLeader()
end

function LeaderName()
    return (SessionGetCommandSourceNames() or {})[leader] or ''
end

-- One small line: who leads, and who has left (TODO 265)
local status = false
local here = nil    -- (the command sources in the game, as the simulation told)

local function Status()
    if not here or SessionIsReplay() then return end
    local names = SessionGetCommandSourceNames() or {}
    local there, left = {}, {}
    for _, s in here do there[s] = true end
    for s, name in names do
        if not there[s] then table.insert(left, name) end
    end
    local text = string.format(LOC('%s leads the mission'), LeaderName())
    if left[1] then text = text .. '    ' .. string.format(LOC('Left: %s'), table.concat(left, ', ')) end
    if not status or IsDestroyed(status) then
        local UIUtil = import('/lua/ui/uiutil.lua')
        local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
        local parent = import('/lua/ui/game/borders.lua').GetMapGroup()
        status = UIUtil.CreateText(parent, '', 12, UIUtil.bodyFont)
        status:SetColor('ffb0b0b0')
        status:SetDropShadow(true)
        status:DisableHitTest()
        LayoutHelpers.AtHorizontalCenterIn(status, GetFrame(0))
        LayoutHelpers.AtTopIn(status, GetFrame(0), 68)
        status.Depth:Set(function() return parent.Depth() + 20 end)
    end
    status:SetText(text)
    LOG('Reforged co-op: ' .. text)
end

-- (for the tests)
function StatusText()
    return status and not IsDestroyed(status) and status:GetText() or nil
end

local function Tell()
    if waiting then return end
    local UIUtil = import('/lua/ui/uiutil.lua')
    local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
    local text = UIUtil.CreateText(GetFrame(0), string.format(LOC('%s is choosing the faction'), LeaderName()), 20, UIUtil.titleFont)
    text:SetDropShadow(true)
    text:DisableHitTest()
    LayoutHelpers.AtCenterIn(text, GetFrame(0), -120)
    text.Depth:Set(function() return GetFrame(0).Depth() + 200 end)
    waiting = text
end

local function Done()
    if waiting then
        waiting:Destroy()
        waiting = false
    end
end

-- Called first in OnSync, with this beat's Sync.
function OnSync()
    if not On() then return end
    if Sync.ReforgedCoopPresent then here = Sync.ReforgedCoopPresent end
    if Sync.ReforgedCoopPresent or Sync.ReforgedCoopLeader then
        leader = Sync.ReforgedCoopLeader or leader
        local ok, why = pcall(Status)
        if not ok then WARN('Reforged co-op: ' .. tostring(why)) end
    end
    if Sync.ReforgedCoopLeader then
        -- (the one who was choosing has left: this player chooses now, or is told who does)
        if waiting then
            Done()
            Sync.RequestPlayerFaction = true
        end
    end
    if Sync.RequestPlayerFaction and not IsLeader() then
        Sync.RequestPlayerFaction = nil
        Tell()
    elseif waiting and (Sync.PlayMFDMovie or Sync.NISMode or Sync.OperationComplete or (Sync.CameraRequests and table.getn(Sync.CameraRequests) > 0)) then
        Done()
    end
end

-- The end-of-operation screen is made: without Restart.
function EndScreen(dialog)
    if not On() or not dialog then return end
    dialog:ApplyFunction(function(control)
        local button = control.restartBtn
        if button and not IsDestroyed(button) then
            button:Destroy()
            control.restartBtn = nil
            if control.continueBtn then control.continueBtn.label:SetText(LOC('<LOC _Continue>Continue')) end
        end
    end)
end
