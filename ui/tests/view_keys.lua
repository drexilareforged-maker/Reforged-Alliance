-- [Q3-ui2] (2026-12-11) Reforged's camera and interface keys (ui.md F-ui-039 and F-ui-041; /moho64ui/reforged/viewkeys.lua):
--   1. the 31 key actions: each under the game's Camera or Interface heading, with its description, Reforged only;
--      on no key in any preset except quick load (Shift-F9 in the Community, Hotbuild and Alternative presets);
--   2. camera spots, by keys a player gives them: spot 1 saved at the base, spot 2 at the front; to 1, to 2, then
--      "back": the base again; "back" again: the front; a turned camera's spot keeps its turn and lean; a spot never
--      saved: nothing;
--   3. the zoom lock: the wheel over the main view zooms; locked it does not (the wheel's step unchanged); unlocked
--      it zooms again;
--   4. the interface switches: strategic icons, icons at every zoom, custom names, group numbers, enemy life bars,
--      each turned over and back; names and bars: life bars, custom names and group numbers off at once, then back
--      as they were; the multifunction panel and the top tabs hidden and shown;
--   5. quick load: with no quick save nothing is loaded; after the game's own Quick Save, the quick save's file is
--      the one loaded (the game's LoadSavedGame stood in for, so the test game goes on).
-- In a Vanilla game (-Options ReforgedMode=vanilla): none of the actions, and the module does nothing.
-- Run by run_test58.ps1 -ThreeArmies -Callbacks. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is
-- "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function near(a, b, tol) return a and b and math.abs(a - b) <= (tol or 1) end

ForkThread(function()
    WaitSeconds(5)
    local VK = import('/moho64ui/reforged/viewkeys.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local run = function(name)
        ConExecute('UI_Lua import("/moho64ui/reforged/viewkeys.lua").Run("' .. name .. '")')
        WaitSeconds(0.2)
    end

    -- 1. the actions
    check("31 actions", table.getn(VK.Actions), 31)
    if vanilla then
        local any = nil
        for _, a in VK.Actions do
            if actions[a.name] then any = a.name end
        end
        check("Vanilla: none of them in Key Bindings", any, nil)
        run('reforged_zoom_lock')
        check("Vanilla: the zoom lock does nothing", VK.ZoomLocked, false)
        run('reforged_camera_save_1')
        check("Vanilla: no camera spot saved", VK.Spots[1], nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local wrong, noText = {}, {}
    for _, a in VK.Actions do
        local k = actions[a.name]
        if not k or k.category ~= a.category or not k.reforgedOnly then table.insert(wrong, a.name) end
        if not descriptions[a.name] then table.insert(noText, a.name) end
    end
    check("each a key action under its heading, Reforged only", table.concat(wrong, ','), '')
    check("each with a description", table.concat(noText, ','), '')
    check("a description: spot 3", descriptions['reforged_camera_go_3'], 'Go to camera spot 3')
    local bound = {}
    for name in HK.Presets do
        local def = HK.Presets[name]
        for _, layer in { 'build', 'unit', 'orders' } do
            for k, a in def[layer] or {} do
                for _, v in VK.Actions do
                    if a == v.name and not (a == 'reforged_quick_load' and k == 'Shift-F9' and (name == 'community' or name == 'hotbuild' or name == 'alternative')) then
                        table.insert(bound, name .. ' ' .. k .. ' ' .. a)
                    end
                end
            end
        end
    end
    check("on no key in any preset but quick load's Shift-F9", table.concat(bound, ','), '')

    -- 2. camera spots, by keys
    local before = HK.Preset()
    HK.SetPreset('original')
    WaitSeconds(0.3)
    local function freeKey(action, taken)
        for _, k in { 'Ctrl-Alt-J', 'Ctrl-Alt-K', 'Ctrl-Alt-U', 'Ctrl-Alt-Y', 'Ctrl-Alt-H' } do
            if k ~= taken and not HK.Conflicts(action, k)[1] then return k end
        end
    end
    local function press(key)
        local mods = {}
        for m in string.gfind(key, '(%a+)%-') do table.insert(mods, m) end
        local _, _, letter = string.find(key, '%-(%a)$')
        moho64ui_Key(string.lower(letter), table.concat(mods, ' '))
        WaitSeconds(0.4)
    end
    local cam = GetCamera('WorldCamera')
    local function focus()
        local s = cam:SaveSettings()
        return s.Focus[1], s.Focus[3], s
    end
    local cdr = GetArmyAvatars()[1]
    local home = cdr and cdr:GetPosition() or { 100, 0, 100 }
    local front = { home[1] + 60, home[2], home[3] + 40 }
    cam:MoveTo(home, nil, 60, 0)
    WaitSeconds(0.5)
    local saveKey = freeKey('reforged_camera_save_1')
    check("Save camera spot 1 put on a free key", saveKey ~= nil and HK.Bind('reforged_camera_save_1', saveKey), true)
    local goKey = freeKey('reforged_camera_go_1', saveKey)
    check("Go to camera spot 1 put on another", goKey ~= nil and goKey ~= saveKey and HK.Bind('reforged_camera_go_1', goKey), true)
    local bx, bz = focus()
    if saveKey then press(saveKey) end
    check("the save key: spot 1 saved", VK.Spots[1] ~= nil, true)
    cam:MoveTo(front, nil, 60, 0)
    WaitSeconds(0.5)
    local fx, fz = focus()
    LOG("TEST note: base " .. bx .. "," .. bz .. "; front " .. fx .. "," .. fz)
    check("the camera moved to the front", near(fx, bx, 20), false)
    run('reforged_camera_save_2')
    if goKey then press(goKey) end
    local x, z = focus()
    check("the go key: spot 1, the base", near(x, bx) and near(z, bz), true)
    run('reforged_camera_go_2')
    x, z = focus()
    check("to spot 2: the front", near(x, fx) and near(z, fz), true)
    run('reforged_camera_back')
    x, z = focus()
    check("back: the base", near(x, bx) and near(z, bz), true)
    run('reforged_camera_back')
    x, z = focus()
    check("back again: the front", near(x, fx) and near(z, fz), true)
    -- (a turned camera)
    cam:MoveTo(home, { 1.0, 0.9, 0 }, 50, 0)
    WaitSeconds(0.5)
    run('reforged_camera_save_3')
    cam:MoveTo(front, { math.pi, 1.2, 0 }, 60, 0)
    cam:RevertRotation()
    WaitSeconds(1.5)
    run('reforged_camera_go_3')
    WaitSeconds(0.3)
    local _, _, s = focus()
    LOG("TEST note: spot 3 shown at heading " .. tostring(s.Heading) .. ", pitch " .. tostring(s.Pitch) .. ", zoom " .. tostring(s.Zoom))
    check("a turned spot: its turn and lean kept", near(s.Heading, 1.0, 0.02) and near(s.Pitch, 0.9, 0.02), true)
    local wasBefore = VK.Before
    x, z = focus()
    run('reforged_camera_go_7')
    local x2, z2 = focus()
    check("a spot never saved: nothing", near(x, x2, 0.01) and near(z, z2, 0.01) and VK.Before == wasBefore, true)
    for _, a in { 'reforged_camera_save_1', 'reforged_camera_go_1' } do HK.Unbind(a) end
    cam:RevertRotation()
    WaitSeconds(1)

    -- 3. the zoom lock
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local wx = math.floor((view.Left() + view.Right()) / 2)
    local wy = math.floor((view.Top() + view.Bottom()) / 2)
    local step = VK.ConVar('cam_ZoomAmount')
    cam:MoveTo(home, nil, 80, 0)
    WaitSeconds(0.5)
    local z0 = cam:GetTargetZoom()
    moho64ui_MouseWheel(wx, wy, 2)
    WaitSeconds(0.3)
    local z1 = cam:GetTargetZoom()
    LOG("TEST note: the wheel at " .. wx .. "," .. wy .. ": " .. z0 .. " -> " .. z1)
    check("unlocked: the wheel zooms", near(z0, z1, 0.5), false)
    run('reforged_zoom_lock')
    check("locked", VK.ZoomLocked, true)
    moho64ui_MouseWheel(wx, wy, -2)
    WaitSeconds(0.3)
    check("locked: the wheel does not zoom", near(cam:GetTargetZoom(), z1, 0.01), true)
    check("locked: the wheel's step unchanged", VK.ConVar('cam_ZoomAmount'), step)
    run('reforged_zoom_lock')
    check("unlocked", VK.ZoomLocked, false)
    moho64ui_MouseWheel(wx, wy, -2)
    WaitSeconds(0.3)
    check("unlocked again: the wheel zooms", near(cam:GetTargetZoom(), z1, 0.5), false)
    check("unlocked: the wheel's step as the options say", VK.ConVar('cam_ZoomAmount'), step)

    -- 4. the interface switches
    for _, t in {
        { 'reforged_toggle_strategic_icons', 'ui_NisRenderIcons' },
        { 'reforged_toggle_icons_every_zoom', 'ui_AlwaysRenderStrategicIcons' },
        { 'reforged_toggle_custom_names', 'ui_RenderCustomNames' },
        { 'reforged_toggle_group_numbers', 'ui_RenderSelectionSetNames' },
        { 'reforged_toggle_enemy_bars', 'ui_ForceLifbarsOnEnemy' },
    } do
        local was = VK.ConVar(t[2])
        run(t[1])
        local now = VK.ConVar(t[2])
        run(t[1])
        check(t[1] .. ": " .. t[2] .. " turned over and back", tostring(was) .. " " .. tostring(now) .. " " .. tostring(VK.ConVar(t[2])),
            tostring(was) .. " " .. tostring(not was) .. " " .. tostring(was))
    end
    local function trio() return tostring(VK.ConVar('ui_RenderUnitBars')) .. " " .. tostring(VK.ConVar('ui_RenderCustomNames')) .. " " .. tostring(VK.ConVar('ui_RenderSelectionSetNames')) end
    local was = trio()
    run('reforged_toggle_names_and_bars')
    check("names and bars: all off", trio(), "false false false")
    run('reforged_toggle_names_and_bars')
    check("names and bars: back as they were", trio(), was)
    local MF = import('/lua/ui/game/multifunction.lua')
    local TB = import('/lua/ui/game/tabs.lua')
    local mfWas, tbWas = MF.controls.bg:IsHidden(), TB.controls.parent:IsHidden()
    run('reforged_toggle_info_panel')
    run('reforged_toggle_menu_tabs')
    WaitSeconds(2)
    local mfNow, tbNow = MF.controls.bg:IsHidden(), TB.controls.parent:IsHidden()
    run('reforged_toggle_info_panel')
    run('reforged_toggle_menu_tabs')
    WaitSeconds(2)
    check("the multifunction panel hidden and shown", tostring(mfWas) .. " " .. tostring(mfNow) .. " " .. tostring(MF.controls.bg:IsHidden()), "false true false")
    check("the top tabs hidden and shown", tostring(tbWas) .. " " .. tostring(tbNow) .. " " .. tostring(TB.controls.parent:IsHidden()), "false true false")

    -- 5. quick load
    local realLoad = _G.LoadSavedGame
    local loaded = nil
    _G.LoadSavedGame = function(file) loaded = file; return true end
    local path, profile, saveType = VK.QuickSavePath()
    local name = LOC("<LOC QuickSave>QuickSave")
    if GetSpecialFileInfo(profile, name, saveType) then
        LOG("TEST note: a quick save from before in this profile: the no-save check left out")
    else
        run('reforged_quick_load')
        check("no quick save: nothing loaded", loaded, nil)
    end
    import('/lua/ui/game/gamemain.lua').QuickSave(name)
    local waited = 0
    while not GetSpecialFileInfo(profile, name, saveType) and waited < 30 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the game's Quick Save wrote its file", GetSpecialFileInfo(profile, name, saveType) and true or false, true)
    run('reforged_quick_load')
    check("quick load: the quick save loaded", loaded, path)
    _G.LoadSavedGame = realLoad

    HK.Reset()
    HK.SetPreset(before)
    LOG("TEST done: " .. failed .. " failed")
end)
