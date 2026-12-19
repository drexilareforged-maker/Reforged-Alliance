-- [reforged-rules] (2026-12-19, builder units2; PR-135 "the Scathis fires from one barrel, the barrel does not rotate",
-- Discord 12-12 and 12-16) Package "scathis", joined to the end of the game's own /units/URL0401/URL0401_script.lua in a
-- Reforged game only. The game's Scathis turns its six-barrel cylinder 60 degrees after every shell (its weapon's
-- PlayRackRecoil, which the game calls once per shot: one shell a shot, a rack recoil). Reforged's balance table gives
-- the weapon a salvo of 20 shells 0.25 s apart, and the game's weapon set-up refuses a rack recoil together with a muzzle
-- delay (rules/12-weapon-setup.lua takes the recoil out), so PlayRackRecoil is never called and the cylinder stood
-- still: one barrel fired all 20 shells.
--   * After every shell the cylinder is turned on by 60 degrees as the game's own does (its rotator), at 600 degrees a
--     second so that it is there by the next shell (the salvo's shells come a tick, 0.1 s, apart; the game's 120 is for one
--     shell every 1.9 s). The goal keeps counting up (the game's wraps it to 0 at 360; a rotator takes the shorter way round,
--     so a goal that runs more than half a turn ahead of it turns it backward).
--   * The barrel's slide back (the recoil) stays out: it is the part the set-up check refuses.
-- Not in Vanilla, which keeps the game's own one-shell shots.
do
    local Before = URL0401
    local Gun = Before.Weapons.Gun01
    local STEP, SPEED = 60, 600  -- (degrees a shell; degrees a second)

    URL0401 = Class(Before) {
        Weapons = {
            Gun01 = Class(Gun) {
                CreateProjectileAtMuzzle = function(self, muzzle)
                    Gun.CreateProjectileAtMuzzle(self, muzzle)
                    -- (the game's own turns it in PlayRackRecoil, which a salvo of several shells never reaches)
                    local rot = self.Rotator
                    -- (a weapon that still has its rack recoil gets PlayRackRecoil from the game: it turns itself)
                    if rot and not self.unit.Dead and (self:GetBlueprint().RackRecoilDistance or 0) == 0 then
                        -- (the goal keeps counting up: the game's own wraps it to 0 at 360, which would turn the cylinder
                        -- 300 degrees back the long way each time a salvo comes round)
                        self.Goal = (self.Goal or 0) + STEP
                        rot:SetSpeed(SPEED)
                        rot:SetGoal(self.Goal)
                        self.currentbarrel = (self.currentbarrel or 1) + 1
                        if self.currentbarrel > 6 then self.currentbarrel = 1 end
                        self.ReforgedBarrelTurns = (self.ReforgedBarrelTurns or 0) + 1
                    end
                end,
            },
        },
    }
    TypeClass = URL0401
end
