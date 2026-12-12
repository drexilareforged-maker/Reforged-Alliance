-- [reforged-rules] (2026-12-11, builder fact) F-sim-383 (clean-room sim.md group D), package "novax": joined to the
-- end of /lua/SimUtils.lua in a Reforged game only. A Novax centre given or captured takes its satellite along (the
-- centre's and the satellite's scripts: this package's units/xeb2402 and units/xea0002).
--   * TransferUnitsOwnership (the one way a unit changes army: a gift, a capture, a defeated army's units handed
--     over) gives each centre first, then its satellite (let go and opened first, if it was still on the cradle), and
--     links the two new ones. A satellite that cannot follow (the receiver's unit cap) is killed, and the centre is
--     free to build another.
--   * A satellite whose centre lives is not given by itself (as the game's own refused it, by its Parent field).
--   * What it answers is what the game's own does: the new units of the units it was asked to give.
do
    local Base = TransferUnitsOwnership
    local function Alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function Following(u)
        local c = u.ReforgedCentre
        return c and c.ReforgedSatellite == u and Alive(c)
    end

    function TransferUnitsOwnership(units, ToArmyIndex)
        local toBrain = GetArmyBrain(ToArmyIndex)
        if not toBrain or toBrain:IsDefeated() or not units or table.getn(units) < 1 then
            return Base(units, ToArmyIndex)
        end
        local plain, centres, asked = {}, {}, {}
        for _, u in units do
            if Alive(u) and Alive(u.ReforgedSatellite) and u.ReforgedSatellite.ReforgedCentre == u then
                table.insert(centres, u)
            elseif Alive(u) and Following(u) then
                asked[u] = true
            else
                table.insert(plain, u)
            end
        end
        if not centres[1] and not next(asked) then return Base(units, ToArmyIndex) end
        local out = Base(plain, ToArmyIndex) or {}
        for _, c in centres do
            local sat = c.ReforgedSatellite
            c.ReforgedHandingOver = true
            local new = Base({ c }, ToArmyIndex)
            local nc = new and new[1]
            if not nc then
                c.ReforgedHandingOver = nil
            else
                table.insert(out, nc)
                c.ReforgedSatellite = nil
                sat.ReforgedCentre = nil
                if sat:GetParent() ~= sat or not sat.ReforgedLaunched then c:ReforgedRelease(sat, false) end
                sat.ReforgedHandingOver = true
                local ns = Base({ sat }, ToArmyIndex)
                ns = ns and ns[1]
                if ns then
                    if ns.Open then ns:Open() end
                    ns.ReforgedLaunched = true
                    nc:ReforgedLink(ns)
                    if asked[sat] then table.insert(out, ns) end
                else
                    sat.ReforgedHandingOver = nil
                    sat:Kill()
                end
            end
        end
        return out
    end
end
