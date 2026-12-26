-- (ours, 2026-12-26; TODO 102) the original look with its glow on, seen from the farthest zoom, with every graphics option at
-- each of its states in turn: a picture each (D:/sc64-build/f94/pics/bright102); none may be blinding (work by sheet102.py)
ForkThread(function()
    WaitSeconds(4)
    local items = {}
    for g, group in import("/lua/options/options.lua").options do
        for _, item in group.items or {} do
            if item.key and item.set and item.custom and item.custom.states and (string.find(item.key, "remaster") or g == "video") then
                items[item.key] = item
            end
        end
    end
    local Prefs = import("/lua/user/prefs.lua")
    local function Set(key, value) items[key].set(key, value, false) end
    local skip = { remaster_look = true, remaster_presets = true, fidelity_presets = true, primary_adapter = true, secondary_adapter = true,
                   remaster_graphics_api = true, remaster_frame_rate = true, vsync = true }
    local dir = "D:/sc64-build/f94/pics/bright102/"
    Set("remaster_look", "original") Set("bloom_render", 1)
    local cam = GetCamera("WorldCamera")
    cam:Reset() WaitSeconds(2)
    moho64ui_CaptureForTests(dir .. "0-base.png") WaitSeconds(0.3)
    local n = 0
    for key, item in items do
        if not skip[key] then
            local was = item.current102 or Prefs.GetOption and Prefs.GetOption(key) or item.default
            if was == nil then was = item.default end
            for _, s in item.custom.states do
                if s.key ~= was then
                    local ok, why = pcall(Set, key, s.key)
                    if not ok then LOG("TEST note: " .. key .. " " .. tostring(s.key) .. ": " .. tostring(why)) end
                    WaitSeconds(0.6)
                    moho64ui_CaptureForTests(dir .. key .. "--" .. tostring(s.key) .. ".png") WaitSeconds(0.15)
                    n = n + 1
                end
            end
            pcall(Set, key, was)
            WaitSeconds(0.2)
        end
    end
    moho64ui_CaptureForTests(dir .. "zz-base.png") WaitSeconds(0.3)
    LOG("TEST note: " .. n .. " pictures")
    LOG("TEST done") ExitApplication()
end)
