-- (for rs110plan.lua, ours, 2026-12-30) rounds 1 to 25 of eight seeds, planned: the strength of a round (mass x health, a kind's price undone) must
-- be the same within a few per cent whatever was drawn; the same seed gives the same waves; what the rounds were. TEST ONLY.
Callbacks.TestRS110Plan = function()
    local M, W, U = import('/moho64ui/reforged/rsurv_mode.lua'), import('/moho64ui/reforged/rsurv_waves.lua'), import('/moho64ui/reforged/survival_units.lua')
    local fails = 0
    local function Check(what, ok) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what) end
    local function One(seed)
        local S = setmetatable({ seedBase = seed, refund = 0, adapt = 1 }, { __index = M.State })
        W.Begin(S)
        local out = {}
        for w = 1, 25 do
            local p = W.Plan(S, w)
            local ids, facs, air, text = {}, {}, 0, {}
            for _, list in { p.bossSquads, p.squads } do
                for _, sq in list do
                    facs[sq.faction] = true
                    if sq.ex then table.insert(ids, sq.ex .. string.format('*%.1f', sq.hp)) end
                    if sq.kind == 'air' then air = air + 1 end
                    for _, m in sq.members do table.insert(text, m.id .. m.count) end
                end
            end
            local nf = 0
            for _, _ in facs do nf = nf + 1 end
            out[w] = { p = p, strong = p.mass * p.hp / p.want, ex = table.concat(ids, ' '), facs = nf, air = air, text = table.concat(text, ' ') .. table.concat(ids, ' ') }
        end
        return out
    end
    ForkThread(function()
        WaitTicks(20)
        local S = M.State
        local line, at = {}, 4
        for w = 1, 25 do
            table.insert(line, string.format('%d: min %.1f, pause %d, next in %d', w, at, W.PauseOf(S, w), W.IntervalOf(S, w)))
            at = at + W.IntervalOf(S, w) / 60
        end
        LOG('RS110 clock ' .. S.rsMode .. ' | ' .. table.concat(line, ' | '))
        local seeds, all = { 4242424, 4242425, 11, 12, 1234567, 7654321, 15999999, 1 }, {}
        for i, s in seeds do all[i] = One(s) end
        for w = 1, 25 do
            local lo, hi, kinds, ex = 9, 0, {}, {}
            for i, a in all do
                lo, hi = math.min(lo, a[w].strong), math.max(hi, a[w].strong)
                table.insert(kinds, (a[w].p.kind == '' and 'mixed' or a[w].p.kind) .. '/' .. a[w].p.units .. '/' .. a[w].facs .. 'f/' .. a[w].air .. 'a' .. (a[w].p.hp > 1.05 and string.format('/hp%.2f', a[w].p.hp) or ''))
                table.insert(ex, a[w].ex)
                if w >= 8 and (a[w].facs < 2 or a[w].air < 1) then Check('round ' .. w .. ' of seed ' .. i .. ' mixes factions and air', false) end
            end
            LOG(string.format('RS110 plan %d: budget %d, strength %.3f to %.3f of it | %s', w, all[1][w].p.budget, lo, hi, table.concat(kinds, ' ')))
            if w >= 7 then LOG('RS110 ex ' .. w .. ': ' .. table.concat(ex, ' | ')) end
            Check(string.format('round %d is as strong in every seed (%.2f to %.2f)', w, lo, hi), lo > 0.93 and hi < (w < 7 and 1.15 or 1.07))
        end
        local again, same, other = One(4242424), true, false
        for w = 1, 25 do
            if again[w].text ~= all[1][w].text then same = false end
            if w >= 8 and all[2][w].text ~= all[1][w].text then other = true end
        end
        Check('the same seed gives the same waves', same)
        Check('another seed gives others', other)
        LOG('TEST done: ' .. fails .. ' failed')
    end)
end
