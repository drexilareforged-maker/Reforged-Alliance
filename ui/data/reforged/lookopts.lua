-- Four looks of the symbols over the units (ours, 2026-12-20; the players' reports 14.12 point 2 "the pause icon is too large", 15.12
-- point 5 "unfinished buildings have icons ... units in the factory: confusing", point 20 "drones cover the screen, their bars too",
-- and 14.12/PR-137 "shells hard to see zoomed out"). The renderer does the drawing (ENGINE CHANGE ui8: console variables
-- remaster_pause_icon_size, remaster_unfinished_dim, remaster_drone_display, remaster_shot_marks); this file puts them as the
-- Options (Interface tab, Reforged header) have them in a Reforged game and as the original game has them (all 1 / 0) in a Vanilla
-- game. Called at every game's start (our hook of /lua/ui/game/gamemain.lua) and from each option's `set`.
--   reforged_pause_icon       35 / 50 / 75 / 100 percent of the original's size       (75)
--   reforged_unfinished_icons 100 off / 50 dimmed / 25 faint                          (50)
--   reforged_drone_display    0 normal / 1 faded, bars only when pointed at / 2 hidden unless pointed at  (1)
--   reforged_shot_marks       100 normal / 150 larger / 200 largest                   (150)
--   reforged_deposit_marks    0 original / 1 clear mass and hydrocarbon marks         (1)  [fix-ui2, sheet No. 112 / PR-40; console remaster_deposit_marks]
--   reforged_planned_look     0 original / 1 clear planned buildings                  (1)  [fix-ui2, Discord 14.12 / PR-80; console remaster_planned_look]

--   reforged_reload_bars      0 when pointed at (as the original) / 1 always, own artillery and missile launchers  (0)  [TODO 272; console remaster_reload_bars]
--   reforged_select_sites     0 as the original / 1 a click selects an own unfinished building  (0)  [TODO 114, 274; console remaster_select_sites]

local Prefs = import('/lua/user/prefs.lua')

Defaults = { reforged_pause_icon = 75, reforged_unfinished_icons = 50, reforged_drone_display = 1, reforged_shot_marks = 150,
             reforged_deposit_marks = 1, reforged_planned_look = 1, reforged_extractor_snap = 1,
             reforged_reload_bars = 0, reforged_select_sites = 0 }

local function Value(key)
    local ok, v = pcall(function() return Prefs.GetOption(key) end)
    if not ok or type(v) ~= 'number' then return Defaults[key] end
    return v
end

local function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

--- the console values for a game (the original's in a Vanilla one): pause size 0.25..1, unfinished alpha 0.2..1, drone mode 0..2, shot size 1..3,
--- then (fix-ui2) the mass marker look 0..1 and the planned building look 0..1, ([farsnap]) the extractor's snap 0..2
--- and (TODO 272) the reload bars 0..1, (TODO 274) the building sites 0..1
function Values(reforged)
    if not reforged then return 1, 1, 0, 1, 0, 0, 0, 0, 0 end
    local pause = math.max(25, math.min(100, Value('reforged_pause_icon'))) / 100
    local dim = math.max(20, math.min(100, Value('reforged_unfinished_icons'))) / 100
    local drone = math.max(0, math.min(2, math.floor(Value('reforged_drone_display') + 0.5)))
    local shot = math.max(100, math.min(300, Value('reforged_shot_marks'))) / 100
    local deposit = math.max(0, math.min(1, Value('reforged_deposit_marks')))
    local planned = math.max(0, math.min(1, Value('reforged_planned_look')))
    local snap = math.max(0, math.min(2, math.floor(Value('reforged_extractor_snap') + 0.5)))
    local reload = Value('reforged_reload_bars') >= 1 and 1 or 0
    local sites = Value('reforged_select_sites') >= 1 and 1 or 0
    return pause, dim, drone, shot, deposit, planned, snap, reload, sites
end

function Apply()
    local pause, dim, drone, shot, deposit, planned, snap, reload, sites = Values(Reforged())
    ConExecute("remaster_pause_icon_size " .. tostring(pause))
    ConExecute("remaster_unfinished_dim " .. tostring(dim))
    ConExecute("remaster_drone_display " .. tostring(drone))
    ConExecute("remaster_shot_marks " .. tostring(shot))
    ConExecute("remaster_deposit_marks " .. tostring(deposit))
    ConExecute("remaster_planned_look " .. tostring(planned))
    ConExecute("remaster_extractor_snap " .. tostring(snap))
    ConExecute("remaster_reload_bars " .. tostring(reload))
    ConExecute("remaster_select_sites " .. tostring(sites))
    return pause, dim, drone, shot, deposit, planned, snap, reload, sites
end

function SessionStart()
    local ok, why = pcall(Apply)
    if not ok then WARN('Reforged symbol looks: ' .. tostring(why)) end
end
