-- [net1] How long an order takes to show (J6, players' report PR-150 "orders are displayed with a micro-delay"). Run inside an
-- online battle as ONLINE_EXTRA of ui/tests/online_direct.lua (tools: D:\sc64-build\net1\net1_online.ps1 -Scenario orders):
-- the player's commander is given Move orders to a place, each as a right click on the ground writes it (a replacing one, a
-- queued one with Shift, alternately), and from that moment every frame asks whether the order is
--   - in the commander's queue as the interface's scripts see it (u:GetCommandQueue()), and
--   - in the order lines the picture is given (moho64ui_OrderGraph, as if Shift were held: a leg that leads to the order).
-- Logged per order: when each first showed (ms of the PC's clock after the order was written), how many times it went away
-- after that and for how long in all (the original's copy of the queues keeps an order for one beat only, so in a network
-- game it showed for a tenth of a second, vanished, and came back with the simulation's own queue), and from when it showed
-- for good. "TEST note: ORDERLAT ..." lines; the check lines say only that each order showed in the end.
function ONLINE_EXTRA(WaitFor, check)
    local samples = rawget(_G, 'ONLINE_ORDER_SAMPLES') or 10
    local window = rawget(_G, 'ONLINE_ORDER_WINDOW') or 2.2
    WaitFor(function() return GameTick() >= 150 end, 200)
    UISelectionByCategory('COMMAND', false, false, false, false)
    local units = GetSelectedUnits() or {}
    if not units[1] then
        UISelectionByCategory('MOBILE', false, false, false, false)
        units = GetSelectedUnits() or {}
    end
    local u = units[1]
    check("a unit to give orders to", u ~= nil, true)
    if not u then return end
    SelectUnits(nil)
    local function graphSees(id)
        local g = moho64ui_OrderGraph(nil, true)
        for _, leg in g.legs or {} do
            if leg.toId == id then return true end
        end
        return false
    end
    local function queueSees(id)
        for _, c in u:GetCommandQueue() or {} do
            if tonumber(c.ID) == id then return true end
        end
        return false
    end
    local shown = 0
    for i = 1, samples do
        local base = u:GetPosition()
        local queued = math.mod(i, 2) == 0
        local tx, tz = base[1] + 6 + 2 * i, base[3] - 4 - 1.5 * i
        local t0, tick0 = moho64ui_WallSeconds(), GameTick()
        local id = moho64ui_IssueMoveForTests({u}, tx, base[2], tz, queued)
        local gFirst, qFirst, gGaps, qGaps, gGone, qGone, gStable, qStable
        local gNow, qNow = false, false
        local last = t0
        local tickG, tickQ
        while moho64ui_WallSeconds() - t0 < window do
            WaitFrames(1)
            local now = moho64ui_WallSeconds()
            local g, q = graphSees(id), queueSees(id)
            if g and not gFirst then gFirst, tickG = now - t0, GameTick() - tick0 end
            if q and not qFirst then qFirst, tickQ = now - t0, GameTick() - tick0 end
            if gFirst and not g then gGone = (gGone or 0) + (now - last) end
            if qFirst and not q then qGone = (qGone or 0) + (now - last) end
            if gNow and not g then gGaps = (gGaps or 0) + 1 end
            if qNow and not q then qGaps = (qGaps or 0) + 1 end
            if g and not gNow then gStable = now - t0 end
            if q and not qNow then qStable = now - t0 end
            gNow, qNow, last = g, q, now
        end
        local function ms(v) return v and string.format("%.0f", v * 1000) or "never" end
        LOG(string.format("TEST note: ORDERLAT n=%d %s tick=%d id=%s graph_first_ms=%s graph_tick=%s graph_gaps=%d graph_gone_ms=%s graph_stable_ms=%s queue_first_ms=%s queue_tick=%s queue_gaps=%d queue_gone_ms=%s queue_stable_ms=%s final=%s/%s",
            i, queued and "queued" or "replace", tick0, tostring(id), ms(gFirst), tostring(tickG), gGaps or 0, ms(gGone or 0), ms(gStable),
            ms(qFirst), tostring(tickQ), qGaps or 0, ms(qGone or 0), ms(qStable), tostring(gNow), tostring(qNow)))
        if gFirst then shown = shown + 1 end
        WaitFrames(1)
        local pause = moho64ui_WallSeconds() + 0.8
        while moho64ui_WallSeconds() < pause do WaitFrames(1) end
    end
    check("every order showed in the order lines", shown, samples)
end
