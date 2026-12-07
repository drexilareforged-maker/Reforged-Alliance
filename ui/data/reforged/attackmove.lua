-- Reforged's attack-move button and key (ours, 2026-12-01; the user: "write up some scripts to replace the FAF scripts
-- that were removed so we can get those functions back. Just make sure it's your own scripts"). The interface's half;
-- the simulation's is our hook of /lua/SimCallbacks.lua (ReforgedAttackMove: the units go to the place and fight
-- whatever they meet on the way).
--
-- Start() puts the game in an order mode of the game's own kind for abilities (RULEUCC_Script, which has the attack
-- cursor): a left click on the ground then goes to the game's /lua/user/userscriptcommand.lua, which hands it on to
-- VerifyScriptCommand here, because the mode names this file as its UserVerifyScript. Here the click becomes our sim
-- callback, with the selection; the game's own script order is not sent (UserValidated stays false). Without Shift the
-- mode ends after the click; with Shift held it stays for more clicks (each queued after the last) and ends when Shift
-- is let go, as the game's other orders do. Start() again while the mode is on ends it. Alt and a right click on the
-- ground is an attack-move too: the engine's own (ui/maui/worldview.cpp), with a formation.
local CM = import('/lua/ui/game/commandmode.lua')

TaskName = 'ReforgedAttackMove'

-- whether a command mode (its name and data, as the game's commandmode.lua has them) is ours
function IsOurs(mode, data)
    return mode == 'order' and type(data) == 'table' and data.TaskName == TaskName
end

function IsActive()
    local m = CM.GetCommandMode()
    return IsOurs(m[1], m[2])
end

local watching = false
local function EndWhenShiftLetGo()
    if watching then return end
    watching = true
    ForkThread(function()
        while IsActive() and IsKeyDown('SHIFT') do
            WaitSeconds(0.05)
        end
        watching = false
        if IsActive() then CM.EndCommandMode(true) end
    end)
end

function Start()
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return end  -- (a Vanilla game: mode.lua)
    if IsActive() then
        CM.EndCommandMode(true)
        return
    end
    local units = GetSelectedUnits()
    if not units or not units[1] then return end
    CM.StartCommandMode('order', {
        name = 'RULEUCC_Script',
        AbilityName = TaskName,
        TaskName = TaskName,
        UserVerifyScript = '/moho64ui/reforged/attackmove.lua',
    })
end

-- The game's VerifyScriptCommand calls this with the click (data: CommandType, Clear, Units, Target) and its own answer,
-- which this fills in.
function VerifyScriptCommand(data, result)
    result.UserValidated = false
    local at = type(data) == 'table' and type(data.Target) == 'table' and data.Target.Position
    if type(at) ~= 'table' or type(at[1]) ~= 'number' or type(at[3]) ~= 'number' then return end
    local clear = data.Clear and true or false
    SimCallback({ Func = 'ReforgedAttackMove', Args = { Location = { at[1], at[2] or 0, at[3] }, Clear = clear } }, true)
    -- (the game's own mark where an order lands: its attack mark, as the game has none of its own for an attack-move)
    pcall(CM.AddCommandFeedbackByType, { at[1], at[2] or 0, at[3] }, 'Attack')
    if clear then
        CM.EndCommandMode(true)
    else
        EndWhenShiftLetGo()
    end
end
