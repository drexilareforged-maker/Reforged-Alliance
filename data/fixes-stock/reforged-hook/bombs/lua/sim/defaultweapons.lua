-- [reforged-weapons] (2026-12-11, builder tgt) Bombs that land on the target, and carpet bombs that keep their line
-- (clean-room sim.md F-sim-344, 345), a Reforged hook (package "bombs": joined to the end of
-- /lua/sim/defaultweapons.lua after the balance package's and before the firing package's, only in a Reforged game).
-- It acts only on weapons the rules mark (data/fixes-stock/rules/61-bombs.lua: Reforged.BombDrop, Reforged.CarpetBomb).
--
-- F-sim-344 When such a weapon makes a bomb, the bomb's downward acceleration is set so that it lands on the target:
--   - the bomber's velocity per tick, its horizontal part scaled up to the bomber's full speed;
--   - the relative speed: that velocity less the target's (0 for a ground target), horizontally;
--   - the fall time t (ticks): the horizontal distance from the bomb to the target (less Reforged.BombDropShort of
--     it, when set) over the relative speed; the target's place after t: its place plus its velocity times t;
--   - the height h: the bomb's height less the surface height at that place;
--   - in a salvo of N bombs (MuzzleSalvoSize), bomb n's fall time is shifted by (n - (N + 1) / 2) x 5 x
--     MuzzleSalvoDelay ticks, so the stick lies centred on the target;
--   - acceleration 2h / T^2 with T = t / 10 seconds (200 h / t^2).
--   The salvo's first bomb records the target (the unit, or the ground point) and, for a unit, the place it will be
--   when the bomb lands; later bombs of the salvo use the unit as it is then, or, once it is dead (and always for a
--   carpet weapon, F-sim-345), the recorded place. A salvo with no target at all falls freely (gravity 4.9) with the same spread, measured to the ground
--   under where the bomb would land. When it cannot be computed (no bomber, no relative speed, no distance, no
--   target for a single bomb, a height under 0.01, a fall time of 0 or less): the default 4.9. The record ends with
--   the salvo (OnWeaponFired), or when the next bomb comes later than a salvo's spacing allows.
-- F-sim-345 A carpet bomb weapon, after its salvo's first bomb, attacks the ground at the recorded place (the target's
--   predicted place), so the rest of the salvo follows that line even if the target dies, turns or leaves the radar:
--   the later bombs of the salvo are computed for that place (not for the unit), and the ground target is set again
--   before each of them is made (an attack order puts its unit back as the weapon's target every beat). The ground
--   target is dropped when the salvo ends, so the next salvo takes the target afresh.
do
    local Base = DefaultProjectileWeapon

    local GRAVITY = 4.9

    local function Flags(bp)
        local own = bp.Reforged
        return own and own.BombDrop == true, own and own.CarpetBomb == true, own and own.BombDropShort
    end

    local function Finite(x) return x == x and x > -1e30 and x < 1e30 end

    -- the record of the salvo under way: a new one at the salvo's first bomb
    local function SalvoRecord(self, bp, size)
        local tick = GetGameTick()
        local rec = self.ReforgedBombSalvo
        local gap = math.ceil((bp.MuzzleSalvoDelay or 0) * 10) + 1
        if not rec or rec.n >= size or tick - rec.tick > gap then
            rec = { n = 0 }
            self.ReforgedBombSalvo = rec
        end
        rec.n = rec.n + 1
        rec.tick = tick
        return rec
    end

    -- the unit the weapon aims at now (a blip's own unit), or nil
    local function AimedUnit(self)
        local t = self:GetCurrentTarget()
        if t and IsBlip(t) then t = t:GetSource() end
        if t and IsUnit(t) and not t:BeenDestroyed() and not t.Dead then return t end
        return nil
    end

    -- the target now: its place, and its velocity per tick (a unit that lives), or the recorded place
    local function TargetNow(self, rec)
        local u = rec.unit
        if u and not u:BeenDestroyed() and not u.Dead then
            local p = (AimedUnit(self) == u and self:GetCurrentTargetPos()) or u:GetPosition()
            local vx, _, vz = u:GetVelocity()
            return p, vx, vz, true
        end
        if rec.pos then return rec.pos, 0, 0, false end
        return nil
    end

    -- (rules1, 2026-12-19, sheet row 82) A bomber out of fuel flies at 0.35 of its speed (the falling package sets
    -- unit.ReforgedFuelMult), and a bomb takes the bomber's speed with it, so it crept down 3 times slower than the same
    -- bomb with fuel. The factor that brings the bomber's horizontal speed back to its blueprint's full airspeed (a tech 1
    -- or 3 bomber on a run flies at it), 1 when it has fuel or is not slowed; never more than the nominal 1 / 0.35 and a
    -- quarter over. The second value is that full speed, per beat.
    local function FuelFactor(unit)
        local m = unit and unit.ReforgedFuelMult
        if not m or m >= 1 or m <= 0 then return 1 end
        local vx, _, vz = unit:GetVelocity()
        local hl = math.sqrt((vx or 0) * (vx or 0) + (vz or 0) * (vz or 0))
        if hl < 0.0001 then return 1 end
        local air = unit:GetBlueprint().Air
        local full = air and air.MaxAirspeed and air.MaxAirspeed / 10
        -- (a bomber that is not slowed down by the lack of fuel, as the tech 2 ones that bomb at 0.6 of their top speed
        -- either way, is left as it is: only one at or under the slowed speed counts)
        if not full or hl > m * full * 1.25 then return 1 end
        local f = full / hl
        local cap = 1.25 / m
        if f < 1 then f = 1 elseif f > cap then f = cap end
        return f, full
    end

    -- the downward acceleration of one bomb (a positive number); `scale` brings an out-of-fuel bomber's velocity to its
    -- full-speed one
    local function Acceleration(self, bp, proj, rec, size, short, scale)
        local unit = self.unit
        scale = scale or 1
        local shift = (rec.n - (size + 1) / 2) * 5 * (bp.MuzzleSalvoDelay or 0)
        if not unit or unit:BeenDestroyed() then return GRAVITY end
        local bpos = proj:GetPosition()
        local tpos, tvx, tvz, live = TargetNow(self, rec)
        if not tpos then
            -- (no target at all: a salvo falls freely, spread as any; a single bomb keeps the default)
            if size <= 1 then return GRAVITY end
            local pvx, _, pvz = proj:GetVelocity()
            local h0 = bpos[2] - GetSurfaceHeight(bpos[1], bpos[3])
            if h0 < 0.01 then return GRAVITY end
            local tf = 10 * math.sqrt(2 * h0 / GRAVITY)
            local gx, gz = bpos[1] + pvx * tf, bpos[3] + pvz * tf
            local h = bpos[2] - GetSurfaceHeight(gx, gz)
            local t = 10 * math.sqrt(math.max(h, 0) * 2 / GRAVITY) + shift
            if h < 0.01 or t <= 0 then return GRAVITY end
            return 200 * h / (t * t)
        end
        local vx, vy, vz = unit:GetVelocity()
        vx, vz = vx * scale, vz * scale
        local hl2 = vx * vx + vz * vz
        if hl2 <= 0 then return GRAVITY end
        local k = math.sqrt((hl2 + vy * vy) / hl2)
        local rx, rz = vx * k - tvx, vz * k - tvz
        local rel = math.sqrt(rx * rx + rz * rz)
        local dx, dz = tpos[1] - bpos[1], tpos[3] - bpos[3]
        local dist = math.sqrt(dx * dx + dz * dz)
        if short and short > 0 and short <= 1 then dist = dist * (1 - short) end
        if rel <= 0 or dist <= 0 then return GRAVITY end
        local t = dist / rel
        local px, pz = tpos[1] + tvx * t, tpos[3] + tvz * t
        local sy = GetSurfaceHeight(px, pz)
        if live then rec.pos = { px, sy, pz } end
        local h = bpos[2] - sy
        t = t + shift
        if h < 0.01 or t <= 0 then return GRAVITY end
        return 200 * h / (t * t)
    end

    DefaultProjectileWeapon = Class(Base) {
        CreateProjectileAtMuzzle = function(self, muzzle)
            local bp = self:GetBlueprint()
            local aimed, carpet, short = Flags(bp)
            -- (a carpet salvo under way: the ground point again before the bomb is made, since an attack order puts
            -- its unit back as the weapon's target every beat; the bomb takes the weapon's target when it is made)
            local g = carpet and self.ReforgedCarpetGround
            if g then
                local rec0 = self.ReforgedBombSalvo
                local size0 = math.max(1, bp.MuzzleSalvoSize or 1)
                local gap0 = math.ceil((bp.MuzzleSalvoDelay or 0) * 10) + 1
                if rec0 and rec0.n < size0 and GetGameTick() - rec0.tick <= gap0 then
                    self:SetTargetGround(g)
                else
                    self.ReforgedCarpetGround = nil
                end
            end
            local proj = Base.CreateProjectileAtMuzzle(self, muzzle)
            local scale = 1
            if proj and not proj:BeenDestroyed() and aimed then
                local full
                scale, full = FuelFactor(self.unit)
                if scale > 1 and full then
                    -- (out of fuel: the bomb leaves at the speed it would have with fuel. A bomb's velocity cannot be
                    -- read in the beat it is made, so a few beats later its direction is read and its speed set to the
                    -- bomber's full one)
                    ForkThread(function()
                        WaitTicks(1)
                        if proj:BeenDestroyed() then return end
                        local pvx, pvy, pvz = proj:GetVelocity()
                        local hl = math.sqrt(pvx * pvx + pvz * pvz)
                        if hl > 0.001 then
                            local k = full / hl
                            proj:SetVelocity(10 * pvx * k, 10 * pvy, 10 * pvz * k)
                        end
                    end)
                end
            end
            if not aimed or not proj or proj:BeenDestroyed() then return proj end
            local size = math.max(1, bp.MuzzleSalvoSize or 1)
            local rec = SalvoRecord(self, bp, size)
            if rec.n == 1 then
                -- (the salvo's target: the unit aimed at, else the ground point)
                rec.unit = AimedUnit(self)
                local p = self:GetCurrentTargetPos()
                if p then rec.pos = { p[1], p[2], p[3] } end
            end
            local a = Acceleration(self, bp, proj, rec, size, short, scale)
            if not Finite(a) or a <= 0 then a = GRAVITY end
            proj:SetBallisticAcceleration(-a)
            if carpet and rec.n == 1 and size > 1 and rec.pos then
                -- (the rest of the salvo goes to the recorded place, not to the unit)
                rec.unit = nil
                g = { rec.pos[1], GetSurfaceHeight(rec.pos[1], rec.pos[3]), rec.pos[3] }
                self:SetTargetGround(g)
                self.ReforgedCarpetGround = g
            end
            return proj
        end,

        OnWeaponFired = function(self)
            self.ReforgedBombSalvo = nil
            if self.ReforgedCarpetGround then
                self.ReforgedCarpetGround = nil
                self:ResetTarget()
            end
            return Base.OnWeaponFired(self)
        end,
    }
end
