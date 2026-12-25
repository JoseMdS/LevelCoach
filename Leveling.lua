-- LevelCoach leveling stats: one line of text under the icon with your progress, XP per hour this
-- session, time to level, kills to level and rested XP. Hidden at max level and with /lc xp.
-- Only uses your own XP numbers (UnitXP, UnitXPMax, GetXPExhaustion), no combat log or chat parsing.

local _, ns = ...
if not ns.specs[ns.playerClass] then return end

local KILL_SAMPLES = 10

local session = { start = GetTime(), gained = 0 }
local kills = {}
local lastXP, lastMax, lastLevel
local combatEnded, questAt = 0, 0

local function Num(v) return ns.Clean(v, "other") end

local function Snapshot()
    lastXP, lastMax, lastLevel = Num(UnitXP("player")), Num(UnitXPMax("player")), Num(UnitLevel("player"))
end

local function OnXP()
    local xp, max, level = Num(UnitXP("player")), Num(UnitXPMax("player")), Num(UnitLevel("player"))
    if not xp or not max or not level then return end
    if lastXP and lastLevel then
        local delta
        if level == lastLevel then
            delta = xp - lastXP
        elseif level > lastLevel and lastMax then
            delta = (lastMax - lastXP) + xp
        end
        if delta and delta > 0 then
            session.gained = session.gained + delta
            -- XP that arrives during a fight (or just after it) and not from a quest turn-in is a kill
            local now = GetTime()
            if (ns.InCombat() or now - combatEnded < 3) and now - questAt > 2 then
                table.insert(kills, delta)
                if #kills > KILL_SAMPLES then table.remove(kills, 1) end
            end
        end
    end
    lastXP, lastMax, lastLevel = xp, max, level
end

function ns.ResetXPSession()
    session.start, session.gained = GetTime(), 0
    wipe(kills)
    Snapshot()
end

local function Short(n)
    if n >= 10000 then return ("%.0fk"):format(n / 1000) end
    if n >= 1000 then return ("%.1fk"):format(n / 1000) end
    return tostring(math.floor(n))
end

local function Duration(sec)
    local m = math.floor(sec / 60 + 0.5)
    if m < 60 then return m .. "m" end
    return ("%dh %02dm"):format(math.floor(m / 60), m % 60)
end

-- The text line, or nil when there is nothing to show (max level, data hidden)
function ns.LevelingText()
    local xp, max, level = Num(UnitXP("player")), Num(UnitXPMax("player")), Num(UnitLevel("player"))
    if not xp or not max or max == 0 or not level or level >= ns.MAX_LEVEL then return nil end
    local parts = { ("Lv %d: %d%%"):format(level, math.floor(xp / max * 100)) }
    local elapsed = GetTime() - session.start
    if session.gained > 0 and elapsed > 60 then
        local rate = session.gained / elapsed * 3600
        parts[#parts + 1] = Short(rate) .. " xp/h"
        parts[#parts + 1] = Duration((max - xp) / rate * 3600) .. " to level"
    end
    if #kills > 0 then
        local sum = 0
        for _, v in ipairs(kills) do sum = sum + v end
        parts[#parts + 1] = "~" .. math.ceil((max - xp) / (sum / #kills)) .. " kills"
    end
    local rested = GetXPExhaustion and Num(GetXPExhaustion())
    if rested and rested > 0 then
        parts[#parts + 1] = ("rested %d%%"):format(math.floor(rested / max * 100))
    end
    return table.concat(parts, " · ")
end

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------
local holder = CreateFrame("Frame", "LevelCoachLeveling", UIParent)
holder:SetSize(220, 14)
holder:Hide()
local text = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
text:SetPoint("CENTER")
text:SetTextColor(0.75, 0.6, 1)

local function Update()
    local main = _G.LevelCoachFrame
    local db = ns.db
    if not db or not db.showXP or not ns.current or not main or not main:IsShown() then holder:Hide() return end
    local line = ns.LevelingText()
    if not line then holder:Hide() return end
    holder:SetScale(main:GetScale())
    holder:ClearAllPoints()
    holder:SetPoint("TOP", main, "BOTTOM", 0, -54) -- under the resource text and the cooldown row
    text:SetText(line)
    holder:SetWidth(math.max(120, text:GetStringWidth() + 8))
    holder:Show()
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION",
                     "PLAYER_REGEN_ENABLED", "QUEST_TURNED_IN" }) do
    pcall(f.RegisterEvent, f, e)
end
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        if not lastXP then Snapshot() end
    elseif event == "PLAYER_XP_UPDATE" then
        pcall(OnXP)
    elseif event == "PLAYER_REGEN_ENABLED" then
        combatEnded = GetTime()
    elseif event == "QUEST_TURNED_IN" then
        questAt = GetTime()
    end
    pcall(Update)
end)
local acc = 0
f:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 2 then return end
    acc = 0
    pcall(Update)
end)
