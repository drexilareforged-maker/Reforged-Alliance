-- (ours, 2026-12-26; TODO 102 again) the original look's glow at each strength: how much brighter the whole picture gets.
-- Pictures <map>-g<strength x 10>.png, and one with the glow off; bright102.py compares their middles.
ForkThread(function()
    WaitSeconds(4)
    local items = {}
    for _, tab in import('/lua/options/options.lua').options do for _, it in tab.items or {} do if it.key then items[it.key] = it end end end
    local name = string.gsub(SessionGetScenarioInfo().map, ".*/", "")
    local dir = rawget(_G, "BRIGHT102_DIR") or "D:/sc64-build/round96/pics/b102c-old/"
    local function Shot(tag) WaitSeconds(0.8) moho64ui_CaptureForTests(dir .. name .. "-" .. tag .. ".png") WaitSeconds(0.3) end
    GetCamera("WorldCamera"):Reset() WaitSeconds(1.5)
    items.remaster_look.set("remaster_look", "original", false)
    items.bloom_render.set("bloom_render", 0, false) Shot("off")
    items.bloom_render.set("bloom_render", 1, false)
    for _, s in { 10, 15, 17, 20, 30 } do ConExecute("ren_BloomBlurKernelScale " .. tostring(s / 10)) Shot("g" .. s) end
    LOG("TEST done") ExitApplication()
end)
