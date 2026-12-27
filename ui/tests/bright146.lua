-- (ours, 2026-12-27; TODO 146) both looks with the glow on, seen from far out: the empty map, then with some hundred units of every kind
ForkThread(function()
    WaitSeconds(3)
    local items = {}
    for g, group in import("/lua/options/options.lua").options do
        for _, item in group.items or {} do if item.key and item.set then items[item.key] = item end end
    end
    local out = SessionGetScenarioInfo().Options.Bright146
    local cam = GetCamera("WorldCamera")
    local function Shoot(name) moho64ui_CaptureForTests("D:/sc64-build/round100/out/bright146/" .. out .. "-" .. name .. ".png") WaitFrames(3) end
    items.bloom_render.set("bloom_render", 1, false)
    cam:Reset() WaitSeconds(2)
    Shoot("modern-empty")
    items.remaster_look.set("remaster_look", "original", false) WaitSeconds(1)
    Shoot("orig-empty")
    SimCallback({ Func = "Bright146", Args = {} }) WaitSeconds(12)
    Shoot("orig-units")
    items.bloom_render.set("bloom_render", 0, false) WaitSeconds(0.5) Shoot("orig-units-noglow")
    items.bloom_render.set("bloom_render", 1, false)
    items.remaster_look.set("remaster_look", "remastered", false) WaitSeconds(1) Shoot("modern-units")
    LOG("TEST done: 0 failed") ExitApplication()
end)
