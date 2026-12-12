-- [reforged-rules] (2026-12-11, builder bal) Target priorities written as category expressions, a Reforged hook (package
-- "balance": joined to the end of /lua/sim/weapon.lua, after the game's own /schook hook, only in a Reforged game).
-- The Reforged balance gives some weapons priorities such as '(AIR * MOBILE - INTELLIGENCE)'. The engine's
-- ParseEntityCategory knows names only (a space between names is their intersection, a comma their union), so a
-- priority with brackets or operators is read here instead:
--   expression = term { ('+' | '-') term }        union, difference
--   term       = factor { ['*'] factor }          intersection ('*', or names side by side as the engine reads them)
--   factor     = NAME | '(' expression ')'
-- A priority without any of '(', ')', '+', '-', '*' goes to ParseEntityCategory as before.
-- Also here: weapons the balance removes stay off, and a weapon's second, turn-only yaw (TurretBoneDualYaw).
do
    local WeaponBeforeBalance = Weapon

    local function Tokens(s)
        local t = {}
        local i, n = 1, string.len(s)
        while i <= n do
            local c = string.sub(s, i, i)
            if c == ' ' or c == ',' then
                i = i + 1
            elseif c == '(' or c == ')' or c == '+' or c == '-' or c == '*' then
                table.insert(t, c)
                i = i + 1
            else
                local j = i
                while j <= n do
                    local d = string.sub(s, j, j)
                    if d == ' ' or d == ',' or d == '(' or d == ')' or d == '+' or d == '-' or d == '*' then break end
                    j = j + 1
                end
                table.insert(t, string.sub(s, i, j - 1))
                i = j
            end
        end
        return t
    end

    local function Parse(s)
        local t = Tokens(s)
        local pos = 1
        local expression
        local function factor()
            local tok = t[pos]
            if tok == '(' then
                pos = pos + 1
                local v = expression()
                if t[pos] == ')' then pos = pos + 1 end
                return v
            end
            pos = pos + 1
            return ParseEntityCategory(tok or '')
        end
        local function term()
            local v = factor()
            while t[pos] and t[pos] ~= '+' and t[pos] ~= '-' and t[pos] ~= ')' do
                if t[pos] == '*' then pos = pos + 1 end
                v = v * factor()
            end
            return v
        end
        expression = function()
            local v = term()
            while t[pos] == '+' or t[pos] == '-' do
                local op = t[pos]
                pos = pos + 1
                local w = term()
                if op == '+' then v = v + w else v = v - w end
            end
            return v
        end
        return expression()
    end

    local function Category(v)
        if type(v) ~= 'string' then return v end
        if string.find(v, '[%(%)%+%-%*]') then return Parse(v) end
        return ParseEntityCategory(v)
    end

    local function Removed(self)
        local own = self:GetBlueprint().Reforged
        return own and own.Removed
    end

    Weapon = Class(WeaponBeforeBalance) {
        -- A weapon the balance takes away (Reforged.Removed, the balance rows) stays in the unit's list, since its
        -- script may name it, and is kept off whatever the script asks.
        OnCreate = function(self)
            WeaponBeforeBalance.OnCreate(self)
            if Removed(self) then self:SetWeaponEnabled(false) end
        end,

        SetWeaponEnabled = function(self, enable)
            if enable and Removed(self) then enable = false end
            return WeaponBeforeBalance.SetWeaponEnabled(self, enable)
        end,

        -- A second, turn-only yaw (TurretBoneDualYaw: its bone; TurretDualYaw, TurretDualYawRange, TurretDualYawSpeed,
        -- each the weapon's own yaw value when unset): one more aim controller on that bone, one step of precedence
        -- below the weapon's, made after the weapon's own and always on, so a gun whose own yaw is narrow turns the
        -- body under it (clean-room clarifications.md section 6: the Loyalist's Heavy Electron Bolter on its Torso).
        SetupTurret = function(self)
            WeaponBeforeBalance.SetupTurret(self)
            local bp = self:GetBlueprint()
            local bone = bp.TurretBoneDualYaw
            if type(bone) ~= 'string' or bone == '' or bp.TurretDualManipulators or not self.AimControl then return end
            if not self.unit:ValidateBone(bone) then return end
            local yaw = bp.TurretDualYaw or bp.TurretYaw or 0
            local range = bp.TurretDualYawRange or bp.TurretYawRange or 180
            local speed = bp.TurretDualYawSpeed or bp.TurretYawSpeed or 90
            local c = CreateAimController(self, 'ReforgedDualYaw', bone)
            c:SetPrecedence((bp.AimControlPrecedence or 10) - 1)
            c:SetFiringArc(yaw - range, yaw + range, speed, 0, 0, 0)
            self.unit.Trash:Add(c)
            self.ReforgedDualYaw = c
        end,

        SetWeaponPriorities = function(self, priTable)
            local list = priTable or self:GetBlueprint().TargetPriorities
            if not list then return end
            if type(list[1]) ~= 'string' then
                return WeaponBeforeBalance.SetWeaponPriorities(self, priTable)
            end
            local cats = {}
            for _, v in ipairs(list) do
                table.insert(cats, Category(v))
            end
            self:SetTargetingPriorities(cats)
        end,
    }
end
