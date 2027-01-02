
-- (TODO 381, test only) Part=still: with the option off nothing moves, with it on it does; Part=sizes: more than 4000 pictures of a panel's pieces, sixty new ones a frame
ForkThread(function()
    WaitSeconds(4)
    local o = SessionGetScenarioInfo().Options or {}
    local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
    local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
    ConExecute('WLD_GameSpeed 0')
    if o.Part == 'still' then
        SelectUnits(GetArmyAvatars()) WaitSeconds(1)
        import('/lua/ui/dialogs/options.lua').CreateDialog(GetFrame(0)) WaitSeconds(1.5)
        for _, k in { 0, 2 } do
            ConExecute('ui_IconEffects ' .. tostring(k)) WaitSeconds(0.4)
            for i = 1, 3 do moho64ui_CaptureForTests(string.format("%s-k%d-%d.png", o.RIPictures, k, i)) WaitSeconds(0.45) end
        end
    else
        local files = { '/textures/ui/common/scx_menu/panel-brd/panel_brd_ul.dds', '/textures/ui/common/scx_menu/panel-brd/panel_brd_lr.dds', '/textures/ui/common/scx_menu/panel-brd/panel_brd_horz_um.dds' }
        local all = {}
        for i = 1, 60 do all[i] = Bitmap(GetFrame(0), files[math.mod(i, 3) + 1]) all[i].Left:Set(200 + math.mod(i, 10) * 90) all[i].Top:Set(150 + math.floor(i / 10) * 70) all[i].Depth:Set(5000) end
        local size = 0
        for f = 1, 300 do
            for i = 1, 60 do size = size + 1 all[i].Width:Set(20 + math.mod(size, 64)) all[i].Height:Set(20 + math.mod(math.floor(size / 64), 64)) end
            WaitFrames(1)
        end
        for i = 1, 60 do all[i]:Destroy() end
    end
    LOG("TEST ok   " .. tostring(o.Part)) LOG("TEST done: 0 failed")
end)
