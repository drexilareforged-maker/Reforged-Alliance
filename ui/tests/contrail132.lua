-- (ours, 2026-12-26; TODO 132) contrails in both looks: pictures from above while aircraft cross the middle of the map
ForkThread(function()
    WaitSeconds(4)
    local opts = SessionGetScenarioInfo().Options
    local name = (opts.ReforgedMode == 'vanilla' and 'v' or 'r') .. (rawget(_G, 'CONTRAIL_TAG') or '')
    local sx, sz = opts and SessionGetScenarioInfo().size[1], SessionGetScenarioInfo().size[2]
    local cam = GetCamera("WorldCamera")
    local items = {}
    for _, tab in import('/lua/options/options.lua').options do for _, it in tab.items or {} do if it.key then items[it.key] = it end end end
    items.remaster_look.set("remaster_look", "original", false)
    items.bloom_render.set("bloom_render", 0, false) WaitSeconds(0.5)
    SimCallback({ Func = 'Contrail132', Args = { a = GetFocusArmy() } })
    for n = 1, 8 do
        if n == 7 then items.bloom_render.set("bloom_render", 1, false) end
        cam:SnapTo({ sx / 2 - 90 + n * 14, 20, sz / 2 + 3 }, { 0, 1.3, 0 }, 110) WaitSeconds(0.8)
        if n == 8 then items.remaster_look.set("remaster_look", "modern", false) WaitSeconds(0.6) end
        moho64ui_CaptureForTests("D:/sc64-build/round96/pics/contrail/" .. name .. n .. ".png")
    end
    WaitSeconds(0.5)
    LOG("TEST done") ExitApplication()
end)
