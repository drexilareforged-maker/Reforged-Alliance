-- [reforged-weapons] (2026-12-11, builder tgt) Energy weapons follow their rate-of-fire bonuses (clean-room sim.md
-- F-sim-342), a Reforged hook (package "weapons-cycle": joined to the end of /lua/sim/defaultweapons.lua after the
-- packages before it in name order; only in a Reforged game). The weapon classes of every faction are made from this
-- module's DefaultProjectileWeapon and DefaultBeamWeapon after it loads, so the two classes below take their place.
--
--   * A weapon that charges from energy (EnergyRequired, EnergyDrainPerSecond) drains EnergyDrainPerSecond x (its
--     rate of fire after buffs / the blueprint's) x its energy-cost multiplier a second (the cost itself, EnergyRequired
--     x that multiplier, as before): a rate-of-fire bonus (the buff code divides the reload time by its multiplier)
--     makes the charge as much faster, so the buffed weapon is not held back by its drain. The original kept the
--     blueprint's drain a second, so the charge took as long as ever. (The rate after buffs: ReforgedRateNow, the
--     package's lua/sim/weapon.lua.)
--   * The reload clock a weapon with RenderFireClock shows on its unit runs for the buffed reload, rounded to whole
--     ticks (the original's ran for the blueprint's).
--   * No drain before the unit is finished: the "fixes" package's F-sim-540 already holds it.
do
    -- A state of the class Base with some of its fields replaced, as a plain State{} (see the "firing" package: a
    -- state made as State(Base[name]) {...} is refused as ambiguous for a derived class with a method of its own of
    -- the same name).
    local function StateFrom(Base, name, own)
        local base = Base[name]
        local spec = {}
        for k, v in base do
            if type(k) == 'string' and string.sub(k, 1, 2) ~= '__' and v ~= Base[k] then spec[k] = v end
        end
        for k, v in own do spec[k] = v end
        return State(spec)
    end

    -- the rate after buffs over the blueprint's (1 without a buff)
    local function RateShare(self, bp)
        local now, base = self.ReforgedRateNow, bp.RateOfFire
        if now and now > 0 and base and base > 0 then return now / base end
        return 1
    end

    local function Spec(Base)
        local clock = Base.RackSalvoFiringState.RenderClockThread
        return {
            GetWeaponEnergyDrain = function(self)
                local bp = self:GetBlueprint()
                return (bp.EnergyDrainPerSecond or 0) * RateShare(self, bp) * (self.AdjEnergyMod or 1)
            end,

            RackSalvoFiringState = StateFrom(Base, 'RackSalvoFiringState', {
                RenderClockThread = function(self, rof)
                    local now = self.ReforgedRateNow
                    if now and now > 0 then
                        rof = math.max(1, math.floor(10 / now + 0.5)) / 10
                    end
                    return clock(self, rof)
                end,
            }),
        }
    end

    local ProjBase = DefaultProjectileWeapon
    local BeamBase = DefaultBeamWeapon
    DefaultProjectileWeapon = Class(ProjBase)(Spec(ProjBase))
    DefaultBeamWeapon = Class(BeamBase)(Spec(BeamBase))
end
