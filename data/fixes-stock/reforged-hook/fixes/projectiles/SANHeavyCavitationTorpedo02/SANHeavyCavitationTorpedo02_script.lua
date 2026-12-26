-- [fixes] (2026-12-26) Reforged games only (a Reforged hook, package "fixes": joined to the end of
-- /projectiles/SANHeavyCavitationTorpedo02/SANHeavyCavitationTorpedo02_script.lua). The torpedo of the Seraphim torpedo launcher
-- (XSB2205) splits in three half a second after its launch. When its target had died by then, the engine ended each part as it made
-- it (a homing shell without a target), the script stopped at the first one ("Attempt to set attribute 'DamageRadius' on nil") and
-- the whole torpedo went on with a third of its damage. As in SANHeavyCavitationTorpedo01, such parts are passed over and the
-- torpedo goes. The spread, the damage and the draws of the random numbers are as they were.
do
    local Before = TypeClass
    local Child = '/projectiles/SANHeavyCavitationTorpedo03/SANHeavyCavitationTorpedo03_proj.bp'
    local Between = import('/lua/utilities.lua').GetRandomFloat

    TypeClass = Class(Before) {
        ProjectileSplit = function(self)
            WaitSeconds(.5)
            if self:BeenDestroyed() then return end
            local vx, vy, vz = self:GetVelocity()
            local n = 3
            local step = 2 * math.pi / n
            local start = Between(0, step)
            local loose = step * 0.4
            local data = {}
            for k, v in self.DamageData or {} do data[k] = v end
            data.DamageAmount = (data.DamageAmount or 0) / n
            for _, fx in import('/lua/EffectTemplates.lua').SHeavyCavitationTorpedoSplit or {} do
                CreateEmitterAtEntity(self, self:GetArmy(), fx)
            end
            for i = 0, n - 1 do
                local x = vx + math.sin(start + i * step + Between(-loose, loose)) * 0.4
                local z = vz + math.cos(start + i * step + Between(-loose, loose)) * 0.4
                local c = self:CreateChildProjectile(Child)
                if c and not c:BeenDestroyed() then
                    c:PassDamageData(data)
                    c:PassData(self:GetTrackingTarget())
                    c:SetVelocity(x, vy, z)
                    c:SetVelocity(7)
                end
            end
            self:Destroy()
        end,
    }
end
