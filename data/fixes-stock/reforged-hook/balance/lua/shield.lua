-- [reforged-rules] (2026-12-11, builder bal) The Reforged shields (clean-room balance.md rules 3.1 and 3.9), a Reforged
-- hook (package "balance": joined to the end of /lua/shield.lua only in a Reforged game). The three shield classes of
-- this file become classes of our own made from the game's, so the units' scripts, which import them afterwards, get
-- these.
--
-- What a shield soaks of a hit (the rest goes on to the units under it), and what it takes itself:
--   - overcharge: every shield takes it whole (not cut by its owner's armour); a shield of a structure takes exactly
--     800 and one of a commander exactly 400;
--   - a commander's death blast: a static shield (its owner a structure) takes it whole; a mobile or personal shield
--     takes none of it, so it passes through to what is under it;
--   - everything else as the original: the owner's armour, then the handicap.
--
-- Spill-over: when a bubble shield (not a personal one) is hit for more than 1 by an enemy unit, every other bubble
-- shield that is up and overlaps it takes a share of that hit as a hit of its own, which spills no further. The share is
-- the hit shield's: its owner's Defense.Shield.ReforgedSpill (the mobile shield generators 0.3, the UEF shield boat
-- 0.35, the Continental 0.5, the Fatboy 0), else the UEF support commander's shield field 0.2 and the UEF commander's
-- bubble 0 (their shields come from upgrades), else 0.15. The bubbles are kept in the order they were made and visited
-- in it, so every PC of a game does the same.
do
    local function Has(cat, unit) return unit and IsUnit(unit) and EntityCategoryContains(cat, unit) end

    -- The damage this shield takes of a hit, before its health caps it.
    local function Takes(self, amount, type)
        local owner = self.Owner
        if type == 'Overcharge' then
            if Has(categories.COMMAND, owner) then return 400 end
            if Has(categories.STRUCTURE, owner) then return 800 end
            return amount
        elseif type == 'Deathnuke' then
            if Has(categories.STRUCTURE, owner) then return amount end
            return 0
        end
        return nil
    end

    local function Reforged(base)
        return Class(base) {
            OnGetDamageAbsorption = function(self, instigator, amount, type)
                local t = Takes(self, amount, type)
                if t == nil then return base.OnGetDamageAbsorption(self, instigator, amount, type) end
                return math.min(self:GetHealth(), t)
            end,

            GetOverkill = function(self, instigator, amount, type)
                local t = Takes(self, amount, type)
                if t == nil then return base.GetOverkill(self, instigator, amount, type) end
                return math.max(0, t - self:GetHealth())
            end,
        }
    end

    local Bubbles = {}

    local function SpillShare(shield)
        local owner = shield.Owner
        local bp = owner and owner.GetBlueprint and owner:GetBlueprint()
        local s = bp and bp.Defense and bp.Defense.Shield and bp.Defense.Shield.ReforgedSpill
        if type(s) == 'number' then return s end
        if Has(categories.UEF * categories.COMMAND, owner) then return 0 end
        if Has(categories.UEF * categories.SUBCOMMANDER, owner) then return 0.2 end
        return 0.15
    end

    local function NoMark() end

    local function Spill(from, instigator, damage, vector, type)
        local pos = from:GetPosition()
        local r = from.ReforgedRadius or 0
        local alive, hit = {}, {}
        for _, s in ipairs(Bubbles) do
            if not s.ReforgedGone then
                table.insert(alive, s)
                if s ~= from and s:IsOn() then
                    local p = s:GetPosition()
                    local dx, dy, dz = p[1] - pos[1], p[2] - pos[2], p[3] - pos[3]
                    local reach = r + (s.ReforgedRadius or 0)
                    if dx * dx + dy * dy + dz * dz < reach * reach then table.insert(hit, s) end
                end
            end
        end
        Bubbles = alive
        for _, s in ipairs(hit) do
            if not s.ReforgedGone then
                s.ReforgedSpilled = true
                -- [shieldmarks] (2026-12-26, TODO 129, a player: "hit marks in places nothing struck, out over open
                -- ground") `vector` is the way of the hit from the struck shield: the neighbour drew a mark of its own
                -- with it, off its own middle. Nothing struck the neighbour, so it shows none.
                s.CreateImpactEffect = NoMark
                s:OnDamage(instigator, damage, vector, type)
                s.CreateImpactEffect = nil
                s.ReforgedSpilled = nil
            end
        end
    end

    local function Bubble(base)
        return Class(base) {
            OnCreate = function(self, spec)
                base.OnCreate(self, spec)
                self.ReforgedRadius = (spec.Size or 0) / 2
                table.insert(Bubbles, self)
            end,

            OnDestroy = function(self)
                self.ReforgedGone = true
                base.OnDestroy(self)
            end,

            OnDamage = function(self, instigator, amount, vector, type)
                base.OnDamage(self, instigator, amount, vector, type)
                if self.ReforgedSpilled or amount <= 1 or self.ReforgedGone then return end
                if not (instigator and IsUnit(instigator) and not instigator:BeenDestroyed()) then return end
                if not IsEnemy(self:GetArmy(), instigator:GetArmy()) then return end
                local share = SpillShare(self)
                if share > 0 then Spill(self, instigator, amount * share, vector, type) end
            end,
        }
    end

    Shield = Bubble(Reforged(Shield))
    UnitShield = Reforged(UnitShield)
    AntiArtilleryShield = Bubble(Reforged(AntiArtilleryShield))
end
