-- (TODO 276, a player's picture: a commander capturing under water, its beam a thick flat pale box) the capture, reclaim and build beams of the four
-- factions' commanders, on land and under water, one picture each; /beams276 <the pictures' first name>
local places
local OnSyncBefore = OnSync
function OnSync() if Sync.Beams276 then places = Sync.Beams276 end if OnSyncBefore then OnSyncBefore() end end
import('/lua/UserSync.lua').OnSync = (function(before) return function() if Sync.Beams276 then places = Sync.Beams276 end return before() end end)(import('/lua/UserSync.lua').OnSync)
ForkThread(function()
    WaitSeconds(3)
    ConExecute("SallyShears") ConExecute("UI_RenderUnitBars") ConExecute("UI_RenderIcons")
    local out = (GetCommandLineArg("/beams276", 1) or {})[1]
    SimCallback({ Func = "Beams276", Args = {} })
    WaitSeconds(10)
    for _, p in places or {} do
        GetCamera("WorldCamera"):SnapTo({ p[1], p[2] + 2.5, p[3] }, { 3.1415927, 0.8, 0 }, 11)
        WaitSeconds(0.5)
        moho64ui_CaptureForTests(out .. "-" .. p[4] .. ".png")
        WaitFrames(3)
    end
    LOG("TEST done: " .. (places and 0 or 1) .. " failed, " .. table.getn(places or {}) .. " places") ExitApplication()
end)
