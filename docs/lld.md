---
status: granskad
ägare: JoseMdS
senast_granskad: 2026-12-25
krav: [LC-KRAV-001, LC-KRAV-002, LC-KRAV-003, LC-KRAV-004, LC-KRAV-005, LC-KRAV-006, LC-KRAV-007, LC-KRAV-008, LC-KRAV-011, LC-KRAV-012, LC-KRAV-013, LC-KRAV-014]
beslut: [ADR-0001, ADR-0002]
---

# LLD – LevelCoach

> Hur addonen är byggd, så att den kan ändras säkert. Uppdateras i samma PR som koden (Claude-skill: `lld-update`).
> Användarguiden finns i [README](https://github.com/JoseMdS/LevelCoach#readme).

## 1. Syfte och avgränsning
LevelCoach visar en stor ikon med nästa förmåga att trycka under leveling i WoW Forever, en mindre ikon med förmågan efter den, en röd ikon när målets cast kan avbrytas och en rad med cooldowns som är redo. Utanför strid visar den påminnelser om buffar, gift, vapenimbue och husdjur, och under ikonen en rad med levelingtakt. Den trycker aldrig på något själv. På klasser och specs utan rotation stänger addonen av sig helt.

## 2. Komponenter och filer
Laddningsordningen styrs av `.toc`: `Core.lua`, `Swing.lua`, alla `Specs/*.lua`, `Display.lua`, sist `Reminders.lua`, `Leveling.lua` och `Options.lua`. Modulerna delar addon-namnrymden `ns`.

| Del | Fil | Ansvar |
|---|---|---|
| Addon | `LevelCoach.toc`, `LevelCoach_Forever.toc`, `LevelCoach_Camelot.toc` | Samma innehåll i tre filer så att klientvarianterna hittar addonen. Interface `16001, 11507`, `SavedVariables: LevelCoachDB` |
| Kärna | `Core.lua` | Spec-register (`ns.RegisterSpec`), talangpoäng och aktiv spec (`TreePoints`, `MainTree`, `ActiveSpec`), spellbok och uppslag på namn (`ScanSpellbook`, `ID`, `Known`), resurser, hälsa, cooldowns, buffar och dots, uppskattningar när data döljs, fiender i närheten |
| Swing-timer | `Swing.lua` | Huvud- och offhand-slag från stridsloggen (bara Classic Era; Forever ger inte addons stridsloggen) |
| Rotationer | `Specs/<Klass><Spec>.lua` | En fil per spec som anropar `ns.RegisterSpec{…}`. Första raden avbryter för andra klasser |
| Visning | `Display.lua` | Ikonen, nästa-ikonen (`ns.NextAfter`), avbrottsikonen, cooldown-raden, resurstext, slash-kommandon (`/lc`, `/levelcoach`), avstängning när ingen spec passar, `ns.ApplySettings` |
| Påminnelser | `Reminders.lua` | Utanför strid: saknade egna buffar per klass/spec (tabellen `BUFFS`), gift på rogue-vapen och shaman-imbue (`GetWeaponEnchantInfo`), husdjur. Egen ram (`LevelCoachReminders`) ovanför ikonen; vanliga ramar, inga secure-knappar |
| Levelingtakt | `Leveling.lua` | XP per timme, tid och kills till nivå, rested XP från `UnitXP`/`UnitXPMax`/`GetXPExhaustion`. Egen ram (`LevelCoachLeveling`) under ikonen |
| Inställningar | `Options.lua` | Fönster i Esc > Options > AddOns (`Settings.RegisterCanvasLayoutCategory`, annars `InterfaceOptions_AddCategory`), skriver direkt i `LevelCoachDB` |

## 3. Flöden

```mermaid
sequenceDiagram
    participant G as WoW-klienten
    participant C as Core.lua
    participant S as Aktiv spec (Specs/*.lua)
    participant D as Display.lua
    G->>C: händelser (talanger, spellbok, aura, kast, mål)
    C->>C: ActiveSpec(): flest talangpoäng, dual spec, ev. /lc spec, ev. Bear Form
    loop varje uppdatering
        D->>S: next()
        S->>C: Ready / Known / HasBuff / Power / Enemies / InMelee
        C-->>S: riktiga värden, eller uppskattningar om Forever döljer dem
        S-->>D: "Spell Name" eller nil
        D->>D: ikon + tangentbindning, annars filler dimmad
        D->>S: next() igen med förslaget i ns.excluded (nästa-ikonen)
        D->>D: interrupt-ikon och redo-cooldowns från specens fält
    end
```

## 4. Gränssnitt

### Spec-kontraktet (`ns.RegisterSpec`)
| Fält | Betydelse |
|---|---|
| `class`, `tree`, `name` | Klass, talangträd (1–3) och namn |
| `default` | Används före talangpoäng (under nivå 10) |
| `when` | Valfritt extra villkor, t.ex. Bear Form för bear-specen |
| `ranged` | Caster/hunter: räkna fiender via hot, anta inte melee |
| `spells` | Förmågor som spåras (för cooldowns och uppskattningar) |
| `melee` | Förmågor som testar melee-avstånd |
| `filler` | Kärnförmåga som visas dimmad när inget annat passar |
| `interrupt` | Avbrottsförmågan |
| `cooldowns` | Raden med redo-cooldowns |
| `resource()` | Text och färg under ikonen |
| `next()` | Returnerar namnet på nästa förmåga eller `nil` |

Ny spec: skapa `Specs/<Klass><Spec>.lua` (kopiera en befintlig) och lägg den i alla tre `.toc` före `Display.lua`.

### Hjälpfunktioner i Core
- `ns.excluded`: tabell med förmågor som `ns.Ready` ska se som inte redo. `ns.NextAfter(spec, spell)` sätter den, kör `next()` och nollställer den.
- `ns.BuffLeft(name)`: sekunder kvar på en egen buff (999 utan tid, 0 saknas, `nil` när spelet döljer auror).

### Slash-kommandon
`/lc` (status och hjälp), `config`, `preview`, `reminders`, `xp [reset]`, `lock`/`unlock`, `scale <n>`, `cds`, `swing`, `mode auto|leveling|endgame`, `debug`, `twist`, `keys`, `always`, `reset`, `shred`, `spells`, `talents`, `spec <namn>|auto`.

## 5. Data
- `LevelCoachDB` (SavedVariables): position och låsning, skala, och växlarna för cooldowns, swing, läge, twist, tangenttext, alltid synlig, shred, tvingad spec, `showPreview`, `showReminders` och `showXP`.
- I minnet (per session): XP vunnen sedan inloggning och de 10 senaste kill-XP-värdena (XP som kommer i strid eller inom 3 s efter, men inte inom 2 s efter en quest-inlämning).
- I minnet: spellboken (namn → högsta rang), senaste kast per förmåga, uppskattad resurs, spårade buffar och dots med normal varaktighet.

## 6. Test och kvalitet
- Manuellt i spelet per klass. `/lc spells` visar vilka förmågor som hittades, `/lc debug` vad spelet döljer.
- CI: `docs.yml` kontrollerar dokumentationen. Lua-tester finns inte ännu.

## 7. Kända begränsningar
- Subtlety, Balance och healers har ingen rotation ([LC-KRAV-006](https://github.com/JoseMdS/LevelCoach/issues/8)).
- Gifter är föremål i Classic, så rotationen föreslår dem aldrig; påminnelsen visar bara att ett vapen saknar gift.
- Påminnelserna är inte klickbara: secure-knappar som visas och döljs kan ge "blocked action".
- Forever ger inte addons stridsloggen: ingen swing-timer, ingen seal twisting för Ret och ingen Slam för Fury där.
- Forevers klassändringar rör sig fortfarande; omdöpta förmågor syns som "not found" i `/lc spells` ([LC-KRAV-009](https://github.com/JoseMdS/LevelCoach/issues/15)).
- Interface 16001 är inte bekräftat av Blizzard ([LC-KRAV-010](https://github.com/JoseMdS/LevelCoach/issues/17)).

## 8. Spårbarhet
| Krav | Var i koden | Test |
|---|---|---|
| [LC-KRAV-001](https://github.com/JoseMdS/LevelCoach/issues/2) Ikon, avbrott | `Display.lua`, specens `interrupt` | manuellt |
| [LC-KRAV-002](https://github.com/JoseMdS/LevelCoach/issues/3) Spec från talanger | `Core.lua`: `TreePoints`, `MainTree`, `ActiveSpec` | `/lc talents` |
| [LC-KRAV-003](https://github.com/JoseMdS/LevelCoach/issues/4) Leveling/endgame | `Display.lua` (`/lc mode`), specs | manuellt |
| [LC-KRAV-004](https://github.com/JoseMdS/LevelCoach/issues/6) Rotationer | `Specs/*.lua` | manuellt per klass |
| [LC-KRAV-005](https://github.com/JoseMdS/LevelCoach/issues/7) Maelstrom 3+ | `Specs/ShamanEnhancement.lua` | manuellt |
| [LC-KRAV-006](https://github.com/JoseMdS/LevelCoach/issues/8) Arms | `Specs/WarriorArms.lua` | manuellt |
| [LC-KRAV-007](https://github.com/JoseMdS/LevelCoach/issues/11) Gift-påminnelse | `Reminders.lua`: `WeaponsMissing`, `PoisonInBags` | manuellt |
| [LC-KRAV-011](https://github.com/JoseMdS/LevelCoach/issues/21) Påminnelser | `Reminders.lua` | manuellt per klass |
| [LC-KRAV-012](https://github.com/JoseMdS/LevelCoach/issues/22) Levelingtakt | `Leveling.lua` | manuellt |
| [LC-KRAV-013](https://github.com/JoseMdS/LevelCoach/issues/23) Nästa-ikon | `Core.lua`: `NextAfter`, `ns.excluded`; `Display.lua` | manuellt |
| [LC-KRAV-014](https://github.com/JoseMdS/LevelCoach/issues/24) Inställningar | `Options.lua` | manuellt |
| [LC-KRAV-008](https://github.com/JoseMdS/LevelCoach/issues/14) Uppskattning när data döljs | `Core.lua`: `Clean`, `SinceCast`, `DurFor`, resursuppskattning; [ADR-0002](adr/0002-namnuppslag-och-uppskattning.md) | `/lc debug` |
