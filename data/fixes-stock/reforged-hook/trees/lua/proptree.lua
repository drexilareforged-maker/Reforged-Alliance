-- [supcom-fork] (2026-12-12, builder fact) Trees: tree groups split with their whole value; trees fall and burn but
-- lose nothing to damage (the clean-room notes F-sim-322, 323). A Reforged hook (package "trees": joined to the end of
-- /lua/proptree.lua only in a Reforged game). Tree and TreeGroup are made anew on top of what they are; the engine
-- makes a tree prop from this module's classes by name, so every tree has them.
-- F-sim-322 A tree group breaks into single trees on any damage (and, as before, when something touches it). Its value
--   is shared out: each tree gets the group's maximum mass and energy x the part of the group still there
--   (ReforgedReclaimLeft: health x the part not reclaimed) / the number of trees, and the group's time multiplier /
--   that number. The group's whole remaining value lives on in its trees. (The original gave each tree its own
--   blueprint's value, and broke a group on damage only 1 time in 10.)
-- F-sim-323 Damage takes no health from a tree; disintegrating or reclaiming removes it.
--   * Knock-down ('Force', or the tree-only knock-down 'TreeForce'): the tree falls (its broken mesh, no collision,
--     so shots pass it); it lies 15 to 20 s, then another 15 to 20 s, sinks and is gone 10 ticks later. A fallen tree
--     never burns.
--   * Catching fire: nuclear damage when Random(1, 250) < 5; fire ('Fire', or the tree-only 'TreeFire') 2 in 35; any
--     other type 1 in 20. A new fire starts only if Random(1, 150) is above the number of trees burning now (at most
--     150 at once).
--   * A burning tree shows its broken mesh after 5 to 6 s; halfway through and at its end it sets fire to the trees
--     within 1 (tree-only fire: no unit, wreck or other prop is touched); at its end it falls in a random direction,
--     then sinks away as before. Units still push it.
--   (The original: damage took health and killed a tree; other damage set it on fire 1 in 8 (nuclear 4 in 250); a
--   burning tree dealt ordinary fire damage around it; a fallen tree lay 30 s, sank for 10 and still stopped shots.)
do
    local PropModule = import('/lua/sim/Prop.lua')
    local FireEffects = import('/lua/EffectTemplates.lua').TreeBurning01
    local Explosions = import('/lua/defaultexplosions.lua')
    local Between = import('/lua/utilities.lua').GetRandomFloat

    local burning = 0       -- trees burning now (all armies: trees belong to no one)

    local function Left(prop)
        local f = rawget(PropModule, 'ReforgedReclaimLeft')
        return f and f(prop) or 1
    end

    local function Knock(type) return type == 'Force' or type == 'TreeForce' end
    local function Fire(type) return type == 'Fire' or type == 'TreeFire' end

    -- tree-only fire on the standing and burning trees within 1 of `tree` (not itself)
    local function Spread(tree)
        if tree:BeenDestroyed() then return end
        local x, y, z = tree:GetPositionXYZ()
        for _, e in pairs(GetReclaimablesInRect(x - 1, z - 1, x + 1, z + 1) or {}) do
            if e ~= tree and not IsUnit(e) and e.ReforgedTree and not e:BeenDestroyed() then
                local px, py, pz = e:GetPositionXYZ()
                local dx, dz = px - x, pz - z
                if dx * dx + dz * dz <= 1 then e:OnDamage(tree, 1, { dx, 0, dz }, 'TreeFire') end
            end
        end
    end

    local function StopBurning(self)
        if self.ReforgedBurning then
            self.ReforgedBurning = nil
            burning = burning - 1
        end
    end

    -- (for the tests) the number of trees burning now
    function ReforgedTreesBurning() return burning end

    local TreeBeforeReforged = Tree
    Tree = Class(TreeBeforeReforged) {
        ReforgedTree = true,

        -- falls, away along `dir` (a knock-down)
        ReforgedFall = function(self, dir)
            self.Motor = self.Motor or self:FallDown()
            self.Motor:Whack(dir[1] or 0, dir[2] or 0, dir[3] or 0, 1, true)
            self:SetMesh(self:GetBlueprint().Display.MeshBlueprintWrecked)
            ChangeState(self, self.FallingState)
        end,

        ReforgedIgnite = function(self, type)
            local catch
            if type == 'Nuke' then
                catch = Random(1, 250) < 5
            elseif Fire(type) then
                catch = Random(1, 35) <= 2
            else
                catch = Random(1, 20) <= 1
            end
            if catch and Random(1, 150) > burning then
                if type == 'Nuke' then self.BurnFromNuke = true end
                ChangeState(self, self.BurningState)
            end
        end,

        OnDamage = function(self, instigator, amount, direction, type)
            if Knock(type) then
                self:ReforgedFall(direction or { 0, 0, 0 })
            elseif type == 'Disintegrate' then
                self:Destroy()
            elseif type ~= 'Reclaimed' then
                self:ReforgedIgnite(type)
            end
        end,

        OnDestroy = function(self)
            StopBurning(self)
            return TreeBeforeReforged.OnDestroy(self)
        end,

        BurningState = State {
            Main = function(self)
                if not self.ReforgedBurning then
                    self.ReforgedBurning = true
                    burning = burning + 1
                end
                local effects = {}
                for _, v in FireEffects do
                    local fx = CreateEmitterAtEntity(self, -1, v):OffsetEmitter(0, 0.5, 0):ScaleEmitter(4)
                    table.insert(effects, fx)
                    self.Trash:Add(fx)
                end
                local light = CreateLightParticleIntel(self, -1, -1, 1.5, 10, 'glow_03', 'ramp_flare_02')
                table.insert(effects, light)
                self.Trash:Add(light)
                self:PlayPropSound('BurnStart')
                self:PlayPropAmbientSound('BurnLoop')
                local mesh = self:GetBlueprint().Display.MeshBlueprintWrecked
                self.Trash:Add(ForkThread(function()
                    WaitSeconds(5 + Random())
                    if not self:BeenDestroyed() then self:SetMesh(mesh) end
                end))
                WaitSeconds(0.5)
                for i = 5, 1, -1 do
                    for _, v in effects do v:Destroy() end
                    effects = {}
                    for _, v in FireEffects do
                        local fx = CreateAttachedEmitter(self, -2, -1, v):OffsetEmitter(0, 0, 0.3):ScaleEmitter(i * 0.5)
                        table.insert(effects, fx)
                        self.Trash:Add(fx)
                    end
                    WaitSeconds(3 + Random(1, 10) * 0.1)
                    if i == 3 then Spread(self) end
                end
                Spread(self)
                StopBurning(self)
                self.Motor = self.Motor or self:FallDown()
                self.Motor:Whack(Between(-1, 1), 0, Between(-1, 1), 0.25, true)
                WaitSeconds(5)
                Explosions.CreateScorchMarkSplat(self, 0.5, -1)
                self:PlayPropAmbientSound(nil)
                for _, v in effects do v:Destroy() end
                self:SinkAway(-0.1)
                self.Motor = nil
                WaitSeconds(10)
                self:Destroy()
            end,

            OnCollisionCheck = function(self, other)
                return IsUnit(other) and true or false
            end,

            OnCollision = function(self, other, nx, ny, nz, depth)
                self.Motor = self.Motor or self:FallDown()
                local obp = other:GetBlueprint()
                if ((obp.SizeX or 0) * (obp.SizeZ or 0)) > 0.2 then
                    self.Motor:Whack(nx, ny, nz, depth, true)
                else
                    self.Motor:Whack(nx, ny, nz, 0.05, false)
                end
            end,

            OnDamage = function(self, instigator, amount, direction, type)
                if Knock(type) then
                    local d = direction or { 0, 0, 0 }
                    self.Motor = self.Motor or self:FallDown()
                    self.Motor:Whack(d[1] or 0, d[2] or 0, d[3] or 0, 1, true)
                elseif type == 'Disintegrate' then
                    self:Destroy()
                end
            end,
        },

        FallingState = State {
            Main = function(self)
                WaitSeconds(15 + 5 * Random())
                WaitSeconds(15 + 5 * Random())
                self:SinkAway(-0.1)
                self.Motor = nil
                WaitTicks(10)
                self:Destroy()
            end,

            OnCollisionCheck = function(self, other) return false end,

            OnCollision = function(self, other, nx, ny, nz, depth) end,

            OnDamage = function(self, instigator, amount, direction, type)
                if type == 'Disintegrate' then self:Destroy() end
            end,
        },

        DeadState = State {
            Main = function(self) end,
            OnCollisionCheck = function(self, other) return false end,
            OnCollision = function(self, other, nx, ny, nz, depth) end,
            OnDamage = function(self, instigator, amount, direction, type) end,
        },
    }

    local GroupBeforeReforged = TreeGroup
    TreeGroup = Class(GroupBeforeReforged) {
        OnDamage = function(self, instigator, amount, direction, type)
            self:Breakup()
        end,

        Breakup = function(self)
            if self:BeenDestroyed() then return end
            local left = Left(self)
            local mass, energy = (self.MaxMassReclaim or 0) * left, (self.MaxEnergyReclaim or 0) * left
            local mult = self.ReclaimTimeMassMult or 1
            local trees = GroupBeforeReforged.Breakup(self)
            local live = {}
            for _, t in trees or {} do
                if t and not t:BeenDestroyed() then table.insert(live, t) end
            end
            local n = table.getn(live)
            if n > 0 then
                for _, t in live do
                    t:SetMaxReclaimValues(mult / n, mult / n, mass / n, energy / n)
                    t:SetReclaimValues(mult / n, mult / n, mass / n, energy / n)
                end
            end
            return trees
        end,
    }
end
