-- [fixes] (2026-12-11, builder bugs2, seventh shift; clean-room sim.md F-sim-612) Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /projectiles/SANHeavyCavitationTorpedo01/SANHeavyCavitationTorpedo01_script.lua).
-- The Seraphim torpedo bomber's torpedo fell to the water, then homed on its target as a whole torpedo for 1 s before
-- it split; a hit in that second dealt the whole damage, and the split took a third off the shell's own damage table.
-- Here it splits the moment it enters the water: three homing torpedoes, each with its own copy of the damage table at
-- a third of the damage, spread around the way it was going at the same speed as before, and the torpedo itself goes.
do
    local Before = TypeClass
    local Child = '/projectiles/SANHeavyCavitationTorpedo04/SANHeavyCavitationTorpedo04_proj.bp'

    TypeClass = Class(Before) {
        ProjectileSplit = function(self)
            if self:BeenDestroyed() then return end
            local vx, vy, vz = self:GetVelocity()
            local n = 3
            local step = 2 * math.pi / n
            local start = Random() * step
            local data = {}
            for k, v in self.DamageData or {} do data[k] = v end
            data.DamageAmount = (data.DamageAmount or 0) / n
            local target = self:GetTrackingTarget()
            for _, fx in import('/lua/EffectTemplates.lua').SHeavyCavitationTorpedoSplit or {} do
                CreateEmitterAtEntity(self, self:GetArmy(), fx)
            end
            for i = 0, n - 1 do
                local a = start + i * step + (Random() - 0.5) * 0.6 * step
                local c = self:CreateChildProjectile(Child)
                -- (2026-12-25) A child the engine ended as it made it is left alone. The balance makes this child
                -- home from its making (Physics.TrackTarget), and the engine, as the original's, destroys a homing
                -- shell that is made with no target in its constructor: its OnCreate never runs, so it has no
                -- damage table, yet the script still gets the object. PassDamageData on it raised "Attempt to set
                -- attribute 'DamageRadius' on nil" whenever the target had died while the torpedo fell: the split
                -- ended there and the whole torpedo lived on with the whole damage. Now the three are made and
                -- passed over (as the flight package's split passes over such a child), and the torpedo goes.
                if c and not c:BeenDestroyed() then
                    local copy = {}
                    for k, v in data do copy[k] = v end
                    c:PassDamageData(copy)
                    c:PassData(target)
                    c:SetVelocity(vx + math.sin(a) * 0.4, vy, vz + math.cos(a) * 0.4)
                    c:SetVelocity(10)
                end
            end
            self:Destroy()
        end,
    }
end
