-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-538, F-sim-361's flare half) Reforged games only (a
-- Reforged hook, package "fixes": joined to the end of /projectiles/AIMAntiMissile01/AIMAntiMissile01_script.lua).
-- The Aeon tactical missile defences' shell (the structure's, the cruiser's, the battleship's) carries its own flares:
-- besides its contact sphere of radius 1, three flare spheres of radius 13, 18 and 23, all centred on the shell. A
-- missile is asked when it crosses a sphere's surface, so the nested sizes catch missiles far out and close in. A
-- weapon's Flare table adds no flare of its own to this shell. An enemy tactical missile that touches the shell is shot
-- down with 200 damage (no blast) and the shell flies on. The rules of a flare's turn are in the package's
-- /lua/defaultantiprojectile.lua.
--
-- The engine finds a crossing only when the missile's own step crosses the sphere as it stands; the shell climbs and
-- falls fast, so a sphere that swept over a missile went unseen and the missile was first asked a few steps from its
-- target. Here the shell also watches every enemy tactical missile each tick: a crossing of a sphere (inward or outward)
-- or a touch, judged on the missile's path relative to the shell over the tick, is asked as the engine would ask it.
-- (A crossing asked twice turns nothing twice: a missile is turned once.)
do
    local Before = TypeClass
    local Flares = import('/lua/defaultantiprojectile.lua')
    local Flare = Flares.Flare
    local Catches = Flares.ReforgedFlareCatches
    local Missiles = import('/lua/sim/projectile.lua')
    local Spheres = { 13, 18, 23 }
    local TouchRadius = 1
    local TouchDamage = 200

    local function Touch(self, other)
        local by = self:GetLauncher()
        if by and by:BeenDestroyed() then by = nil end
        other:OnDamage(by, TouchDamage, Vector(0, 1, 0), 'Normal')
    end

    -- the missile's place relative to the shell
    local function Rel(self, m)
        local a = self:GetPosition()
        local b = m:GetPosition()
        return { b[1] - a[1], b[2] - a[2], b[3] - a[3] }
    end

    local function Len(v) return math.sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3]) end

    -- the closest the missile came to the shell over the tick (from p0 to p1, relative to the shell)
    local function Closest(p0, p1)
        local dx, dy, dz = p1[1] - p0[1], p1[2] - p0[2], p1[3] - p0[3]
        local dd = dx * dx + dy * dy + dz * dz
        local t = 0
        if dd > 0 then
            t = -(p0[1] * dx + p0[2] * dy + p0[3] * dz) / dd
            if t < 0 then t = 0 elseif t > 1 then t = 1 end
        end
        return Len({ p0[1] + t * dx, p0[2] + t * dy, p0[3] + t * dz })
    end

    local function Watch(self)
        local army = self:GetArmy()
        local seen = {}
        while true do
            local list = Missiles.ReforgedTacticalMissiles
            for i = 1, list.n do
                if self:BeenDestroyed() then return end
                local m = list[i]
                if m and Catches(army, m) then
                    local now = Rel(self, m)
                    local was = seen[m]
                    seen[m] = now
                    if was then
                        local d0, d1, near = Len(was), Len(now), Closest(was, now)
                        if d0 > TouchRadius and near <= TouchRadius then
                            Touch(self, m)
                        end
                        if not m:BeenDestroyed() then
                            for k = table.getn(Spheres), 1, -1 do
                                local r = Spheres[k]
                                if (d0 > r and near <= r) or (d0 <= r and d1 > r) then
                                    self.ReforgedFlareBy[r]:OnCollisionCheck(m)
                                    if m:BeenDestroyed() then break end
                                end
                            end
                        end
                    end
                end
            end
            WaitTicks(1)
            if self:BeenDestroyed() then return end
        end
    end

    TypeClass = Class(Before) {
        OnCreate = function(self, inWater)
            Before.OnCreate(self, inWater)
            self.ReforgedFlares = {}
            self.ReforgedFlareBy = {}
            for _, r in Spheres do
                local f = Flare { Owner = self, Radius = r }
                table.insert(self.ReforgedFlares, f)
                self.ReforgedFlareBy[r] = f
                self.Trash:Add(f)
            end
            self:ForkThread(Watch)
        end,

        AddFlare = function(self, tbl) end,

        OnCollisionCheck = function(self, other)
            if Catches(self:GetArmy(), other) then
                Touch(self, other)
                if other:BeenDestroyed() then return false end
            end
            return Before.OnCollisionCheck(self, other)
        end,
    }
end
