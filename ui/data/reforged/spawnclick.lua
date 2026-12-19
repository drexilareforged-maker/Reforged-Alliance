-- [ui5] Debug Spawn: place by a click on the map (ours, 2026-12-19; players' report PR-143 "the cheat spawn tab has no option to
-- choose where the unit appears"). The original's window (Alt-F2, /lua/ui/dialogs/createunit.lua) makes the units at the point of
-- the screen where the window was opened, under the window itself. In a Reforged game the window has a box, "Place by a click on the
-- map" (on at first, kept in the profile as reforged_spawn_by_click): with it the Create button (and a double click on a unit) does not
-- make the units at once; the window closes, the first picked unit's ghost follows the cursor in the build mode with nothing
-- selected (the engine sends a building order with no units, as the original's build dragger does), and a click on the map makes
-- everything picked, as many as the Count says, for the army the window shows, at that place. Shift keeps the mode: each click
-- makes them again. Esc or a click on a button ends it. Without the box, or in a Vanilla game, the window is the original's.
-- Interface only: the units are made by the console's CreateUnit, as the window does it (the simulation makes them only with cheats
-- on); with cheats off the window's own way is kept (no mode is started).
Pending = false   -- (also for the tests) the list of { id, army } the next click makes
Made = 0          -- (for the tests) how many CreateUnit the clicks sent
Mode = false      -- whether the placing mode is on

function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

function ByClick()
    local v = import('/lua/user/prefs.lua').GetFromCurrentProfile('reforged_spawn_by_click')
    return v == nil or (v ~= 0 and v ~= false)
end

function SetByClick(on)
    local Prefs = import('/lua/user/prefs.lua')
    Prefs.SetToCurrentProfile('reforged_spawn_by_click', on and 1 or 0)
    if rawget(_G, 'SavePreferences') then SavePreferences() end
end

local function CheatsOn()
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = info and info.Options
    return o ~= nil and (o.CheatsEnabled == 'true' or o.CheatsEnabled == true)
end

-- the window's CreateUnit command, as the dialog sends it: the placing mode takes it instead when it can. True when taken.
function Intercept(cmd)
    if type(cmd) ~= 'string' or not Reforged() or not ByClick() or not CheatsOn() then return false end
    local _, _, id, army = string.find(cmd, '^CreateUnit (%S+) (%-?%d+)')
    if not id or not army then return false end
    local fresh = not Pending
    Pending = Pending or {}
    table.insert(Pending, { id = id, army = tonumber(army) })
    if fresh then
        -- (after the window's loop has sent them all: one start for the lot)
        ForkThread(function()
            WaitSeconds(0.1)
            Begin()
        end)
    end
    return true
end

function Begin()
    if not Pending or not Pending[1] then Pending = false return end
    local CM = import('/lua/ui/game/commandmode.lua')
    SelectUnits(nil)
    CM.StartCommandMode('build', { name = Pending[1].id })
    Mode = true   -- (after the start: a mode that was on is ended by it, and that must not forget the list)
    local n = table.getn(Pending)
    pcall(function()
        import('/moho64ui/reforged/hud.lua').Notice("Click on the map to place " .. tostring(n) .. " unit" .. (n == 1 and "" or "s") ..
            " (Shift: more than once, Esc: cancel).", 'ff8fe388', 8)
    end)
end

-- a building order was issued (commandmode.lua's OnCommandIssued): with no unit in it while the mode is ours, it is the click
function OnCommand(command)
    if not Mode or not Pending then return end
    if type(command) ~= 'table' or command.CommandType ~= 'BuildMobile' then return end
    if command.Units and command.Units[1] then return end
    for _, p in Pending do
        ConExecute('CreateUnit ' .. p.id .. ' ' .. tostring(p.army))
        Made = Made + 1
    end
end

-- the mode ended (a click without Shift, Esc, another order)
function End()
    Mode = false
    Pending = false
end
