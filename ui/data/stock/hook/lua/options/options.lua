-- FA Remastered: the program's own looks as options of each player, in the Remastered tab of the
-- game's Options menu, after Video (this file is a hook: the program reads it after the game's
-- /lua/options/options.lua, which stays as it is). Each sends a console command the program
-- takes (ui/user/keymap.cpp, LookSettings); the game's picture follows at once. They are only
-- seen: nothing in the simulation depends on them. 2026-10-15: "The new looks will go
-- into options menu for each player"; 2026-11-08, the menu grown big: their own tab, in sections
-- (docs/ui-options-layout.md; the tab buttons narrowed for five: ui/data/hook/lua/ui/dialogs/options.lua).
-- [gpudrive] The text of an option in English, and in Russian when the game's language is Russian (as the lobby's Survival).
local function GpuTr(en, ru)
    local l = ''
    pcall(function() l = string.lower(tostring(rawget(_G, '__language') or '')) end)
    if l == 'ru' or string.sub(l, 1, 3) == 'ru-' or string.sub(l, 1, 3) == 'ru_' then return ru end
    return en
end

local function Look(command)
    return function(key, value, startup)
        ConExecute(command .. " " .. tostring(value))
    end
end

-- [gpuamd2] (PR-50: AMD Radeon cards timed out at the first frames of a game) Ray Tracing starts OFF on an AMD card
-- (the program's moho64ui_GraphicsCardVendor, 0x1002) until an AMD player confirms it works there, unless the player
-- turned it on himself in this menu: that choice is the profile's remaster_ray_tracing_own (1 his own On), sent to the
-- program as "remaster_ray_tracing_own", which holds "remaster_ray_tracing 1" off on an AMD card without it
-- (ui/user/keymap.cpp). An On kept in the profile by an earlier version's default (no own choice) is set back to Off
-- at start, so the menu shows what is used. NVIDIA, Intel and the rest as before.
-- On Linux it starts off on every card (2026-12-23, the first test version: no real card has been tried there yet).
local function OnLinux()
    return rawget(_G, 'moho64ui_OnLinux') ~= nil and moho64ui_OnLinux() == true
end
local function AmdCard()
    return OnLinux() or (rawget(_G, 'moho64ui_GraphicsCardVendor') ~= nil and moho64ui_GraphicsCardVendor() == 4098)
end
function RayTracingOwn()
    return import('/lua/user/prefs.lua').GetFromCurrentProfile('remaster_ray_tracing_own') == 1
end
function RayTracingHeldForCard()  -- (also for the tests)
    return AmdCard() and not RayTracingOwn()
end
local function SetRayTracing(key, value, startup)
    if AmdCard() then
        local Prefs = import('/lua/user/prefs.lua')
        if startup then
            if value == 1 and not RayTracingOwn() then
                local kept = Prefs.GetFromCurrentProfile('options')
                if type(kept) == 'table' and kept.remaster_ray_tracing == 1 then
                    kept.remaster_ray_tracing = 0
                    Prefs.SetToCurrentProfile('options', kept)
                end
                value = 0
            end
        else
            -- (the menu's OK: what it shows is the player's own choice)
            local own = (value == 1) and 1 or 0
            if Prefs.GetFromCurrentProfile('remaster_ray_tracing_own') ~= own then
                Prefs.SetToCurrentProfile('remaster_ray_tracing_own', own)
                if rawget(_G, 'SavePreferences') then SavePreferences() end
            end
        end
        ConExecute("remaster_ray_tracing_own " .. (RayTracingOwn() and 1 or 0))
    end
    ConExecute("remaster_ray_tracing " .. tostring(value))
end

-- [ui5] Effects Quality 0.75 at Ultra and High (measured here: in a 330-unit battle the frames over
-- 33 ms fell from 81 to 7-15 at 0.75). A profile that kept the older Ultra or High (remaster_preset 3 or 4) holds the
-- older level's 1.0: once, at the first start-up of this version, that 1.0 becomes 0.75. Told apart from a 1.0 the
-- player chose: a look set by hand to any other value than its level's makes the preset Custom (RemasterPresetLookChanged),
-- and Custom is left as it is, so Ultra or High with 1.0 is the older level's own value. The one-time mark is the profile's
-- remaster_effects_quality_075 (outside the options table, so the menu's Reset keeps it); the player can set Full by hand after.
function RemasterEffectsQualityMigrated(value, kept, marked)  -- (also for the tests: the value to use, and whether it is a change)
    if marked then return value, false end
    if value == 1 and type(kept) == 'table' and (kept.remaster_preset == 3 or kept.remaster_preset == 4) then
        return 0.75, true
    end
    return value, false
end
local function SetEffectsQuality(key, value, startup)
    if startup then
        local Prefs = import('/lua/user/prefs.lua')
        if Prefs.GetFromCurrentProfile('remaster_effects_quality_075') == nil then
            local kept = Prefs.GetFromCurrentProfile('options')
            local changed
            value, changed = RemasterEffectsQualityMigrated(value, kept, false)
            if changed then
                kept.remaster_effects_quality = value
                Prefs.SetToCurrentProfile('options', kept)  -- (the profile hands out copies)
            end
            Prefs.SetToCurrentProfile('remaster_effects_quality_075', 1)
            if rawget(_G, 'SavePreferences') then SavePreferences() end
        end
    end
    ConExecute("remaster_effects_quality " .. tostring(value))
end

-- A slider that shows its effect while it is dragged (the pick of 2026-11-09: "the picture follows while you
-- drag; Cancel puts the old value back"): the game's dialog calls an option's `update` at every step of a drag and
-- when the value is set (/lua/ui/dialogs/options.lua, OnScrub and OnValueSet), before OK. The look's console
-- command goes out there, and the key is marked. When the dialog closes (our hook of it passes RemasterEndPreview
-- as its exit's first step) every marked slider is given the profile's kept value: after OK that is the new one,
-- after Cancel the one before. (The game's own `cancel` is called only for the tab shown, so it would miss a slider
-- dragged on a tab the player then left.) The sliders' values are in hundredths, as their `set` sends them.
RemasterPreviewed = {}
local function Preview(command, default)
    return function(control, value)
        if type(value) ~= 'number' then return end
        RemasterPreviewed[command] = default
        ConExecute(command .. " " .. tostring(value / 100))
    end
end
function RemasterEndPreview()
    local kept = import('/lua/user/prefs.lua').GetFromCurrentProfile('options') or {}
    for command, default in RemasterPreviewed do
        local value = kept[command]
        if type(value) ~= 'number' then value = default end
        ConExecute(command .. " " .. tostring(value / 100))
    end
    RemasterPreviewed = {}
end

-- The Remastered Preset (requested: "yes that works for me so lets add it"): the new looks below set
-- together, as the game's own Fidelity Presets set its settings (optionslogic.SetValue while the dialog is
-- open; each can still be changed after; Custom leaves them as they are). Off is the original game's look
-- whole. What each level turns on is a first proposal, to be set by the renderer's measured costs (his request
-- for the tooltips). Frame Rate, Graphics API, the two upscalers and Frame Generation are choices of
-- smoothness and screen, not looks: no level touches them. Water Ripples come on with Weather Effects (the
-- renderer's advice, 2026-10-18); the Cinematic Lens Blur is a replay camera's, in no level.
-- Hidden Unit Outlines from Low on (readability), Battle Effects and Energy Shields from Medium on (each well under
-- half a millisecond, the renderer's measure). 2026-10-18: a player starts with every look on at its
-- highest, Ultra ("if they can't handle it they lower it"). The ten looks of the big test (Ocean Glitter on
-- down; each about a millisecond or less at 4K, the renderer's measure of 2026-11-04, Sharpen ~0.9 and Unit Glow
-- ~1.0 the most): High and Ultra as their defaults; Medium without Sharpen; Low without Shore Soak too (~0.6);
-- Unit Glow 75 on every level (below 100 it adds hullEvenColours + hullShare, ~1 ms but within the noise: kept for
-- the look, the renderer's advice); the ones that help the player read the battle (Ghost Look, Guide over Grass,
-- Cloak Look, Stealth Veil, costing only when on screen: Cloak ~0.4 ms, Veil ~0.2 at most, the other two nothing
-- measurable, his remeasure of the same evening) from Low on, as Hidden Unit Outlines; Off has each as the
-- original game shows it, or our earlier look where the original has none.
local remasterPresets = {
    [0] = { remaster_look = 'original', remaster_effects = 0, remaster_effects_quality = 1, remaster_tracers = 0,
            remaster_rich_ground = 0, remaster_snow_tracks = 0, remaster_soft_shadows = 0,
            remaster_ground_detail = 0, remaster_atmosphere = 0, remaster_weather_effects = 0,
            remaster_water_ripples = 0, remaster_ray_tracing = 0, remaster_hidden_outlines = 0,
            remaster_battle_effects = 0, remaster_energy_shields = 0,
            remaster_ocean_glitter = 0, remaster_sea_sparkle = 0, remaster_unit_detail = 0, remaster_cloud_layout = 0, remaster_storm_clouds = 0, remaster_night_sky = 0, remaster_water_mirror = 0, remaster_shore_soak = 0, remaster_shield_bend = 2, remaster_unit_glow = 100,
            remaster_sharpen = 0, remaster_gateway = 0, remaster_warpin_colours = 0, remaster_ghost_look = 1, remaster_guide = 0,
            remaster_cloak_look = 1, remaster_stealth_veil = 0 },
    [1] = { remaster_look = 'remastered', remaster_effects = 1, remaster_effects_quality = 0.5,
            remaster_tracers = 1, remaster_rich_ground = 1, remaster_snow_tracks = 1, remaster_soft_shadows = 0,
            remaster_ground_detail = 0, remaster_atmosphere = 0, remaster_weather_effects = 0,
            remaster_water_ripples = 0, remaster_ray_tracing = 0, remaster_hidden_outlines = 1,
            remaster_battle_effects = 0, remaster_energy_shields = 0,
            remaster_ocean_glitter = 1, remaster_sea_sparkle = 0, remaster_unit_detail = 1, remaster_cloud_layout = 1, remaster_storm_clouds = 1, remaster_night_sky = 1, remaster_water_mirror = 0, remaster_shore_soak = 0, remaster_shield_bend = 1, remaster_unit_glow = 75,
            remaster_sharpen = 0, remaster_gateway = 1, remaster_warpin_colours = 1, remaster_ghost_look = 1, remaster_guide = 1,
            remaster_cloak_look = 1, remaster_stealth_veil = 1 },
    [2] = { remaster_look = 'remastered', remaster_effects = 1, remaster_effects_quality = 0.75,
            remaster_tracers = 1, remaster_rich_ground = 1, remaster_snow_tracks = 1, remaster_soft_shadows = 1,
            remaster_ground_detail = 1, remaster_atmosphere = 0, remaster_weather_effects = 0,
            remaster_water_ripples = 0, remaster_ray_tracing = 0, remaster_hidden_outlines = 1,
            remaster_battle_effects = 1, remaster_energy_shields = 1,
            remaster_ocean_glitter = 1, remaster_sea_sparkle = 0, remaster_unit_detail = 1, remaster_cloud_layout = 1, remaster_storm_clouds = 1, remaster_night_sky = 1, remaster_water_mirror = 1, remaster_shore_soak = 1, remaster_shield_bend = 1, remaster_unit_glow = 75,
            remaster_sharpen = 0, remaster_gateway = 1, remaster_warpin_colours = 1, remaster_ghost_look = 1, remaster_guide = 1,
            remaster_cloak_look = 1, remaster_stealth_veil = 1 },
    [3] = { remaster_look = 'remastered', remaster_effects = 1, remaster_effects_quality = 0.75,
            remaster_tracers = 1, remaster_rich_ground = 1, remaster_snow_tracks = 1, remaster_soft_shadows = 1,
            remaster_ground_detail = 1, remaster_atmosphere = 1, remaster_weather_effects = 1,
            remaster_water_ripples = 1, remaster_ray_tracing = 0, remaster_hidden_outlines = 1,
            remaster_battle_effects = 1, remaster_energy_shields = 1,
            remaster_ocean_glitter = 1, remaster_sea_sparkle = 0, remaster_unit_detail = 1, remaster_cloud_layout = 1, remaster_storm_clouds = 1, remaster_night_sky = 1, remaster_water_mirror = 1, remaster_shore_soak = 1, remaster_shield_bend = 1, remaster_unit_glow = 75,
            remaster_sharpen = 50, remaster_gateway = 1, remaster_warpin_colours = 1, remaster_ghost_look = 1, remaster_guide = 1,
            remaster_cloak_look = 1, remaster_stealth_veil = 1 },
    [4] = { remaster_look = 'remastered', remaster_effects = 1, remaster_effects_quality = 0.75,
            remaster_tracers = 1, remaster_rich_ground = 1, remaster_snow_tracks = 1, remaster_soft_shadows = 1,
            remaster_ground_detail = 1, remaster_atmosphere = 1, remaster_weather_effects = 1,
            remaster_water_ripples = 1, remaster_ray_tracing = 1, remaster_hidden_outlines = 1,
            remaster_battle_effects = 1, remaster_energy_shields = 1,
            remaster_ocean_glitter = 1, remaster_sea_sparkle = 0, remaster_unit_detail = 1, remaster_cloud_layout = 1, remaster_storm_clouds = 1, remaster_night_sky = 1, remaster_water_mirror = 1, remaster_shore_soak = 1, remaster_shield_bend = 1, remaster_unit_glow = 75,
            remaster_sharpen = 50, remaster_gateway = 1, remaster_warpin_colours = 1, remaster_ghost_look = 1, remaster_guide = 1,
            remaster_cloak_look = 1, remaster_stealth_veil = 1 },
}
function RemasterPresetValues(level)  -- (also for the tests)
    local values = remasterPresets[level]
    if not values then return nil end
    local out = {}
    for key, value in values do out[key] = value end
    -- (ray tracing only where the card can: elsewhere its one state is Off)
    if moho64ui_RayTracingSupported() == false or RayTracingHeldForCard() then out.remaster_ray_tracing = 0 end  -- [gpuamd2] (AMD: only the player's own)
    return out
end
local presetSetting = false  -- (the preset is setting its looks: their own updates leave it as it is)
local function SetRemasterPreset(control, level)
    local values = RemasterPresetValues(level)
    if not values then return end  -- (Custom)
    local logic = import("/lua/options/optionslogic.lua")
    presetSetting = true
    for key, value in values do
        local item = logic.FindOptionItem(key)
        if item and item.type == 'slider' then
            -- (a slider's SetValue with skipUpdate does nothing, and without it only moves the thumb: FAF's slider
            -- change and maui/slider.lua SetValue; the dialog's working set takes a slider's value in its
            -- OnValueSet, as when the mouse lets go of it. Before 2026-11-08 the levels never reached Sharpen
            -- and Unit Glow at Night.)
            if item.control and not IsDestroyed(item.control) then
                item.control:SetValue(value)
                item.control:OnValueSet(item.control:GetValue())
            end
        else
            logic.SetValue(key, value, true)
        end
    end
    presetSetting = false
end

-- The first-start graphics check's next step down (ui/data/hook/lua/ui/game/gamemain.lua; 2026-10-18: "turn
-- ray tracing off first, then step the preset down"): given the options as they stand, the changes that lower the
-- remastered looks by one step and, for a step of the preset, the level it went to; nil when nothing is left to lower.
-- Ray Tracing goes first (where the card can ray trace: elsewhere it does nothing, and is left as it is); then the
-- Remastered Preset one level down, Ultra, High, Medium, Low, never to Off (the original's look), a level that would
-- change nothing being passed over (High after Ray Tracing went: it is Ultra without it). A level only ever lowers:
-- what the player has set lower than the level has stays as he set it (each value the lesser of his and the level's;
-- his Original Look stays), so from Custom the levels are tried from Ultra down. The Remastered Preset then names the
-- level the looks match, or Custom (as the Remastered tab would show them).
function RemasterLowerStep(current)
    local rayTracing = moho64ui_RayTracingSupported() ~= false
    local function Counts(key) return rayTracing or key ~= 'remaster_ray_tracing' end
    local changes, level = nil, nil
    if rayTracing and current.remaster_ray_tracing == 1 then
        changes = { remaster_ray_tracing = 0 }
    else
        local from = current.remaster_preset
        if type(from) ~= 'number' or from > 4 then from = 5 end  -- (Custom)
        for l = from - 1, 1, -1 do
            local step, any = {}, false
            for key, value in RemasterPresetValues(l) do
                local now, want = current[key], value
                if key == 'remaster_look' then
                    if now == 'original' then want = now end
                elseif type(now) == 'number' and type(value) == 'number' then
                    want = math.min(now, value)
                end
                if want ~= now and Counts(key) then
                    step[key] = want
                    any = true
                end
            end
            if any then
                changes, level = step, l
                break
            end
        end
    end
    if not changes then return nil end
    local after = {}
    for key, value in current do after[key] = value end
    for key, value in changes do after[key] = value end
    local named = 5
    for l = 4, 0, -1 do
        local same = true
        for key, value in RemasterPresetValues(l) do
            if after[key] ~= value and Counts(key) then
                same = false
                break
            end
        end
        if same then
            named = l
            break
        end
    end
    if named ~= current.remaster_preset then changes.remaster_preset = named end
    return changes, level
end

local looks = {
    {
        title = "Frame Rate",
        key = 'remaster_frame_rate',
        tip = "How often a new picture is drawn. Vertical Sync: in step with the screen's refresh, no tearing. Uncapped: as fast as the PC can. A number: at most that many frames a second.",
        type = 'toggle',
        default = 'vsync',
        set = Look("remaster_frame_rate"),
        custom = {
            states = {
                { text = "Vertical Sync", key = 'vsync' },
                { text = "Uncapped", key = 'uncapped' },
                -- (2026-11-11, the review's 4.2 item 11: 90 for a quiet PC, 165 and 240 for the screens above 144 Hz)
                -- (30 and 45: a player's wish for a quiet PC, TODO 86)
                { text = "30", key = 30 },
                { text = "45", key = 45 },
                { text = "60", key = 60 },
                { text = "90", key = 90 },
                { text = "120", key = 120 },
                { text = "144", key = 144 },
                { text = "165", key = 165 },
                { text = "240", key = 240 },
            },
        },
    },
    {
        -- (ours, TODO 123: a player's question on where the frame rate can be seen)
        title = "Show Frame Rate",
        key = 'remaster_fps_counter',
        tip = "Shows how many frames a second are drawn, as a small number at the top of the screen. For everything the game measures press Ctrl-Alt-S (Show performance statistics).",
        type = 'toggle',
        default = 0,
        set = Look("remaster_fps_counter"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's latency limiter (look 7 of the list of 2026-10-17, render 0ed9975): one frame waiting to
        -- be shown, each begun just in time for its refresh. On by default (the renderer's ask), in no preset
        title = "Low Latency",
        key = 'remaster_low_latency',
        tip = "Fewer frames wait to be shown, so the picture answers the mouse and the keys sooner; on a busy PC a frame may now and then come a refresh late.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_low_latency"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        title = "Remastered Preset",
        key = 'remaster_preset',
        tip = "Sets the remastered looks below together, from Off (the original game's look) to Ultra. Each can still be changed after; Custom leaves them as they are. Season is not one of them: it stays as you chose it at every level, Off too.",
        type = 'toggle',
        default = 4,
        update = SetRemasterPreset,
        set = function(key, value, startup) end,
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _Low>", key = 1 },
                { text = "<LOC _Medium>", key = 2 },
                { text = "<LOC _High>", key = 3 },
                { text = "<LOC _Ultra>", key = 4 },
                { text = "<LOC _Custom>", key = 5 },
            },
        },
    },
    {
        -- (The rule: every new look is a player's option, the original's way included. The
        -- renderer's whole look at once: lighting, sky, water, ground shading, unit shaders, glow,
        -- the build look; effects, tracers, the day, weather, map edge and rich ground stay apart.)
        title = "Look",
        key = 'remaster_look',
        tip = "The remastered picture as a whole (lighting, sky, water, ground shading, the units' shading and glow, the build look), or the original game's. Effects, tracers, the day, the weather and rich ground keep their own options.",
        type = 'toggle',
        default = 'remastered',
        set = Look("remaster_look"),
        custom = {
            states = {
                { text = "Remastered", key = 'remastered' },
                { text = "Original", key = 'original' },
            },
        },
    },
    {
        -- (2026-10-15: a choice, Direct3D 12 by default; from the next map loaded)
        title = "Graphics API",
        key = 'remaster_graphics_api',
        tip = "Draws with Direct3D 12 or Vulkan. Applies from the next map loaded.",
        type = 'toggle',
        default = 'd3d12',
        set = Look("remaster_graphics_api"),
        custom = {
            states = {
                { text = "Direct3D 12", key = 'd3d12' },
                { text = "Vulkan", key = 'vulkan' },
            },
        },
    },
    {
        title = "Render Scale",
        key = 'remaster_upscale',
        tip = "How large the world is drawn before it is scaled up to the screen: smaller is a higher frame rate for a softer picture. Scaled up by AMD FSR 1, or by FSR 3 when Temporal Upscaling (FSR 3) is on. Off: drawn at the screen's own size.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_upscale"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 1 },
                { text = "Ultra Quality", key = 0.77 },
                { text = "Quality", key = 0.67 },
                { text = "Balanced", key = 0.59 },
                { text = "Performance", key = 0.5 },
            },
        },
    },
    {
        -- (the renderer's request 30, 2026-10-16: AMD's FSR 3 in place of FSR 1, at Upscaling's share; at
        -- Upscaling "Off" it smooths the edges at the screen's own size. It takes Anti-Aliasing's place, from
        -- the next map loaded as that setting.)
        title = "Temporal Upscaling (FSR 3)",
        key = 'remaster_temporal_upscale',
        tip = "Draws the world smaller and sharpens it up to the screen with AMD FSR 3, in place of anti-aliasing. Raises the frame rate only where the graphics card is what holds it back; in a big late game the processor usually is. Switched off in a running game it stays on until the next map, where the game's Anti-Aliasing takes over again.",
        type = 'toggle',
        default = 0,
        set = Look("remaster_temporal_upscale"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- [gpudrive] GPU-driven rendering (World::gpuDriven): one switch. On: the graphics card's own paths wherever the card has
        -- them, nothing picked frame by frame: the trees and rocks in view picked on the card (a compute pass and one draw a
        -- level, World::cardScenery 2) and the sun's shadow worked out once a pixel (with Soft Shadows). Off: the processor's
        -- paths alone. The picture is the same but for the soft edge of the ground's shadows. English, and Russian when the
        -- game's language is Russian (as the lobby's Survival options).
        title = GpuTr("GPU-Driven Rendering", "Отрисовка силами видеокарты"),
        key = 'remaster_gpu_driven',
        tip = GpuTr("On: the graphics card does work the processor would otherwise do for the picture (it picks the trees and rocks in view, and works out the sun's shadow on the ground once a pixel), which leaves the processor more time for big battles. It also leaves out effects that are off the screen and the water reflections of effects when no water is in view; and only in a very big battle, with more effects than can be drawn quickly, it leaves out the smallest ones (the engine glow, smoke and trails of far-away or tiny aircraft and units). A normal game and everything near the camera are drawn in full. It costs the card a little more time each frame, so if your graphics card is the limit, turn the other graphics settings down or switch this off. Off: the processor does it all.",
                    "Вкл.: видеокарта сама делает часть работы для картинки, которую иначе делал бы процессор (выбирает деревья и камни в кадре и считает тень солнца на земле для каждого пикселя), и у процессора остаётся больше времени на большие бои. Она также не рисует эффекты за пределами экрана и отражения эффектов в воде, когда воды в кадре нет; и только в очень большом бою, когда эффектов больше, чем можно быстро нарисовать, не рисует самые мелкие (свечение двигателей, дым и следы далёких или совсем маленьких самолётов и юнитов). Обычная игра и всё рядом с камерой рисуются полностью. Это немного увеличивает нагрузку на видеокарту, поэтому, если именно она ограничивает частоту кадров, снизьте остальные настройки графики или выключите этот пункт. Выкл.: всё делает процессор."),
        type = 'toggle',
        default = 1,
        set = Look("remaster_gpu_driven"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    -- The lighting upgrade (the renderer's request 31; 2026-10-17: all of it in, bundled to keep the
    -- menu short), each off unless chosen. Costs at 1440p in docs/render-lighting.md, "The options".
    {
        -- light in the air (sun shafts, lamp beams, glowing mist), volumetric clouds, the sky from the
        -- atmosphere's tables; with the lobby's Time of Day
        title = "Atmosphere",
        key = 'remaster_atmosphere',
        tip = "Light in the air (sunlight shafts through the trees and under breaks in the cloud, lamp beams, glowing mist), volumetric clouds with their shadows drifting over the land, the sky, zooming out through the cloud layer to the whole map, and land and mountains past the map's edge. Needs a Time of Day chosen in the lobby.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_atmosphere"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::clouds.mix (render b6e66de, its request 56; 2026-11-06, new looks are options)
        title = "Cloud Layout",
        key = 'remaster_cloud_layout',
        tip = "How the 3D clouds lie in the sky. Mixed: at random places and of mixed sizes, as real weather. Varied: clouds of more sizes in a fairer sky, wide masses and few small ones with clear sky between. Even: in even rows of one size, as before. Only with Atmosphere on.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_cloud_layout"),
        custom = {
            states = {
                { text = "Even", key = 0 },
                { text = "Mixed", key = 1 },
                -- (the renderer's request 75, 2026-11-11: a third choice, Mixed untouched and still the default)
                { text = "Varied", key = 2 },
            },
        },
    },
    {
        -- the renderer's World::stormCells (render 309e718, its request 57; 2026-11-06: "Yes, keep it")
        title = "Storm Clouds",
        key = 'remaster_storm_clouds',
        tip = "How a storm's clouds look. Cells: towering storm cells with darker bases and breaks of sun between them. Plain: the storm's clouds as before. Only with Atmosphere on.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_storm_clouds"),
        custom = {
            states = {
                { text = "Plain", key = 0 },
                { text = "Cells", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::starryNight (render acf9384, its request 58; 2026-11-07: a beautiful starry night)
        title = "Night Sky",
        key = 'remaster_night_sky',
        tip = "The sky at night. Starry: deep and dark, full of stars, the band of the galaxy and a halo round the moon. Plain: the night sky as before.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_night_sky"),
        custom = {
            states = {
                { text = "Plain", key = 0 },
                { text = "Starry", key = 1 },
            },
        },
    },
    {
        -- the sun's shadows sharp at the foot and soft farther off; small contact shadows at units' feet
        title = "Soft Shadows",
        key = 'remaster_soft_shadows',
        tip = "The sun's shadows sharp where they start and soft farther off, and small contact shadows at units' feet.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_soft_shadows"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::surroundTreeShadows (render ffc7877c [surshadow], 2026-11-21): the trees on the land
        -- outside the map cast real shadows; off = no shadows there, the picture as before. In no preset (the
        -- rule: a new look keeps the earlier way as a choice). It shows only with shadows on and the modern look.
        title = "Shadows of Trees Outside the Map",
        key = 'remaster_outside_shadows',
        tip = "On: the trees that stand on the land outside the map cast shadows, as the ones on the map do. Off: no shadows out there, as before. Needs shadows on and the Remastered look.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_outside_shadows"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- bounce light and reflections (the reflections from the next map loaded). Only where the graphics
        -- card can ray trace: elsewhere one state, greyed out (the dialog reads the states when it opens; the
        -- renderer says after its first picture whether the card can)
        title = "Ray Tracing",
        key = 'remaster_ray_tracing',
        tip = "Bounce light and reflections, on graphics cards that can ray trace. Reflections apply from the next map loaded. On AMD Radeon cards it starts off until it is confirmed to work there; you can turn it on.",
        type = 'toggle',
        default = 0,
        set = SetRayTracing,  -- [gpuamd2]
        custom = setmetatable({}, {
            __index = function(t, k)
                if k ~= 'states' then return nil end
                if moho64ui_RayTracingSupported() == false then
                    return { { text = "Not on this graphics card", key = 0 } }
                end
                if RayTracingHeldForCard() then  -- [gpuamd2] (one short line: off on AMD for now, his to turn on)
                    return { { text = OnLinux() and "Off on Linux for now (can be turned on)" or "Off on AMD for now (can be turned on)", key = 0 }, { text = "<LOC _On>", key = 1 } }
                end
                return { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } }
            end,
        }),
    },
    {
        -- rain and snow lit where they fall (they sparkle round lamps), rain's splashes, wet shorelines and the
        -- shallows' caustics
        title = "Weather Effects",
        key = 'remaster_weather_effects',
        tip = "Rain and snow lit by lamps, rain's splashes, wet shorelines and caustics in shallow water, units wet in rain and muddy from soft ground, snow lying on the units themselves, and weather on the horizon beyond the map's edge: fog banks, distant showers, ice floes while snow lies.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_weather_effects"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's water ripples (World::waterRipples; the next looks of 2026-10-17): the modern look's
        -- water, on a map with water
        title = "Water Ripples",
        key = 'remaster_water_ripples',
        tip = "Shells landing in water, ships, hovering units and units wading leave rings and wakes that spread, cross and fade.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_water_ripples"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's request 33: grass near the camera, pressed flat round units and buildings; since render
        -- 23e9550 also the battle's scorches and craters kept on the ground, weathering (up to 2000)
        title = "Ground Detail",
        key = 'remaster_ground_detail',
        tip = "Grass and small plants near the camera, sunlight through leaves and grass, and the scorches and craters of battle kept on the ground.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_ground_detail"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's request 34 (the list of 2026-10-17, item 7): AMD's FSR 3 frame generation; like
        -- Temporal Upscaling it needs one sample a pixel, so on it turns the Anti-Aliasing off (render request 52:
        -- before, with the Anti-Aliasing on it silently did nothing)
        title = "Frame Generation",
        key = 'remaster_frame_generation',
        tip = "Shows a frame made between each two drawn ones: twice the frames shown, but it ADDS INPUT DELAY (about 12 ms more) and costs time on every real frame (about 3 ms). The upscaler (FSR) is the smoother choice. Off unless chosen; no preset turns it on. Turns anti-aliasing off while on (from the next map); switched off in a running game without FSR 3 it stays on until the next map.",
        type = 'toggle',
        default = 0,
        set = Look("remaster_frame_generation"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the cinematic camera's lens (World::lens, render/cinecam.h; the renderer's answer of 2026-10-18): depth of
        -- field only while the replay's cinematic camera shows (the key "Cinematic camera in replays")
        title = "Cinematic Lens Blur",
        key = 'remaster_lens',
        tip = "A camera lens's depth of field: what the camera follows sharp, the near and far blurred. Only in the cinematic camera of a replay.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_lens"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        title = "Remastered Effects",
        key = 'remaster_effects',
        tip = "The remastered effects (explosions, smoke, fire, build effects), or the original game's.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_effects"),
        custom = {
            states = {
                { text = "<LOC _On>", key = 1 },
                { text = "Original", key = 0 },
            },
        },
    },
    {
        title = "Effects Quality",
        key = 'remaster_effects_quality',
        tip = "How many particles the effects throw out: all of them, three quarters or half. Less is faster in big battles. Ultra and High use three quarters.",
        type = 'toggle',
        default = 0.75,
        set = SetEffectsQuality,
        custom = {
            states = {
                { text = "Full", key = 1 },
                { text = "Three Quarters", key = 0.75 },
                { text = "Half", key = 0.5 },
            },
        },
    },
    {
        title = "Shell Tracers",
        key = 'remaster_tracers',
        tip = "Tank shells drawn as hot tracers, or as the original game's plain line.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_tracers"),
        custom = {
            states = {
                { text = "<LOC _On>", key = 1 },
                { text = "Original", key = 0 },
            },
        },
    },
    {
        -- the renderer's World::ribbons.contrailVapour (render 74a8c0c7; 2026-11-20: "Yes add the option for
        -- contrails"): on = the look since that render; off = the bright trail the remaster drew before; in no preset
        title = "Vapour Contrails",
        key = 'remaster_contrail_vapour',
        tip = "On: an aircraft's contrail is pale vapour, lit by the sun or the moon like a thin cloud. Off: the earlier bright trail, as bright at night as by day.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_contrail_vapour"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        title = "Rich Ground on Remastered Maps",
        key = 'remaster_rich_ground',
        tip = "The richer ground of FA Remastered's own remastered maps. Off: their ground as plain as the original's.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_rich_ground"),
        custom = {
            states = {
                { text = "<LOC _On>", key = 1 },
                { text = "<LOC _Off>", key = 0 },
            },
        },
    },
    {
        title = "Tracks in Snow",
        key = 'remaster_snow_tracks',
        tip = "Units tread tracks into lying snow.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_snow_tracks"),
        custom = {
            states = {
                { text = "<LOC _On>", key = 1 },
                { text = "<LOC _Off>", key = 0 },
            },
        },
    },
    {
        -- the renderer's photographic finish (World::photoLook, render ef7e1bb; 2026-10-18: "it should just be an
        -- option in game as in you can choose which one you want"): a style pick, Off unless chosen, in no preset
        title = "Photographic Look",
        key = 'remaster_photo_look',
        tip = "A photographic finish: the exposure adapts to the scene like an eye, a film-like colour grade, and a light vignette and grain. Natural keeps today's colours; Film, Warm and Cold War grade them. Remastered look only.",
        type = 'toggle',
        default = 0,
        set = Look("remaster_photo_look"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "Natural", key = 1 },
                { text = "Film", key = 2 },
                { text = "Warm", key = 3 },
                { text = "Cold War", key = 4 },
            },
        },
    },
    {
        -- the renderer's seasons (WorldPicture::SetSeason, render c267feb; 2026-10-18: seasons as a player's
        -- option, visuals' autumn art for SETONS_R): a style pick, today's Summer unless chosen, in no preset; the
        -- picture's alone, from the next map opened
        title = "Season",
        key = 'remaster_season',
        tip = "The map's season, where the map has one: autumn ground, plants and leaves in the wind, and autumn weather (showers, morning fog). Applies from the next map.",
        type = 'toggle',
        default = 0,
        set = Look("remaster_season"),
        custom = {
            states = {
                { text = "Summer", key = 0 },
                { text = "Autumn", key = 1 },
            },
        },
    },
    {
        -- the renderer's battle looks as one setting (agreed 2026-10-18): World's blastWaves, blastDust, blastDebris, litSmoke, smokeShadows, heatShimmer, unitScars
        title = "Battle Effects",
        key = 'remaster_battle_effects',
        tip = "Blast waves that press the grass and bend the trees, dust and debris, rocks that chip and scorch when hit, smoke and fire lit properly with their shadows, heat shimmer, wrecks and craters that glow and cool, dust, spray and contrails behind moving units, engines' exhausts as glowing plumes, explosions that light their surroundings, remade build effects, and battle scars on units that survive.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_battle_effects"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::energyShields
        title = "Energy Shields",
        key = 'remaster_energy_shields',
        tip = "Shield bubbles that look like energy: what is behind bends as through glass, each hit sends ripples across.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_energy_shields"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- ours (2026-11-13): the renderer's WorldPicture::SetWrecksOnceSeen, the engine's PropSeenBy; off = the
        -- original game's way; set by no preset level (it is no look: it changes what the player is shown)
        title = "Wrecks Appear Once Seen",
        key = 'remaster_wrecks_once_seen',
        tip = "Off (the original game's way): a wreck shows at once, also one made out of your sight, under the fog. On: a unit's wreck shows, takes the reclaim cursor and gets its reclaim label only once your army or an ally has seen its place. Trees, rocks and the map's own wrecks always show.",
        type = 'toggle',
        default = 0,
        set = Look("remaster_wrecks_once_seen"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- ours (2026-11-17; the renderer's WorldPicture::SetWreckPoses, render 7b30aa05, the engine's batch 173): on =
        -- the original game's way; set by no preset level (it costs nothing and is the original's)
        title = "Wreck Poses",
        key = 'remaster_wreck_poses',
        tip = "On (the original game's way): a unit's wreck keeps the pose the unit died in, a tank's turret turned where it pointed, a walker lying as it fell. Off: every wreck in its resting pose.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_wreck_poses"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's look 15, WorldPicture::SetHiddenOutlines: only what the player may see; none in the Original look
        title = "Hidden Unit Outlines",
        key = 'remaster_hidden_outlines',
        tip = "A faint outline in the army's colour where a unit is hidden behind trees or a hill: your own and allied units, and enemies in sight. Not in the Original look.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_hidden_outlines"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::lampsTeamColour (its request 50;, by request): not a quality step, so in no preset
        title = "Unit Glow Colour",
        key = 'remaster_lamp_colour',
        tip = "The faint glow of the units' own lights: in their army's colour, or in their faction's own (UEF blue whatever colour you play). Headlights and the rest keep their colours.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_lamp_colour"),
        custom = {
            states = {
                { text = "Faction colour", key = 0 },
                { text = "Team colour", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::headLampColour (its request 78; the test of 2026-11-13: "option for either or follow
        -- the color of your team color is best"): Team at first; the lamps are the remaster's, so in no preset
        title = "Head Lamp Colour",
        key = 'remaster_head_lamp_colour',
        tip = "The beams and lamps of the remastered units' head lights at night: a flashlight's white, the faction's own colour (UEF blue), or your army's colour.",
        type = 'toggle',
        default = 2,
        set = Look("remaster_head_lamp_colour"),
        custom = {
            states = {
                { text = "White", key = 0 },
                { text = "Faction colour", key = 1 },
                { text = "Team colour", key = 2 },
            },
        },
    },
    {
        -- ours (2026-11-13): the renderer's WorldPicture::SetAlliesPauseMarks; on = the original game's way (it
        -- marks every allied army's paused units); set by no preset level
        title = "Allies' Pause Marks",
        key = 'remaster_allies_pause_marks',
        tip = "On (the original game's way): the red pause mark shows on your allies' paused or switched-off units as on your own. Off: on your own units only.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_allies_pause_marks"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's HotMetal::softScorch (render 5d77cf6; requested: the remastered look the default, the old one kept)
        title = "Scorch Glow",
        key = 'remaster_scorch',
        tip = "A fresh scorch where a unit died, while its metal is still hot: Soft, a deep-red bed with bright cracks; Bright, the earlier orange-hot sheet. Needs Battle Effects on.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_scorch"),
        custom = {
            states = {
                { text = "Bright", key = 0 },
                { text = "Soft", key = 1 },
            },
        },
    },
    -- The renderer's looks from the big test (2026-11-01; render/world.h): each on by default, the earlier look kept
    -- as Off (requested: new looks are player options); in the preset levels by their costs (remasterPresets above).
    -- (ui/user/user_state.h LookSettings has which field of the world each sets.)
    {
        -- the renderer's Ocean::glitter
        title = "Ocean Glitter",
        key = 'remaster_ocean_glitter',
        tip = "The sun's glitter on the sea as a soft path of light round the sun's reflection, the water elsewhere calm. Off: the earlier glitter, the whole sea sparkling with single bright pixels.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_ocean_glitter"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's Ocean::nearSparkle (render 03fc92c; the pick)
        title = "Sea Sparkle",
        key = 'remaster_sea_sparkle',
        tip = "Small glints on the steepest wave faces you look down on, where they catch the sky, also where the camera looks. Off unless chosen: the sea looks calmer without them.",
        type = 'toggle',
        default = 0,
        set = Look("remaster_sea_sparkle"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::unitDetail (render 5ee436a; requested: a factory's side 'feels too low res')
        title = "Close-up Detail",
        key = 'remaster_unit_detail',
        tip = "A fine grain in remastered units' paint and relief, seen only at the nearest zoom where their textures are magnified; none at play zoom. Off: as before.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_unit_detail"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's Water::shoreSoak
        title = "Shore Soak",
        key = 'remaster_shore_soak',
        tip = "The ground under the shallow water drawn soaked and dark like the wet beach above it, so the water meets the shore. Off: the earlier look, the shallows bright past the wet band.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_shore_soak"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- ours as an option (2026-11-17): the renderer's WorldPicture::SetStrongWaterMirror (render 507b42ca; the user to
        -- the renderer: "Yes, default on"); off = the mirror as the remaster drew it before; set by no preset level
        title = "Land Mirrored in Water",
        key = 'remaster_land_mirror',
        tip = "On: without Ray Tracing the water mirrors the land and rocks beside it strongly, as the ray-traced mirror does. Off: the earlier look, where the water mirrors mostly the sky. With Ray Tracing on it changes nothing.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_land_mirror"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::waterFxMirror (its request 69, 2026-11-10; with the modern look, on maps with water)
        title = "Effects Mirrored in Water",
        key = 'remaster_water_mirror',
        tip = "The water mirrors blasts, fire, beams, tracers, trails and shield shells. Off: the water mirrors none of them, the earlier look. Needs the Remastered look; a small cost while a fight is over water.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_water_mirror"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's EnergyShields::bend and steadyUnits (with Energy Shields on)
        title = "Shield Bending",
        key = 'remaster_shield_bend',
        tip = "How much an energy shield bends what is behind it, as through glass. Subtle: a little, and units and buildings under it stay sharp. Full: everything behind it bent, the earlier look. Off: nothing bent. Needs Energy Shields on.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_shield_bend"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "Subtle", key = 1 },
                { text = "Full", key = 2 },
            },
        },
    },
    {
        -- the renderer's World::hullGlow (and hullReach, hullAir, hullEvenColours, hullShare from it: LookSettings)
        title = "Unit Glow at Night",
        key = 'remaster_unit_glow',
        tip = "How strongly the units' own lights glow at night. 100: the earlier glow, at full strength and reach, each army's colour as bright as its lamps say and crowded bases adding up.",
        type = 'slider',
        default = 75,
        set = function(key, value, startup)
            ConExecute("remaster_unit_glow " .. tostring(value / 100))
        end,
        update = Preview('remaster_unit_glow', 75),
        custom = {
            min = 0,
            max = 100,
            inc = 5,
        },
    },
    {
        -- the renderer's World::hazeMist (request 50; 2026-11-09: "an option we can adjust like unit glow").
        -- A taste setting: no preset level sets it (remasterPresets), and the original look has no haze of ours.
        title = "Haze & Mist",
        key = 'remaster_haze_mist',
        tip = "How much haze and mist the air holds in clear weather: the mist on low ground, the dust in the air, the haze the far land fades into. 100: as made. 0: clear air. 200: twice as thick. Fog, storms and snowfall are the weather's own and stay. The menu's flight follows it too.",
        type = 'slider',
        default = 100,
        set = function(key, value, startup)
            ConExecute("remaster_haze_mist " .. tostring(value / 100))
        end,
        update = Preview('remaster_haze_mist', 100),
        custom = {
            min = 0,
            max = 200,
            inc = 10,
        },
    },
    {
        -- the renderer's Post::sharpen
        title = "Sharpen",
        key = 'remaster_sharpen',
        tip = "Sharpens the picture's fine detail, the units' textures most, without halos. 0: no sharpening, the earlier picture. Not with an upscaler, which sharpens by itself.",
        type = 'slider',
        default = 50,
        set = function(key, value, startup)
            ConExecute("remaster_sharpen " .. tostring(value / 100))
        end,
        update = Preview('remaster_sharpen', 50),
        custom = {
            min = 0,
            max = 100,
            inc = 5,
        },
    },
    {
        -- the renderer's World::remasteredGate (with the modern look and the remastered effects)
        title = "Remastered Gateway",
        key = 'remaster_gateway',
        tip = "The quantum gateway's field remade. Off: the original's texture. Needs the Remastered look and Remastered Effects.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_gateway"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::warpInColours (its request 67, 2026-11-10; with the modern look and the remastered effects)
        title = "Warp-in in Faction Colours",
        key = 'remaster_warpin_colours',
        tip = "A commander warps in with its faction's colours: the shimmer on it and the flashes round it. Off: the earlier warp-in, the shield look on the commander and the game's blue flashes. Needs the Remastered look and Remastered Effects.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_warpin_colours"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::ghostLook (ui request 41)
        title = "Ghost Look",
        key = 'remaster_ghost_look',
        tip = "A structure queued or being placed shows as a see-through ghost with a brighter outline, as in the original game. Off: the earlier look, a solid model in one colour.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_ghost_look"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::guidePull
        title = "Guide over Grass",
        key = 'remaster_guide',
        tip = "A building's green outline and the placement guide drawn over the grass with a dark edge, easy to line up. Off: the earlier look, partly hidden in tall grass.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_guide"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::cloakLook
        title = "Cloak Look",
        key = 'remaster_cloak_look',
        tip = "A cloaked unit drawn as in the original game: a see-through shimmer in its faction's shield colour, its lights off. Off: drawn as an ordinary unit.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_cloak_look"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        -- the renderer's World::stealthLook (ours: the original shows nothing for radar stealth)
        title = "Stealth Veil",
        key = 'remaster_stealth_veil',
        tip = "Your own and allied units hidden from radar (their stealth on, or in a stealth field) wear a faint shimmering veil, so you see which are hidden. Off: as in the original game, no sign.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_stealth_veil"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
}

-- [birdsgrass] Birds and Grass (2026-12-09, a player's report on the live game: the birds and the grass drawn too big): two
-- parts of Ground Detail a player may leave out, World::wildlife (the birds, the gulls, the fireflies) and World::groundCover
-- (the grass blades and the low plants among them), in Ground & Weather (remasterSections). On by default; Off at the start
-- of a Vanilla game (ui/game/gamemain.lua); in no preset. One block of its own.
for _, item in {
    {
        title = "Birds",
        key = 'remaster_birds',
        tip = "Small flocks of birds over the woods and gulls over the shores, that scatter when fighting comes near, and fireflies at dusk. Part of Ground Detail. Off at the start of a Vanilla game.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_birds"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
    {
        title = "Grass",
        key = 'remaster_grass',
        tip = "Grass and low plants on the ground near the camera, pressed flat round units and buildings. Part of Ground Detail. Off at the start of a Vanilla game.",
        type = 'toggle',
        default = 1,
        set = Look("remaster_grass"),
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "<LOC _On>", key = 1 },
            },
        },
    },
} do
    table.insert(looks, item)
end

-- Ray Tracing's default (requested: every look on at its highest): On where the card can ray trace; where it
-- cannot, its one state, Off. Asked when it is read, as its states are (the card is known once a picture opened).
for _, item in looks do
    if item.key == 'remaster_ray_tracing' then
        item.default = nil
        setmetatable(item, { __index = function(t, k)
            if k == 'default' then return (moho64ui_RayTracingSupported() == false or RayTracingHeldForCard()) and 0 or 1 end  -- [gpuamd2]
        end })
    end
end

-- The Remastered tab (requested: the Video tab "getting kinda big ... keep the same theme/look"; the layout:
-- docs/ui-options-layout.md, its recommendation (a)): the looks above in sections under the game's own header rows (FAF's
-- Gameplay and Interface tabs have them). The Preset comes first (2026-11-11, the review's 4.2 item 11: the one
-- control that sets all the rest stood ten rows down), then from the screen down to the picture's finish. Display &
-- Performance's seven are the ones no preset level touches; every key a level sets is on this same tab, as the dialog needs
-- (optionslogic.SetValue changes only an option whose control is on the page shown). The prefs keep the options as one
-- flat table, not per tab (optionslogic.GetCurrent), so a player's values stay as they were. A look named in no
-- section goes under a last header "More" (none today: ui/tests/lobby.lua keeps it so).
local remasterSections = {
    { "Preset", { 'remaster_preset', 'remaster_look' } },
    { "Display & Performance", { 'remaster_frame_rate', 'remaster_fps_counter', 'remaster_low_latency', 'remaster_graphics_api', 'remaster_upscale',
                                 'remaster_temporal_upscale', 'remaster_frame_generation', 'remaster_gpu_driven' } },
    { "Sky & Light", { 'remaster_atmosphere', 'remaster_cloud_layout', 'remaster_storm_clouds', 'remaster_night_sky',
                       'remaster_haze_mist', 'remaster_soft_shadows', 'remaster_outside_shadows', 'remaster_ray_tracing' } },
    { "Ground & Weather", { 'remaster_rich_ground', 'remaster_ground_detail', 'remaster_grass', 'remaster_birds', 'remaster_snow_tracks',
                            'remaster_weather_effects', 'remaster_season' } },
    { "Water", { 'remaster_water_ripples', 'remaster_ocean_glitter', 'remaster_sea_sparkle', 'remaster_shore_soak',
                 'remaster_land_mirror', 'remaster_water_mirror' } },
    { "Effects & Battle", { 'remaster_effects', 'remaster_effects_quality', 'remaster_tracers', 'remaster_contrail_vapour', 'remaster_battle_effects',
                            'remaster_scorch', 'remaster_energy_shields', 'remaster_shield_bend', 'remaster_gateway',
                            'remaster_warpin_colours' } },
    { "Units & Readability", { 'remaster_unit_detail', 'remaster_unit_glow', 'remaster_lamp_colour', 'remaster_head_lamp_colour',
                               'remaster_hidden_outlines', 'remaster_ghost_look', 'remaster_guide', 'remaster_cloak_look',
                               'remaster_stealth_veil', 'remaster_wrecks_once_seen', 'remaster_wreck_poses',
                               'remaster_allies_pause_marks' } },
    { "Picture & Camera", { 'remaster_photo_look', 'remaster_sharpen', 'remaster_lens' } },
}
local function Header(title)  -- (the game's header row: its box unseen, only its title; "expected everywhere": FAF's)
    return { title = title, type = 'header', default = '', key = '' }
end
do
    local byKey, placed = {}, {}
    for _, item in looks do byKey[item.key] = item end
    local items, headerRows, states = {}, {}, {}
    -- "Go to Section" (the "drop down menus that open up different remaster options"): the game's own drop-down,
    -- its choice scrolls the tab to that section's header; it hides nothing (the presets and the command palette
    -- need every row there). Nothing of it is applied (no set); each time the tab is made it shows the first section.
    local gotoItem = {
        title = "Go to Section",
        key = 'remaster_goto_section',
        tip = "Scrolls this tab to the chosen section.",
        type = 'toggle',
        default = 1,
        remasterNotSearched = true,  -- (the command palette leaves it out: ui/data/lua/palette.lua)
        custom = { states = states },
        update = function(control, value)
            local row = headerRows[value]
            -- the combo's group, the row's box, the dialog's grid (FAF's CreateOption)
            local grid = row and control:GetParent() and control:GetParent():GetParent()
            grid = grid and grid:GetParent()
            if grid and grid.ScrollSetTop then grid:ScrollSetTop('Vert', row) end
        end,
    }
    gotoItem.init = function()
        if gotoItem.change and gotoItem.control then gotoItem.change(gotoItem.control, 1, true) end
    end
    table.insert(items, gotoItem)
    local function Section(title, keys)
        table.insert(items, Header(title))
        table.insert(states, { text = title, key = table.getn(states) + 1 })
        headerRows[table.getn(states)] = table.getn(items)
        for _, item in keys do
            table.insert(items, item)
            placed[item.key] = true
        end
    end
    for _, section in remasterSections do
        local keys = {}
        for _, key in section[2] do
            if byKey[key] and not placed[key] then table.insert(keys, byKey[key]) end
        end
        Section(section[1], keys)
    end
    local more = {}
    for _, item in looks do
        if not placed[item.key] then table.insert(more, item) end
    end
    if table.getn(more) > 0 then Section("More", more) end
    options.remaster = { title = "Remastered", key = 'remaster', items = items }
    local at = table.getn(optionsOrder) + 1
    for i, key in optionsOrder do
        if key == 'video' then at = i + 1 end
    end
    table.insert(optionsOrder, at, 'remaster')
end

-- The tab the Options dialog shows chosen, as a click on its button chooses it (Video's "Show" button; the command
-- palette finds the buttons the same way). A frame later: the button that asks is a row of the page this replaces.
function RemasterShowOptionsTab(key)
    local tabData = options[key]
    ForkThread(function()
        WaitFrames(1)
        local tab = false
        GetFrame(0):ApplyFunction(function(control)
            if not tab and control.tabData == tabData and control.OnClick and not control:IsHidden() then tab = control end
        end)
        if tab then tab:OnClick() end
    end)
end

-- Colour Vision (ours, the Interface tab;, by request): the armies' colours, where the player sees them, from a
-- palette that stays apart for a kind of colour blindness (the host's GetArmiesTable colours, a unit's teamColor, the
-- strategic icons and the minimap; ui/user/session_bindings.cpp, ColorVisionColor, has the palettes and their source).
-- Off is the original's colours. Only what is seen: the simulation keeps its army colours (a marker ping still sends the
-- army's own colour: our hook of /lua/ui/game/ping.lua), so a replay is the same either way. FAF's GetArmiesTable is
-- a copy renewed every 4 seconds (/lua/ui/override/ArmiesTable.lua): what reads it (chat names, the unit panel) takes
-- the new colours within that; the strategic icons and the minimap at once. The score board laid its colour bars when
-- it was made: they are given the new colours here, at once (the host's own colours, not FAF's copy; not a defeated
-- army's black, and not while the team colour button has them).
function RemasterRecolourScoreBoard()  -- (also for the tests)
    local score = __modules and __modules['/lua/ui/game/score.lua']
    if not (score and score.controls and score.controls.armyLines and moho64ui_ColorVision and moho64ui_ArmyColors) then
        return
    end
    local _, teamColors = moho64ui_ColorVision()
    if teamColors then return end
    for _, line in score.controls.armyLines do
        local _, seen
        if line.armyID and line.armyID > 0 then _, seen = moho64ui_ArmyColors(line.armyID) end
        if line.color and not line.OOG and seen then
            line.color:SetSolidColor(seen)
        end
    end
end
-- (ours under a header of their own: after FAF's last header, "Casting tools", they looked as if they belonged to it)
table.insert(options.ui.items, Header("FA Remastered"))
table.insert(options.ui.items, {
    title = "Colour Vision",
    key = 'remaster_color_vision',
    tip = "The armies' colours from a palette that stays apart for colour blindness: on units' icons, the minimap, the score board, chat names and the unit panel. Deuteranopia and Protanopia are the red-green kinds, Tritanopia the blue-yellow one; High Contrast stays apart for all of them at once. Off: the game's own colours. Only your screen changes.",
    type = 'toggle',
    default = 0,
    set = function(key, value, startup)
        ConExecute("remaster_color_vision " .. tostring(value))
        RemasterRecolourScoreBoard()
    end,
    custom = {
        states = {
            { text = "<LOC _Off>", key = 0 },
            { text = "Deuteranopia (red-green)", key = 1 },
            { text = "Protanopia (red-green)", key = 2 },
            { text = "Tritanopia (blue-yellow)", key = 3 },
            { text = "High Contrast", key = 4 },
        },
    },
})

-- The original's path preview, which it has and never shows (requested: "try it first ... I want to see it in
-- action first"): while Shift is held, with the order lines, a line with an arrowhead from the largest selected unit
-- (from its last order) to the place under the mouse, in the colour of the order a click there would give. The exe
-- draws it when its console variable ui_DrawPathPreview is on, which nothing sets (ui/user/user_units.cpp
-- WorkOutPathPreview). Interface tab, off unless chosen.
table.insert(options.ui.items, {
    title = "Path Preview",
    key = 'remaster_path_preview',
    tip = "While Shift is held, an arrow from your selected units' last order to the mouse, in the colour of the order a click there would give.",
    type = 'toggle',
    default = 0,
    set = function(key, value, startup)
        ConExecute("ui_DrawPathPreview " .. tostring(value))
    end,
    custom = {
        states = {
            { text = "<LOC _Off>", key = 0 },
            { text = "<LOC _On>", key = 1 },
        },
    },
})

-- [no-dead-row] (2026-12-11) No "Score Screen Extras" row: nothing on the original game's score screen read it, so
-- it changed nothing. It comes back with the score screen's own graphs, wired to our code.

-- (2026-12-05: the Key Bindings import from another game client's profile is left out of Reforged, by request:
-- no code of M28 or FAF used or named)

-- What plays behind the main menu (approved the flight on 2026-11-08: docs/ui-menuflight.md; the ui chat's lead
-- put both here, on the Interface tab, until the Remaster options are laid out anew): the live flight over a staged
-- battle on Seton's Clutch Remastered (the default; without that map: Dusk), the evening flight over the stock map as
-- before, or one still picture. Live: the main menu changes at once. And the battle's sound: none (the original's menu
-- played music only, the default) or heard from afar.
-- The automatic crash report (ours; ui/user/report.cpp AutoCrashReport; 2026-11-15: "a background thing that
-- can be disabled in settings"). Read by the main menu's hook when the menu is made (the profile's value: nothing is
-- sent to the program by `set`).
table.insert(options.ui.items, {
    title = "Crash Reports",
    key = 'remaster_crash_reports',
    tip = "On: when the game stopped with a fault or did not close properly (a freeze, a forced close), its next start writes a report as one zip onto your Desktop (the logs, the fault's dump with your user name hidden, the replay, your settings) and says so on the main menu. Nothing is sent anywhere: you decide whether to pass it on. Off: no report is written by itself; the console's remaster_report still writes one.",
    type = 'toggle',
    default = 1,
    set = function(key, value, startup) end,
    custom = {
        states = {
            { text = "<LOC _Off>", key = 0 },
            { text = "<LOC _On>", key = 1 },
        },
    },
})
table.insert(options.ui.items, {
    title = "Menu Background",
    key = 'remaster_menu_background',
    tip = "What plays behind the main menu: a cinematic flight over a staged battle on Seton's Clutch Remastered, the earlier evening flight over the original map, or a still picture (the lightest).",
    type = 'toggle',
    default = 'flight',
    set = Look("remaster_menu_background"),
    custom = {
        states = {
            { text = "Remastered Flight", key = 'flight' },
            { text = "Original Dusk", key = 'dusk' },
            { text = "Still", key = 'still' },
        },
    },
})
table.insert(options.ui.items, {
    title = "Menu Battle Sound",
    key = 'remaster_menu_sound',
    tip = "The menu flight's battle heard from afar under the music, or not at all (the original's menu played music only). From the battle's next start.",
    type = 'toggle',
    default = 'off',
    set = Look("remaster_menu_sound"),
    custom = {
        states = {
            { text = "<LOC _Off>", key = 'off' },
            { text = "Distant", key = 'distant' },
        },
    },
})

-- The game's own graphics settings drive the renderer (Fidelity, Shadow Fidelity, Anti-Aliasing,
-- Level Of Detail, Texture Detail; ui/user/keymap.cpp) and mean what they say (by request), so a player
-- who has never chosen starts at the full look: their defaults are raised to the highest. The
-- anti-aliasing choices are the renderer's (Off, 2, 4).
-- Options the remastered picture does its own way are left out of the menu (the renderer's answer
-- to ui request 24, 2026-10-16): Shadow Resolution (Shadow Fidelity sets the shadows' size),
-- Shadow render distance (the shadows cover every zoom) and Render Sky (the sky lights the scene;
-- without it the picture is wrong, not faster).
-- Vertical Sync and Frametime as well (2026-11-09, the review): they and the Remastered tab's Frame Rate set the
-- same frame pacing (ui/user/keymap.cpp, SC_VERTICALSYNC / SC_FRAMETIMECLAMP / REMASTER_FRAME_RATE). The game's two
-- send only on OK, ours also at the start, so a change on the Video tab held until the next start and then fell
-- back to Frame Rate's. Frame Rate has both (Vertical Sync; Uncapped or a limit), so it is the one place.
local leftOut = { shadow_resolution = true, shadow_render_distance = true, render_skydome = true, vsync = true, frametime = true }
for i = table.getn(options.video.items), 1, -1 do
    if leftOut[options.video.items[i].key] then
        table.remove(options.video.items, i)
    end
end
-- Video is the game's own again; where our looks were, a signpost to their tab (the game's 'button' row)
table.insert(options.video.items, Header("FA Remastered"))
table.insert(options.video.items, {
    title = "Picture options: the Remastered tab",
    key = 'remaster_show_tab',
    tip = "FA Remastered's own picture options (the Remastered Preset, sky, water, effects, units and more) are in the Remastered tab, next to this one.",
    type = 'button',
    default = 0,
    remasterNotSearched = true,
    set = function(key, value, startup) end,
    update = function(control, value) RemasterShowOptionsTab('remaster') end,
    custom = { text = "Show" },
})

-- The Fidelity Presets as the game's, but without Render Sky (left out above), and with Bloom
-- Render on at High and Ultra: the glow belongs to the full modern look (the game's presets turn
-- it off at every level).
local function SetPreset(control, value)
    local logic = import("/lua/options/optionslogic.lua")
    local aa = GetAntiAliasingOptions()
    local aaHigh, aaMedium = 0, 0
    if table.getn(aa) > 0 then
        aaHigh = aa[table.getn(aa)]
        aaMedium = aa[math.ceil(table.getn(aa) / 2)]
    end
    local presets = {
        [0] = { {'fidelity', 0}, {'shadow_quality', 0}, {'texture_level', 2}, {'antialiasing', 0}, {'level_of_detail', 0}, {'bloom_render', 0} },
        [1] = { {'fidelity', 1}, {'shadow_quality', 1}, {'texture_level', 1}, {'antialiasing', 0}, {'level_of_detail', 1}, {'bloom_render', 0} },
        [2] = { {'fidelity', 2}, {'shadow_quality', 2}, {'texture_level', 0}, {'antialiasing', aaMedium}, {'level_of_detail', 2}, {'bloom_render', 1} },
        [3] = { {'fidelity', 2}, {'shadow_quality', 3}, {'texture_level', 0}, {'antialiasing', aaHigh}, {'level_of_detail', 2}, {'bloom_render', 1} },
    }
    for _, pair in presets[value] or {} do
        logic.SetValue(pair[1], pair[2], true)
    end
end

for _, item in options.video.items do
    if item.key == 'fidelity_presets' then item.update = SetPreset
    elseif item.key == 'bloom_render' then item.default = 1  -- (the game's: off; the renderer's look has it on)
    elseif item.key == 'fidelity' then item.default = 2
    elseif item.key == 'shadow_quality' then item.default = 3
    elseif item.key == 'level_of_detail' then
        item.default = 2
        -- [lodextreme] (engine batch 4, E23) Extreme: the models' finer levels kept twice as far (the renderer's mesh
        -- detail 2; ui/user/keymap.cpp SC_CAMERASCALELOD 3). In no preset. Not offered in a Vanilla game.
        if item.custom and item.custom.states and table.getn(item.custom.states) == 3
                and not import("/moho64ui/reforged/mode.lua").Vanilla() then
            table.insert(item.custom.states, { text = "Extreme", key = 3 })
        end
    elseif item.key == 'texture_level' then item.default = 0  -- (High)
    elseif item.key == 'antialiasing' then
        item.default = 4
        item.custom.states = {
            { text = "<LOC OPTIONS_0029>Off", key = 0 },
            { text = "2", key = 2 },
            { text = "4", key = 4 },
        }
    end
end

-- [bloomrow] (engine batch 4, E23) Bloom Intensity, under Bloom Render, where the game's own list has none: the renderer's
-- glow strength (ren_BloomBlurKernelScale = the row / 10; 15 is the renderer's own 1.5). It acts only with Bloom on.
-- Not offered in a Vanilla game.
do
    local at, has = nil, false
    for i, item in options.video.items do
        if item.key == 'bloom_render' then at = i end
        if item.key == 'bloom_intensity' then has = true end
    end
    if at and not has and not import("/moho64ui/reforged/mode.lua").Vanilla() then
        table.insert(options.video.items, at + 1, {
            title = "Bloom Intensity",
            key = 'bloom_intensity',
            tip = "How strongly bright things glow: 10 almost none, 15 as made, 17 brighter. Only with Bloom Render on.",
            type = 'slider',
            default = 15,
            set = function(key, value, startup)
                ConExecute("ren_BloomBlurKernelScale " .. tostring(value / 10))
            end,
            custom = { min = 10, max = 17, inc = 1 },
        })
    end
end

-- The simulation's order for a new game that has no lobby (a campaign operation; the lobby's own option
-- "Simulation Order" decides for a skirmish or a network game): 2026-10-31, multicore option 2, our own order for
-- new games by default. Read at the launch (ui/app/game_session.cpp LaunchSinglePlayer). Replays play in their own.
-- (under a header of its own, as ours in the Interface tab: after FAF's "Cursor features" it looked as one of them)
table.insert(options.gameplay.items, Header("FA Remastered"))
table.insert(options.gameplay.items, {
    title = "Simulation Order for New Games",
    key = 'remaster_sim_order',
    tip = "How a new campaign operation works out each moment. Remastered: FA Remastered's own order, made to use many processor cores. Original: the original game's order. Both are exact; a skirmish takes the lobby's own choice, a replay the order it was recorded in.",
    type = 'toggle',
    default = 'parallel',
    custom = {
        states = {
            { text = "Remastered", key = 'parallel' },
            { text = "Original", key = 'original' },
        },
    },
})
-- [campcap] (TODO 114, 2026-12-26, players' wish) The player's own unit limit in a campaign operation; the original's is 500 and an
-- operation's script sets only the other armies'. Read at the launch (singleplayerlaunch.lua's hook), applied by the simulation
-- (data/fixes-stock/hook/lua/simInit.lua) to the player's army alone, and kept in the operation's saves and replay.
table.insert(options.gameplay.items, {
    title = "Unit Limit in Campaign Operations",
    key = 'reforged_campaign_units',
    tip = "How many units you may have at once in a new campaign operation. The original game's limit is 500. The enemies and allies keep theirs.",
    type = 'toggle',
    default = 500,
    set = function(key, value, startup) end,
    custom = {
        states = {
            { text = "500", key = 500 },
            { text = "750", key = 750 },
            { text = "1000", key = 1000 },
            { text = "1500", key = 1500 },
        },
    },
})

-- [campaignmods] (2027-01-02) Whether a new campaign operation loads the game mods selected in the Mods menu:
-- off, the original's behavior (the campaign's own Campaign Branch balance only); on, the Campaign Branch first and
-- then the selected game mods, the same list skirmish loads. Read at the launch (mods.lua GetCampaignMods).
table.insert(options.gameplay.items, {
    title = "Mods in Campaign Operations",
    key = 'reforged_campaign_mods',
    tip = "Whether a new campaign operation loads the game mods selected in the Mods menu. On: the same game mods as skirmish, on top of the campaign's own balance. Off: only the campaign's own balance, as in the original.",
    type = 'toggle',
    default = 0,
    set = function(key, value, startup) end,
    custom = {
        states = {
            { text = "<LOC _Off>", key = 0 },
            { text = "<LOC _On>", key = 1 },
        },
    },
})

-- A look of the Remastered Preset changed by hand: the preset shows Custom once that look is no longer its level's (the
-- design's optional step, docs/ui-options-layout.md 4.2; as the game's own Fidelity, Shadow Fidelity and Render Sky set
-- Fidelity Presets to Custom from their `update`: FAF's /lua/options/options.lua, with optionslogic.SetValue(key, 4, true)).
-- The dialog calls an item's `update` when the player chooses in its drop-down (combo.OnClick without skipUpdate) or lets
-- go of / drags its slider (OnValueSet, OnScrub: FAF's /lua/ui/dialogs/options.lua); the preset's own setting goes through
-- SetValue with skipUpdate, or for a slider through OnValueSet (SetRemasterPreset), which `presetSetting` lets pass. A look
-- set back to the level's value leaves the preset as it is then (Custom stays Custom, as the game's).
function RemasterPresetLookChanged(key, value)  -- (also for the tests)
    if presetSetting then return end
    local logic = import("/lua/options/optionslogic.lua")
    local preset = logic.FindOptionItem('remaster_preset')
    local combo = preset and preset.control
    if not combo or IsDestroyed(combo) or not combo.keyMap then return end
    local level = combo.keyMap[combo:GetItem()]
    local values = RemasterPresetValues(level)
    if values and values[key] ~= nil and values[key] ~= value then
        logic.SetValue('remaster_preset', 5, true)
    end
end
do
    local levelKeys = remasterPresets[4]
    for _, tabKey in optionsOrder do
        for _, item in (options[tabKey] and options[tabKey].items) or {} do
            if type(item.key) == 'string' and levelKeys[item.key] ~= nil and not item.remasterPresetWatched then
                local own, key = item.update, item.key
                item.remasterPresetWatched = true
                item.update = function(control, value)
                    if own then own(control, value) end
                    RemasterPresetLookChanged(key, value)
                end
            end
        end
    end
end

-- [supcom-fork] Reforged's in-game information and helpers (ours, 2026-12-01; the QoL list's part B), under a header
-- of their own in the Interface tab. Each is on at first, but the upgrades on one bar (off since 2026-12-09). Read
-- where they work: /moho64ui/reforged/hud.lua (score board, economy panel, stall warning, Notify), paint.lua (map
-- painting), our hooks of orders.lua (hotkey labels) and construction.lua (upgrades on one bar); the range rings and
-- the icon size are the engine's console variables.
do
    local function Toggle(title, key, tip, set)
        return {
            title = title, key = key, tip = tip, type = 'toggle', default = 1,
            set = set or function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        }
    end
    local items = options.ui.items
    table.insert(items, Header("Reforged"))
    table.insert(items, Toggle("Score Board", 'reforged_score_board',
        "Under the score panel: your own and your allies' mass and energy income, units, army value and kills (every army's for an observer and in a replay). Enemies show only their score, above."))
    -- ([scoretable] 2026-12-30, TODO 298: /moho64ui/reforged/scoretable.lua; not offered in a Vanilla game)
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local one = Toggle("Score Table", 'reforged_score_table',
            "One: a single table at the top right with everything: clock, speed, units, and a line for each player with the score and, for you and your allies, units, army value, kills, mass and energy. With many players it is short and opens while the mouse is over it. One, always full: the same table never short, unless it would cover the buttons at the top middle. Two: the original game's list of players with the Score Board under it. With the Score Board off there is only the original game's list.")
        one.default = 'one'
        one.custom.states = { { text = "One", key = 'one' }, { text = "One, always full", key = 'full' }, { text = "Two", key = 'two' } }
        table.insert(items, one)
    end
    table.insert(items, Toggle("Economy Panel", 'reforged_economy_panel',
        "Under the economy bar: your mass extractors by tier, how many are upgrading, and buttons that upgrade idle tech 1 or tech 2 extractors: one a click, five with Shift and a click, the nearest to your commander first, and only while your spare mass and energy can carry the upgrade."))
    -- (PR-67, 2026-12-19: the economy panel's Upgrade T1 / Upgrade T2 buttons on their own: on by default, as they have been)
    table.insert(items, Toggle("Extractor Upgrade Buttons", 'reforged_extractor_buttons',
        "The Upgrade T1 and Upgrade T2 buttons of the Economy Panel: a click upgrades one idle extractor of that tier, Shift and a click five. Off: the panel only counts your extractors and no click upgrades them (an extractor still upgrades from the build menu and its hotbuild key)."))
    -- ([ui3] 2026-12-11, F-ui-062) the mass fabricator panel; not offered in a Vanilla game
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        table.insert(items, Toggle("Fabricator Panel", 'reforged_fabricator_panel',
            "At the top of the screen while you have a mass fabricator: how many run and how many are switched off, the energy they would all draw, what they draw now and the mass they make. The arrow under it hides it; drag it with the middle mouse button to move it. Also a key in Key Bindings."))
    end
    table.insert(items, Toggle("Stall Warning", 'reforged_stall_warning',
        "A sound and a note when mass or energy runs out while more is wanted than comes in (at most every 15 seconds)."))
    table.insert(items, Toggle("Notify", 'reforged_notify',
        "A note when an ally's commander starts, finishes or stops an upgrade. In the chat: /notify on or /notify off."))
    table.insert(items, Toggle("Map Painting", 'reforged_map_paint',
        "Hold Ctrl and Alt and drag with the right mouse button to draw on the map: your allies see it, and so does the replay. Ctrl, Alt and a right click wipes your drawings. Off: you draw nothing and see nobody's."))
    table.insert(items, Toggle("Hotkey Labels", 'reforged_hotkey_labels',
        "Each order button shows the key that gives its order, and each build icon its hotbuild key (from the Hotkey Preset and your own keys: press it again for the next tier), from your key bindings.",
        -- ([ui-58 follow-up] 2026-12-11) shown or taken off at once, not at the next selection: the labels made again
        -- once the value is saved (`set` runs before that; /moho64ui/reforged/hotkeys.lua RefreshLabels)
        function(key, value, startup)
            if startup then return end
            ForkThread(function()
                WaitSeconds(0.1)
                local ok, why = pcall(function() import('/moho64ui/reforged/hotkeys.lua').RefreshLabels() end)
                if not ok then WARN("Reforged: the hotkey labels: " .. tostring(why)) end
            end)
        end))
    -- (2026-12-09, a long-time player: single keys, presets and keys of one's own; /moho64ui/reforged/hotkeys.lua.
    -- `set` runs before the options are saved, so the value goes in; at the program's start it is only noted. Not
    -- offered in a Vanilla game: each game has a state of its own, which reads this file anew)
    local reforgedHotkeys = not import('/moho64ui/reforged/mode.lua').Vanilla()
    if reforgedHotkeys then table.insert(items, {
        title = "Hotkey Preset",
        key = 'reforged_hotkeys',
        tip = "Which keys build. Original: the game's own keys, no hotbuild. Community: the game's own keys as the community version of the game revised them (Alt-R reclaim labels, G spread orders), no hotbuild. Reforged (Alt): Alt and a letter builds (Alt-E an extractor). Reforged (single key): the letter alone builds while the selection can build something of its family (E an extractor, at a factory E an engineer), and gives its order otherwise; Alt and the letter always gives the order (Alt-E Reclaim). Hotbuild: the classic hotbuild keyboard (W factory, S extractor, F power, M upgrade...; at a factory the rows are tech 1, 2 and 3), Q Patrol, A Reclaim, Z Repeat build, Tab Pause, Esc Stop. Alternative hotbuild: the community's other hotbuild keyboard (Z factory, X extractor, C power, G point defense or the selected buildings' upgrade...; at a factory each letter a role, the highest tier first), W Move, R Attack, Q Reclaim, T Repair, Esc Stop, Tab Pause. Key Bindings (F1) shows every key and lets you put any of them on any key. Reforged games only: a Vanilla game keeps the game's own keys. WASD camera: Reforged (Alt) with W, A, S and D moving the camera (up, left, down, right) while held; the orders those keys had move: Attack to G, Stop to X, Dive to K, Zoom Out to J (each with its Shift twin).",
        type = 'toggle',
        default = 'alt',
        set = function(key, value, startup)
            local ok, why = pcall(function() import('/moho64ui/reforged/hotkeys.lua').SetPreset(value, startup) end)
            if not ok then WARN("Reforged hotkeys: the preset: " .. tostring(why)) end
        end,
        custom = {
            states = {
                { text = "Original", key = 'original' },
                -- ([Q3-keys] 2026-12-11: the community's default keys, /moho64ui/reforged/hotkeys.lua)
                { text = "Community", key = 'community' },
                { text = "Reforged (Alt)", key = 'alt' },
                { text = "Reforged (single key)", key = 'single' },
                -- ([hotbuild layout] 2026-12-10: the classic hotbuild keyboard, /moho64ui/reforged/hotkeys.lua)
                { text = "Hotbuild", key = 'hotbuild' },
                -- ([Q3-ui2] 2026-12-11: the community's alternative hotbuild keyboard, /moho64ui/reforged/hotkeys.lua)
                { text = "Alternative hotbuild", key = 'alternative' },
                -- (PR-69, 2026-12-19: the camera on W A S D; the orders those keys had move: /moho64ui/reforged/hotkeys.lua)
                { text = "WASD camera", key = 'wasd' },
            },
        },
    }) end
    if reforgedHotkeys then table.insert(items, {
        title = "Key Bindings",
        key = 'reforged_key_bindings',
        tip = "Every key action with its keys: choose a preset, put any action or hotbuild family on any key (what the key did before is shown first), or reset to the preset. In a game also F1.",
        type = 'button',
        default = 0,
        remasterNotSearched = true,
        set = function(key, value, startup) end,
        update = function(control, value)
            local ok, why = pcall(function() import('/lua/ui/dialogs/keybindings.lua').CreateUI() end)
            if not ok then WARN("Reforged hotkeys: Key Bindings: " .. tostring(why)) end
        end,
        custom = { text = "Open" },
    }) end
    -- (2026-12-09, fix 39: off unless chosen, under a key of its own; our construction.lua hook says why)
    local oneBar = Toggle("Commander Upgrades on One Bar", 'reforged_upgrades_all_slots',
        "A commander's upgrades of every slot (both arms and the back) show together, whichever slot tab is chosen. "
        .. "Off: each slot tab lists its own slot's upgrades, as in the original game.")
    oneBar.default = 0
    table.insert(items, oneBar)
    table.insert(items, Toggle("Range Rings Under the Mouse", 'reforged_rings_all',
        "The weapon and intel range rings of any unit under the mouse: an enemy's and an ally's too, not only your own.",
        function(key, value, startup) ConExecute("range_RenderHighlightedAll " .. tostring(value)) end))
    -- (requested: an interface scale: the whole interface bigger for 1440p and 4K screens;
    -- the program draws it bigger and keeps the text sharp, maui/interface_scale.h. Taken up at once: the interface is
    -- laid out again, as after a window's resize; the program also reads it at its start)
    table.insert(items, {
        title = "Interface Scale",
        key = 'reforged_ui_scale',
        tip = "The size of the whole interface: menus, the panels and the text. Bigger suits 1440p and 4K screens; the text stays sharp.",
        type = 'toggle',
        default = 1,
        set = function(key, value, startup)
            -- (not at the start: the program has read the option already, and the command line's --ui-scale goes first)
            if startup then return end
            if moho64ui_SetInterfaceScale and type(value) == 'number' then moho64ui_SetInterfaceScale(value) end
        end,
        custom = {
            states = {
                { text = "100%", key = 1 },
                { text = "125%", key = 1.25 },
                { text = "150%", key = 1.5 },
                { text = "175%", key = 1.75 },
                { text = "200%", key = 2 },
                { text = "250%", key = 2.5 },
            },
        },
    })
    -- ([iconsize] 2026-12-10, a player's report on the live ui-53: the icons too small, worst on large monitors. The
    -- engine now draws them this many times the screen's own size (1440 lines 1.33, 2160 lines 2), so
    -- every step makes them bigger on every screen; until then the larger of the two, and 150% did nothing on 4K.)
    table.insert(items, {
        title = "Strategic Icon Size",
        key = 'reforged_icon_scale',
        tip = "The size of the units' strategic icons when zoomed out, on top of the size for your screen: 1440p and 4K screens already show them bigger. 100% is the original game's size on a 1080p screen.",
        type = 'toggle',
        default = 1,
        set = function(key, value, startup) ConExecute("ui_StrategicIconScale " .. tostring(value)) end,
        custom = {
            states = {
                { text = "100%", key = 1 },
                { text = "125%", key = 1.25 },
                { text = "150%", key = 1.5 },
                { text = "175%", key = 1.75 },
                { text = "200%", key = 2 },
                { text = "250%", key = 2.5 },
                { text = "300%", key = 3 },
            },
        },
    })
    table.insert(items, {
        title = "Mass Marker Size",
        key = 'reforged_deposit_scale',
        tip = "The size of the mass and hydrocarbon markers seen from far up.",
        type = 'toggle',
        default = 1,
        set = function(key, value, startup) ConExecute("ui_DepositIconScale " .. tostring(value)) end,
        custom = {
            states = {
                { text = "100%", key = 1 },
                { text = "150%", key = 1.5 },
                { text = "200%", key = 2 },
                { text = "300%", key = 3 },
            },
        },
    })
    -- ([selectthreshold] 2026-12-11, a player's report on ui-56: "Units often fail to be selected". How many pixels from
    -- a unit's box a click still selects it: for play, while the reclaim order is chosen, in a replay. Reforged games
    -- only: /moho64ui/reforged/selectthreshold.lua applies the one that counts at each game's start and as the
    -- command mode changes, and lets a click slip twice that far; a Vanilla game keeps the engine's own 10 and no
    -- slip. `set` gets the value before it is saved.)
    for _, row in {
        { "Selection Threshold", 'reforged_select_threshold', 10, 40,
          "How many pixels from a unit a click still selects it. Higher makes units easier to click, most on big screens; among several in reach the one nearest the mouse is chosen. A click whose mouse moves a little while the button is down (up to twice this) and boxes no unit still selects where it was pressed. Reforged games only." },
        { "Reclaim Selection Threshold", 'reforged_select_threshold_reclaim', 10, 40,
          "The same while the reclaim order is chosen: how many pixels from a unit or wreck the click still takes it. Reforged games only." },
        { "Replay Selection Threshold", 'reforged_select_threshold_replay', 20, 80,
          "The same while watching a replay. Reforged games only." },
    } do
        local title, key, default, max, tip = row[1], row[2], row[3], row[4], row[5]
        table.insert(items, {
            title = title, key = key, tip = tip, type = 'slider', default = default,
            set = function(key, value, startup)
                if startup then return end
                local ok, why = pcall(function() import('/moho64ui/reforged/selectthreshold.lua').Apply(key, value) end)
                if not ok then WARN("Selection threshold: " .. tostring(why)) end
            end,
            custom = { min = 8, max = max, inc = 2 },
        })
    end
end

-- [cmdring] (ours, 2026-12-11) Commander Highlight, in the Interface tab under the Reforged rows: a gold ring of our own
-- drawing around every commander's strategic icon, own and enemy (support commanders keep the plain icon they share
-- with it: the engine tells them apart by category, render/icons.cpp), and with "Icon and Ground" a gold ring on the
-- ground under a commander seen close up. The engine's console variable ui_CommanderHighlight; at each game's start
-- the gamemain.lua hook sets it again (Off in a Vanilla game).
do
    table.insert(options.ui.items, {
        title = "Commander Highlight",
        key = 'reforged_commander_highlight',
        tip = "A gold ring around every commander's strategic icon, yours and the enemy's, so the commander stands out from support commanders, which keep the plain icon. Icon and Ground: also a gold ring on the ground under a commander seen close up. Reforged games only.",
        type = 'toggle',
        default = 1,
        set = function(key, value, startup)
            local vanilla = false
            pcall(function() vanilla = import('/moho64ui/reforged/mode.lua').Vanilla() end)
            if vanilla or (value ~= 0 and value ~= 1 and value ~= 2) then value = vanilla and 0 or 1 end
            ConExecute("ui_CommanderHighlight " .. tostring(value))
        end,
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "Icon", key = 1 },
                { text = "Icon and Ground", key = 2 },
            },
        },
    })
end

-- [supcom-fork] Ctrl-Assist Copies Orders (ours, 2026-12-11; /moho64ui/reforged/distribute.lua, our commandmode.lua
-- hook): engineers told to assist one of your engineers while Ctrl is held copy its orders instead. Off at first.
do
    table.insert(options.ui.items, {
        title = "Ctrl-Assist Copies Orders",
        key = 'reforged_ctrl_assist_copy',
        tip = "Engineers told to assist one of your engineers while Ctrl is held copy its orders instead (their own orders are cleared first). Engineers and Select: the engineer copied is added to the selection too. Reforged games only.",
        type = 'toggle',
        default = 0,
        set = function(key, value, startup) end,
        custom = {
            states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "Engineers", key = 1 },
                { text = "Engineers and Select", key = 2 },
            },
        },
    })
end

-- [fatboychoice] (ours, 2026-12-09, game ui-51; requested: the Fatboy's community model made each player's own choice, the
-- original's model by default) The Fatboy's model in the Video tab, among the game's own graphics rows (before our header):
-- the original game's own (the default) or the community-made one by mochegonni (data/art, mounted at /reforged-art;
-- data/art/display_models.bp). Only the player's own picture: the simulation poses the game's own skeleton for every
-- player and replay (render/display_models.h). The program takes it from the next map opened (ui/user/keymap.cpp,
-- reforged_display_model; LookSettings::displayModels). Not offered in a Vanilla game, which draws the game's own
-- (each game has a state of its own, which reads this file anew; the program also leaves it out there).
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local row = {
            title = "Fatboy Model",
            key = 'reforged_fatboy_model',
            tip = "The look of the UEF's Fatboy. Original: the game's own model. Community: the Fatboy remade by mochegonni, a member of the Reforged community. Only your own picture changes: the Fatboy fights the same, and other players and replays show the model each viewer chose. From the next game (or map) on.",
            type = 'toggle',
            default = 'original',
            set = function(key, value, startup)
                ConExecute("reforged_display_model fatboy " .. (value == 'community' and "1" or "0"))
            end,
            custom = {
                states = {
                    { text = "Original", key = 'original' },
                    { text = "Community (by mochegonni)", key = 'community' },
                },
            },
        }
        local items = options.video.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.type == 'header' and item.title == "FA Remastered" then at = i break end
        end
        table.insert(items, at, row)
        -- [painted] (ours, 2027-01-02, game ui-116) The maps' new look: the whole ground painted from its own hills, cliffs and
        -- shores (render/ground_paint.h). On unless the player turns it off; only the picture, and at once, in a game too.
        table.insert(items, at, {
            title = "Painted Maps",
            key = 'reforged_painted_maps',
            tip = "The new look of the maps: the whole ground painted from the map's own hills, cliffs and shores, with its own colors. Off: the original's repeated ground textures. Only your own picture changes, at once, during a game too. Vanilla games keep the original's ground.",
            type = 'toggle',
            default = 'on',
            set = function(key, value, startup)
                ConExecute("remaster_painted_ground " .. (value == 'off' and "0" or "1"))
            end,
            custom = {
                states = {
                    { text = "<LOC _Off>", key = 'off' },
                    { text = "<LOC _On>", key = 'on' },
                },
            },
        })
    end
end

-- [cmd] (2026-12-11, task AQ item 4) Ring-building's choices on the Gameplay tab (/moho64ui/reforged/ring.lua): what an
-- assist order or the cap key puts round an extractor, a radar or artillery. Not offered in a Vanilla game, which has
-- no ring-building. Placed before the tips block below so their tips reach the dialog.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local ok, rows = pcall(function() return import('/moho64ui/reforged/ring.lua').OptionRows() end)
        if ok and rows then
            table.insert(options.gameplay.items, Header("Reforged: Ring-Building"))
            for _, row in rows do table.insert(options.gameplay.items, row) end
        else
            WARN("Reforged ring-building: options: " .. tostring(rows))
        end
    end
end

-- [Q3-ui2] (2026-12-11) Rows of the community's Options (ui.md Appendix A) for the keys of Q3-ui2, in a block of their
-- own: under a header in the Interface tab, the hotbuild cycle's (F-ui-017: /moho64ui/reforged/hotbuild.lua and
-- hbpreview.lua read them when a key is pressed); under headers in the Gameplay tab, the control groups' (F-ui-022:
-- our selection.lua hook) and the commands' (F-ui-042: orderkeys.lua). Not offered in a Vanilla game, which has none
-- of them.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local ui = options.ui.items
        table.insert(ui, Header("Hotbuild"))
        table.insert(ui, {
            title = "Enable Cycle Preview for Hotbuild",
            key = 'reforged_hotbuild_preview',
            tip = "After a hotbuild key, a row of what it can build, with the current choice lit, at three quarters of the screen's height; a factory choosing among several units keeps it up until the choosing ends.",
            type = 'toggle',
            default = 1,
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
        table.insert(ui, {
            title = "Cycle Reset Time (ms)",
            key = 'reforged_hotbuild_cycle_ms',
            tip = "How long after a hotbuild key the same key picks the next choice; after that it starts at the first again. The preview shows for half of it, then fades over the other half.",
            type = 'slider',
            default = 1100,
            set = function(key, value, startup) end,
            custom = { min = 100, max = 5000, inc = 100 },
        })
        local gameplay = options.gameplay.items
        -- (the Gameplay tab's Control groups: our hook of /lua/ui/game/selection.lua reads them at each recall and
        -- when a group is made)
        local offOn = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } }
        table.insert(gameplay, Header("Control groups"))
        table.insert(gameplay, {
            title = "Steal from other control groups",
            key = 'reforged_group_steal',
            tip = "A unit put in a control group leaves every other group, so each unit is in one group at most.",
            type = 'toggle', default = 0, set = function(key, value, startup) end,
            custom = { states = offOn },
        })
        table.insert(gameplay, {
            title = "Add to factory control group",
            key = 'reforged_group_factory_add',
            tip = "Units built by a factory in a control group join that group. (A grouped building's upgrade always joins its groups.)",
            type = 'toggle', default = 0, set = function(key, value, startup) end,
            custom = { states = offOn },
        })
        table.insert(gameplay, {
            title = "Double tap control group behavior",
            key = 'reforged_group_tap',
            tip = "A group recalled twice quickly: what the camera does. Its turn is put back to north up.",
            type = 'toggle', default = 'zoom', set = function(key, value, startup) end,
            custom = { states = {
                { text = "Do nothing", key = 'none' },
                { text = "Move only", key = 'move' },
                { text = "Move, zoom out only", key = 'zoomout' },
                { text = "Move and zoom", key = 'zoom' },
            } },
        })
        table.insert(gameplay, {
            title = "Double tap control group decay (in ms)",
            key = 'reforged_group_tap_ms',
            tip = "How quickly the second recall of a group must follow the first to count as a double tap.",
            type = 'slider', default = 1000, set = function(key, value, startup) end,
            custom = { min = 100, max = 2000, inc = 10 },
        })
        -- (the Gameplay tab's Commands: /moho64ui/reforged/orderkeys.lua reads it at each right click and every frame)
        table.insert(gameplay, Header("Commands"))
        table.insert(gameplay, {
            title = "Hold alt to force attack move",
            key = 'reforged_alt_attack_move',
            tip = "While Alt is held (without Ctrl) with units selected, the cursor is the attack-move's and a right click gives an attack-move wherever it lands, on a unit too. Off: Alt and a right click on the ground is an attack-move, on a unit the unit's own order.",
            type = 'toggle',
            default = 0,
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
    end
end

-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-060) The reclaim labels' rows (/moho64ui/reforged/reclaimlabels.lua, read
-- there each time the labels are worked out), in the Interface tab after Map Painting: whether nearby labels share one
-- (their sum) once the camera is farther out than a zoom of its own, and how much bigger a label grows with its mass.
do
    local items = options.ui.items
    local at = table.getn(items) + 1
    for i, item in items do
        if item.key == 'reforged_map_paint' then at = i + 1 break end
    end
    local rows = {
        {
            title = "Combine Nearby Reclaim Labels",
            key = 'reforged_reclaim_combine',
            tip = "Reclaim labels (Ctrl and Shift held, or the Reclaim Labels key): labels close together share one with their sum once the camera is farther out than the zoom below. Off: every wreck, rock and tree has its own (the biggest thousand).",
            type = 'toggle', default = 1,
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        },
        {
            title = "Combine Reclaim Labels From Zoom",
            key = 'reforged_reclaim_combine_zoom',
            tip = "How far out the camera must be before nearby reclaim labels share one. At 150, the farthest a reclaim order is taken from, a label closer in always marks something you can reclaim.",
            type = 'slider', default = 150,
            set = function(key, value, startup) end,
            custom = { min = 150, max = 600, inc = 10 },
        },
        {
            title = "Reclaim Label Size by Value",
            key = 'reforged_reclaim_size',
            tip = "How much bigger a reclaim label grows with the mass it shows (up to two and a half times). 0: every label the same size.",
            type = 'slider', default = 10,
            set = function(key, value, startup) end,
            custom = { min = 0, max = 100, inc = 5 },
        },
    }
    for i, row in rows do table.insert(items, at + i - 1, row) end
end

-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-068 and F-ui-069) Notify's other rows, in the Interface tab under Notify
-- (/moho64ui/reforged/notify.lua reads them as each note comes): the allies' constructions it tells of, and the labels
-- over allied commanders while they upgrade. Not offered in a Vanilla game, which has no Notify (each game has a state
-- of its own, which reads this file anew).
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local function Toggle(title, key, default, tip)
            return {
                title = title, key = key, tip = tip, type = 'toggle', default = default,
                set = function(key, value, startup) end,
                custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
            }
        end
        local items = options.ui.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_notify' then at = i + 1 break end
        end
        local rows = {
            Toggle("Notify Experimentals", 'reforged_notify_experimentals', 0,
                "A note when an ally starts building an experimental (once for each kind, until it is given up)."),
            Toggle("Notify Tech", 'reforged_notify_tech', 0,
                "A note when an ally starts upgrading a factory to tech 2 or tech 3 (once for each kind of factory)."),
            Toggle("Notify Other", 'reforged_notify_other', 0,
                "A note when an ally starts building a strategic missile launcher or a tech 3 artillery (once for each kind)."),
            Toggle("Notify Labels", 'reforged_notify_overlay', 1,
                "Over an allied commander while it upgrades: the upgrade, how far along it is and how long is left. In the chat: /notify labels on or /notify labels off."),
            -- ([ui3] the Notify screen: Ctrl-Alt-F1, or /notify screen in the chat)
            Toggle("Notify Everything", 'reforged_notify_all', 1,
                "The master switch of every Notify notice and label; what each one is set to stays. Also in the Notify screen (Ctrl-Alt-F1, or /notify screen in the chat), where each upgrade and build can have a text of your own."),
            Toggle("Notify Custom Texts", 'reforged_notify_custom', 1,
                "Show the texts you wrote in the Notify screen in the notices (Off: the game's own names)."),
        }
        for i, row in rows do table.insert(items, at + i - 1, row) end
    end
end

-- [ui3] (2026-12-11; ui.md F-ui-071) the unit panel's extra figures (/moho64ui/reforged/vetbar.lua), under the Notify rows.
-- Not offered in a Vanilla game, which keeps the game's own panel.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local items = options.ui.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_notify_overlay' then at = i + 1 break end
        end
        table.insert(items, at, {
            title = "Display More Unit Stats", key = 'reforged_more_unit_stats', type = 'toggle', default = 0,
            tip = "The unit panel also shows the shield (now / most, and how fast it recovers) and the build rate.",
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
        table.insert(items, at + 1, {
            title = "Single Unit Selected Info", key = 'reforged_single_unit_info', type = 'toggle', default = 0,
            tip = "With one unit selected and the mouse over no unit, the unit panel keeps showing the selected unit. A unit at work (building, upgrading, reclaiming) shows how far along it is in the place of the fuel bar.",
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
        local gameplay = options.gameplay.items
        table.insert(gameplay, {
            title = "Factories Default To Repeat Build", key = 'reforged_factory_repeat', type = 'toggle', default = 0,
            tip = "The first time you select one of your factories its repeat build switches on. After that your own choice stands.",
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
        -- (TODO 346, a player's wish of 2027-01-01) the wheel over the build icons; /lua/ui/game/construction.lua (our hook)
        table.insert(items, at + 2, {
            title = "Mouse Wheel Scrolls the Build Bar", key = 'reforged_wheel_build_bar', type = 'toggle', default = 1,
            tip = "With the pointer on the build icons, or on the queue beside them, the mouse wheel moves through them when not all fit. Off: the wheel zooms the map there too, as in the original game.",
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
        -- (TODO 348, the same player's) more rows of build icons; /moho64ui/reforged/buildrows.lua
        table.insert(items, at + 3, {
            title = "Build Bar Rows", key = 'reforged_build_rows', type = 'toggle', default = 1,
            tip = "How many rows of build icons the panel may show when they do not all fit in one, as with unit mods or a large interface. It grows upwards only as far as it must. One: as in the original game. For the bar along the bottom of the screen.",
            set = function(key, value, startup)
                if startup then return end
                ForkThread(function()   -- (`set` runs before the value is saved)
                    WaitSeconds(0.1)
                    local ok, why = pcall(function() import('/lua/ui/game/construction.lua').ReforgedRowsAgain() end)
                    if not ok then WARN("Reforged build rows: " .. tostring(why)) end
                end)
            end,
            custom = { states = { { text = "One", key = 1 }, { text = "Up to two", key = 2 }, { text = "Up to three", key = 3 } } },
        })
        -- ([ui3] 2026-12-11, F-ui-066) a middle click on the idle buttons selects what is on screen
        table.insert(gameplay, {
            title = "Middle-Click Idle Buttons", key = 'reforged_idle_middle', type = 'toggle', default = 0,
            tip = "A middle click on the idle engineer or idle factory button (or on a tech level in the list it opens) selects all the idle units of it that are on screen; with Shift it adds them to your selection.",
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
    end
end

-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-083) The Gameplay tab's cursor row: the attack ring (the biggest splash among
-- the selected units' weapons) all the time units that can attack are selected (/moho64ui/reforged/cursorrings.lua).
-- Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        table.insert(options.gameplay.items, {
            title = "Always Show Splash Damage Indicator",
            key = 'reforged_splash_always',
            tip = "A ring under the cursor with the size of the biggest splash of the selected units' weapons, whenever units that can attack are selected, not only when giving an attack order.",
            type = 'toggle', default = 0,
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
    end
end

-- [ui8vis] (ours, 2026-12-19; a player's report on the Scathis: "the damage zone remains the same + it has contours") Show
-- Artillery Landing Area, on the Gameplay tab after the splash row: a weapon that throws its shells anywhere within a fixed circle
-- round the aimed spot (the Scathis) gets a soft ring at that circle, round the game's small splash disc, while an attack order
-- is given (and with the splash row's "always" on). On at first. Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local items = options.gameplay.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_splash_always' then at = i + 1 break end
        end
        table.insert(items, at, {
            title = "Show Artillery Landing Area", key = 'reforged_splash_spread', type = 'toggle', default = 1,
            tip = "A weapon whose shells scatter over a wide circle round the aimed spot (the Scathis) shows that circle as a soft ring round the small splash disc under the cursor, so the disc is not mistaken for the whole damage zone.",
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
    end
end

-- [shieldlook] (ours, 2026-12-11; a player's report on ui-57: the shields hid too much of the units and ground under them)
-- Shield Opacity in the Video tab, among the game's own graphics rows (before our header): how much of a shield's bubble
-- shows at rest, in every look (100 is the look's own: with the Original look the game's own shield, with the Remastered
-- look a lighter one than before) and in both game modes: it is only seen, nothing in the simulation reads it. The flash
-- where a shield is hit is not touched. The program takes it at once (ui/user/keymap.cpp, remaster_shield_opacity: the
-- percent / 100); while the slider is dragged the picture follows it (Preview). No preset level sets it.
do
    local row = {
        title = "Shield Opacity",
        key = 'remaster_shield_opacity',
        tip = "How much of a shield's bubble shows while it is not being hit. Lower it to see more of the units and the ground under shields. 100: the look's own shield (with the Original look, the game's own). A hit still flashes on it.",
        type = 'slider',
        default = 100,
        set = function(key, value, startup)
            ConExecute("remaster_shield_opacity " .. tostring(value / 100))
        end,
        update = Preview('remaster_shield_opacity', 100),
        custom = { min = 0, max = 150, inc = 5 },
    }
    local items = options.video.items
    local at = table.getn(items) + 1
    for i, item in items do
        if item.type == 'header' and item.title == "FA Remastered" then at = i break end
    end
    table.insert(items, at, row)
end

-- The selection tab's two options (/moho64ui/reforged/selecttab.lua). Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        table.insert(options.gameplay.items, {
            title = "Separate Idle Builders",
            key = 'reforged_selection_idle',
            tip = "In the selection tab, builders with nothing to do get their own buttons, marked idle, after the other units.",
            type = 'toggle', default = 0,
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
        table.insert(options.gameplay.items, {
            title = "Improved Unit Deselection",
            key = 'reforged_selection_deselect',
            tip = "A right click on a kind of unit in the selection tab takes 1 unit of it out of the selection with Shift, 5 with Ctrl, 10 with both.",
            type = 'toggle', default = 1,
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
    end
end

-- Our options' tips in the game's tooltip table: FAF's dialog shows only Tooltips["options_" .. key]
-- (/lua/ui/help/tooltips.lua; its CreateOption, Tooltip.CreateMouseoverDisplay) and never an item's `tip`, so until
-- 2026-11-08 hovering one of ours showed its key and "No Description". An entry already there (a later FAF's) is kept.
do
    local ok, tips = pcall(import, '/lua/ui/help/tooltips.lua')
    tips = ok and tips and tips.Tooltips
    if tips then
        for _, tabKey in optionsOrder do
            for _, item in (options[tabKey] and options[tabKey].items) or {} do
                if item.tip and type(item.key) == 'string' and (string.find(item.key, '^remaster_') or string.find(item.key, '^reforged_'))
                    and not tips['options_' .. item.key] then
                    tips['options_' .. item.key] = { title = item.title, description = item.tip }
                end
            end
        end
    else
        WARN("FA Remastered: the options' tips: no tooltip table")
    end
end

-- [Q3-ui2] (2026-12-11) The launch rule's row (ui.md F-ui-042, Appendix A): Gameplay tab, after "Hold alt to force attack
-- move" under the Commands header. /moho64ui/reforged/launch.lua reads it at each click. Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local gameplay = options.gameplay.items
        local at = table.getn(gameplay) + 1
        for i, item in gameplay do
            if item.key == 'reforged_alt_attack_move' then at = i + 1 break end
        end
        table.insert(gameplay, at, {
            title = "Launch commands ignore units",
            key = 'reforged_launch_ignore_units',
            tip = "Whether a click in the tactical or strategic missile launch mode aims at the unit under the cursor (the launcher then follows it) or at the ground there. Always: the ground. Unless holding Ctrl / Only when holding Ctrl: the ground without / with Ctrl held. Never: the unit, as the game does.",
            type = 'toggle',
            default = 0,
            set = function(key, value, startup) end,
            custom = { states = {
                { text = "Always", key = 0 }, { text = "Unless holding Ctrl", key = 1 },
                { text = "Only when holding Ctrl", key = 2 }, { text = "Never", key = 3 },
            } },
        })
    end
end

-- [Q3-ui2] (2026-12-11) The camera rows (ui.md F-ui-040, Appendix A), Gameplay tab: a "Camera controls" header over the
-- game's camera rows, Pan Speed widened to 10-400 in steps of 10 (the game's own is 1-200), and two rows of ours after the
-- keyboard rows: "Invert pan direction with middle mouse button" (off: the engine's SetInvertMiddleMouseButton, taken at
-- the start of the program too) and "Shake intensity" (0-100 in steps of 5, 100 at first: the console's cam_ShakeMult, a
-- hundredth of it). Not offered in a Vanilla game, whose rows stay the game's own.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local gameplay = options.gameplay.items
        local first, last = nil, nil
        for i, item in gameplay do
            if item.key == 'wheel_sensitivity' then first = i end
            if item.key == 'keyboard_rotate_accelerate_multiplier' then last = i end
            if item.key == 'keyboard_pan_speed' and type(item.custom) == 'table' then
                item.custom.min, item.custom.max, item.custom.inc = 10, 400, 10
            end
        end
        local at = (last or table.getn(gameplay)) + 1
        table.insert(gameplay, at, {
            title = "Shake intensity",
            key = 'reforged_shake_intensity',
            tip = "How much the camera shakes from explosions and heavy footsteps. 100 is the game's own, 0 none.",
            type = 'slider',
            default = 100,
            set = function(key, value, startup)
                if type(value) == 'number' then ConExecute('cam_ShakeMult ' .. (value / 100)) end
            end,
            custom = { min = 0, max = 100, inc = 5 },
        })
        table.insert(gameplay, at, {
            title = "Invert pan direction with middle mouse button",
            key = 'reforged_invert_pan',
            tip = "Dragging with the middle mouse button moves the view the other way: the ground follows the mouse (off) or the view follows it (on).",
            type = 'toggle',
            default = 0,
            set = function(key, value, startup)
                if SetInvertMidMouseButton then SetInvertMidMouseButton(value == 1) end
            end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
        if first then table.insert(gameplay, first, Header("Camera controls")) end
    end
end

-- [Q3-ui2] (2026-12-11) The zoom pop row (ui.md F-ui-087, Appendix A), Gameplay tab, in the camera group after
-- "Shake intensity": the distance the zoom pop key jumps to (1 to 160, 80 at first; /moho64ui/reforged/zoompop.lua reads
-- it at each press). Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local gameplay = options.gameplay.items
        local at = table.getn(gameplay) + 1
        for i, item in gameplay do
            if item.key == 'reforged_shake_intensity' then at = i + 1 break end
        end
        table.insert(gameplay, at, {
            title = "Zoom pop distance",
            key = 'reforged_zoom_pop_distance',
            tip = "How far from the ground the zoom pop key brings the camera when it jumps to the place under the mouse.",
            type = 'slider',
            default = 80,
            set = function(key, value, startup) end,
            custom = { min = 1, max = 160, inc = 1 },
        })
    end
end

-- [Q3-ui2] (2026-12-11) The factory queue templates' row (ui.md F-ui-077, Appendix A), Gameplay tab, under a "Build templates"
-- header at the end of the tab: "Factory build queue templates", Off at first. /moho64ui/reforged/queuetemplates.lua
-- reads it. Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local gameplay = options.gameplay.items
        local header = nil
        for _, item in gameplay do
            if item.type == 'header' and item.title == 'Build templates' then header = item end
        end
        if not header then table.insert(gameplay, Header("Build templates")) end
        table.insert(gameplay, {
            title = "Factory build queue templates",
            key = 'reforged_factory_queue_templates',
            tip = "Lets you keep a factory's build queue as a template: a Templates tab with the saved queues shows when only factories are selected, and a button beside the pause button (or its key) saves the queue.",
            type = 'toggle',
            default = 0,
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
    end
end

-- [Q3-ui2] (2026-12-11) The build templates' other rows (ui.md F-ui-078, Appendix A), Gameplay tab, in the "Build templates"
-- group: "All faction templates" (On at first), "Template rotation", "Visible template names" (Off at first) and "Template
-- name cutoff" (0 to 10, 0 at first). /moho64ui/reforged/buildtemplates.lua reads them. Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local gameplay = options.gameplay.items
        local header = nil
        for _, item in gameplay do
            if item.type == 'header' and item.title == 'Build templates' then header = item end
        end
        if not header then table.insert(gameplay, Header("Build templates")) end
        local states = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } }
        table.insert(gameplay, {
            title = "All faction templates",
            key = 'reforged_template_all_factions',
            tip = "Offers a structure template to engineers of every faction: each structure in it is swapped for the same one of the engineer's faction. A template with a structure the engineer has no counterpart for is not shown.",
            type = 'toggle',
            default = 1,
            set = function(key, value, startup) end,
            custom = states,
        })
        table.insert(gameplay, {
            title = "Template rotation",
            key = 'reforged_template_rotation',
            tip = "While a structure template is on the cursor, a click of the middle mouse button turns it 90 degrees.",
            type = 'toggle',
            default = 0,
            set = function(key, value, startup) end,
            custom = states,
        })
        table.insert(gameplay, {
            title = "Visible template names",
            key = 'reforged_template_names',
            tip = "Prints each template's name under its icon in the build menu (seven characters of it).",
            type = 'toggle',
            default = 0,
            set = function(key, value, startup) end,
            custom = states,
        })
        table.insert(gameplay, {
            title = "Template name cutoff",
            key = 'reforged_template_name_cutoff',
            tip = "How many characters at the start of a template's name are left out of the name shown under its icon.",
            type = 'slider',
            default = 0,
            set = function(key, value, startup) end,
            custom = { min = 0, max = 10, inc = 1 },
        })
    end
end

-- [U7] (ours, 2026-12-11; ui.md F-ui-147) Map Painting's other rows, in the Interface tab after it (/moho64ui/reforged/paint.lua
-- reads them as each stroke comes): a third state for Map Painting, "Only While Watching", and how long a stroke stays,
-- for a player and for a watcher.
do
    local items = options.ui.items
    local at = table.getn(items) + 1
    for i, item in items do
        if item.key == 'reforged_map_paint' then
            item.tip = "Drag with the right mouse button over the map, with no unit selected and no order being given, to draw on it: your allies see it in your colour, and so does the replay; a watcher draws in white and the other watchers see it. Alt and the right button over strokes wipe them from your view; Ctrl and Alt over another player's stroke wipe it and everything that player draws from now on. Ctrl, Alt and the right button draw with units selected too, and with a click wipe your own. Off: you draw nothing and see nobody's."
            table.insert(item.custom.states, { text = "Only While Watching", key = 2 })
            at = i + 1
            break
        end
    end
    local rows = {
        {
            title = "Painting Duration",
            key = 'reforged_paint_seconds',
            tip = "Seconds a stroke stays on the map for a player, then it fades.",
            type = 'slider', default = 25,
            set = function(key, value, startup) end,
            custom = { min = 10, max = 40, inc = 5 },
        },
        {
            title = "Painting Duration When Watching",
            key = 'reforged_paint_seconds_watching',
            tip = "Seconds a stroke stays on the map for a watcher, then it fades.",
            type = 'slider', default = 15,
            set = function(key, value, startup) end,
            custom = { min = 10, max = 40, inc = 5 },
        },
    }
    for i, row in rows do table.insert(items, at + i - 1, row) end
end

-- [ui3] (ours, 2026-12-11; ui.md F-ui-148) The Interface tab's row after the painting rows: whether this client tells the
-- game's watchers where its mouse is on the map (/moho64ui/reforged/cursors.lua). Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local items = options.ui.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_paint_seconds_watching' then at = i + 1 break end
        end
        table.insert(items, at, {
            title = "Show My Cursor To Watchers",
            key = 'reforged_cursor_share',
            tip = "Watchers of the game see a small marker with your name where your mouse is on the map. It is not saved in the replay, and not shown to the other players.",
            type = 'toggle', default = 0,
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
    end
end

-- [ui3] (ours, 2026-12-11; ui.md F-ui-091) The Interface tab's display choices, after Show My Cursor To Watchers: Show Player Names (On, or
-- Allies Only: an enemy is "Player <n>" in our score board and in the chat), Always Show Enemy Lifebars (the console's
-- ui_ForceLifbarsOnEnemy, off) and Always Show Custom Names (ui_RenderCustomNames; on, as the game starts). The interface
-- scale and the camera shake already have rows. Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local items = options.ui.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_cursor_share' then at = i + 1 break end
        end
        local rows = {
            {
                title = "Show Player Names", key = 'reforged_show_names', type = 'toggle', default = 1,
                tip = "On: every player's name as it is. Allies Only: every enemy player is called Player and a number in the score list and board, in the unit panel, in the chat and at his commander (for streaming).",
                set = function(key, value, startup) end,
                custom = { states = { { text = "<LOC _On>", key = 1 }, { text = "Allies Only", key = 2 } } },
            },
            {
                title = "Always Show Enemy Lifebars", key = 'reforged_enemy_lifebars', type = 'toggle', default = 0,
                tip = "Life bars over enemy units all the time, not only when the mouse is over them.",
                set = function(key, value, startup) ConExecute("ui_ForceLifbarsOnEnemy " .. tostring(value)) end,
                custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
            },
            {
                title = "Always Show Custom Names", key = 'reforged_custom_names', type = 'toggle', default = 1,
                tip = "The names of the commanders (their players') and of the units players named, shown under them on the map.",
                set = function(key, value, startup) ConExecute("ui_RenderCustomNames " .. tostring(value)) end,
                custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
            },
        }
        for i, row in rows do table.insert(items, at + i - 1, row) end
    end
end

-- [ui3] (ours, 2026-12-12; ui.md F-ui-073) Show Factory Queue On Hover: the first seven entries of the build queue of the factory
-- under the mouse, over the unit panel. Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local items = options.ui.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_single_unit_info' then at = i + 1 break end
        end
        table.insert(items, at, {
            title = "Show Factory Queue On Hover", key = 'reforged_factory_queue', type = 'toggle', default = 1,
            tip = "With the mouse over a factory, the first seven entries of its build queue are shown over the unit panel. Only When Observing: when you watch or your army is out of the game. Always: also your own and your allies' factories while you play (an enemy's queue is never shown to a player).",
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "Only When Observing", key = 1 }, { text = "Always", key = 2 } } },
        })
    end
end

-- [ui3] (ours, 2026-12-12; ui.md F-ui-074) Show Weapon Detail In The Build Menu: the armour, the weapons (with their damage a second) and the
-- builder's orders over the large tooltip of a unit in the build menu. Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local items = options.ui.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_factory_queue' then at = i + 1 break end
        end
        table.insert(items, at, {
            title = "Show Weapon Detail In The Build Menu", key = 'reforged_weapon_detail', type = 'toggle', default = 1,
            tip = "The large tooltip of a unit in the build menu also shows its armour, its weapons (damage, splash, range, reload and damage a second) and the sums by kind. It follows the Construction Tooltip Information setting: nothing is added when that is not Full.",
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
    end
end

-- [ui3] (ours, 2026-12-12; ui.md F-ui-086) Plane Height Indication, on the Gameplay tab after the splash row: with one bomber selected, a
-- ring on the ground under the cursor, a sphere at the height it flies at and small spheres between. Off at first. Not
-- offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local items = options.gameplay.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_splash_always' then at = i + 1 break end
        end
        table.insert(items, at, {
            title = "Plane Height Indication", key = 'reforged_plane_height', type = 'toggle', default = 0,
            tip = "With one bomber selected: a ring on the ground under the cursor, a sphere at the height the bomber flies at above that point and small spheres between them.",
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
    end
end

-- [ui3] (ours, 2026-12-12; ui.md F-ui-091) Use Factional Interface Text Colour, on the Interface tab after Always Show Custom Names. On (the
-- default) is the game as it is: the text takes the colours of the player's faction skin. Off: the default colours for every
-- faction. Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local items = options.ui.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_custom_names' then at = i + 1 break end
        end
        table.insert(items, at, {
            title = "Use Factional Interface Text Colour", key = 'reforged_faction_text', type = 'toggle', default = 1,
            tip = "On: the interface text takes the colour of your faction. Off: the default colour for every faction.",
            set = function(key, value, startup)
                if not startup then pcall(function() import('/lua/ui/uiutil.lua').ReforgedFactionText(value) end) end
            end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
    end
end

-- [ui3] (ours, 2026-12-12; ui.md F-ui-075) Draggable Build Queue: a factory's queued entries move by pressing one and dragging it
-- onto another. Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local items = options.ui.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_factory_queue' then at = i + 1 break end
        end
        table.insert(items, at, {
            title = "Draggable Build Queue", key = 'reforged_queue_drag', type = 'toggle', default = 0,
            tip = "Press an entry of a factory's build queue and drag it onto another to move it there (the unit being built stays first). A click without moving still adds one (Shift or Ctrl: five), a right click removes one. Alt and a left click on a build icon first clears the queue but the unit under way. A tech 3 support factory upgrade cannot be taken out of the queue by a right click.",
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        })
    end
end

-- [wireup] (ours, 2026-12-12; ui.md F-ui-085) Water Depth Indication, on the Gameplay tab after the plane height row: over water, a mark on
-- the sea floor under the cursor and small spheres between it and the surface; the mark is red where the water is too
-- shallow for ships. Off at first. Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local items = options.gameplay.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_plane_height' then at = i + 1 break end
        end
        table.insert(items, at, {
            title = "Water Depth Indication", key = 'reforged_water_depth', type = 'toggle', default = 0,
            tip = "Over water: a mark on the sea floor under the cursor and small spheres up to the surface show the depth. The mark is red where ships cannot sail (shallower than 1.5). Only when building, when you issue commands, or always.",
            set = function(key, value, startup) end,
            custom = { states = {
                { text = "<LOC _Off>", key = 0 },
                { text = "Only when building", key = 1 },
                { text = "When you issue commands", key = 2 },
                { text = "<LOC _On>", key = 3 },
            } },
        })
    end
end

-- [ui8cmd] (2026-12-19; the players' 16.12 list: PR-134 radars spread out, PR-80 build limit lines) Four rows on the Gameplay tab after the
-- water depth row, read by /moho64ui/reforged/placerings.lua. Not offered in a Vanilla game, which keeps the original's looks.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local offOn = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } }
        local items = options.gameplay.items
        local at = table.getn(items) + 1
        for i, item in items do
            if item.key == 'reforged_water_depth' then at = i + 1 break end
        end
        local rows = {
            {
                title = "Show Build Range When Placing", key = 'reforged_build_range_placing', type = 'toggle', default = 1,
                tip = "While you place a building, a ring round each selected builder shows how far it can build from where it stands, also when the Selection range overlay is off. Off: the ring shows only as the range overlays have it.",
                set = function(key, value, startup) end, custom = { states = offOn },
            },
            {
                title = "Radar Spread Warning", key = 'reforged_radar_spread_warning', type = 'toggle', default = 1,
                tip = "While you place a radar, sonar or omni, the coverage rings of those you already have or have ordered are shown dimly, and the ring at the cursor turns yellow when more than half of it lies inside one of them and red when nearly all of it does. You can still place it there.",
                set = function(key, value, startup) end, custom = { states = offOn },
            },
            {
                title = "Spread Radars in a Row", key = 'reforged_radar_row_spread', type = 'toggle', default = 1,
                tip = "Dragging out a row of radars, sonars or omnis places them as far apart as their coverage is wide, so that the rings just touch, in place of side by side. Off: side by side, as the original game.",
                set = function(key, value, startup) end, custom = { states = offOn },
            },
            {
                title = "Order Lines Without Shift", key = 'reforged_order_lines', type = 'toggle', default = 0,
                tip = "The lines of queued orders, drawn in the original game only while Shift is held. Engineers: the lines of your engineers and commanders stay up, selected or not (so the buildings you queued show where they will stand). All units: the lines of every unit of yours. Shift held shows all of them as before.",
                set = function(key, value, startup)
                    if startup then return end
                    pcall(function() ConExecute("ui_OrderLinesAlways " .. tostring(value)) end)
                end,
                custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "Engineers", key = 1 }, { text = "All units", key = 2 } } },
            },
        }
        for i, row in rows do table.insert(items, at + i - 1, row) end
    end
end

-- [ui8cmd] (2026-12-19; the players' 15.12 list, point 6: the kills of enemy units shown) One row on the Interface tab after the unit
-- panel's, read by /moho64ui/reforged/enemykills.lua. Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local offOn = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } }
        local ui = options.ui.items
        local from = table.getn(ui) + 1
        for i, item in ui do
            if item.key == 'reforged_single_unit_info' then from = i + 1 break end
        end
        table.insert(ui, from, {
            title = "Show Enemy Kills", key = 'reforged_enemy_kills', type = 'toggle', default = 1,
            tip = "The unit panel shows the number of units a unit has killed for any unit under the mouse or selected that you can see, an enemy's or an ally's too, not only your own. Off: the kills of an enemy's unit are left out of the panel.",
            set = function(key, value, startup) end, custom = { states = offOn },
        })
    end
end

-- [ui8] (2026-12-20; the players' reports: 14.12 "the pause icon is too large, make it smaller or adjustable", 15.12 "unfinished buildings
-- have icons, units in the factory too: confusing", "drones cover the screen, their build bars too", PR-137 shells hard to see zoomed out)
-- Four rows on the Interface tab after the Extractor Upgrade Buttons, read by /moho64ui/reforged/lookopts.lua, which gives the renderer's
-- console variables their values at each game's start (a Vanilla game keeps the original's). Not offered in a Vanilla game.
do
    if not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local function Apply()
            pcall(function() import('/moho64ui/reforged/lookopts.lua').Apply() end)
        end
        local ui = options.ui.items
        local from = table.getn(ui) + 1
        for i, item in ui do
            if item.key == 'reforged_extractor_buttons' then from = i + 1 break end
        end
        local function Row(title, key, default, tip, states)
            return {
                title = title, key = key, tip = tip, type = 'toggle', default = default,
                -- (`set` runs before the value is saved: the console variables are read again a moment later)
                set = function(k, value, startup) if not startup then ForkThread(function() WaitSeconds(0.1) Apply() end) end end,
                custom = { states = states },
            }
        end
        local rows = {
            Row("Pause Icon Size", 'reforged_pause_icon', 75,
                "How large the pause mark is over a unit that is paused or switched off, as a share of the original game's (which is large). Original size: as the original game.",
                { { text = "Tiny (35%)", key = 35 }, { text = "Small (50%)", key = 50 }, { text = "Medium (75%)", key = 75 }, { text = "Original size", key = 100 } }),
            Row("Unfinished Icons", 'reforged_unfinished_icons', 50,
                "How the strategic symbol of a building that is going up, or of a unit still in a factory's bay, is drawn: dimmed or faint, so that it is not taken for a finished one. Off: as the original game, the full symbol.",
                { { text = "<LOC _Off>", key = 100 }, { text = "Dimmed", key = 50 }, { text = "Faint", key = 25 } }),
            Row("Drone Display", 'reforged_drone_display', 1,
                "The small build drones (the Cybran and UEF ones) in large numbers cover the screen. Faded: their symbols are half see-through and their life and build bars show only while a drone is selected or under the mouse. Hidden: no symbol or bar until selected or under the mouse. Normal: as the original game.",
                { { text = "Normal", key = 0 }, { text = "Faded", key = 1 }, { text = "Hidden", key = 2 } }),
            -- (TODO 272, a player's wish of 2026-12-29: "see the reload of T2/T3 artillery")
            Row("Reload Bars", 'reforged_reload_bars', 0,
                "When the reload bar of your own artillery and missile launchers shows. When pointed at: only while the unit is selected or under the mouse, as the original game. Always: over each of them that is reloading (tier 2 and 3 artillery, the experimental artillery, mobile missile launchers, most ships and submarines with cruise missiles). While you play, other players' units never show it.",
                { { text = "When pointed at", key = 0 }, { text = "Always", key = 1 } }),
            -- (TODO 114, 274, the wish of two players)
            Row("Select Building Sites", 'reforged_select_sites', 0,
                "An unfinished building of yours can be selected with a click on it, to see how far it is and to destroy it with the self-destruct key. It takes no orders until it stands; an unfinished factory always could be selected and given orders. Boxes, double clicks and the selection keys never take one. Off: as the original game.",
                { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } }),
            Row("Projectile Marks", 'reforged_shot_marks', 150,
                "The marks that show shells and missiles in flight when the camera is far out (artillery shells are hard to see otherwise): their size, and with the larger ones a dark edge, and a soft glow round the picture marks. Normal: as the original game.",
                { { text = "Normal", key = 100 }, { text = "Larger", key = 150 }, { text = "Largest", key = 200 } }),
            -- (fix-ui2, 2026-12-21; sheet No. 112 / PR-40 "the mex icons are very hard to see, they blend into the ground, worse with a wreck on top";
            -- Discord 14.12 / PR-80 "a planned building is hard to see when no builder is selected, without Shift nothing shows")
            Row("Mass Marker Look", 'reforged_deposit_marks', 1,
                "The marks on mass and hydrocarbon deposits. Clear: a brighter mark with a dark outline, also from close up while no building stands on the deposit, and drawn over a wreck or a tree lying on it. Original look: as the original game (dim marks that blend into the ground, shown from far up only).",
                { { text = "Original look", key = 0 }, { text = "Clear", key = 1 } }),
            -- ([farsnap] 2026-12-27; a wish from the Russian chat, 2026-12-25)
            Row("Extractor Snap", 'reforged_extractor_snap', 1,
                "While you place an extractor or a hydrocarbon plant: how far the building jumps to a free deposit. Wide: also from far out, to the nearest free one near the mouse. Whole map: always to the nearest free one. Original: only close to the mouse.",
                { { text = "Original", key = 0 }, { text = "Wide", key = 1 }, { text = "Whole map", key = 2 } }),
            Row("Planned Building Look", 'reforged_planned_look', 1,
                "A building you have ordered and that is not begun yet. Clear: its ghost is brighter, its outline shows at any time (also with nothing selected and without Shift), and its symbol shows from far up. Original look: as the original game.",
                { { text = "Original look", key = 0 }, { text = "Clear", key = 1 } }),
        }
        for i, row in rows do table.insert(ui, from + i - 1, row) end
    end
end

-- [targetmenu] (2026-12-24) Target Priority Menu's row (/moho64ui/reforged/targetmenu/settings.lua), in the Interface tab.
do
    local ok, why = pcall(function()
        local Settings = import('/moho64ui/reforged/targetmenu/settings.lua')
        -- (the vault's mod of it brings the same row)
        local rows = Settings.Rows
        for _, m in rawget(_G, '__active_mods') or {} do if m.uid == 'target-priority-menu-reforged-1' then rows = {} end end
        for _, r in rows do
            table.insert(options.ui.items, {
                title = r.title, key = r.key, tip = r.tip, type = 'toggle', default = r.default,
                set = function(key, value, startup) end,
                custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
            })
        end
    end)
    if not ok then WARN('Target Priority Menu: options: ' .. tostring(why)) end
end

-- [scalefirst] (2026-12-27; players could not find it, one looked for 15 minutes: TODO 35) The size of the interface is the
-- first row of the Interface tab. (Last in this file: the rows of everything else are in their places by now.)
do
    local ui = options.ui.items
    for i, row in ui do
        if row.key == 'reforged_ui_scale' then
            table.remove(ui, i)
            table.insert(ui, 1, row)
            break
        end
    end
end

-- [language] (ours, 2026-12-28; TODO 233 "there is no language selection option in the game settings") The language of the game's texts,
-- first on the Interface tab, both modes. The game itself follows the preference options_overrides.language (its userInit.lua reads it when a
-- game state starts; its Localization.lua takes that language where /loc/<language>/strings_db.lua is there, else English, else what is
-- there), and had no row for it. Offered: the languages this copy of the game has the texts of, no other. The preference is what counts:
-- the row shows it, whoever wrote it. The texts already on the screen stay as they are, so it is for the next start.
do
    local names = { us = "English", ru = "Русский", de = "Deutsch", fr = "Français", es = "Español", it = "Italiano", pl = "Polski", cz = "Čeština", cs = "Čeština" }
    local function Installed()
        local found, seen = {}, {}
        local ok, files = pcall(DiskFindFiles, '/loc', '*strings_db.lua')
        for _, file in (ok and files) or {} do
            local _, _, la = string.find(string.lower(tostring(file)), '/loc/([^/]+)/strings_db%.lua$')
            if la and not seen[la] then
                seen[la] = true
                table.insert(found, la)
            end
        end
        table.sort(found)
        return found, seen
    end
    local ok, why = pcall(function()
        local found, seen = Installed()
        if table.getn(found) == 0 then return end
        local function Chosen()  -- (the row's key for the preference: an unset one, or a language that is not there, is 'auto')
            local la = string.lower(tostring(GetPreference('options_overrides.language', '') or ''))
            return seen[la] and la or 'auto'
        end
        local auto = seen.us and 'us' or found[1]
        local states = {}
        if table.getn(found) == 1 then
            states = { { text = names[auto] or string.upper(auto), key = 'auto' } }
        else
            states = { { text = LOC("Automatic") .. " (" .. (names[auto] or string.upper(auto)) .. ")", key = 'auto' } }
            for _, la in found do table.insert(states, { text = names[la] or string.upper(la), key = la }) end
        end
        local function Shown()
            local now = Chosen()
            return table.getn(found) > 1 and now or 'auto'
        end
        -- (the profile's own copy of the value, which the Options show, follows the preference. A profile without one would be given the
        -- row's default, Automatic, and choosing that profile would then undo the preference: it is given what is in use now)
        local profiles, current, changed = GetPreference('profile.profiles'), GetPreference('profile.current'), false
        for i, profile in type(profiles) == 'table' and profiles or {} do
            local kept = type(profile.options) == 'table' and profile.options.reforged_language or nil
            if (kept or 'auto') ~= Shown() and (kept == nil or i == current) then
                profile.options = profile.options or {}
                profile.options.reforged_language = Shown()
                changed = true
            end
        end
        if changed then SetPreference('profile.profiles', profiles) end
        table.insert(options.ui.items, 1, {
            title = "Language", key = 'reforged_language', type = 'toggle', default = 'auto',
            tip = "The language of the game's texts and voices, from the next start of the game. Only languages your copy of the game has are listed. To add one, choose it in Steam (the game's Properties, Language) and let Steam download it. The launcher has its own language setting.",
            set = function(key, value, startup)
                if startup or value == Shown() then return end
                SetPreference('options_overrides.language', value == 'auto' and '' or value)
                SavePreferences()
            end,
            custom = { states = states },
        })
    end)
    if not ok then WARN('Reforged: the language row: ' .. tostring(why)) end
end
