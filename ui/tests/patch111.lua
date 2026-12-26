-- (ours, 2026-12-26; TODO 111) the hard-edged pale patches in the sea beside cliffs: one view, one look switched off at a time
ForkThread(function()
    WaitSeconds(4)
    local cam = GetCamera("WorldCamera")
    local items = {}
    for _, tab in import('/lua/options/options.lua').options do for _, it in tab.items or {} do if it.key then items[it.key] = it end end end
    local n = 0
    local function shot(name)
        WaitSeconds(1.5)
        cam:SnapTo({272, 17.5, 176}, { 2.6, 0.12, 0 }, 24) WaitSeconds(0.7)
        moho64ui_CaptureForTests("D:/sc64-build/round96/pics/p96-" .. name .. ".png") WaitSeconds(0.3)
    end
    shot("00-all")
    local list = { {'remaster_ray_tracing', false}, {'remaster_water_mirror', false}, {'remaster_soft_shadows', false}, {'remaster_atmosphere', false}, {'remaster_land_mirror', false}, {'remaster_shore_soak', false}, {'shadow_quality', 0} }
    for i, e in list do
        local it = items[e[1]]
        if not it or not it.set then LOG("TEST note no setter " .. e[1])
        else
            local off = e[2]
            if off == false and it.custom and it.custom.states then
                for _, s in it.custom.states do if s.key == 0 or s.key == false or s.key == 'off' then off = s.key end end
            end
            local ok, err = pcall(it.set, e[1], off)
            local l = moho64ui_Looks()
            LOG("TEST note " .. e[1] .. " -> " .. tostring(off) .. " " .. tostring(ok) .. " " .. tostring(err) .. " rays " .. tostring(l.rayTracing) .. " atmosphere " .. tostring(l.atmosphere))
            shot("0" .. i .. "-" .. e[1])
        end
    end
    LOG("TEST done") ExitApplication()
end)
