-- [reforged-weapons] (2026-12-11, builder tgt) Tactical missile flight, and the Cybran tactical missile that splits when
-- it is shot down (clean-room sim.md F-sim-359, 360), a Reforged hook (package "flight": joined to the end of
-- /lua/sim/Projectile.lua, only in a Reforged game). The package's hooks of the tactical missiles' own scripts
-- (projectiles/<id>/<id>_script.lua) wrap each missile's class with ReforgedTacticalFlight(class, kind) below; the
-- package's weapon.lua gives a missile launched at a unit that unit to home on.
--
-- F-sim-359 A tactical missile flies a computed arc (its own thread, proj.ReforgedFlight, from its creation; the
--   original's turn rates by distance bands are no longer used):
--   1. Launch: turn rate L for a number of ticks.
--   2. Boost: a pitch A (degrees) and a peak height = the target's height + its horizontal distance / H. The climb is
--      the peak less the missile's height, at least M. The mean upward speed while turning from the pitch now (c) to A
--      is MaxSpeed x (cos c - cos A) / (A - c) (radians); the turn takes climb / that speed, at |A - c| over that time.
--   3. Glide: th = the angle between the velocity and the line to the target, d = the distance; the arc is th d / sin th
--      long (th d past a right angle, where that circle has no bound: a target behind), flown at the mean speed of the missile's speed now accelerating (Physics.Acceleration) to MaxSpeed when it
--      is below 95 % of it. Turn rate 2 th / the glide time; lifetime the glide time + 3 s. A missile with MaxZigZag
--      over 1 ramps its turn rate from 0 instead: over 4 s of glide 10 steps of 4 ticks of +5 deg/s, over 2 s 5 steps
--      of 4 ticks of +10, over 1 s 5 steps of 2 ticks of +10, else 50 at once; its glide time less 4, 2 or 1 s.
--   4. Terminal, for the last quarter of the glide (or terminal distance / terminal speed where set): a missile with a
--      terminal speed first slows from MaxSpeed to it by 4 every 2 ticks; then zig-zag a fraction of MaxZigZag (0.25,
--      Aeon 0.5) and the turn rate x (1 + 0.6 MaxZigZag). After the terminal time + 1 s it aims at the ground under
--      itself, turn rate 40, 30, 20, 10 deg/s every 6 ticks, so a missile that missed goes into the ground.
--   Each kind's L ticks / L turn / H / M / A (each with a random range, drawn from the game's own Random):
--   base 2 / 6 / 5 / 2 / 0; UEF 12+-2 / 6+-2 / 5.5+-0.5 / 10+-1 / 50+-5; the UEF launcher's TIFMissileCruise01
--   10+-2 / 30+-2 / 11+-0.5 / 10+-1 / 30+-5; Cybran 2 / 6 / 5 / 2 / 0; Aeon 2 / 6 / 5 / 2 / 20; Seraphim
--   4+-1 / 8+-1 / 5 / 4 / 12+-2, terminal speed 20 over the last 10; the UEF commander's tactical nuke 6 / 6 / 10 / 2 /
--   60. UEF, Cybran and Aeon tactical missiles have a collision sphere of 0.11 x (MaxSpeed + MaxSpeedRange).
--   proj:ReforgedStopFlight() ends the flight (flares and the redirector call it); proj:ReforgedGlide() starts it again
--   at the glide, toward the target point now (the redirector), and says whether the missile has a flight at all.
--   A missile given a shell as its new target while it flies (a flare or decoy turned it onto the shell that carries
--   it) ends its flight and homes as the original's missile did: its class's own turn rates by distance, every 0.1 s
--   (the original's loop, without its 0.3 s start). That homing is the flight now: ReforgedStopFlight ends it too.
-- F-sim-360 A Cybran tactical missile whose health damage takes to 0 (not one that struck its target) releases 3
--   CIFMissileTacticalSplit01 where it is, made by its launcher (so the kills are the launcher's), each with the
--   missile's damage data with DamageAmount and DamageRadius from the launcher's SplitDamage (0 and 1 when missing), its
--   weapon, its redirect marks, its velocity; each goes for the ground under the missile's target point (turn rate 40,
--   no unit) and zig-zags: 10, after 9 ticks nine steps of 3 ticks of k and frequency 0.1 k (k = 9 .. 1), then 0.5 and
--   frequency 1. A child is out of reach of damage for its first 0.3 s, as the original's. Children have the 0.11
--   sphere. The original flung 3 children outward at 120 degrees with no target and no launcher.
do
    local ProjectileBeforeFlight = Projectile

    local RAD = math.pi / 180
    local DEG = 180 / math.pi

    -- L ticks, L turn, H, M, A (and their random ranges); sphere: the 0.11 collision sphere; zig: the terminal
    -- zig-zag fraction; termSpeed / termDist: the terminal speed over the last distance
    local KINDS = {
        base = { lt = 2, lr = 6, h = 5, m = 2, a = 0 },
        uef = { lt = 12, ltR = 2, lr = 6, lrR = 2, h = 5.5, hR = 0.5, m = 10, mR = 1, a = 50, aR = 5, sphere = true },
        uefsilo = { lt = 10, ltR = 2, lr = 30, lrR = 2, h = 11, hR = 0.5, m = 10, mR = 1, a = 30, aR = 5, sphere = true },
        cybran = { lt = 2, lr = 6, h = 5, m = 2, a = 0, sphere = true, split = true },
        aeon = { lt = 2, lr = 6, h = 5, m = 2, a = 20, sphere = true, zig = 0.5 },
        seraphim = { lt = 4, ltR = 1, lr = 8, lrR = 1, h = 5, m = 4, a = 12, aR = 2, termSpeed = 20, termDist = 10 },
        nuke = { lt = 6, lr = 6, h = 10, m = 2, a = 60 },
    }

    local SPLIT_BP = '/projectiles/CIFMissileTacticalSplit01/CIFMissileTacticalSplit01_proj.bp'

    local function Draw(base, range)
        if range and range > 0 then return base + range * (2 * Random() - 1) end
        return base
    end

    local function Ticks(seconds) return math.max(1, math.floor(seconds * 10 + 0.5)) end

    local function Finite(x) return x == x and x > -1e30 and x < 1e30 end

    -- the target point now (kept as proj.ReforgedAim), or nil when there is none (a target gone: the engine's NaN)
    local function Aim(self)
        local t = self:GetCurrentTargetPosition()
        if t and Finite(t[1]) and Finite(t[2]) and Finite(t[3]) then
            self.ReforgedAim = { t[1], t[2], t[3] }
            return t
        end
        return nil
    end

    local function Physics(self) return self:GetBlueprint().Physics or {} end

    -- the 0.11 x (MaxSpeed + MaxSpeedRange) collision sphere
    local function Sphere(self)
        local ph = Physics(self)
        local r = 0.11 * ((ph.MaxSpeed or 0) + (ph.MaxSpeedRange or 0))
        if r > 0 then self:SetCollisionShape('Sphere', 0, 0, 0, r) end
    end

    local function Boost(self, K)
        local H, M, A = Draw(K.h, K.hR), Draw(K.m, K.mR), Draw(K.a, K.aR) * RAD
        local t = Aim(self)
        if not t or H <= 0 then return end
        local pos = self:GetPosition()
        local vx, vy, vz = self:GetVelocity()
        local cur = math.atan2(vy, math.sqrt(vx * vx + vz * vz))
        local dx, dz = t[1] - pos[1], t[3] - pos[3]
        local climb = math.max(t[2] + math.sqrt(dx * dx + dz * dz) / H - pos[2], M)
        local diff = A - cur
        if math.abs(diff) < 0.001 then return end
        local up = (Physics(self).MaxSpeed or 0) * (math.cos(cur) - math.cos(A)) / diff
        if not (up > 0.01) or not (climb > 0) then return end
        local time = climb / up
        self:SetTurnRate(math.abs(diff) / time * DEG)
        WaitTicks(Ticks(time))
    end

    -- the terminal phase and the dive (time: what is left of the glide, rate: the turn rate now)
    local function Terminal(self, K, time, rate)
        local ph = Physics(self)
        local maxs = ph.MaxSpeed or 0
        local zig = ph.MaxZigZag or 0
        local term = (K.termSpeed and K.termDist) and K.termDist / K.termSpeed or 0.25 * time
        if time - term > 0 then WaitTicks(Ticks(time - term)) end
        local slowed = 0
        if K.termSpeed and maxs > K.termSpeed then
            local s = maxs
            while s > K.termSpeed do
                s = math.max(K.termSpeed, s - 4)
                self:SetMaxSpeed(s)
                WaitTicks(2)
                slowed = slowed + 2
            end
        end
        if zig > 0 then self:ChangeMaxZigZag(zig * (K.zig or 0.25)) end
        self:SetTurnRate(rate * (1 + 0.6 * zig))
        local left = Ticks(term + 1) - slowed
        if left > 0 then WaitTicks(left) end
        local p = self:GetPosition()
        self:SetNewTargetGround({ p[1], GetSurfaceHeight(p[1], p[3]), p[3] })
        self:TrackTarget(true)
        for _, r in { 40, 30, 20, 10 } do
            self:SetTurnRate(r)
            WaitTicks(6)
        end
    end

    local function Glide(self, K)
        -- (no target point: a tick or two for the weapon's new target, F-sim-357, else the engine's lost target)
        local t = Aim(self)
        for i = 1, 2 do
            if t then break end
            WaitTicks(1)
            t = Aim(self)
        end
        if not t then return end
        local pos = self:GetPosition()
        local vx, vy, vz = self:GetVelocity()
        local dx, dy, dz = t[1] - pos[1], t[2] - pos[2], t[3] - pos[3]
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        local vl = math.sqrt(vx * vx + vy * vy + vz * vz)
        if d < 0.01 or vl < 1e-6 then return end
        local c = math.max(-1, math.min(1, (vx * dx + vy * dy + vz * dz) / (vl * d)))
        local th = math.acos(c)
        local arc = d
        if th > math.pi / 2 then
            -- (past a right angle the circle along the velocity through the target grows without bound, to a line at
            -- 180 degrees: a target behind, as a missile redirected over its launcher has, is turned to on a circle
            -- of diameter d, th d long)
            arc = th * d
        elseif th > 0.001 then
            arc = th * d / math.sin(th)
        end
        local ph = Physics(self)
        local maxs, acc = ph.MaxSpeed or 0, ph.Acceleration or 0
        local s = self:GetCurrentSpeed() * 10
        local time
        if s < 0.95 * maxs and acc > 0 then
            local ta = (maxs - s) / acc
            local da = (s + maxs) / 2 * ta
            if arc <= da then
                time = (math.sqrt(s * s + 2 * acc * arc) - s) / acc
            else
                time = ta + (arc - da) / maxs
            end
        elseif maxs > 0 then
            time = arc / maxs
        end
        if not time or not (time > 0) or not Finite(time) then return end
        self:SetLifetime(time + 3)
        local rate
        if (ph.MaxZigZag or 0) > 1 then
            local steps, every, add, less = 0, 0, 0, 0
            if time > 4 then
                steps, every, add, less = 10, 4, 5, 4
            elseif time > 2 then
                steps, every, add, less = 5, 4, 10, 2
            elseif time > 1 then
                steps, every, add, less = 5, 2, 10, 1
            end
            if steps == 0 then
                rate = 50
                self:SetTurnRate(rate)
            else
                rate = 0
                for i = 1, steps do
                    rate = rate + add
                    self:SetTurnRate(rate)
                    WaitTicks(every)
                end
            end
            time = time - less
        else
            rate = 2 * th / time * DEG
            self:SetTurnRate(rate)
        end
        Terminal(self, K, time, rate)
    end

    local function Flight(self, K)
        -- (the UEF commander's nuke keeps its own launch effects)
        local fx = self.CreateEffects and self.InitialEffects and self.LaunchEffects
        if fx then self.CreateEffects(self, self.InitialEffects, self:GetArmy(), 1) end
        self:SetTurnRate(Draw(K.lr, K.lrR))
        local ticks = math.floor(Draw(K.lt, K.ltR) + 0.5)
        if ticks > 0 then WaitTicks(ticks) end
        if fx then
            self.CreateEffects(self, self.LaunchEffects, self:GetArmy(), 1)
            if self.ThrustEffects then self.CreateEffects(self, self.ThrustEffects, self:GetArmy(), 1) end
        end
        Boost(self, K)
        Glide(self, K)
    end

    -- a missile a flare or decoy turned: the original's own homing loop (its class's SetTurnRateByDist)
    local function Homing(self)
        self.WaitTime = 0.1
        if self.GetDistanceToTarget then self.Distance = self:GetDistanceToTarget() end
        while not self:BeenDestroyed() do
            self:SetTurnRateByDist()
            WaitSeconds(self.WaitTime or 0.1)
        end
    end

    -- F-sim-360: the split children
    local function ChildZigZag(child)
        WaitTicks(9)
        for k = 9, 1, -1 do
            child:ChangeMaxZigZag(k)
            child:ChangeZigZagFrequency(0.1 * k)
            WaitTicks(3)
        end
        child:ChangeMaxZigZag(0.5)
        child:ChangeZigZagFrequency(1)
    end

    local function ChildDamageData(self)
        local data = table.copy(self.DamageData or {})
        local l = self:GetLauncher()
        local s = l and IsUnit(l) and l:GetBlueprint().SplitDamage
        data.DamageAmount = (s and s.DamageAmount) or 0
        data.DamageRadius = (s and s.DamageRadius) or 1
        return data
    end

    local function Split(self)
        self.ReforgedSplit = true
        self:ReforgedStopFlight()
        local pos = self:GetPosition()
        local aim = Aim(self) or self.ReforgedAim or pos
        local ground = { aim[1], GetSurfaceHeight(aim[1], aim[3]), aim[3] }
        local data = self.ChildDamageData or ChildDamageData(self)
        local vx, vy, vz = self:GetVelocity()
        local speed = self:GetCurrentSpeed() * 10
        local l = self:GetLauncher()
        local byLauncher = l and IsUnit(l) and not l:BeenDestroyed()
        for i = 1, 3 do
            local child
            if byLauncher then
                local lp = l:GetPosition()
                child = l:CreateProjectile(SPLIT_BP, pos[1] - lp[1], pos[2] - lp[2], pos[3] - lp[3], vx, vy, vz)
            else
                child = self:CreateChildProjectile(SPLIT_BP)
            end
            if child and not child:BeenDestroyed() then
                if vx * vx + vy * vy + vz * vz > 0 then
                    child:SetVelocity(vx, vy, vz)
                    child:SetVelocity(speed)
                end
                child:PassDamageData(data)
                child.ReforgedWeapon = self.ReforgedWeapon
                child.ReforgedTarget = nil
                child.ReforgedCollideFriendly = self.ReforgedCollideFriendly
                child.ReforgedRedirected = self.ReforgedRedirected
                child:SetNewTargetGround(ground)
                child:TrackTarget(true)
                child:SetTurnRate(40)
                child:ChangeMaxZigZag(10)
                child:ForkThread(ChildZigZag)
            end
        end
    end

    -- the class of a tactical missile with the flight of its kind (the package's hooks of the missiles' scripts)
    function ReforgedTacticalFlight(Base, kind)
        local K = KINDS[kind] or KINDS.base
        local own = {
            ReforgedFlightKind = kind,
            OnCreate = function(self, inWater)
                Base.OnCreate(self, inWater)
                if K.sphere then Sphere(self) end
                self.ReforgedFlight = self:ForkThread(Flight, K)
            end,
            -- (the original's own thread, forked by the class's OnCreate, does nothing now)
            MovementThread = function(self) end,
            -- turned onto a shell in flight (a flare's or decoy's): the flight ends, the original's homing takes over
            SetNewTarget = function(self, target)
                Base.SetNewTarget(self, target)
                if self.ReforgedFlight and target and IsProjectile(target) then
                    self:ReforgedStopFlight()
                    if self.SetTurnRateByDist then
                        self.ReforgedFlight = self:ForkThread(Homing)
                        self.MoveThread = self.ReforgedFlight
                    end
                end
            end,
        }
        if K.split then
            local Missile = import('/lua/cybranprojectiles.lua').CLOATacticalMissileProjectile
            own.PassDamageData = function(self, damageData)
                Missile.PassDamageData(self, damageData)
                self.ChildDamageData = ChildDamageData(self)
            end
            own.OnDamage = function(self, instigator, amount, vector, damageType)
                -- (self.Split: the original's mark of a missile that struck something other than a shell)
                if not self.Split and not self.ReforgedSplit and not self:BeenDestroyed() and amount >= self:GetHealth() then
                    Split(self)
                end
                return Missile.OnDamage(self, instigator, amount, vector, damageType)
            end
        end
        return Class(Base)(own)
    end

    -- the split children's class (the package's hook of CIFMissileTacticalSplit01's script)
    function ReforgedSplitChild(Base)
        return Class(Base) {
            OnCreate = function(self, inWater)
                Base.OnCreate(self, inWater)
                Sphere(self)
            end,
            -- (the original's: 0.3 s out of reach of damage, then destroyed by water; the split gives the flight)
            DelayForDestruction = function(self)
                self.CanTakeDamage = false
                WaitSeconds(0.3)
                self.invincible = false
                self.CanTakeDamage = true
                self:SetDestroyOnWater(true)
            end,
        }
    end

    Projectile = Class(ProjectileBeforeFlight) {
        ReforgedStopFlight = function(self)
            local th = self.ReforgedFlight
            self.ReforgedFlight = nil
            if th then KillThread(th) end
        end,

        ReforgedGlide = function(self)
            local K = self.ReforgedFlightKind and KINDS[self.ReforgedFlightKind]
            if not K or self:BeenDestroyed() then return false end
            self:ReforgedStopFlight()
            self.ReforgedFlight = self:ForkThread(Glide, K)
            return true
        end,
    }
end
