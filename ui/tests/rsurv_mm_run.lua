-- Reforged Survival, stage 2: the minimap in a real window (moho64ui_CaptureForTests), one state per game (option RSurvLook: off = no dome,
-- up, down), the minimap opened the original's way. TEST ONLY.
local function Sim(step, extra)
    local args = { Step = step }
    if extra then for k, v in extra do args[k] = v end end
    SimCallback({ Func = 'TestRSurv', Args = args }, true)
end
ForkThread(function()
    WaitSeconds(4)
    local opts = SessionGetScenarioInfo().Options
    local look = opts.RSurvLook or 'up'
    local c = GetArmyAvatars()[1]:GetPosition()
    local gamemain = import("/lua/ui/game/gamemain.lua")
    local minimap = import("/lua/ui/game/minimap.lua")
    local waited = 0
    while (gamemain.gameUIHidden or not minimap.controls.displayGroup) and waited < 60 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    WaitSeconds(1)
    if not import('/lua/user/prefs.lua').GetFromCurrentProfile('stratview') then minimap.ToggleMinimap() end
    if look == 'off' then Sim('control')
    else
        Sim('start', { R = tonumber(opts.RSurvR) or 60, F = 1 })
        WaitSeconds(3)
        if look == 'down' then Sim('down') end
    end
    while GetGameTimeSeconds() < 15 do WaitSeconds(0.2) end
    local cam = GetCamera('WorldCamera')
    for i = 1, 20 do
        pcall(function() cam:SnapTo({ c[1], c[2], c[3] }, { 2.4, 0.7, 0 }, 200) end)
        WaitFrames(2)
    end
    WaitSeconds(1)
    LOG("TEST note: window picture " .. look .. ": " .. tostring(moho64ui_CaptureForTests(opts.RSurvCap .. '/mm_' .. look .. '.png')))
    WaitSeconds(1)
    LOG("TEST done: 0 failed")
end)
