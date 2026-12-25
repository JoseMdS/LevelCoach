-- LevelCoach settings window: Esc > Options > AddOns > LevelCoach, or /lc config.
-- Every control writes straight into LevelCoachDB (the same settings the /lc commands change).

local ADDON, ns = ...
if not ns.specs[ns.playerClass] then return end

local panel = CreateFrame("Frame", "LevelCoachOptions")
panel.name = "LevelCoach"
panel:Hide()
local refreshers = {}

local function Apply() if ns.ApplySettings then ns.ApplySettings() end end

local function Header(text, y)
    local fs = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 16, y)
    fs:SetText(text)
    return fs
end

local function Check(label, key, tip, x, y, onChange)
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", x, y)
    cb:SetSize(26, 26)
    local fs = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    fs:SetText(label)
    if cb.Text then cb.Text:SetText("") end
    if cb.text then cb.text:SetText("") end
    cb:SetScript("OnClick", function(self)
        ns.db[key] = self:GetChecked() and true or false
        if onChange then onChange(ns.db[key]) end
        Apply()
    end)
    if tip then
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label)
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    refreshers[#refreshers + 1] = function() cb:SetChecked(ns.db[key] and true or false) end
    return cb
end

-- A row of buttons where one is selected (mode, spec)
local function Choice(values, labels, key, x, y)
    local buttons = {}
    local function mark()
        for i, b in ipairs(buttons) do
            if ns.db[key] == values[i] then b:LockHighlight() else b:UnlockHighlight() end
        end
    end
    local cx = x
    for i, v in ipairs(values) do
        local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        b:SetText(labels[i])
        b:SetSize(math.max(70, (b:GetFontString() and b:GetFontString():GetStringWidth() or 50) + 24), 22)
        b:SetPoint("TOPLEFT", cx, y)
        cx = cx + b:GetWidth() + 4
        b:SetScript("OnClick", function() ns.db[key] = v mark() Apply() end)
        buttons[i] = b
    end
    refreshers[#refreshers + 1] = mark
end

local function Slider(label, x, y)
    local ok, s = pcall(CreateFrame, "Slider", "LevelCoachScaleSlider", panel, "OptionsSliderTemplate")
    if not ok then
        s = CreateFrame("Slider", "LevelCoachScaleSlider", panel, "BackdropTemplate")
        s:SetOrientation("HORIZONTAL")
        s:SetSize(180, 16)
        s:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
                        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border", edgeSize = 8,
                        insets = { left = 3, right = 3, top = 6, bottom = 6 } })
        s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    end
    s:SetWidth(180)
    s:SetPoint("TOPLEFT", x, y)
    s:SetMinMaxValues(0.5, 3)
    s:SetValueStep(0.05)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("BOTTOMLEFT", s, "TOPLEFT", 0, 4)
    for _, region in ipairs({ s:GetRegions() }) do -- hide the template's own labels
        if region.GetObjectType and region:GetObjectType() == "FontString" then region:SetText("") end
    end
    s:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v * 20 + 0.5) / 20
        title:SetText(("%s: %.2f"):format(label, v))
        if ns.db and ns.db.scale ~= v then ns.db.scale = v Apply() end
    end)
    refreshers[#refreshers + 1] = function()
        s:SetValue(ns.db.scale or 1)
        title:SetText(("%s: %.2f"):format(label, ns.db.scale or 1))
    end
end

local built = false
local function Build()
    if built then return end
    built = true
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("|cffff8000LevelCoach|r")
    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetText("Leveling rotation helper. The same settings are also /lc commands.")

    Header("Display", -60)
    Check("Lock position", "locked", "Unlock to drag the icon. Locked, it shows in combat or with a hostile target.", 16, -80)
    Check("Show even out of combat", "alwaysShow", nil, 16, -106)
    Check("Cooldown row", "showCooldowns", "Gold-bordered icons for cooldowns that are ready.", 16, -132)
    Check("Keybind text", "showKeybinds", nil, 16, -158)
    Check("Next-ability preview", "showPreview", "A smaller icon to the right shows what comes after the main suggestion.", 260, -80)
    Check("Buff, poison and pet reminders", "showReminders", "Out of combat, blue-bordered icons above the main icon for missing self-buffs, poisons, weapon imbues and pets.", 260, -106)
    Check("Leveling stats", "showXP", "XP per hour, time to level, kills to level and rested XP under the icon. Hidden at level 60.", 260, -132)
    Check("Swing timer", "showSwing", "Classic Era only: Forever doesn't give addons the combat log.", 260, -158)
    Slider("Scale", 20, -206)
    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetText("Reset position")
    reset:SetSize(130, 22)
    reset:SetPoint("TOPLEFT", 260, -200)
    reset:SetScript("OnClick", function() SlashCmdList.LEVELCOACH("reset") end)

    Header("Rotation", -244)
    local modeLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    modeLabel:SetPoint("TOPLEFT", 16, -266)
    modeLabel:SetText("Mode (auto switches to the endgame rotation at 60):")
    Choice({ "auto", "leveling", "endgame" }, { "Auto", "Leveling", "Endgame" }, "mode", 16, -282)

    local specLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    specLabel:SetPoint("TOPLEFT", 16, -314)
    specLabel:SetText("Spec (auto follows your talents):")
    local values, labels = { "auto" }, { "Auto" }
    for _, d in ipairs(ns.specs[ns.playerClass] or {}) do
        values[#values + 1] = d.alias or d.name:lower()
        labels[#labels + 1] = d.name
    end
    Choice(values, labels, "spec", 16, -330)

    local y = -364
    if ns.playerClass == "DRUID" then
        Check("Always suggest Shred instead of Claw", "alwaysShred", "For when you keep behind the target.", 16, y)
        y = y - 26
    end
    if ns.playerClass == "PALADIN" or ns.playerClass == "SHAMAN" then
        Check("Seal / totem twisting", "twist", "Costs a lot of mana and pays off mostly in groups. Seal twisting needs the swing timer.", 16, y)
    end
end

local function Refresh()
    if not ns.db then return end
    Build()
    for _, fn in ipairs(refreshers) do pcall(fn) end
end
panel:SetScript("OnShow", Refresh)
panel.refresh = Refresh -- older options frames call this

local category
local function Register()
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "LevelCoach")
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

function ns.OpenOptions()
    if InCombatLockdown and InCombatLockdown() then
        print("|cffff8000LevelCoach|r: the settings window opens after combat.")
        return
    end
    if category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel) -- the old frame needs two calls the first time
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    if not ns.db then return end -- class has no specs (LevelCoach is off)
    local ok, err = pcall(Register)
    if not ok then ns.lastError = "options: " .. tostring(err) end
end)
