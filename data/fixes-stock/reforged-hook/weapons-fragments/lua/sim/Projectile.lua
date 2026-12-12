-- [reforged-weapons] (2026-12-12, builder tgt, eighth shift) Shells that split into fragment shells on impact, with
-- the numbers read from the shell's blueprint (balance.md package 6, the "fragments" rows; clean-room clarifications
-- Q2: a shell with Fragments N splits into N shells, one continuing straight and the others flung out at random
-- angles). A Reforged hook (package "weapons-fragments": joined to the end of /lua/sim/Projectile.lua after the
-- packages before it in name order; only in a Reforged game).
--
--   A shell whose blueprint has Physics.ReforgedFragments (the number of shells it becomes, the straight one included)
--   and Physics.ReforgedFragmentId (the shell blueprint the fragments are, as a path) splits on impact by those two
--   fields instead of the numbers its own script has: the original's six splitting shells (the Aeon and UEF
--   fragmentation sensor shells, the Aeon quantic clusters, the Seraphim Thuntho shell) hard-code their counts, 1 + 4,
--   1 + 5, 1 + 5, 1 + 8, 1 + 3 and 5 (no straight one). Each fragment takes the parent's damage record and flies off
--   with the original's own speed and sideways spread (kept per shell below); the straight one keeps the parent's
--   velocity. A fragment shell of the Aeon second stage that strikes a shield deals its damage and ends instead of
--   splitting, as the original's does. Anything else the shell's own script does on impact (the split effects, the
--   vision marker of the UEF shell) is done here too.
--   Physics.ReforgedFragmentRadius (the table's "spread radius of the fragments": 7 and 4 on the two Aeon sensor
--   shells; clarifications.md R-q5 Q26) is a distance on the ground: the shell's velocity is cut so that its speed is its
--   InitialSpeed (vMult = InitialSpeed / speed per second); t = ((vy + sqrt(vy^2 + 9.8 H)) / 4.9) / vMult is the time
--   the fragments take to fall H = DetonateBelowHeight (vy per second, negative falling); every fragment gets the
--   ballistic acceleration that drops the central one H in t, and the others a sideways speed radius / t (times a random
--   0.9 to 1.1) along an angle: evenly spaced from a random start, each moved by up to `var` spacings. Speeds are then
--   set to InitialSpeed (the central one) or InitialSpeed +- InitialSpeedRange (the others). The second stage's quirk
--   (clarifications.md Q26, Q30): its cut factor, ballistic acceleration and sideways speed are all worked out for the
--   first shell of it that splits in the game and kept for every later one (each later shell still reads its own
--   velocity, cuts it by the kept factor); `once` in its style. Its lift of 2 (Q30) is map units per second, added
--   last, to the vertical part of the fragments' velocity only, after the x10 and the cut and unscaled: the fall time
--   and the acceleration are worked out from the unlifted, uncut vertical speed.
--   No ReforgedFragments, no change. A shell with the fields but no entry below takes the UEF sensor shell's numbers;
--   without ReforgedFragmentRadius the original's fixed sideways push (spread, per tick) is used.
do
    local ProjectileBeforeFrag = Projectile
    local EffectTemplate = import('/lua/EffectTemplates.lua')
    local RandomFloat = import('/lua/utilities.lua').GetRandomFloat
    local VizMarker = import('/lua/sim/VizMarker.lua').VizMarker

    -- per shell (by blueprint name): the split effects (a template name; at the entity, or at the root bone), the
    -- speed of the fragments, the factor on the vertical velocity of the straight one and of the others, whether
    -- there is a straight one, the sideways spread, the angle variation (times the angle between neighbours)
    local Default = { fx = 'TFragmentationSensorShellFrag', bone = false, speed = 6, vy = 1, straight = true,
                      spread = 0.5, var = 0.35, viz = false, shield = false }
    local Styles = {
        tiffragmentationsensorshell01 = { viz = true },
        aiffragmentationsensorshell01 = { fx = 'Aeon_QuanticClusterFrag01', bone = true, speed = 16, vy = 0.8,
                                          spread = 0.8, var = 8, lift = 0 },
        aiffragmentationsensorshell02 = { fx = 'Aeon_QuanticClusterFrag02', bone = true, speed = 12, vy = 0.8,
                                          spread = 0.4, var = 13, shield = true, lift = 2, once = true },
        aifquanticcluster01 = { speed = 6, spread = 10 },
        aifquanticcluster02 = { speed = 6, spread = 5 },
        sifthunthoartilleryshell01 = { fx = 'SThunderStormCannonProjectileSplitFx', speed = 18, straight = false,
                                       spread = 0.15, var = 0.8 },
    }

    local FirstSplit = nil   -- { acceleration, sideways speed per tick, cut factor } of the first second-stage split of the game

    local function StyleOf(self)
        local id = self:GetBlueprint().BlueprintId or ''
        local _, _, found = string.find(id, '([^/]+)_proj%.bp$')
        local name = string.lower(found or '')
        local own = Styles[name]
        local out = {}
        for k, v in Default do out[k] = v end
        if own then for k, v in own do out[k] = v end end
        return out
    end

    local function Split(self, targetType, targetEntity)
        local ph = self:GetBlueprint().Physics
        local total, childBp = ph.ReforgedFragments, ph.ReforgedFragmentId
        local st = StyleOf(self)
        if st.shield and targetType == 'Shield' then
            self:DoDamage(self, self.DamageData, targetEntity)
            self:OnImpactDestroy(targetType, targetEntity)
            return
        end
        for _, e in EffectTemplate[st.fx] or {} do
            if st.bone then
                CreateEmitterAtBone(self, -1, self:GetArmy(), e)
            else
                CreateEmitterAtEntity(self, self:GetArmy(), e)
            end
        end
        local vx, vy, vz = self:GetVelocity()
        local radius = ph.ReforgedFragmentRadius
        local ballistic = nil   -- { acceleration, sideways speed per tick, vMult, speed, range }
        if type(radius) == 'number' and radius > 0 then
            local H, speed = ph.DetonateBelowHeight or 0, ph.InitialSpeed or 0
            local vxs, vys, vzs = vx * 10, vy * 10, vz * 10   -- (per second; the lift is added last, below)
            local now = math.sqrt(vxs * vxs + vys * vys + vzs * vzs)
            if H > 0 and speed > 0 and now > 0 then
                local mult = speed / now   -- the cut factor (the speed it makes is InitialSpeed per second)
                local t = ((vys + math.sqrt(vys * vys + 9.8 * H)) / 4.9) / mult
                if t > 0 then
                    local acceleration, sideways = 2 * (-H - vys * mult * t) / (t * t), radius / t / 10
                    if st.once then
                        -- (the quirk: the first shell of this kind to split sets them for the whole game)
                        if not FirstSplit then FirstSplit = { acceleration, sideways, mult } end
                        acceleration, sideways, mult = FirstSplit[1], FirstSplit[2], FirstSplit[3]
                    end
                    ballistic = { acceleration, sideways, mult, speed, ph.InitialSpeedRange or 0 }
                    -- the fragments' vector: cut by the factor, then the lift (per second) on the vertical part only
                    vx, vy, vz = vxs * mult / 10, (vys * mult + (st.lift or 0)) / 10, vzs * mult / 10
                end
            end
        end
        local function Child(x, y, z, speed)
            local c = self:CreateChildProjectile(childBp)
            c:SetVelocity(x, y, z)
            c:SetVelocity(speed)
            if ballistic then c:SetBallisticAcceleration(ballistic[1]) end
            c:PassDamageData(self.DamageData)
        end
        local random = total
        if st.straight then
            if ballistic then
                Child(vx, vy, vz, ballistic[4])
            else
                self:CreateChildProjectile(childBp):SetVelocity(vx, st.vy * vy, vz):SetVelocity(st.speed):PassDamageData(self.DamageData)
            end
            random = total - 1
        end
        if random > 0 then
            local angle = (2 * math.pi) / random
            local angleInitial = RandomFloat(0, angle)
            local variation = angle * st.var
            for i = 0, random - 1 do
                local a1 = angleInitial + i * angle + RandomFloat(-variation, variation)
                local a2 = angleInitial + i * angle + RandomFloat(-variation, variation)
                if ballistic then
                    local push = ballistic[2] * RandomFloat(0.9, 1.1)
                    Child(vx + math.sin(a1) * push, vy, vz + math.cos(a2) * push,
                        ballistic[4] + RandomFloat(-ballistic[5], ballistic[5]))
                else
                    local proj = self:CreateChildProjectile(childBp)
                    proj:SetVelocity(vx + math.sin(a1) * st.spread, st.vy * vy, vz + math.cos(a2) * st.spread)
                    proj:SetVelocity(st.speed)
                    proj:PassDamageData(self.DamageData)
                end
            end
        end
        if st.viz and self.Data then
            local pos = self:GetPosition()
            VizMarker({ X = pos[1], Z = pos[3], Radius = self.Data.Radius, LifeTime = self.Data.Lifetime,
                        Army = self.Data.Army, Omni = false, WaterVision = false })
        end
        self:Destroy()
    end

    Projectile = Class(ProjectileBeforeFrag) {
        OnCreate = function(self, inWater)
            ProjectileBeforeFrag.OnCreate(self, inWater)
            local ph = self:GetBlueprint().Physics
            if ph and type(ph.ReforgedFragments) == 'number' and ph.ReforgedFragments > 0
                and type(ph.ReforgedFragmentId) == 'string' then
                self.OnImpact = Split
            end
        end,
    }
end
