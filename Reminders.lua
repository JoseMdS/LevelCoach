-- LevelCoach reminders: out of combat, small blue-bordered icons above the main icon for things you
-- forgot: a missing self-buff, a weapon without poison (Rogue) or imbue (Shaman), or no pet.
-- Out of combat the game shows addons your auras, so this works on Forever too. The icons are plain
-- frames (not secure buttons), so showing and hiding them can never cause a blocked action.

local _, ns = ...
if not ns.specs[ns.playerClass] then return end -- class not supported: nothing to remind

local SIZE, MAX = 28, 6
local EXPIRING = 60 -- remind this many seconds before a long buff runs out

-- Per class: any = buffs that count (yours or a group member's), like = name pattern that counts,
-- cast = what to suggest (first one you know), spec = only for that spec.
local BUFFS = {
    SHAMAN = {
        { any = { "Lightning Shield" }, cast = { "Lightning Shield" } },
    },
    PALADIN = {
        { like = " Aura$", cast = { "Sanctity Aura", "Retribution Aura", "Devotion Aura" }, spec = "Retribution" },
        { like = " Aura$", cast = { "Devotion Aura", "Retribution Aura" }, spec = "Protection" },
        { like = "Blessing of", cast = { "Blessing of Might", "Blessing of Kings" }, spec = "Retribution" },
        { like = "Blessing of", cast = { "Blessing of Sanctuary", "Blessing of Kings", "Blessing of Might" }, spec = "Protection" },
        { any = { "Righteous Fury" }, cast = { "Righteous Fury" }, spec = "Protection" },
    },
    DRUID = {
        { any = { "Mark of the Wild", "Gift of the Wild" }, cast = { "Mark of the Wild" } },
        { any = { "Thorns" }, cast = { "Thorns" } },
    },
    MAGE = {
        { any = { "Arcane Intellect", "Arcane Brilliance" }, cast = { "Arcane Intellect" } },
        { any = { "Molten Armor", "Mage Armor", "Ice Armor", "Frost Armor" },
          cast = { "Molten Armor", "Mage Armor", "Ice Armor", "Frost Armor" } },
    },
    WARLOCK = {
        { any = { "Fel Armor", "Demon Armor", "Demon Skin" }, cast = { "Fel Armor", "Demon Armor", "Demon Skin" } },
    },
    PRIEST = {
        { any = { "Power Word: Fortitude", "Prayer of Fortitude" }, cast = { "Power Word: Fortitude" } },
        { any = { "Inner Fire" }, cast = { "Inner Fire" } },
        { any = { "Shadowform" }, cast = { "Shadowform" }, spec = "Shadow" },
    },
    HUNTER = {
        { like = "^Aspect of", cast = { "Aspect of the Hawk", "Aspect of the Monkey" } },
        { any = { "Trueshot Aura" }, cast = { "Trueshot Aura" }, spec = "Marksmanship" },
    },
}

local function FirstKnown(list)
    for _, name in ipairs(list) do
        if ns.Known(name) then return name end
    end
end

local POISON_ICON = "Interface\\Icons\\Ability_Poisons"

-- A poison in your bags (name, icon), so the reminder can show what to apply
local function PoisonInBags()
    if not C_Container or not C_Container.GetContainerNumSlots then return nil end
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local link = info and info.hyperlink
            local name = link and link:match("%[(.-)%]")
            if name and name:find("Poison") and not name:find("Crippling") then
                return name, info.iconFileID
            end
        end
    end
end

local function IsWeapon(slot)
    local id = GetInventoryItemID and GetInventoryItemID("player", slot)
    if not id then return false end
    local classID
    if C_Item and C_Item.GetItemInfoInstant then classID = select(6, C_Item.GetItemInfoInstant(id))
    elseif GetItemInfoInstant then classID = select(6, GetItemInfoInstant(id)) end
    return classID == 2
end

-- Weapons without an enchant (or with under 5 minutes left): "main-hand weapon", "off-hand weapon", "weapons" or nil
local function WeaponsMissing(checkOff)
    if not GetWeaponEnchantInfo then return nil end
    local hasMain, mainMs, _, _, hasOff, offMs = GetWeaponEnchantInfo()
    hasMain, mainMs = ns.Clean(hasMain, "auras"), ns.Clean(mainMs, "auras")
    hasOff, offMs = ns.Clean(hasOff, "auras"), ns.Clean(offMs, "auras")
    if hasMain == nil then return nil end
    local main = IsWeapon(16) and (not hasMain or (mainMs or 0) < 300000)
    local off = checkOff and IsWeapon(17) and (not hasOff or (offMs or 0) < 300000)
    if main and off then return "weapons" end
    if main then return "main-hand weapon" end
    if off then return "off-hand weapon" end
end

-- list of { texture, tooltip } for what's missing right now
local function Collect()
    local out = {}
    local spec = ns.current
    if not spec then return out end

    for _, b in ipairs(BUFFS[ns.playerClass] or {}) do
        if not b.spec or b.spec == spec.name then
            local cast = FirstKnown(b.cast)
            if cast then
                local missing
                if b.like then
                    missing = not ns.HasBuffLike(b.like)
                else
                    missing = true
                    for _, name in ipairs(b.any) do
                        local left = ns.BuffLeft(name)
                        if left == nil then missing = not ns.HasBuff(name) break end
                        if left > EXPIRING then missing = false break end
                        if left > 0 then missing = "soon" end
                    end
                end
                if missing then
                    out[#out + 1] = { ns.Texture(cast), cast .. (missing == "soon" and " is running out" or " is missing"), cast }
                end
            end
        end
    end

    if ns.playerClass == "ROGUE" and (UnitLevel("player") or 0) >= 20 then
        local which = WeaponsMissing(true)
        if which then
            local name, icon = PoisonInBags()
            out[#out + 1] = { icon or POISON_ICON, "No poison on your " .. which
                .. (name and (" (you have " .. name .. ")") or " (buy poisons from a poison vendor)") }
        end
    elseif ns.playerClass == "SHAMAN" then
        local imbue = FirstKnown(spec.name == "Enhancement"
            and { "Windfury Weapon", "Flametongue Weapon", "Rockbiter Weapon" }
            or { "Flametongue Weapon", "Rockbiter Weapon" })
        if imbue and WeaponsMissing(false) then
            out[#out + 1] = { ns.Texture(imbue), "No weapon imbue: cast " .. imbue, imbue }
        end
    end

    -- Pets
    if ns.playerClass == "HUNTER" or ns.playerClass == "WARLOCK" then
        local exists = ns.Clean(UnitExists("pet"), "other")
        if exists == false or ns.PetDead() then
            local list
            if ns.playerClass == "HUNTER" then
                list = ns.PetDead() and { "Revive Pet" } or { "Call Pet", "Revive Pet" }
            else
                list = { "Summon Felguard", "Summon Voidwalker", "Summon Imp" }
            end
            local spell = FirstKnown(list)
            if spell then out[#out + 1] = { ns.Texture(spell), "No pet: " .. spell, spell } end
        end
    end
    return out
end
ns.CollectReminders = Collect

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------
local holder = CreateFrame("Frame", "LevelCoachReminders", UIParent)
holder:SetSize(SIZE, SIZE)
holder:Hide()
ns.reminderFrame = holder

local icons = {}
for i = 1, MAX do
    local b = CreateFrame("Frame", nil, holder, "BackdropTemplate")
    b:SetSize(SIZE, SIZE)
    b:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
    b:SetBackdropBorderColor(0.2, 0.6, 1, 1)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetPoint("TOPLEFT", 2, -2)
    b.tex:SetPoint("BOTTOMRIGHT", -2, 2)
    b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("LevelCoach")
        GameTooltip:AddLine(self.text or "", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    icons[i] = b
end

local function Busy()
    if ns.InCombat() then return true end
    if IsMounted and IsMounted() then return true end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
    if UnitOnTaxi and UnitOnTaxi("player") then return true end
    return false
end

local function Update()
    local main = _G.LevelCoachFrame
    local db = ns.db
    if not db or not db.showReminders or not ns.current or not main or not main:IsShown() or Busy() then
        holder:Hide()
        return
    end
    local list = Collect()
    local n = math.min(#list, MAX)
    if n == 0 then holder:Hide() return end
    holder:SetScale(main:GetScale())
    holder:ClearAllPoints()
    -- Above the main icon, clear of the swing timer bars
    holder:SetPoint("BOTTOM", main, "TOP", 0, 24)
    local width = n * SIZE + (n - 1) * 4
    holder:SetSize(width, SIZE)
    for i, b in ipairs(icons) do
        local r = list[i]
        if r and i <= n then
            b:ClearAllPoints()
            b:SetPoint("LEFT", holder, "LEFT", (i - 1) * (SIZE + 4), 0)
            b.tex:SetTexture(r[1] or POISON_ICON)
            b.text = r[2]
            b:Show()
        else
            b:Hide()
        end
    end
    holder:Show()
end
ns.UpdateReminders = function() pcall(Update) end

local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 1 then return end
    acc = 0
    local ok, err = pcall(Update)
    if not ok then ns.lastError = "reminders: " .. tostring(err) end
end)
ticker:RegisterEvent("PLAYER_REGEN_DISABLED")
ticker:SetScript("OnEvent", function() holder:Hide() end) -- hide right away when a fight starts
