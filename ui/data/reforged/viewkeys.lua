-- [Q3-ui2] (2026-12-11) Reforged's camera and interface keys (ui.md F-ui-039 and F-ui-041; keys.md 8 and 10). Our own,
-- from the clean-room notes and the original game's scripts only. The key actions are made from `Actions` below by
-- our keyactions.lua hook, under the game's own "Camera" and "Interface" headings, Reforged games only
-- (`reforgedOnly`); none is on a key at first except where a preset puts one (hotkeys.lua: Shift-F9 quick load in the
-- Community, Hotbuild and Alternative presets).
--   Camera (F-ui-039): ten camera spots, each saved and gone to by a key of its own (where the main camera looks, how
--     far out it is and its turn; the game's sounds of its own camera spots); "back" to where the camera was before
--     the last jump to a spot (pressed again: to that spot again); the mouse wheel's zoom locked and unlocked (while it
--     is locked the wheel over the main views is taken; its step, the option "Zoom Wheel Sensitivity", is never
--     changed, so unlocked the wheel zooms as the options say). A spot not saved yet: nothing. The game's own camera
--     spot cycle stays as it is.
--   Interface (F-ui-041): strategic icons on or off; icons at every zoom; names and bars, all of them at once (life
--     bars, custom unit names, control-group numbers), and back as they were; custom unit names; control-group
--     numbers over units; enemy life bars always shown; the multifunction panel and the top tabs, hidden or shown as
--     their arrows do; quick load: this profile's quick save (the game's own Quick Save key) loaded, in a
--     single-player game only.
-- The interface's switches are the engine's console variables (ui_NisRenderIcons, ui_AlwaysRenderStrategicIcons,
-- UI_RenderUnitBars, ui_RenderCustomNames, ui_RenderSelectionSetNames, ui_ForceLifbarsOnEnemy), read through the
-- engine's moho64ui_ConsoleNames and set with a value, so the console says nothing.

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and v
end

local function Say(text)
    LOG("Reforged view keys: " .. text)
    pcall(function()
        import('/lua/ui/game/textdisplay.lua').PrintToScreen({ text = text, size = 16, color = 'ffffd200', duration = 2,
                                                               location = 'center' })
    end)
end

local function Cue(cue)
    pcall(function() PlaySound(Sound({ Bank = 'Interface', Cue = cue })) end)
end

-- A console variable's value now (true or false for a switch), or nil when the engine cannot say
function ConVar(name)
    local names = rawget(_G, 'moho64ui_ConsoleNames')
    if not names then return nil end
    local want = string.lower(name)
    for _, v in names() do
        if string.lower(v.name) == want then return v.value end
    end
    return nil
end

-- A switch set to `on`; a switch whose value the engine cannot say is turned over (the original's console does that
-- when no value is given)
local function SetSwitch(name, on)
    ConExecute(name .. (on and ' true' or ' false'))
end
local function Flip(name)
    local now = ConVar(name)
    if now == nil then
        ConExecute(name)
    else
        SetSwitch(name, not now)
    end
end

-- Camera spots ----------------------------------------------------------------------------------------------------

Spots = {}         -- [0 .. 9]: the main camera's SaveSettings() when the spot was saved
Before = false     -- where the camera was before the last jump to a spot (Back goes there)
ZoomLocked = false

local function MainCamera() return GetCamera('WorldCamera') end

-- A saved place shown again, at once. Looking north, as the game's own spots are shown (RestoreSettings: the lean
-- then follows the zoom as ever); turned, with its turn and lean kept (MoveTo).
local function Show(s)
    local cam = MainCamera()
    if not cam or not s then return end
    local heading = s.Heading or math.pi
    if math.abs(math.abs(heading) - math.pi) < 0.01 then
        cam:RestoreSettings(s)
    else
        cam:MoveTo(s.Focus, { heading, s.Pitch, 0 }, s.Zoom, 0)
    end
end

function SaveSpot(n)
    local cam = MainCamera()
    if not cam then return end
    Spots[n] = cam:SaveSettings()
    Cue('UI_Camera_Save_Position')
end

function GoToSpot(n)
    local cam = MainCamera()
    if not cam or not Spots[n] then return end
    Before = cam:SaveSettings()
    Show(Spots[n])
    Cue('UI_Camera_Recall_Position')
end

function Back()
    local cam = MainCamera()
    if not cam or not Before then return end
    local here = cam:SaveSettings()
    Show(Before)
    Before = here
    Cue('UI_Camera_Recall_Position')
end

function ToggleZoomLock()
    ZoomLocked = not ZoomLocked
    Say(ZoomLocked and "Zoom locked" or "Zoom unlocked")
end

-- Whether a wheel turn over this world view is to be taken (our worldview.lua hook asks): the main views' while the
-- zoom is locked, never the minimap's
function TakesWheel(view)
    if not ZoomLocked or Vanilla() then return false end
    local name = view and view._cameraName
    return name == 'WorldCamera' or name == 'WorldCamera2'
end

-- Interface -------------------------------------------------------------------------------------------------------

NamesHidden = false   -- names and bars put away: the custom names' and group numbers' switches as they were

function ToggleNamesAndBars()
    if NamesHidden then
        ConExecute('UI_RenderUnitBars true')   -- (the player's own choice of life bars back)
        SetSwitch('ui_RenderCustomNames', NamesHidden.names)
        SetSwitch('ui_RenderSelectionSetNames', NamesHidden.sets)
        NamesHidden = false
    else
        NamesHidden = { names = ConVar('ui_RenderCustomNames') ~= false, sets = ConVar('ui_RenderSelectionSetNames') ~= false }
        ConExecute('UI_RenderUnitBars false')  -- (put away, as a cinematic does; the player's choice is kept)
        SetSwitch('ui_RenderCustomNames', false)
        SetSwitch('ui_RenderSelectionSetNames', false)
    end
end

-- this profile's quick save, where the game's own Quick Save writes it
function QuickSavePath()
    local saveType = 'SaveGame'  -- ([campload] TODO 65: a campaign mission's too, every save is written as this kind)
    local profile = import('/lua/user/prefs.lua').GetCurrentProfile()
    return GetSpecialFilePath(profile.Name, LOC("<LOC QuickSave>QuickSave"), saveType), profile.Name, saveType
end

function QuickLoad()
    if SessionIsMultiplayer() or SessionIsReplay() then return end
    local ok, nis = pcall(function() return import('/lua/ui/game/gamemain.lua').IsNISMode() end)
    if ok and nis then return end
    local path, profile, saveType = QuickSavePath()
    if not GetSpecialFileInfo(profile, LOC("<LOC QuickSave>QuickSave"), saveType) then
        Say("No quick save yet")
        return
    end
    -- ([oldsave] a quick save of an older version with other rules: asked first)
    import('/moho64ui/reforged/oldsave.lua').Ask(path, GetFrame(0), function()
        SetFrontEndData('NextOpBriefing', nil)
        local worked, err, detail = LoadSavedGame(path)
        if not worked then
            local UIUtil = import('/lua/ui/uiutil.lua')
            UIUtil.ShowInfoDialog(GetFrame(0), "Quick load failed: " .. tostring(detail or err), "<LOC _Ok>")
        end
    end)
end

-- the key actions: name, heading ('camera' or 'ui'), what Key Bindings says, what it does
Actions = {}
local function Call(name, category, text, f) table.insert(Actions, { name = name, category = category, text = text, run = f }) end

for i = 0, 9 do
    local n = i
    Call('reforged_camera_save_' .. n, 'camera', 'Save camera spot ' .. n .. ' (where the camera looks, its zoom and turn)',
        function() SaveSpot(n) end)
end
for i = 0, 9 do
    local n = i
    Call('reforged_camera_go_' .. n, 'camera', 'Go to camera spot ' .. n, function() GoToSpot(n) end)
end
Call('reforged_camera_back', 'camera', 'Back to the camera before the last jump to a spot (again: to the spot)', Back)
Call('reforged_zoom_lock', 'camera', 'Lock or unlock the mouse wheel zoom', ToggleZoomLock)
Call('reforged_toggle_strategic_icons', 'ui', 'Strategic icons on / off', function() Flip('ui_NisRenderIcons') end)
Call('reforged_toggle_icons_every_zoom', 'ui', 'Strategic icons at every zoom on / off', function() Flip('ui_AlwaysRenderStrategicIcons') end)
Call('reforged_toggle_names_and_bars', 'ui', 'Names and bars on / off (life bars, custom names, group numbers)', ToggleNamesAndBars)
Call('reforged_toggle_custom_names', 'ui', 'Custom unit names on / off', function() Flip('ui_RenderCustomNames') end)
Call('reforged_toggle_group_numbers', 'ui', 'Control group numbers over units on / off', function() Flip('ui_RenderSelectionSetNames') end)
Call('reforged_toggle_enemy_bars', 'ui', 'Enemy life bars always shown on / off', function() Flip('ui_ForceLifbarsOnEnemy') end)
Call('reforged_toggle_info_panel', 'ui', 'Multifunction panel (minimap and overlay buttons) shown / hidden',
    function() import('/lua/ui/game/multifunction.lua').ToggleMFDPanel() end)
Call('reforged_toggle_menu_tabs', 'ui', 'Top menu tabs shown / hidden', function() import('/lua/ui/game/tabs.lua').ToggleTabDisplay() end)
Call('reforged_quick_load', 'ui', 'Quick load (the quick save of this profile; single player)', QuickLoad)

local byName = {}
for i, a in Actions do
    a.order = i
    byName[a.name] = a
end

-- A key action of ours pressed (our keyactions.lua hook makes each one call this)
function Run(name)
    if Vanilla() then return end
    local a = byName[name]
    if not a then return end
    local ok, why = pcall(a.run)
    if not ok then WARN("Reforged view keys: " .. name .. ": " .. tostring(why)) end
end
