-- [reforged-weapons] (2026-12-11, builder tgt) Spread fixed in world size (clean-room sim.md F-sim-343; balance.md 4.3,
-- the Scathis url0401), a Reforged hook (package "weapons-spread": joined to the end of /lua/sim/defaultweapons.lua
-- after the packages before it in name order; only in a Reforged game).
--
--   A weapon with ReforgedFixedSpread (a radius in world units) sets, at the start of every rack salvo (each entry into
--   its rack salvo firing state), its firing randomness to 12 x radius / the horizontal distance from its unit to its
--   target, so its shells land within about the same circle at any range. No target, or a target nearer than 0.5:
--   left as it was.
do
    local Base = DefaultProjectileWeapon

    -- (a plain state with Base's own fields and `own`: see the firing package's StateFrom for why not State(base))
    local function StateFrom(name, own)
        local base = Base[name]
        local spec = {}
        for k, v in base do
            if type(k) == 'string' and string.sub(k, 1, 2) ~= '__' and v ~= Base[k] then spec[k] = v end
        end
        for k, v in own do spec[k] = v end
        return State(spec)
    end

    local MainBeforeSpread = Base.RackSalvoFiringState.Main

    DefaultProjectileWeapon = Class(Base) {
        RackSalvoFiringState = StateFrom('RackSalvoFiringState', {
            Main = function(self)
                local r = self:GetBlueprint().ReforgedFixedSpread
                if r and r > 0 then
                    local t = self:GetCurrentTargetPos()
                    local p = self.unit:GetPosition()
                    if t then
                        local dx, dz = t[1] - p[1], t[3] - p[3]
                        local d = math.sqrt(dx * dx + dz * dz)
                        if d >= 0.5 then self:SetFiringRandomness(12 * r / d) end
                    end
                end
                return MainBeforeSpread(self)
            end,
        }),
    }
end
