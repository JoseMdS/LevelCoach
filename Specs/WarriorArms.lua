local _, ns = ...
if ns.playerClass ~= "WARRIOR" then return end -- other classes never build this spec
local Ready, ReadyAny, Known, HasBuff = ns.Ready, ns.ReadyAny, ns.Known, ns.HasBuff

-- Slam is fine whenever it has no cast time (some clients make it instant). With a cast time it is only
-- worth it right after a main-hand swing, which needs the swing timer (Classic Era only).
local function SlamFits()
    local id = ns.ID("Slam")
    if not id then return false end
    local cast
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(id)
        cast = info and ns.Clean(info.castTime, "spells")
    elseif GetSpellInfo then
        cast = ns.Clean(select(4, GetSpellInfo(id)), "spells")
    end
    if cast == 0 then return true end
    return ns.SwingSince ~= nil and ns.SwingSince("mh") < 0.4 and ns.SwingRemaining("mh") > 1.5
end

-- Arms: Rend up, Overpower when it lights up, Mortal Strike on cooldown, Sweeping Strikes and
-- Whirlwind on packs, Heroic Strike/Cleave to dump rage.
ns.RegisterSpec{
    spells = { "Heroic Strike", "Hamstring", "Sunder Armor", "Pummel", "Recklessness", "Berserker Rage", "Bloodrage", "Battle Shout", "Charge", "Intercept", "Victory Rush", "Execute", "Whirlwind", "Mortal Strike", "Sweeping Strikes", "Overpower", "Slam", "Rend", "Cleave", "Thunder Clap", "Demoralizing Shout" },
    class = "WARRIOR", tree = 1, name = "Arms",
    filler = { "Mortal Strike", "Heroic Strike" }, -- shown dimmed when nothing else fits
    melee = { "Heroic Strike", "Hamstring", "Sunder Armor" },
    interrupt = "Pummel",
    cooldowns = { "Recklessness", "Berserker Rage", "Bloodrage" },
    resource = function() return ns.PowerShown(ns.PT.Rage), 1, 0.25, 0.25 end,
    next = function()
        if not ns.HasHostileTarget() then
            if Ready("Battle Shout") and not HasBuff("Battle Shout") then return "Battle Shout" end
            return nil
        end
        local rage, hp, enemies = ns.Power(ns.PT.Rage), ns.HealthPct(), ns.Enemies()

        if not ns.InMelee() then
            return ReadyAny("Charge", "Intercept")
        end
        if not HasBuff("Battle Shout") and Ready("Battle Shout") then return "Battle Shout" end
        if hp < 85 and Ready("Victory Rush") then return "Victory Rush" end
        if Ready("Execute") then return "Execute" end
        -- Packs: Sweeping Strikes first so the next hits cleave
        if enemies >= 2 and not HasBuff("Sweeping Strikes") and Ready("Sweeping Strikes") then
            return "Sweeping Strikes"
        end
        -- Rend on mobs that live long enough for the bleed to tick
        if ns.Lives(40) and ns.Debuff("Rend") == 0 and Ready("Rend") then return "Rend" end
        if Ready("Overpower") then return "Overpower" end
        if Ready("Mortal Strike") then return "Mortal Strike" end
        if enemies >= 2 and Ready("Whirlwind") then return "Whirlwind" end
        if enemies >= 3 and not ns.TargetHasDebuff("Thunder Clap") and Ready("Thunder Clap") then
            return "Thunder Clap"
        end
        if Known("Mortal Strike") and SlamFits() and rage >= 45 and Ready("Slam") then return "Slam" end
        if Ready("Victory Rush") then return "Victory Rush" end
        -- Rage dump on next swing (off the global cooldown)
        local dumpAt = Known("Mortal Strike") and 60 or 30
        if rage >= dumpAt then
            local swing = (enemies >= 2 and Known("Cleave")) and "Cleave" or "Heroic Strike"
            if not ns.Queued(swing) and Ready(swing) then return swing end
        end
        if ns.InCombat() and enemies >= 2 and not ns.TargetHasDebuff("Demoralizing Shout")
           and Ready("Demoralizing Shout") then return "Demoralizing Shout" end
    end,
}
