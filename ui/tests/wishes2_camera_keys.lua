-- [wishes2, PR-69] The camera on other keys:
--   1. the key actions: Move Camera Up / Down / Left / Right are in Key Bindings with their texts, under
--      the game's own headings, on no key in the Reforged (Alt) preset; none of them in a Vanilla game;
--   2. the WASD camera preset: offered (a button, the Options' list), W A S D give the four camera actions, the orders those
--      keys had stand on G, X, K, J with their Shift twins, the Shift twins of W A S D are free, the game's other keys and
--      the Reforged (Alt) hotbuild keys are as in Reforged (Alt); the engine's key map holds them; another preset back: W is
--      Zoom Out again;
--   3. the keys held move the camera (a game; the camera's own frame stepped by moho64ui_CameraStep): W up the view, S down,
--      A left, D right, as far as the arrow key moves it in the same time; let go it stops; Ctrl-W (select the military
--      icons) and a text box with the focus do not move it; in Reforged (Alt) W does not move it;
-- In a Vanilla game (-Options ReforgedMode=vanilla): none of the actions, W stays Zoom Out and moves nothing.
-- Run by run_test60.ps1 -ThreeArmies -Callbacks. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is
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

ForkThread(function()
    WaitSeconds(5)
    local KM = import('/lua/keymap/keymapper.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local actions = KM.GetKeyActions(false)
    local ways = { 'up', 'down', 'left', 'right' }

    -- 1. the actions
    if vanilla then
        local any = false
        for _, w in ways do if actions['reforged_camera_move_' .. w] then any = true end end
        check("Vanilla: no camera key action", any, false)
        check("Vanilla: W is Zoom Out", string.find(moho64ui_KeyMapAction('W') or '', 'ZoomOut', 1, true) ~= nil, true)
        check("Vanilla: A is Attack", string.find(moho64ui_KeyMapAction('A') or '', 'RULEUCC_Attack', 1, true) ~= nil, true)
    else
        for _, w in ways do
            local a = actions['reforged_camera_move_' .. w]
            check("Move Camera " .. w .. ": the action", a ~= nil and a.category == 'camera' and a.reforgedOnly == true, true)
            check("Move Camera " .. w .. ": its text", type(descriptions['reforged_camera_move_' .. w]) == 'string', true)
        end
        for _, w in ways do
            check("Move Camera " .. w .. ": on no key in Reforged (Alt)", table.getn(HK.KeysOf('reforged_camera_move_' .. w)), 0)
        end
    end
    if vanilla then
        -- W held in a Vanilla game moves nothing
        moho64ui_WindowFocus(true)
        local cam = GetCamera('WorldCamera')
        local f0 = cam:GetFocusPosition()
        moho64ui_Key('w', '', 'down')
        for i = 1, 30 do moho64ui_CameraStep('WorldCamera', 1 / 60) end
        moho64ui_Key('w', '', 'up')
        local f1 = cam:GetFocusPosition()
        check("Vanilla: W held does not move the camera", math.abs(f1[1] - f0[1]) + math.abs(f1[3] - f0[3]) < 0.001, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- 2. the preset
    local order = HK.PresetOrder
    check("WASD camera is the last preset", order[table.getn(order)], 'wasd')
    check("WASD camera has its name", HK.Presets.wasd and HK.Presets.wasd.name, 'WASD camera')
    check("the Options list it", (function()
        local O = import('/lua/options/options.lua')
        for _, it in O.options.ui.items do
            if it.key == 'reforged_hotkeys' then
                for _, s in it.custom.states do if s.key == 'wasd' then return true end end
            end
        end
        return false
    end)(), true)
    local before = HK.Preset()
    check("Reforged (Alt) at first: W is Zoom Out", HK.Current(false).orders.W, 'zoom_out')
    check("Reforged (Alt) at first: A is Attack", HK.Current(false).orders.A, 'attack')
    local alt = {}
    for k, a in HK.Current(false).orders do alt[k] = a end
    local altBuild = HK.Current(false).build
    HK.SetPreset('wasd')
    WaitSeconds(1)
    local o = HK.Current(false).orders
    check("WASD: W Move Camera Up", o.W, 'reforged_camera_move_up')
    check("WASD: A Move Camera Left", o.A, 'reforged_camera_move_left')
    check("WASD: S Move Camera Down", o.S, 'reforged_camera_move_down')
    check("WASD: D Move Camera Right", o.D, 'reforged_camera_move_right')
    check("WASD: Attack on G", o.G, 'attack')
    check("WASD: Distribute orders on Shift-Z", o['Shift-Z'], 'reforged_distribute_orders')
    check("WASD: Shift Attack on Shift-G", o['Shift-G'], 'shift_attack')
    check("WASD: Stop on X", o.X, 'stop')
    check("WASD: Shift Stop on Shift-X", o['Shift-X'], 'shift_stop')
    check("WASD: Dive on K", o.K, 'dive')
    check("WASD: Shift Dive on Shift-K", o['Shift-K'], 'shift_dive')
    check("WASD: Zoom Out on J", o.J, 'zoom_out')
    check("WASD: Zoom Out fast on Shift-J", o['Shift-J'], 'zoom_out_fast')
    check("WASD: Zoom In stays on Q", o.Q, 'zoom_in')
    for _, k in { 'Shift-W', 'Shift-A', 'Shift-S', 'Shift-D' } do
        check("WASD: " .. k .. " is free", o[k], nil)
    end
    -- every other key as in Reforged (Alt)
    local moved = { W = true, A = true, S = true, D = true, G = true, X = true, K = true, J = true, ['Shift-W'] = true, ['Shift-A'] = true,
        ['Shift-S'] = true, ['Shift-D'] = true, ['Shift-G'] = true, ['Shift-X'] = true, ['Shift-K'] = true, ['Shift-J'] = true,
        ['Shift-Z'] = true }  -- (TODO 256: Distribute orders, G being Attack here)
    local differs = {}
    for k, a in alt do if not moved[k] and o[k] ~= a then table.insert(differs, k .. '=' .. tostring(o[k])) end end
    for k, a in o do if not moved[k] and alt[k] ~= a then table.insert(differs, k .. '=' .. tostring(a)) end end
    check("WASD: every other order key as in Reforged (Alt)", table.concat(differs, ' '), '')
    local nb, nbAlt = 0, 0
    for _ in HK.Current(false).build do nb = nb + 1 end
    for _ in altBuild do nbAlt = nbAlt + 1 end
    check("WASD: the hotbuild families as in Reforged (Alt)", nb, nbAlt)
    check("the engine: W", moho64ui_KeyMapAction('W'), 'remaster_camera_move up')
    check("the engine: A", moho64ui_KeyMapAction('A'), 'remaster_camera_move left')
    check("the engine: S", moho64ui_KeyMapAction('S'), 'remaster_camera_move down')
    check("the engine: D", moho64ui_KeyMapAction('D'), 'remaster_camera_move right')
    check("the engine: G", moho64ui_KeyMapAction('G'), 'StartCommandMode order RULEUCC_Attack')
    check("the engine: Shift-W free", moho64ui_KeyMapAction('Shift-W'), nil)

    -- 3. the keys held
    moho64ui_WindowFocus(true)
    local cam = GetCamera('WorldCamera')
    local function hold(code, mods, frames)
        local f0 = cam:GetFocusPosition()
        moho64ui_Key(code, mods, 'down')
        for i = 1, frames do moho64ui_CameraStep('WorldCamera', 1 / 60) end
        moho64ui_Key(code, mods, 'up')
        local f1 = cam:GetFocusPosition()
        return f1[1] - f0[1], f1[3] - f0[3]
    end
    local function len(x, z) return math.sqrt(x * x + z * z) end
    local ux, uz = hold(317, '', 30)    -- the arrow up
    check("the arrow up moves the camera", len(ux, uz) > 1, true)
    local dx, dz = hold(319, '', 30)    -- the arrow down: back
    local wx, wz = hold('w', '', 30)
    check("W moves the camera", len(wx, wz) > 1, true)
    check("W moves the camera as far as the arrow up", math.abs(wx - ux) < 0.01 * len(ux, uz) + 0.001 and math.abs(wz - uz) < 0.01 * len(ux, uz) + 0.001, true)
    LOG(string.format("TEST note: 30 frames: arrow up %.3f, %.3f; W %.3f, %.3f", ux, uz, wx, wz))
    local sx, sz = hold('s', '', 30)
    check("S moves the camera", len(sx, sz) > 1, true)
    check("S moves it back, as far", math.abs(sx + wx) < 0.01 * len(ux, uz) + 0.001 and math.abs(sz + wz) < 0.01 * len(ux, uz) + 0.001, true)
    local ax, az = hold('a', '', 30)
    local lx, lz = hold(316, '', 30)  -- the arrow left
    check("A moves the camera", len(ax, az) > 1, true)
    check("A moves it as far as the arrow left", math.abs(ax - lx) < 0.02 * len(lx, lz) + 0.001 and math.abs(az - lz) < 0.02 * len(lx, lz) + 0.001, true)
    local rx, rz = hold('d', '', 30)
    check("D moves the camera", len(rx, rz) > 1, true)
    check("D moves it the other way, as far", math.abs(rx + ax) < 0.02 * len(lx, lz) + 0.001 and math.abs(rz + az) < 0.02 * len(lx, lz) + 0.001, true)
    -- let go: it stops
    moho64ui_Key('w', '', 'down')
    for i = 1, 10 do moho64ui_CameraStep('WorldCamera', 1 / 60) end
    moho64ui_Key('w', '', 'up')
    local g0 = cam:GetFocusPosition()
    for i = 1, 30 do moho64ui_CameraStep('WorldCamera', 1 / 60) end
    local g1 = cam:GetFocusPosition()
    check("let go: the camera stops", len(g1[1] - g0[1], g1[3] - g0[3]) < 0.001, true)
    -- Ctrl-W and Shift-W are not W
    moho64ui_Key(308, '', 'down')    -- (the Ctrl key held, as a player holds it)
    local cx, cz = hold('w', 'Ctrl', 30)
    moho64ui_Key(308, '', 'up')
    check("Ctrl-W does not move the camera", len(cx, cz) < 0.001, true)
    moho64ui_Key(306, '', 'down')
    local hx, hz = hold('w', 'Shift', 30)
    moho64ui_Key(306, '', 'up')
    check("Shift-W does not move the camera", len(hx, hz) < 0.001, true)
    -- two opposite keys: nothing
    moho64ui_Key('w', '', 'down')
    moho64ui_Key('s', '', 'down')
    local f0 = cam:GetFocusPosition()
    for i = 1, 30 do moho64ui_CameraStep('WorldCamera', 1 / 60) end
    local f1 = cam:GetFocusPosition()
    moho64ui_Key('w', '', 'up')
    moho64ui_Key('s', '', 'up')
    check("W and S together: still", len(f1[1] - f0[1], f1[3] - f0[3]) < 0.001, true)
    -- a text box with the focus: the key is typed, the camera stays
    local UIUtil = import('/lua/ui/uiutil.lua')
    local edit = import('/lua/maui/edit.lua').Edit(GetFrame(0))
    edit.Width:Set(100)
    edit.Height:Set(20)
    edit:AcquireFocus()
    WaitFrames(2)
    local ex, ez = hold('w', '', 30)
    check("a text box has the focus: W does not move the camera", len(ex, ez) < 0.001, true)
    edit:AbandonFocus()
    edit:Destroy()
    WaitFrames(2)
    -- another preset back: W is Zoom Out, held it moves nothing
    HK.SetPreset(before)
    WaitSeconds(1)
    check("Reforged (Alt) back: W is Zoom Out", string.find(moho64ui_KeyMapAction('W') or '', 'ZoomOut', 1, true) ~= nil, true)
    local bx, bz = hold('w', '', 30)
    check("Reforged (Alt): W held does not pan the camera", len(bx, bz) < 0.001, true)

    HK.SetPreset(before)
    LOG("TEST done: " .. failed .. " failed")
end)
