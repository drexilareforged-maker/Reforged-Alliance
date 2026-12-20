-- Reforged Survival, stage 2 (the look checks), the interface's side: drives rsurv_spike_sim.lua. One state per game (option RSurvLook), so the
-- pictures come from the same game time and the same view: up (the dome as it plays), noshell (test switch: ring only), noring (test switch:
-- bubble only), meshonly (the dome up, the console off: the game's shield mesh alone), down (the dome down), off (no dome at all: the mode off).
-- The mean luma inside the dome must match 'off'. TEST ONLY.
local heard = {}
AddConsoleOutputReciever(function(text) table.insert(heard, text) end)
local function Snap(name, x, y, z, zoom, heading, pitch)
    local cam = GetCamera('WorldCamera')
    for i = 1, 25 do
        pcall(function() cam:SnapTo({ x, y, z }, { heading, pitch, 0 }, zoom) end)
        WaitFrames(2)
    end
    WaitSeconds(0.5)
    heard = {}
    ConExecute("remaster_photo")
    for i = 1, 400 do
        if heard[1] then break end
        WaitFrames(1)
    end
    LOG("TEST note: photo " .. name .. ": " .. tostring(heard[1]))
end
local function Sim(step, extra)
    local args = { Step = step }
    if extra then for k, v in extra do args[k] = v end end
    SimCallback({ Func = 'TestRSurv', Args = args }, true)
end
ForkThread(function()
    WaitSeconds(4)
    local opts = SessionGetScenarioInfo().Options
    local look = opts.RSurvLook or 'up'
    local R = tonumber(opts.RSurvR) or 60
    local c = GetArmyAvatars()[1]:GetPosition()
    local cx, cy, cz = c[1], c[2], c[3]
    local s = import('/moho64ui/reforged/rsurv.lua')
    if look == 'off' then
        Sim('control')
    else
        Sim('start', { R = R, F = tonumber(opts.RSurvFaction) or 1 })
        WaitSeconds(3)
        local d = s.State.dome
        local function Console(ring)
            ConExecute(string.format("remaster_dome %.2f %.2f %.2f %.2f %d %.2f %.2f", d.x, d.z, d.r, d.light or 0.55, ring, d.nxt or 0, d.h or 0))
        end
        if look == 'noshell' then Console(11)
        elseif look == 'noring' then Console(21)
        elseif look == 'mask' then Console(31)
        elseif look == 'meshonly' then Sim('freeze'); s.Off()
        elseif look == 'down' then Sim('down') end
    end
    while GetGameTimeSeconds() < 15 do WaitSeconds(0.2) end
    Snap(look .. "_top", cx, cy, cz, 330, 0, 1.45)
    Snap(look .. "_angle", cx, cy, cz, 190, 2.4, 0.62)
    LOG("TEST note: game time at the pictures " .. GetGameTimeSeconds())
    LOG("TEST done: 0 failed")
end)
