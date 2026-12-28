-- (TODO 214, point 7) a drone station (Kennel) beside a silo: helps it, stops with the pause, repairs it when damaged while paused, helps again after
ForkThread(function()
    local OK = import('/moho64ui/reforged/orderkeys.lua')
    WaitSeconds(3)
    local function Sim(what) SimCallback({ Func = "Silo3", Args = { What = what } }) end
    local function Pick() UISelectionByCategory("NUKE STRUCTURE", false, false, false, false) WaitSeconds(0.3) return GetSelectedUnits() or {} end
    Sim('make') WaitSeconds(16) Sim('working') WaitSeconds(1)
    Pick() OK.Stop() WaitSeconds(2) Sim('stopped') WaitSeconds(6) Sim('still') WaitSeconds(1)
    Sim('hurt') WaitSeconds(10) Sim('repaired') WaitSeconds(1)
    SetPaused(Pick(), false) WaitSeconds(8) Sim('again') WaitSeconds(1) Sim('done')
end)
