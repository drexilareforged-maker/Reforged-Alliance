-- (TODO 214, point 7) Stop on a nuke silo with helpers: judged. Reforged: the missile stands still, nobody works on it, a damaged silo is repaired, the pause ended = work again;
-- a commander's own missile survives a Stop. Vanilla: a Stop drops the missile and auto mode (as the original).
ForkThread(function()
    local OK = import('/moho64ui/reforged/orderkeys.lua')
    local van = import('/moho64ui/reforged/mode.lua').Vanilla()
    WaitSeconds(3)
    local function Sim(what) SimCallback({ Func = "Silo2", Args = { What = what, Vanilla = van and true or false } }) end
    local function Pick(cat) UISelectionByCategory(cat, false, false, false, false) WaitSeconds(0.3) return GetSelectedUnits() or {} end
    LOG("TEST note: vanilla " .. tostring(van))
    Sim('make') WaitSeconds(14) Sim('working') WaitSeconds(1)
    local s = Pick("NUKE STRUCTURE") LOG("TEST note: silos selected " .. table.getn(s))
    OK.Stop() WaitSeconds(1.5) Sim('stopped') WaitSeconds(6) Sim('still') WaitSeconds(1)
    if not van then
        Sim('hurt') WaitSeconds(5) Sim('repaired') WaitSeconds(8) Sim('still2') WaitSeconds(1)
        SetPaused(Pick("NUKE STRUCTURE"), false) WaitSeconds(5) Sim('again') WaitSeconds(1)
    end
    local c = Pick("COMMAND") LOG("TEST note: commanders selected " .. table.getn(c))
    Sim('acubefore') WaitSeconds(0.5) OK.Stop() WaitSeconds(1.5) Sim('acuafter') WaitSeconds(1)
    Sim('done')
end)
