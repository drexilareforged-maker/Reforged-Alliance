-- [coop] (ours, 2026-12-27) A campaign mission with partners: what the interface does differently (the armies and their rules:
-- coop_sim.lua; the setup: coop_setup.lua). The mission asks its player for the faction; a partner chose theirs in the lobby, so
-- their game says who is choosing instead of asking too. The end screen offers no Restart: a game of several players starts from its lobby.

waiting = false  -- (the line shown to a partner)
local on = nil

function On()
    if on == nil then
        local ok, info = pcall(SessionGetScenarioInfo)
        if not ok or not info then return false end
        on = info.Options and info.Options.ReforgedCoop == 'on' or false
    end
    return on
end

-- (the campaign's player: army 1 of every mission; a replay asks nobody)
function IsLeader()
    return GetFocusArmy() == 1 and not SessionIsReplay()
end

local function LeaderName()
    local armies = GetArmiesTable().armiesTable
    return armies and armies[1] and armies[1].nickname or ''
end

local function Tell()
    if waiting then return end
    local UIUtil = import('/lua/ui/uiutil.lua')
    local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
    local text = UIUtil.CreateText(GetFrame(0), LOCF('<LOC reforged_coop_0001>%s is choosing the faction', LeaderName()), 20, UIUtil.titleFont)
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
