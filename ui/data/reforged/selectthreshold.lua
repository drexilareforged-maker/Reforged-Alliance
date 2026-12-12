-- [selectthreshold] How far from a unit a click still selects it (ours, 2026-12-11; a player's report on ui-56: "Units
-- often fail to be selected"). The engine picks the unit whose box shows within ui_SelectTolerance pixels of the mouse
-- (ui/maui/worldview.cpp SrcPointedAt; 10, the engine's own). Three rows of the Options' Interface tab set it in a
-- Reforged game: one for play, one while the reclaim order is chosen, one for replays (20 at first: a replay's units
-- are often watched from far up). With it ui_ClickSlipPixels, twice that: a click whose mouse moved a little while the
-- button was down (a small box that selects nothing) is still the click where the button went down (worldview.cpp
-- DragRelease). A Vanilla game keeps the engine's own: 10, and no slip (the original's box). Applied at each game's
-- start (our gamemain.lua hook), when a command mode starts or ends (commandmode.lua's behaviours) and when a row
-- changes.

Defaults = { play = 10, reclaim = 10, replay = 20 }
Keys = { play = 'reforged_select_threshold', reclaim = 'reforged_select_threshold_reclaim', replay = 'reforged_select_threshold_replay' }
local EngineOwn = 10

local applied = nil
local reclaiming = false
local hooked = false

local function Vanilla()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and vanilla
end

local function InReplay()
    local ok, replay = pcall(function() return SessionIsReplay() end)
    return ok and replay and true or false
end

-- Which row counts now: 'replay', 'reclaim' or 'play'.
function Which()
    if InReplay() then return 'replay' end
    if reclaiming then return 'reclaim' end
    return 'play'
end

-- The pixels wanted now, and the slip allowed. `key`, `value`: a row's new value, not saved yet (the Options' set runs
-- before the save).
function Wanted(key, value)
    if Vanilla() then return EngineOwn, 0 end
    local which = Which()
    local v
    if key == Keys[which] then v = value else v = import('/lua/user/prefs.lua').GetOption(Keys[which]) end
    if type(v) ~= 'number' then v = Defaults[which] end
    v = math.max(0, math.min(80, v))
    return v, 2 * v
end

-- Whether a click is to pick no unit at all now (ui.md F-ui-029, F-ui-042; a Reforged game only): while hard move is on,
-- and while a missile launch is being aimed with the option "Launch commands ignore units" on Always. The engine takes a
-- tolerance below 0 as "no unit is near enough" (the cursor and the clicks then see the ground alone).
local OffValue = -1000
local launching = false
function Ignoring()
    if Vanilla() or InReplay() then return false end
    local on = false
    pcall(function() on = import('/moho64ui/reforged/unitkeys.lua').IsHardMove() end)
    if on then return true end
    if launching then
        local ok, o = pcall(function() return import('/moho64ui/reforged/launch.lua').Option() end)
        if ok and o == 'always' then return true end
    end
    return false
end

function Apply(key, value)
    local v, slip = Wanted(key, value)
    if Ignoring() then v = OffValue end
    if v ~= applied then
        applied = v
        ConExecute('ui_SelectTolerance ' .. tostring(v))
        ConExecute('ui_ClickSlipPixels ' .. tostring(slip))
    end
    return v, slip
end

-- At a game's start: the command mode's behaviours (once a session) and the value for this game.
function Start()
    applied = nil
    reclaiming = false
    launching = false
    if not hooked then
        hooked = true
        local CM = import('/lua/ui/game/commandmode.lua')
        CM.AddStartBehavior(function(mode, data)
            reclaiming = mode == 'order' and type(data) == 'table' and data.name == 'RULEUCC_Reclaim'
            launching = mode == 'order' and type(data) == 'table' and (data.name == 'RULEUCC_Tactical' or data.name == 'RULEUCC_Nuke')
            Apply()
        end)
        CM.AddEndBehavior(function(mode, data)
            reclaiming = false
            launching = false
            Apply()
        end)
    end
    return Apply()
end
