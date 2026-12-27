-- comfort pack: the Cybran shield's stages in order with arrows, the green frame of Auto, the interface size first
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local OUT = "D:/sc64-build/round99/comfort/out/"
ForkThread(function()
    WaitSeconds(6)
    local C = import('/lua/ui/game/construction.lua')
    local orders = import('/lua/ui/game/orders.lua')
    local AutoOC = import('/moho64ui/reforged/autooc.lua')
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local tag = vanilla and 'v' or 'r'
    local ui = import('/lua/options/options.lua').options.ui.items
    check("the interface size is the first row", ui[1].key, 'reforged_ui_scale')
    local n = 0
    for _, r in ui do if r.key == 'reforged_ui_scale' then n = n + 1 end end
    check("and there once", n, 1)
    local cdr = GetArmyAvatars()[1]
    local home, army = cdr:GetPosition(), GetFocusArmy()
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local unitview = import('/lua/ui/game/unitview.lua')
    SimCallback({ Func = 'UI3Struct', Args = { army = army, bp = 'urb4202', x = home[1] + 14, z = home[3] } }, false)
    GetCamera('WorldCamera'):SnapTo(home, nil, 70)
    WaitSeconds(4)
    local p = view:Project({ home[1] + 14, home[2], home[3] })
    moho64ui_MouseMove(view.Left() + p.x - 30, view.Top() + p.y - 30)
    WaitSeconds(0.2)
    moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
    WaitSeconds(1.5)
    local info = unitview.GetRolloverInfo()
    local u = info and info.entityId and GetUnitById(info.entityId)
    check("the shield is under the mouse", u and u:GetBlueprint().BlueprintId, 'urb4202')
    SelectUnits({ u })
    WaitSeconds(1.5)
    moho64ui_CaptureForTests(OUT .. tag .. "-shield.png")
    WaitSeconds(0.5)
    local tab, list = nil, {}
    if C.ReforgedShownTab then tab, list = C.ReforgedShownTab() end
    local items, says = C.FormatData(list, 'construction'), {}
    for _, it in items do table.insert(says, it.type == 'arrow' and '>' or string.lower(tostring(it.id or it.type))) end
    LOG("TEST note: tab " .. tostring(tab) .. ": " .. table.concat(says, ' '))
    check("the stages of this tab in order, arrows between", table.concat(says, ' '), vanilla and 'urb4204' or 'urb4204 > urb4205')  -- (ED4 and ED5 are tech 3 in Reforged)
    SelectUnits({ cdr })
    WaitSeconds(1)
    local button = orders.ReforgedAutoOverchargeButton()
    if vanilla then check("Vanilla: no Auto button", button == nil, true)
    else
        check("off: no frame", button.ReforgedFrameOn or false, false)
        button:OnClick({ Left = true })
        WaitSeconds(1.5)
        check("on: the frame is there", button.ReforgedFrameOn, true)
        moho64ui_CaptureForTests(OUT .. tag .. "-auto.png")
        WaitSeconds(0.5)
        button:OnClick({ Left = true })
        WaitSeconds(1.5)
        check("off again: the frame is gone", button.ReforgedFrameOn, false)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
