# CLAUDE.md — Fajr al-Andalus (فجر الأندلس)

A mobile-first (Android first, then iOS) online strategy game set in al-Andalus (8th–15th century).
The player is an Emir (الأمير): builds a city, recruits historical heroes, equips himself at the forge,
trains an army, hunts, joins events and fights alongside an alliance on a shared map.
This file is the project's single source of truth. Read it fully before any work.
Version 3 — 2026-12-13 (mobile-first: Flutter app + Laravel API).

---


## ⚠️ Newer decisions win over this file (2027-01-02)

This spec is older than the code in places. When they disagree, follow `server/config/game`, then `docs/HANDOFF.md`, `docs/WAR-1.md` and `docs/IDEAS-ROADMAP.md`. Known differences:

- **No `barracks`.** Each troop type has its own camp: `infantry_camp`, `archery_camp`, `cavalry_camp`, `siege_workshop`.
- **Displayed power** comes from `config/game/power.php` (one building curve, hero, pet, troop and emir tables), not `base_power × n²`. It never feeds a battle.
- **War caps:** research 60% and 150% in total for each attack or defense stat. Every other stat keeps 30% and 100%.
- **Attacker losses at a player's city** grow with the wall and the strength gap, up to all dead.
- **Heroes** reach level 100, limited by the hero hall.

## 0. How to work with the owner (mandatory)

- The owner is a senior Laravel developer. He does **not** edit files by hand:
  apply every change directly to the project files yourself.
- After each task, explain **in Arabic** what you did, which files changed and how to try it.
  In Arabic text, keep English terms (classes, commands, paths) on their own line or in `code`,
  never mixed mid-sentence.
- Small runnable steps. After each step: migrate, run tests, fix errors before moving on.
- Every game number (cost, time, stat, rate, odds, cap) lives in `config/game/*.php`, never in code.
- When this file is unclear or conflicts with the code, ask the owner before guessing.

---

## 1. Fixed decisions

| Topic | Decision |
| --- | --- |
| Name (working) | فجر الأندلس — Fajr al-Andalus |
| Setting | al-Andalus. Real historical figures allowed. No names, art, UI, hero designs, set names or numbers copied from any other game. |
| Platform | Mobile first: Flutter app, Android (Google Play) first, iOS later. Web build of the same Flutter app optional later. |
| Language | Arabic first, RTL. All strings in `lang/ar`, `lang/en`. |
| Core rule | Money buys time, looks and comfort, and speeds progress; it never buys power a free player can't reach. |
| Battles | Fair: most losses become wounded, not dead. Planning, formations and counters beat raw spending. |
| Fun | Events, the map, hunting and collecting are the heart of the game, not extras. |

---

## 2. Tech stack

- PHP 8.4, **Laravel 13**, MySQL 8, Redis (cache, queues, locks), Laravel Horizon.
- The repository has two parts: `server/` (Laravel API) and `app/` (Flutter client).
- **Server:** Laravel is a pure JSON API (`routes/api.php`, versioned `/api/v1`), auth with **Sanctum** tokens.
  A small Blade admin panel is allowed for the owner (events, players, bans); no player-facing web UI.
- **Client: Flutter** (latest stable, Dart 3) for all screens, with **Flame** for the world map and the hunt
  mini-game. State: **Bloc/Cubit**. Navigation: **go_router**. HTTP: `dio`. Local cache: `drift` or `hive`.
  Texts live in `lib/core/l10n/app_strings.dart` (Arabic first, English second; no code generation).
  May move to ARB files later. RTL everywhere (`EdgeInsetsDirectional`).
  Countdown timers run on the device from `finishes_at` + server time offset (fetched at login).
- Claude Code has Flutter skills installed (VGV plugin: bloc, testing, navigation, internationalization,
  material-theming, layered-architecture; dart-flutter skills). Use them when writing Flutter code.
- **Laravel Reverb** (Pusher protocol) for real-time: chat, march arrival, attack warnings, queue completion,
  event updates. Flutter connects with a Pusher-compatible client.
- **Push notifications:** Firebase Cloud Messaging (construction done, under attack, event starting).
- **Purchases:** Google Play Billing on Android (required for digital goods), App Store later;
  server-side receipt verification. No external payment gateway inside the app.
- Server tests: **PHPUnit** (Laravel default, already set up). Larastan level 6+ and Pint later. Flutter tests: flutter_test + bloc_test + mocktail.
- At project creation, verify Larastan and the Hijri date package support Laravel 13 / PHP 8.4.

---

## 3. Architecture rules

### 3.1 Server is the only authority
The client sends intentions ("upgrade farm #3"), never amounts, results or times.

### 3.2 Resources: automatic accrual, lazy evaluation
Resources flow into the city stock automatically (no "collect" clicks).
Per city and resource store `amount, rate_per_hour, capacity, settled_at`.
Current = `min(capacity, amount + rate × elapsed_hours)`, floored at 0.
`settle()` persists it before any spend, before any rate change, and for **both sides before every battle**.
`capacity` comes from the warehouse; production stops at capacity.

### 3.3 Timed actions
One table `timed_actions(city_id, type, payload, started_at, finishes_at, status, lock_version, bonus_snapshot)`
for construction, research, training, healing, crafting, marches, buffs.
- On create, dispatch a **delayed job** at `finishes_at`. On speed-up, dispatch a new one; the old one
  sees `status != pending` or a changed `lock_version` and exits.
- `ProcessDueActions` runs **every minute** as a safety net only.
- Reading a city completes its own due rows first.
- Completion is idempotent: transaction + `lockForUpdate()` + `status = pending` check.
- **Bonuses are snapshotted when an action starts** (`bonus_snapshot`). Changing equipment loadout later
  does not change running actions. This blocks loadout-swap exploits.

### 3.4 One bonus pipeline
`BonusResolver` is the only place that sums bonuses. Sources: research, heroes, lord equipment, gems,
set bonuses, lord skills, titles, pets, alliance tech, buffs, subscription, kingdom season.
Per-source caps and a **global cap per stat** live in `config/game/caps.php` (section 17).

### 3.5 Code layout
```
app/Game/
  Config/      typed readers over config/game/*.php
  Domain/      pure PHP: Formulas, BattleSimulator, DamageModel, LootTables, HuntEngine
  Services/    Resource, Building, Training, Research, Hero, Lord, Forge, Gem, Pet, March,
               Alliance, Event, Achievement, Reward, Bonus
  Actions/     one class per player intention
  Jobs/        CompleteTimedAction, ProcessDueActions, ResolveBattle, RotateEvents, DailyReset
app/Http/Controllers/Api/V1/   thin controllers calling Actions; API Resources for JSON
app/ (Flutter, separate folder at repo root `app/`):
  lib/core/        api client, auth, server clock, theme, l10n, websocket
  lib/features/    city, building, barracks, research, heroes, emir, forge, map, alliance,
                   events, hunt, achievements, shop, mail  (each: data / domain / bloc / view)
  lib/game/        Flame components: world map, hunt
config/game/   resources buildings troops research heroes lord forge gems sets pets
               battle map alliance events achievements vip shop caps
```
`Domain/` must run without the framework (used by balance commands).

### 3.6 Anti-cheat
Rate-limit every action. Every resource/item change goes to `resource_ledger` / `item_ledger`
(who, what, why, delta). Player-to-player transfers have a daily cap (anti multi-account).
Never trust client timestamps.

---

## 4. Core loop

Gather → build and upgrade → train troops, level heroes, craft gear → hunt bandits, enemies and animals
→ loot, materials, XP → faster next cycle. Events give a reason to log in every day.
Target session 5–10 minutes, several times a day.

---

## 5. City and buildings

### 5.1 Resources
| Key | Arabic | Source | Use |
| --- | --- | --- | --- |
| `wheat` | قمح | Farm, gathering | Training, upkeep, healing |
| `wood` | خشب | Sawmill, gathering | Buildings, troops |
| `stone` | حجر | Quarry, gathering | Walls, big buildings, forge |
| `dinar` | دينار | Market, gathering, quests | Research, heroes, forge |
| `iron` | حديد | Iron mine (palace 15, plot 9), gathering | Buildings Lv16+ (10% of wood cost), deep research (Batch 23). Never sold for gold or money |
| `gold` | ذهب | Purchases, quests, events (premium) | Speed-ups, recruitment, cosmetics, loadouts |

### 5.2 Buildings (phase 1)
| Key | Arabic | Max | Role | Unlock |
| --- | --- | --- | --- | --- |
| `palace` | القصر | 25 | Caps other buildings; plots; march slots | start |
| `farm` / `sawmill` / `quarry` | مزرعة / منشرة / محجر | 25 | Production, **on resource plots 1–8** | start / start / palace 3 |
| `iron_mine` | منجم حديد | 25 | Iron production (half quarry output), **dedicated plot 9** | palace 15 |
| `market` | السوق | 25 | Dinar per hour, trade with allies (daily cap) | palace 5 |
| `warehouse` | المخزن | 25 | Storage capacity + loot protection | palace 2 |
| `barracks` | الثكنة | 25 | Trains all troop types, tiers, batch size | start |
| `drill_ground` | ساحة التدريب | 25 | Max troops per march | palace 4 |
| `hospital` | دار الشفاء | 25 | Wounded capacity, healing speed | palace 4 |
| `house_of_wisdom` | بيت الحكمة | 25 | Research | palace 3 |
| `wall` | السور | 25 | Defense bonus, traps (phase 2) | palace 6 |
| `hero_hall` | دار الأبطال | 25 | Recruitment, hero level cap | palace 2 |
| `forge` | دار الصناعة | 25 | Lord equipment crafting, materials, gems | palace 6 |
| `embassy` | دار السفراء | 25 | Alliance help count, reinforcements | palace 5 |
| `watchtower` | برج المراقبة | 25 | Attack warning detail, scouting | palace 7 |
| `mews` | دار الصقور | 25 | Pets and the hunt | palace 8 |

- Every building except the resource buildings is unique per city (unique `city_id, type`).
- Resource plots: 4 at start, +1 at palace 5/10/15/20 (plots 1–8 for farm, sawmill, or quarry), plus **plot 9 dedicated exclusively to `iron_mine` at palace 15** (Batch 22a).
- Palace prerequisites (Batch 22a): Palace N needs `wall` and `barracks` at N−1 from palace 8, and `warehouse` at N−1 as well from palace 16.
- Construction queues: 1 free; 2nd with the subscription or a 24 h queue item from events.
- Upgrades shorter than 3 minutes finish free.

### 5.3 Formulas (Batch 22a — Long Speed)
```
cost(n)  = base_cost × 1.35^(n−1)                                  (n ≤ 10)
         = base_cost × 1.35^9 × 1.778^(n−10)                       (n > 10; palace wood uses 1.818)
iron(n)  = round(wood_cost(n) × 0.10)                              (n ≥ 16)
time(n)  = base_time × 1.45^(n−1)                                  (n ≤ 15)
         = base_time × 1.45^14 × 1.852^(n−15)                      (n > 15; base: farm 30 s, standard 60 s, palace 120 s)
power(n) = base_power × n²
production_per_hour(n) = 100 × n × 1.12^(n−1)                      (iron_mine × 0.5)
```
- **Palace 25 (Long Speed):** ≈ 50M wheat, 70M wood, 7M iron; raw build time ≈ 5.5d (Lv20), 35d (Lv23), 65d (Lv24), 120d (Lv25).
- **Warehouse capacity:** Lv N−1 holds the most expensive Lv N upgrade + 10% margin (Lv19 ≈ 3.9M, Lv22 ≈ 23.3M, Lv24 ≈ 77M, **Lv25 = 84M**), never below legacy capacity.
- **Over-capacity rule:** Chests, gathering, loot, and mail may exceed warehouse capacity without clipping; only automatic production stops at capacity.
- **Loot protection:** 10% of capacity up to Lv20 (710,000), ramping linearly in protected amount to 4,000,000 at Lv25 (never decreasing, never below legacy protection). Everything above protected is lootable. Inventory resource boxes (including 50k / 500k / 5M chests) can't be looted.
- **Kingdom migration (Batch 30):** Allowed once every 3 days subject to kingdom rank condition; new kingdoms remain closed for 100 days.

### 5.4 City UI helpers (phase 1)
- **"Ready in" calculator** under any unaffordable button: time until resources are enough, from current
  rates. If the rate is ≤ 0 (wheat with upkeep) show "won't be reached at current income".
- Push notification when it becomes affordable (opt-in).

---

## 6. Troops

### 6.1 Types and counters
| Key | Arabic | Beats (+30%) | Weak to (−30%) |
| --- | --- | --- | --- |
| `cavalry` | فرسان | archers | infantry |
| `archer` | رماة | infantry | cavalry |
| `infantry` | مشاة | cavalry | archers |
| `siege` (phase 2) | منجنيق | walls/traps +100% | all troops −50% |
| `traps` (phase 2) | أفخاخ | defensive only, built at the wall | — |

### 6.2 Tiers
| Tier | Barracks lvl | Cost × | Time/unit | Power |
| --- | --- | --- | --- | --- |
| T1 | 1 | 1 | 1.2 s | 0.1 |
| T2 | 5 | 2.2 | 2.2 s | 0.2 |
| T3 | 10 | 4.8 | 4 s | 0.4 |
| T4 | 16 | 10.6 | 7.2 s | 0.8 |
| T5 | 22 | 23.3 | 13 s | 1.6 |

T1 infantry: 5 wheat, 4 wood. Each tier also needs its military research.
Batch 21 made armies ×10 and each soldier ten times cheaper (cost, time, upkeep, load), so 10 T1 = 1 power.
Fractions are allowed per soldier. Cost and time are computed on the whole batch and rounded **up** once
(minimum 1 second), so splitting a batch never saves anything; power is summed and rounded down once.

### 6.3 Training, upkeep, hospital
- Batch cap = 1,000 + 400 × barracks level (+ research %). One training queue (+1 with subscription).
- Upkeep (wheat/h per troop): T1 0.02, T2 0.04, T3 0.06, T4 0.07, T5 0.08.
- Wheat at 0 → "Hungry": troops don't die; −20% attack **when attacking and when defending**; no new training.
- Hospital capacity = 20,000 + 15,000 × level. Healing = 30% of training cost, 20% of its time.
- March cap = 5,000 + 3,000 × drill ground level. City defense line = 150,000 + 20,000 × wall level.
  Embassy reinforcements = 2,000 × level. Load = 2.5 per soldier (siege ×1.8).

---

## 7. Research (بيت الحكمة)

Four branches: Economy (الاقتصاد), Military (الحرب), City (العمران), Defense (الدفاع).
Military includes tier unlocks T2–T5, attack/defense/HP per type, march size, march slots.
```
research_time(n) = base_time × 1.5^(n−1)
research_cost(n) = base_cost × 1.4^(n−1)
```
One queue. Tree in `config/game/research.php` with `requires` and `x,y` for drawing.

---

## 8. Heroes (الأبطال)

### 8.1 Model
- Rarity: common / rare / legendary. Base stat value: 100 / 130 / 170.
- Level 1–50 (cap = hero_hall level × 2). +4% stats per level: `level_mult = 1 + 0.04 × (level − 1)`.
- Stars 1–5 from shards (بطاقات). `star_mult`: ★1 1.00, ★2 1.15, ★3 1.32, ★4 1.52, ★5 1.75.
- Stats: attack, defense, leadership. `stat = base × level_mult × star_mult`.
  Attack/defense → % for the troops he leads = stat / 60. Leadership → +20 troops per point of march size.
- Equipment: 4 slots (sword, armor, helmet, horse) crafted at the forge; separate from shards.
- One hero leads one march.

### 8.2 Stars unlock skills
| Step | Shards | Unlocks |
| --- | --- | --- |
| Recruit | 10 | Hero + skill 1 |
| ★2 | 20 | Skill 1 stronger |
| ★3 | 40 | Skill 2 |
| ★4 | 80 | Both stronger |
| ★5 | 120 | **Skill 3 (commander skill)** |
Legendary total 270 shards; rare 180; common 90 (scale the same table).
Skill strength grows with stars, not with extra items.

Reference values (attack stat → troop %):
common lvl 50 ★5 = 518 (+8.6%); legendary lvl 50 ★1 = 503 (+8.4%); legendary lvl 50 ★5 = 880 (+14.7%).
**Total hero contribution (stats + all skills) to one army ≤ +35%.**

### 8.3 Roster (phase 1) — example Tariq ibn Ziyad
- ★1 «إحراق السفن»: +10% infantry attack in rounds 1–2, +2% per star (★5 = +18%).
- ★3 «جبل طارق»: −8% infantry losses.
- ★5 «فاتح الأندلس»: attacking a city: +5% all-army attack, +10% loot.

| Hero | Rarity | Specialty |
| --- | --- | --- |
| طارق بن زياد | Legendary | Attack – infantry |
| عبد الرحمن الداخل | Legendary | All-round command |
| المنصور بن أبي عامر | Legendary | Attack – cavalry |
| يوسف بن تاشفين | Rare | Defense |
| موسى بن نصير | Rare | Rally |
| عبد الرحمن الناصر | Rare | Building |
| عباس بن فرناس | Rare | Research |
| زرياب | Common | Economy |
| قائد الرماة (fictional) | Common | Defense – archers |
| شيخ القوافل (fictional) | Common | Gathering |

### 8.4 Shard sources and limits
- Free (~80 shards/month for an active player): weekly race milestones (featured hero, ~40/month),
  alliance store (5/week), free season track (20), free advanced recruit every 72 h, first-kill chests.
- Paid: shard packs, gold recruitment, paid season track.
- **Monthly cap on purchased shards** (default 100/month). Paid max legendary ≈ 6 weeks, free ≈ 3–4 months.
- **Hero of the month**: one legendary whose shards drop more in free events that month.
- **Universal shard** (بطاقة شاملة) from big events, usable on any hero.
- Recruitment odds shown in the UI; legendary pity within 40 advanced recruits.

---

## 9. The Emir (الأمير)

### 9.1 Level and profile
- Emir level 1–100 from XP (bandits, quests, events, hunting).
- Profile: power, enemy kill points, level bar, Energy (الهمة), Stamina (الحيوية),
  equipped title, medals, buttons to equipment, skills, rankings, achievements, settings.
- **Energy (الهمة — Phase 1, activated with World Map):** cap `100`, lazy regen `+1` every `6 min` (`10/h`, computed from `energy_at` like resources). Spent on PvE world-map actions: attacking bandits & the 7 themed enemies (`10` energy/attack), ruins exploration, and map events. Refillable with energy items from quests/events; prevents infinite bot farming.
- **Stamina (الحيوية — Phase 2, hidden in UI during Phase 1):** cap `100`, separate lazy regen pool reserved strictly for the historical **Campaign** stages (crossing of 711, Córdoba, Zallaqa...) and Arena/Boss challenges so solo campaign progress never competes with world-map hunting. **Daily Hunt (`mews`) does NOT consume Energy or Stamina** — it uses its own daily free arrows counter (resetting at 00:00 in kingdom timezone). Hide the Stamina bar from the UI in Milestone 11 until Campaign/Arena launches.

### 9.2 Equipment: 8 slots
Head (عمامة/خوذة), chest (جبّة/درع), weapon (سلاح), gloves (قفاز), boots (حذاء/خف), 3 accessories (خاتم/سوار).
Each piece gives 3–7 stats from two groups:
- Military: attack / defense / HP per troop type, hero attack, march speed.
- Economic: construction speed, research speed, training speed, production per resource, gathering speed, load.

### 9.3 Quality = tier, gated by Emir level
| Quality | Color | Emir level | Phase |
| --- | --- | --- | --- |
| Common | grey | 1 | 1 |
| Good | green | 15 | 1 |
| Rare | blue | 30 | 1 |
| Epic | purple | 45 | 1 |
| Legendary | gold | 60 | 1 |
| Glory (المجد) ★1–5 | red | 80 | 2 |

### 9.4 Forge (دار الصناعة): upgrading = crafting the next quality
To craft quality Q of a piece you need:
1. The same piece at quality Q−1 (its gems move to the new piece).
2. 4 materials of quality Q (amounts per recipe).
3. Stone + dinar.
4. Time: green 1 h, blue 3 h, purple 8 h, gold 16 h, red 24 h (instant finish with gold; alliance help works).
Grey pieces are crafted from materials only. Crafting uses the forge queue (1 queue).
Dismantle a piece: returns 50% of its materials (rounded down) and its gems.

### 9.5 Materials
6 material families (e.g. خريطة، مقبض، ناب، قنديل، مخطوطة، عظم), each in 5 qualities (grey→gold).
- **Merge** 4 of one quality → 1 of the next. **Split** 1 → 3 of the quality below.
- **Each set's special material drops from its own enemy on the map** (section 11.3), so the map
  decides what you can craft.

### 9.6 Sets (سلسلة الأطقم) — our own, historical
Each of the 7 sets uses a distinct combination of **4 of the 6 material families** (`map_scroll` خريطة, `hilt` مقبض, `fang` ناب, `lantern` قنديل, `manuscript` مخطوطة, `bone` عظم). Each map enemy/activity has a primary drop table matching its set's 4 materials, so the map decides what you can craft while keeping inventory compact (max 6 × 5 = 30 stacks) and letting excess shared materials be merged (`4→1`) for other sets.

| Set | Arabic | Focus | Material enemy | 4 Recipe Materials |
| --- | --- | --- | --- | --- |
| Murabitun | المرابطون | Infantry defense/HP | Mountain raiders (غزاة الجبال) | مقبض، عظم، ناب، خريطة |
| Muwahhidun | الموحّدون | Cavalry attack/defense/HP | Border riders (فرسان الثغور) | ناب، مقبض، قنديل، عظم |
| Thughur Archers | رماة الثغور | Archer attack/defense/HP | Forest bandits (لصوص الغابات) | عظم، خريطة، مقبض، قنديل |
| Fleet | الأسطول | Siege / training / capacity | Coastal pirates (قراصنة الساحل) | خريطة، قنديل، مقبض، مخطوطة |
| Caliph's Guard | حرس الخليفة | All-army attack/defense/hospital | Rebel fortresses (معاقل الثوار) | مقبض، ناب، مخطوطة، عظم |
| Zahra Builders | بنّاؤو الزهراء | Construction speed & stone/wood | Ruins exploration (الأطلال) | مخطوطة، قنديل، عظم، خريطة |
| Cordoba Scholars | علماء قرطبة | Research speed & dinar/wheat | Caravan events (القوافل) | مخطوطة، خريطة، قنديل، ناب |
2 / 4 / 6 pieces of one set give rising set bonuses.

### 9.7 Gems (الأحجار)
- 4 sockets per piece, always available.
- One gem = one stat (e.g. "archer attack", "infantry HP", "hero attack", "research speed").
- Grades 1–5 (grey→gold): +1.0 / +1.8 / +2.7 / +3.6 / +4.5%. Merge 3 of a grade → 1 of the next.
- Removing a gem is free; it returns to the inventory.

### 9.8 Loadouts (الأطقم الجاهزة)
Save full equipment + gems setups ("attack archers", "defense", "building"...).
2 free slots; 3rd and 4th for gold or from events. One-tap switch.
Bonuses are snapshotted at action start (3.3), so switching never affects running actions.

### 9.9 Emir skill tree (مهارات الأمير)
- 1 skill point per Emir level. Tree in stages (I, II, III); a stage opens when the previous one is full.
- Passive nodes (3–5 levels each): troop attack, defense, HP, hero attack, training speed, march speed,
  hero load, gathering.
- Active skills between stages (1 level, cooldown), our own names, for example:
  «النفير العام» +5% march size 1 h (cd 24 h) · «بيت المال» instant resources (cd 24 h) ·
  «حماية الخزائن» resources can't be looted 1 h (cd 24 h) · «إسعاف الميدان» +20% wounded saved 1 h ·
  «إرهاب العدو» −5% enemy defense 1 h · «الصانع الماهر» −10% forge time.
- Free reset once a week; extra resets with an item.

---

## 10. Battle

### 10.1 Flow
Choose target, hero, troop mix and **formation** → free battle simulation → march (real time) →
`settle()` both sides → `BattleSimulator` (pure, seeded) → report to both sides.

### 10.2 Formations (free, chosen per march)
| Formation | Arabic | Effect |
| --- | --- | --- |
| Shield wall | جدار المشاة | Infantry +12% defense; archers take −10% damage |
| Spearhead | رأس الحربة | Cavalry +15% attack in rounds 1–2; cavalry losses +10% |
| Skirmish | المناوشة | Losses −10%, damage −10% (bandits, retreats) |
Formation effects stay within ±15%.

### 10.3 Simulator (6 rounds)
For attacking type `a` against defending type `d`, damage is split by the **defender's HP share**
(`units_d × hp_d / Σ units × hp`), not by unit count:
```
raw    = units_a × attack_a × counter(a,d) × (1 + attack_bonus_a)
dealt  = raw × share_d × attack_a / (attack_a + defense_d × (1 + defense_bonus_d)) × round_factor
losses = dealt / hp_d
```
`round_factor` = 0.18 (tunable). Simultaneous strikes. Winner = more remaining power after round 6 (ties: defender).
`php artisan game:simulate` runs thousands of battles and prints win rates per composition/formation.

### 10.4 Losses
| Battle | Dead | Wounded |
| --- | --- | --- |
| PvE (bandits, enemies, events) | 0% | 100% |
| Attacker vs player | 30% | 70% (excess over hospital = dead) |
| Defender in own city | 0% while hospital has room, then 50% of excess | rest |
| Kingdom war battlefield | 0% | instant recovery after the event |

### 10.5 Report
Interactive report: an 8–10 s Flutter animated playback of the 6-round log (bars shrinking per type), then the numbers.

### 10.6 Protection
Shields 8 h / 24 h / 3 days; attacking or scouting ends your shield. New player protection 72 h or palace 6.
Auto 8 h shield after losing > 40% of troop power (max once per 24 h).

---

## 11. World map

### 11.1 Layout
- One map per kingdom, 500 × 500 tiles, sparse `map_tiles`.
- **Andalusian regions**: river plains (السهول) — richer wheat/wood; mountain marches (الثغور الجبلية) —
  richer stone, mountain raiders; coasts and ports (السواحل) — richer dinar, pirates; the centre (قرطبة) —
  highest-level everything. Every region still has all resource types.
- Flame renders 32×32 chunks from `/api/map/chunk/{x}/{y}`; marches are drawn by interpolating
  `departs_at`/`arrives_at` on the client, not by streaming positions.

### 11.2 Things on the map
| Object | Arabic | What it gives |
| --- | --- | --- |
| Resource nodes lvl 1–5 | مناجم وحقول | Resources (2–3 h to empty); can be attacked while gathering |
| Bandits lvl 1–30 | قطاع الطرق | Emir/hero XP, resources, speed-ups, materials. 10 Energy. First kill per level: shard chest |
| Themed enemies | أعداء الأطقم | Set materials (table 9.6) |
| Rebel fortresses | معاقل الثوار | Big bosses for **rallies**; best materials and gems |
| Ruins | الأطلال | Exploration: send a hero for 1–8 h, troops can't be attacked meanwhile; random relic rewards |
| Caravans (phase 2) | القوافل | Escort or raid during caravan events |
| Neutral forts (phase 2) | الحصون | Alliance territory and kingdom war |
| Animals (hunt) | الطرائد | See section 12 |

### 11.3 Marches
Slots: 1, +1 palace 10, +1 palace 20, +1 research. Random teleport free once for beginners; targeted teleport item.
Attack warning → screen has **"Request reinforcements"**: posts city coords and arrival time to alliance chat.

---

## 12. Hunting and pets (الصيد ودار الصقور)

Our answer to "something fun every day", rooted in Arab falconry.

### 12.1 Daily hunt (mini-game, Flame)
- Unlocks with the mews (palace 8). 20 arrows/throws per day (+5 with subscription).
- A short scene: game animals (gazelle, hare, partridge, boar, the rare white oryx) cross the screen;
  tap to throw the falcon/arrow. Points by animal and accuracy. Results are computed on the server from
  the seed + input timings (no client-trusted score).
- Points → pet food, hunt tokens (hunt shop), sometimes shards or gems.
- Weekly hunt ranking with rewards. Rare animal days during events.

### 12.2 Pets
| Pet | Arabic | Bonus (examples) |
| --- | --- | --- |
| Saker falcon | صقر | +scouting speed, reveals enemy formation |
| Arabian horse | حصان عربي | +march speed |
| Saluki | سلوقي | +gathering speed |
| Andalusian lynx | الوشق الأندلسي | +cavalry attack |
| Desert eagle | عقاب | +archer attack |
- First pet free; others from relics (shards) in events and the hunt shop.
- Pet level 1–60 with pet food; skills unlock at levels 10/30/60. One pet active at a time.
- **Pet contribution ≤ +10%** to any stat.

---

## 13. Alliance (التحالف)

- 50 members (+ alliance tech). Ranks R1–R5.
- Help: each help −1% of total time or 60 s (larger); max helps = 5 + embassy level / 5.
  Works on construction, research, healing, crafting.
- Donations → personal honor points (store) + alliance credits (tech). Daily cap.
- Alliance store: shields, speed-ups, teleports, materials, hero shards (5/week).
- Rallies (5/10/30 min) on rebel fortresses and players. Reinforcements.
- Alliance quests issued by leaders; alliance chests; chat; announcements; mail.
- Market trade between members with a daily cap.

---

## 14. Events — the heart of the game

### 14.1 Daily
| Event | Arabic | Rule |
| --- | --- | --- |
| Daily quests | المهام اليومية | Points per action; chests at 20/40/60/80/100 |
| Sign-in | التسجيل اليومي | 7-day cycle (big chest day 7); also a 28-day calendar |
| Daily hunt | الصيد | Section 12 |
| Wishing well | ساقية الأمنيات | 3 free wishes/day for random resources (+1 per mews level 10/20) |
| Free recruit | تجنيد مجاني | 1 basic every 24 h |
| Free chest + optional ads | صندوق مجاني | Shop chest every 24 h; up to 5 ads/day for 15-min speed-ups |
| Bandit hunt | قطاع الطرق | Energy refills; first daily kills give bonus loot |

### 14.2 Weekly rotation
| Day | Event | Arabic |
| --- | --- | --- |
| Mon | Race day 1 — «عمارة الزهراء» (building) | سباق الأمراء |
| Tue | Race day 2 — «مجالس طليطلة» (research) | |
| Wed | Race day 3 — «فرسان قرطبة» (heroes) | |
| Thu | Race day 4 — «معسكرات الثغور» (training) | |
| Fri | Race day 5 — «سوق قرطبة» (gathering/economy) | |
| Sat | Race day 6 — «يوم الزحف» (combat, bandits, rallies) | |
| Sun | Results + rest; alliance boss «معقل الثوار الكبير» (rally event, 1 h window) | |
- Race: personal milestones (3 tiers) daily + daily and weekly ranking. Weekly #1 gets a title shown next
  to the name in chat and on the map for one week.
- Every week also: pirate raid night «غارة القراصنة» (Wed 20:00): waves of pirates attack all cities;
  defend, help allies with reinforcements; rewards per wave survived.

### 14.3 Every two weeks
- Alliance duel «منازلة التحالفات» (phase 2): two alliances matched, 6 themed days, alliance score.
- Treasure maps «خرائط الكنز»: dig sites on the map from map items; some guarded by bandits.

### 14.4 Every 4 weeks — season
- Kingdom war «حرب الممالك» (phase 2): kingdoms Córdoba, Seville, Granada, Toledo. Alliances join one.
  Three strategic points (mountain fort, sea port, bridge/crossing) each give a season-long bonus,
  then the citadel. Winner kingdom rewards; strongest alliance leader gets «أمير الأندلس».
- Season pass «بطاقة الموسم» (28 days): free + paid tracks; cosmetics, time, shards (counted in the cap).
- Arena season «الميدان» (phase 2): async PvP with hero teams, cups and ranks.

### 14.5 Monthly
- Hero of the month, monthly subscription refresh, monthly power-growth leaderboard.

### 14.6 Yearly (Hijri + Gregorian)
Ramadan (iftar and suhoor login rewards, night events), Eid al-Fitr, Eid al-Adha, Hijri new year,
game anniversary, summer and winter events. Admin-editable dates (±1 day for moon sighting).

### 14.7 Mini-games (luck, free only)
Rotating fun events (wheel, dice board, card flip) use **event points earned by playing**, never gold
directly. No paid gambling; any paid chance item shows its odds.

### 14.8 Event engine
`events(key, type, starts_at, ends_at, config, status)`, `event_progress` per player/alliance,
`RotateEvents` opens/closes and mails rewards. All rewards go through `RewardService`.
Every event is defined in config/DB so new events need no new code where possible
(types: points race, collect-and-exchange, boss rally, wave defense, mini-game, login calendar).

---

## 15. Achievements and titles (الإنجازات والألقاب)

- Achievement lines with tiers I–V: resources gathered, buildings, power, heroes owned, total hero levels,
  research done, bandits/enemies defeated, rallies, battles won, hunt points, pet levels, forge crafts,
  Emir level, alliance help given.
- Each tier gives achievement points (towards big chests) and items.
- Completing a line unlocks a **title** with a permanent small bonus (1–5%). All unlocked titles apply;
  one is displayed next to the name. **Titles total ≤ +10% per stat.**

---

## 16. VIP and shop

- VIP points on the **account** (`user_id`), not the city. Login streaks give VIP points too.
- VIP perks = comfort: free finish threshold 3→10 min, extra daily chest, auto-help, cosmetic frame.
- Gold and purchases are account-wide. Resources, troops and buildings are per city.
- Shop: gold packs, subscription, season pass, cosmetics (castle skins, march effects, frames),
  speed-up and material bundles (monthly caps), loadout slots.
- Purchases table + server-side receipt validation (Google Play first; web payment provider: open).

---

## 17. Power caps (config/game/caps.php)

Per stat (e.g. "infantry attack"), maximum contribution by source:
| Source | Max |
| --- | --- |
| Research | 30% |
| Hero (stats + skills, own army only) | 35% |
| Emir equipment + gems + set bonuses | 40% |
| Emir skills | 15% |
| Pets | 10% |
| Titles | 10% |
| Buffs/items/alliance tech/season | 20% |
| **Global cap per stat** | **100%** |
The reference game reaches +120% from equipment alone; ours stays lower on purpose to avoid power creep.

---

## 17b. Game Economy (اقتصاد اللعبة — المصادر والمصارف)

| Resource | Sources (من وين بيجي) | Sinks (وين بينصرف) | Balance / Current Status |
| --- | --- | --- | --- |
| **Wheat (قمح)** | Farms, world-map gathering, Bayt al-Mal skill, **daily quests (20pt chest), 7-day sign-in (day 1), weekly race, Ramadan gifts, achievements, alliance shop** | Building upgrades, research, troop training, hospital healing, **hourly troop upkeep**, alliance donations | Continuous sink via upkeep prevents infinite hoarding; hitting 0 triggers Hungry (−20% attack, no training). |
| **Wood (خشب)** | Sawmills, world-map gathering, Bayt al-Mal skill, **daily quests (20pt chest), 7-day sign-in (day 1), weekly race** | Building upgrades, research, troop training, hospital healing, alliance donations | Balanced early-to-late sink across buildings and army. |
| **Stone (حجر)** | Quarries (Palace 3), world-map gathering, Bayt al-Mal skill, **daily quests (40pt chest), 7-day sign-in (day 2)** | Higher buildings, walls, research, **Forge crafting**, alliance donations | Becomes critical from Palace 3+ and Forge crafting (grey→gold). |
| **Dinar (دينار)** | Market (Palace 5), starting grant (1,000), Bayt al-Mal skill, **map bandits & 7 enemies, daily quests (40/80pt), sign-in (day 2/4), weekly race, Ramadan/Eid gifts, achievements, alliance shop** | Research, **Hero level-up**, **Forge crafting**, **alliance creation (500)**, alliance donations | Strong early-to-late flow now supplied steadily by daily quests, sign-in, map PvE, and achievements even before Palace 5 Market. |
| **Gold (ذهب)** | Starting grant (500), **daily quests (100pt: 50g), 7-day sign-in (day 4: 30g, day 7: 100g), Ramadan daily gift (40g)**, Shop/VIP | Timer speed-ups (1g/min), extra loadout slots (3rd/4th), early skill reset, shields (**NEVER hero pulls**) | Strictly buys time/comfort/cosmetics; completely decoupled from hero summoning (zero pay-for-power). |
| **Summon Seals (أختام الاستدعاء)** | Starting grant (`5`), **daily quests (100pt: +1), 7-day sign-in (day 7: +2), weekly race (300pt: +1), Daily Hunt shop (50 tokens: +1), Alliance shop (400 honor, 2/week), Eid gifts (+1)** — **NEVER sold in Shop or VIP** | Hero Hall banners (`basic = 1` seal, `advanced = 5` seals; pity 40 unchanged) | Purely gameplay-earned currency (~15 casual / ~19 active / ~24 max advanced pulls per month including free 72h pulls). |
| **Materials (المواد)** | Starter chest (12), 24h daily chest (8), **7 themed map enemies**, dismantling gear (50% return), **daily quests (60pt), sign-in (day 3/6), weekly race, achievements, Ramadan/Eid gifts, alliance shop** | Forge crafting (4 materials of quality Q per piece), merging `4→1` (sinks excess low-tier mats) | Clean sink via `4→1` pyramid (gold piece needs 256 grey-equivalent per material). |
| **Gems (الأحجار)** | Starter chest (6 grade-1), **24h daily chest (1/day)**, **map enemies**, **daily quests (80pt), sign-in (day 5/7), weekly race, Eid al-Fitr gift, alliance shop** | Merging `3→1` (grade 1→5), socketing into 4 slots/item (free removal) | Gap closed: steady daily + weekly + map + alliance shop flow with `3→1` upgrade sink. |
| **Hero Shards & Universal Shards (بطاقات الأبطال والشاملة)** | Free basic (24h) & advanced (72h) pulls, **`summon_seal` pulls (never gold)**, duplicate conversions, 10 starter universal shards, **daily quests (100pt: +1), 7-day sign-in (day 7: +2), weekly race (300pt: +1), achievements (+1), Eid gifts (+1), alliance shop (5/week)** | Hero recruitment (10 shards), star promotion `★2–★5` (90 / 180 / 270 total by rarity), 1:1 universal conversion | Strong long-term progression sink; 100% earned via gameplay (zero paid shortcuts). |
| **Alliance Honor (نقاط التحالف)** | Helping ally timers (`+25`, **capped at 500/day**), alliance tech donations (`+50..+80`, 10/day) | **Alliance Shop only** (8h shield, materials, gem, universal shards 5/wk, **summon seals 2/wk**, wheat, dinar — never gold) | Purely cooperative currency; daily help cap prevents infinite farming. |

---

## 18. Database (first migrations)

```
users, kingdoms, user_wallet(user_id, gold), vip(user_id, points, level), purchases(user_id, ...)
cities(user_id, kingdom_id, name, x, y, palace_level, power, shield_until, hungry)
city_resources(city_id, resource, amount, rate_per_hour, capacity, updated_at)
resource_ledger, item_ledger
buildings(city_id, type, plot, level)
timed_actions(city_id, type, payload, started_at, finishes_at, status, lock_version, bonus_snapshot)
troops(city_id, type, tier, count, wounded)
research(city_id, tech_key, level)
player_heroes(city_id, hero_key, level, xp, stars, shards, status)
hero_equipment(player_hero_id, slot, item_key, quality)
emir(city_id, level, xp, skill_points, energy, energy_at, stamina, stamina_at, title_key)
emir_skills(city_id, node_key, level), emir_skill_cooldowns(city_id, skill_key, ready_at)
emir_items(city_id, item_key, set_key, slot, quality, stars, equipped_slot)
emir_item_gems(emir_item_id, socket, gem_key, grade)
emir_loadouts(city_id, name, slots json)
materials(city_id, material_key, quality, quantity), gems(city_id, gem_key, grade, quantity)
inventory(city_id, item_key, quantity)
pets(city_id, pet_key, level, xp, active), hunt_runs(city_id, date, seed, arrows_used, points)
map_tiles(kingdom_id, x, y, type, level, owner_city_id, remaining, data)  -- unique(kingdom_id,x,y)
marches(city_id, hero_id, troops, formation, from/to, purpose, departs_at, arrives_at, returns_at, status)
battle_reports(attacker_city_id, defender_city_id, seed, input, result, round_log)
alliances, alliance_members, alliance_helps, alliance_donations, alliance_tech, rallies
chat_messages, mail
quests, quest_progress, events, event_progress, rewards_log
achievements(city_id, line_key, tier, progress), titles(city_id, title_key)
```

---

## 19. Build order

Each milestone ends with passing tests and a short Arabic summary.

1. Skeleton: `server/` Laravel 13 API + Sanctum + `config/game/*` + seeders + city on sign-up; `app/` Flutter project (RTL, Arabic, theme, go_router, Bloc, API client, login/register, server clock).
2. Resources and buildings: accrual, upgrades, delayed jobs, safety-net job, city screen, "ready in".
3. Barracks: training, upkeep, hungry, hospital, healing.
4. Research tree + `BonusResolver` + caps.
5. Heroes: roster, recruitment with odds/pity, levels, stars, skills.
6. Battle simulator + formations + `game:simulate` + interactive report.
7. World map: regions, chunks, marches, gathering, bandits, themed enemies, scouting, PvP, shields.
8. Emir: level, energy, skill tree, active skills.
9. Forge: materials (merge/split), crafting chain grey→gold, sets, gems, loadouts, dismantle.
10. Alliance: help, donations, tech, store, chat, rallies, reinforcements, reinforcement request button.
11. Daily systems: quests, sign-in, wishing well, free recruit, achievements and titles.
12. Hunting and pets (Flame mini-game).
13. Events engine + weekly race + alliance boss + pirate raid night + yearly calendar.
14. Shop and VIP with Google Play Billing + server receipt checks; FCM push notifications; internal test track on Google Play.
15. Phase 2: kingdom war season, Glory quality, traps, caravans, alliance duel, arena,
    campaign (historical stages: the crossing of 711, Córdoba, Zallaqa...), ruins exploration,
    hero synergies (historical pairs; Tariq and Musa had a known falling-out — use as flavour).
16. Siege Engines (`siege`) full 4th troop type (moved up from Phase 2; implemented after 11–15 merge to `main`).
17. Hero Roster Expansion: 20 army heroes (5 per troop type: 1 L / 2 R / 2 C) + 6 city heroes.

---

## 19b. Progress

- Milestone 1 (skeleton): **done** on 2026-12-13 — `server/` API (auth, city on sign-up, lazy resources,
  `/time`, `/city`) with PHPUnit tests; `app/` Flutter (splash, login, register, live city screen) with tests.
  See README.md for how to run it.
- Milestone 2 (building with timers + drawn city): **done** on 2026-12-13.
  - Server: `BuildingService` (build, upgrade, free/gold speed-up, lazy finish on every city request,
    `game:finish-actions` every minute as a safety net), one builder queue, buildings capped at the palace
    level, new production starts at the timer end. Errors are `GameRuleViolation` (422 + `code`).
    Endpoints: `POST /city/buildings`, `POST /city/buildings/{id}/upgrade`, `POST /city/actions/{id}/speedup`.
    Every city endpoint answers with the whole city (`next`, `actions`, `plots`, `catalog`, `gold`, `rules`).
  - App: the city is drawn with Flutter `CustomPainter` inside `InteractiveViewer` (pan/zoom), placeholder
    Andalusian art in `building_art.dart` (to be replaced by final art without code changes elsewhere);
    tap a place → sheet to build/upgrade/speed up; live countdowns; auto-refresh when a timer ends.
  - Decision: the city uses plain Flutter painting; Flame stays for the world map and the hunt (real-time scenes).
  - City view v2 (same day): full-screen isometric scene (diamond walls, river, terraces) with a floating HUD
    (emir/power/shop-gold on top, resources, side event buttons, bottom menu, builder pill). Art is PNG per
    building in `app/assets/buildings/<type>.png` (+ optional `app/assets/city/ground.png`); missing art falls
    back to the code painter. Art style: high-detail 3D-rendered isometric Andalusian buildings on a base tile
    (first four generated: palace, hero_hall, house_of_wisdom, barracks — low-res previews, to be replaced).
- Milestone 3 (barracks, troops, upkeep, hungry state, hospital): **done** on 2026-12-21.
  - Server: `config/game/troops.php`, `troops` migration + `Troop` model, `TroopService` (training, wheat
    upkeep, hungry state, hospital healing, power calculation, `finishDue` / `finishAllDue` in
    `game:finish-actions`, speed-ups via `POST /city/actions/{id}/speedup`). Endpoints:
    `POST /city/troops/train`, `POST /city/troops/heal`.
  - App: `TroopStack`, `TroopAction`, `ArmyInfo` models; `army_sheet.dart` (Overview / Train / Heal tabs,
    live countdowns, free/gold speed-ups, hungry warnings); wired to the bottom Army button, Barracks and
    Hospital building sheets, and HUD timer pills.
- Milestone 4 (research tree + `BonusResolver` + caps): **done** on 2026-12-21.
  - Server: `config/game/caps.php` (research 30%, hero 35%, emir_gear 40%, emir_skills 15%, pets 10%,
    titles 10%, buffs 20%, global 100%) and `config/game/research.php` (4 branches: economy, city, military,
    defense; 16 techs). `BonusResolver` is the single bonus pipeline with placeholder hooks for upcoming
    sources. `research` migration + `Research` model + `ResearchService` (1 queue, governed by House of
    Wisdom level and prerequisites, `POST /city/research`, speed-up and `game:finish-actions` support).
    Every timed action (build, train, heal, research) snapshots bonuses into `timed_actions.bonus_snapshot`
    at start and never recalculates on finish.
  - App: `ResearchAction`, `ResearchTech`, `ResearchInfo` models; `research_sheet.dart` (full-screen visual
    4-branch tech tree with medallion nodes, glowing prerequisite connectors, live countdown & speed-up);
    wired to House of Wisdom sheet and HUD research pill.
- Milestone 5 (heroes: roster, recruitment with odds/pity, levels, stars, skills): **done** on 2026-12-21.
  - Server: `config/game/heroes.php` (10 Andalusian heroes across common/rare/legendary, skills at ★1/★3/★5,
    basic & advanced banners with visible odds and 40-pull legendary pity, monthly gold pull cap = 30 reset on
    the 1st of the month in kingdom timezone while free pulls/events are exempt, 10 starting universal shards
    with 1:1 conversion, Hero of the Month boosted weight on advanced banner). `player_heroes` +
    `hero_recruit_states` migrations + models; `HeroService` (pull with `monthly_limit`, summon from shards,
    dinar level-up capped at `hero_hall × 2`, star-up, universal shard conversion, power calculation); wired
    directly into `BonusResolver::heroBonuses()` (35% cap enforced). Endpoints: `POST /city/heroes/pull`,
    `POST /city/heroes/{key}/recruit`, `POST /city/heroes/{key}/level-up`, `POST /city/heroes/{key}/star-up`,
    `POST /city/heroes/{key}/convert-shards`.
  - App: `HeroInfo`, `HeroSkill`, `HeroStats`, `HeroesInfo`, `HeroPullResult` models; full-screen
    `heroes_screen.dart` (Roster grid with Hero of the Month badge + Recruit banners with monthly gold pulls
    counter, odds, pity progress, free countdown, reveal dialog, hero detail sheet with universal shard
    conversion, stats/skills/level-up/star-up); wired to bottom Heroes button and Hero Hall.
- Milestone 6a (Emir, 8 equipment slots, 7 sets, materials, and Forge): **done** on 2026-12-21.
  - Server: `config/game/forge.php` (Emir 1–100 XP curve, 8 slots, qualities grey→gold enabled and red/Glory
    disabled for Phase 2, 6 material families with 4→1 merge and 1→3 split, 7 historical sets with 2/4/6 set
    bonuses, temporary starter & 24h daily material chests). `emirs`, `emir_items`, `materials` migration +
    models; `EmirService` & `ForgeService` (timed crafting with `bonus_snapshot`, free/gold speed-ups,
    `game:finish-actions`, 50% dismantle, equip/unequip gated by Emir level); wired into
    `BonusResolver::emirGearBonuses()` (40% cap enforced; swapping gear never changes running timers).
    Endpoints: `POST /city/emir/chest/{daily|starter}`, `POST /city/emir/items/{id}/{equip|unequip}`,
    `POST /city/forge/craft`, `POST /city/forge/items/{id}/dismantle`,
    `POST /city/forge/materials/{merge|split}`.
  - App: `EmirInfo`, `EmirItemInfo`, `MaterialStack`, `ForgeInfo`, `ForgeAction` models; full-screen
    `emir_forge_screen.dart` (Emir 8-slot paperdoll + Forge crafting + Inventory with chests, merge/split,
    equip/dismantle); wired to top Emir avatar, bottom Bag button, Forge building sheet, and HUD forge pill.
- Milestone 6b (Gems, Loadouts, and Emir Skill Tree): **done** on 2026-12-21.
  - Server: `config/game/gems.php` (4 sockets/item, 7 gem types, grades 1–5 +1.0%..+4.5%, 3→1 merge, free
    removal, 2 free loadout slots + 3rd/4th for gold) & `config/game/emir_skills.php` (9 passive nodes across
    3 stages, 3 active skills with 24h cooldowns, free weekly reset). `GemService`, `LoadoutService`,
    `EmirSkillService` wired into `BonusResolver` (gems inside `emir_gear` 40% cap, passive skills inside
    `emir_skills` 15% cap, active buffs inside `buffs` 20% cap; dismantle returns socketed gems).
    Endpoints: `POST /city/gems/merge`, `POST /city/emir/items/{id}/gems/{socket|unsocket}`,
    `POST /city/emir/loadouts/{save|unlock}`, `POST /city/emir/loadouts/{slot}/apply`,
    `POST /city/emir/skills/{upgrade|activate|reset}`.
  - App: Gem sockets on equipment cards, Gems inventory sub-tab with 3→1 merge, Loadouts bar on Emir tab,
    and full Skills tab in `emir_forge_screen.dart`.
- Milestone 7 (Battle simulator, formations, reports, `game:simulate`): **done** on 2026-12-21.
  - Server: `config/game/battle.php` (6-round HP-share damage model, 4 formations `balanced` / `shield_wall`
    / `spearhead` / `skirmish`, counter triangle, fair loss rules for PvE/PvP/Kingdom War, practice bandit
    presets). Pure framework-free seeded `App\Game\Domain\BattleSimulator`; `battle_reports` migration +
    `BattleReport` model; `BattleService` (free simulation, PvE practice raids applying wounded & Emir XP);
    `php artisan game:simulate` balance command. Endpoints: `POST /city/battle/simulate`,
    `POST /city/battle/practice`, `GET /city/battle/reports`.
  - App: `battle_screen.dart` (simulator, formation/hero/preset pickers, interactive 6-round animated
    playback dialog, saved reports list); wired from the Army sheet.
- Milestone 8 (World map, marches, gathering, bandits & 7 themed enemies, energy regen, scouting, PvP, shields): **done** on 2026-12-21.
  - Server: `config/game/map.php` (regions `cordoba`/`mountains`/`coasts`/`plains`, lazy sparse chunk population,
    lazy Emir Energy regen `+1` every 6 min & 10-energy PvE cost, march travel/load/slots by Palace, shields `8h`/`24h`/`3d`,
    72h automatic newbie shield dropping at Palace Lv6 or on attack/scout, Warehouse protected resources + 25,000 per-attack
    PvP loot cap, deterministic ID-ordered city locking for simultaneous PvP marches, auto 8h shield on >40% power loss,
    resource nodes, bandits + 7 themed enemies tied to the 7 Forge sets). Also added 1 daily grade-1 gem to `claimDailyChest`.
    `marches` + `emirs.energy_at` migration; `March` model; `MapService` (`chunk`, `activateShield`, `scout` dropping
    scouter's shield, Watchtower Lv3+ troop detail); `MarchService` (`dispatch`, `finishDue`, `finishAllDue`, gather /
    PvE / PvP resolution with hospital protection, 25% PvP loot, material/gem/XP drops); wired into `CityController::show`,
    `game:finish-actions`, and `CityResource`. Endpoints: `GET /map/chunk`, `POST /map/march`, `POST /map/scout`,
    `POST /city/shield`. Feature tests in `MapMarchTest`.
  - App: `MarchInfo` + shield & due-timer support in `city.dart`, map/march/scout/shield calls in `CityRepository` &
    `CityCubit`, interactive `world_map_screen.dart` (zoom/pan 13×13 grid, directional pad, "My City" re-center, Energy
    pill, Shield dialog, active marches bar with live countdowns, tile action sheet for Gather / PvE / Scout / PvP),
    wired to the bottom menu Map button in `city_hud.dart` & `city_page.dart`.
- Milestone 9 (Alliances — creation, R1–R5 ranks, 7-day auto leadership transfer, help, donations & tech, honor-only shop): **done** on 2026-12-21.
  - Server: `config/game/alliance.php` (dinar-only creation `500` dinar, 3-char unique tag, 6 Andalusian emblems,
    `open` / `approval` join modes, R1–R5 permissions, **24-hour rejoin cooldown** after leaving or being kicked,
    **7-day inactive leader auto-transfer** cascading strictly `R4 → R3 → R2 → R1` where "most active" is defined
    explicitly as latest `last_active_at` login/activity — not donations, timer help `-1%` or `60s` max 10 helps/action
    with `+25` honor **capped at 500 honor/day**, daily resource donations `10/day` for 4 alliance techs flowing through
    `BonusResolver` under `alliance` cap `10%`, honor-only Alliance Shop with 6 items including `5/week` universal hero shards). Migration `create_alliances_tables`; 6 models (`Alliance`, `AllianceMember`,
    `AllianceJoinRequest`, `AllianceHelp`, `AllianceTech`, `AllianceEvent`); `AllianceService` & `AllianceController`
    with 13 endpoints under `/api/v1/alliances*` and `/api/v1/alliance*`; wired into `BonusResolver`, `CityResource`,
    and `game:finish-actions`. Feature tests in `AllianceTest` + cap test in `BonusResolverTest`.
  - App: `AllianceSummary` in `city.dart`, repository/cubit actions, full `alliance_screen.dart` (Browse/Search &
    Create when unaligned; 4 tabs Members+Requests+Activity, Help+Help All, Tech+Donate, Honor Shop when aligned),
    wired to bottom menu Alliance button in `city_hud.dart` & `city_page.dart`.
- Milestone 10 (Daily quests, 7-day sign-in, achievements, titles ≤10% via `BonusResolver`, weekly Race of Emirs, Ramadan/Eid calendar): **done** on 2026-12-21.
  - Server: `config/game/events.php` (6 daily quests resetting in kingdom TZ + 5 milestone chests 20/40/60/80/100,
    7-day rolling sign-in, 6 achievements unlocking 6 equippable Andalusian titles flowing through `BonusResolver`
    under `titles` cap `10%`, weekly Race of Emirs with Andalusian weekday names + 3 daily milestones 50/150/300,
    and dynamic Hijri seasonal events `ramadan`, `eid_al_fitr`, `eid_al_adha` computed automatically via PHP
    `IntlCalendar` (`islamic-umalqura`) with admin `moon_offset_days` (±1 day)). Migration `add_alliance_guards_and_events_tables`;
    models `DailyState`, `SignInState`, `PlayerAchievement`, `PlayerTitle`; `EventService` & `EventController` (7 endpoints
    under `/api/v1/events*`), progress hooks wired into building/alliance/march services; all rewards granted exclusively
    through existing core services. Feature tests in `EventsTest`.
  - App: `events_screen.dart` with 4 tabs (Daily Quests + Chests, 7-Day Sign-In, Achievements + Equippable Titles,
    Weekly Race + Seasonal Calendar); wired directly to the HUD `tasks`, `gifts`, and `events` side buttons.
- Milestone 11 (Pets & Daily Hunt + hide Stamina from UI): **done & merged into `main`** on 2026-12-22 (verified on desktop + LDPlayer).
  - Server: `config/game/pets.php` (`daily_arrows = 20` configurable, `mews_required_level = 1`, 5 Andalusian pets
    levels `1..60` with skills at `10/30/60`, 5 hunt animals including rare `white_oryx`, token-only Hunt Shop).
    Migration `create_pets_and_hunt_tables` (`city_pet_states`, `player_pets`, `hunt_runs`); models `CityPetState`,
    `PlayerPet`, `HuntRun`; `PetHuntService` & `PetHuntController` (7 endpoints under `/api/v1/pets*`, server-authoritative
    seeded hunt scoring from `seed` + `tap_ms`, kingdom-TZ daily reset, never consumes Energy/Stamina); wired into
    `BonusResolver::petBonuses()` (strict `10%` `pets` cap) and `CityResource`. Feature tests in `PetsHuntTest`.
  - App: `pets_hunt_screen.dart` (3 tabs: interactive Daily Hunt wave with `arrows_remaining/daily_arrows`, Pets
    roster with feed/unlock/activate, Hunt Shop); wired to `mews` building in `slot_sheet.dart`; removed `Stamina`
    from `emir_forge_screen.dart` until Phase 2.
- Milestone 12 (Shop, VIP comfort-only, Billing fake + Google Play Service Account ready, FCM/Crashlytics scaffolds, Blade Privacy/Delete pages, Alliance-safe Account Deletion, Device Anti-Cheat): **done & merged into `main`** on 2026-12-22 (verified on desktop + LDPlayer).
  - Server: `config/game/shop.php` (`billing_mode = fake|google_play`, `fake` strictly rejected when `APP_ENV=production`;
    comfort-only VIP 0..7 with free finish time, extra loadout slots, auto-help & cosmetic frames — zero combat stats
    and zero extra hunt arrows; non-P2W SKUs with monthly caps), `config/game/anti_cheat.php` (`enforce_by_ip = false`,
    `max_accounts_per_device = 3`, passive IP audit flags only). Migration `create_shop_vip_notifications_and_anticheat_tables`
    (+ `account_deletion_requests`); models `UserVip`, `Purchase`, `DeviceToken`, `AntiCheatAuditLog`, `AccountDeletionRequest`;
    `GooglePlayReceiptVerifier`, `ShopVipService`, `AntiCheatService`, `AccountDeletionService` (transfers Alliance R5
    leadership & anonymizes audit PII), `NotificationService`, `php artisan game:progression`; Blade HTML web pages
    `/privacy` & `/account/delete` (Arabic + English, web deletion form even after uninstall); API endpoints
    (`/api/v1/shop*`, `/api/v1/vip*`, `/api/v1/devices/fcm-token`, `/api/v1/privacy`, `DELETE /api/v1/account`);
    device/email-based `auth-device` rate limiter. Feature tests in `ShopVipComplianceTest`.
  - **FCM & Crashlytics status (SCAFFOLD ONLY — not yet connected to Firebase):** `NotificationService` (server) and
    `CrashReporter` (`app/lib/core/telemetry/crash_reporter.dart`) are ready integration hooks only. To activate live
    Crashlytics & FCM before Closed Beta: create a Firebase project, place `google-services.json` in `app/android/app/`,
    add `firebase_core`, `firebase_messaging`, `firebase_crashlytics` to `app/pubspec.yaml`, forward `CrashReporter.recordError`
    to `FirebaseCrashlytics`, and set `FCM_ENABLED=true`, `FCM_PROJECT_ID`, `FCM_SERVICE_ACCOUNT_JSON` in `server/.env`.
  - App: `CrashReporter` (`main.dart`), `shop_vip_screen.dart` (Shop / VIP & Cosmetics / Account & Privacy + Delete
    My Account), wired to `_TopBar` shop button. Testing guide in `docs/TESTING-milestone-12.md`.
- Milestone 13 (Guided New-Player Tutorial — 6 steps, skippable, starter rewards): **done & merged into `main`** on 2026-12-22 (verified on desktop + LDPlayer).
  - Server: `config/game/tutorial.php` (6 ordered first-15-min steps + completion bonus, `skippable = true`),
    migration `create_tutorial_states_table`, model `TutorialState`, `TutorialService` & `TutorialController`
    (`GET /api/v1/tutorial`, `POST /api/v1/tutorial/claim`, `POST /api/v1/tutorial/skip`), embedded in `CityResource`.
    Feature tests in `TutorialTest`.
  - App: `tutorial_banner.dart` floating skippable banner on `CityHud` with one-tap navigation & reward claim.
    Testing guide in `docs/TESTING-milestone-13.md`.
- Milestone 14 (Production Server Readiness — MySQL 8, Redis, Docker stack, Health Check, 14-day Backups & Logs, k6 Load Test, VPS Deploy Guide): **done & merged into `main`** on 2026-12-22 (local/test suite verified & merged; VPS live deploy remains pending host setup).
  - Server: audited migrations for MySQL 8 (`account_deletion_requests.email` indexed at 191 chars) + added
    `server/phpunit.mysql.xml` for MySQL 8 test runs; `GET /api/v1/health` (`HealthController`) checking DB,
    Redis/Cache, and Queue; `php artisan game:backup-db --keep=14` (`BackupDatabase`) scheduled daily at 03:00
    alongside `game:finish-actions` every minute in `routes/console.php`; daily rotating logs (14 days);
    feature tests in `ProductionReadinessTest`.
  - Infra & Load Testing: `server/Dockerfile` (PHP 8.4-FPM + OPcache + Redis + pdo_mysql), `docker/nginx/default.conf`,
    `docker-compose.yml` (app, nginx, mysql 8, redis 7, worker, scheduler), `server/.env.production.example` (no real
    secrets), `loadtest/fajer-500-users.js` (k6 500-VU core loop), `docs/DEPLOY.md`, and `docs/TESTING-milestone-14.md`.
- Milestone 15 (Read-only Bonus Breakdown + Original vs Boosted Durations + Hero Lore Draft): **done & merged into `main`** on 2026-12-22 (verified on desktop + LDPlayer; `flutter analyze` at 0 issues, `107` PHPUnit + `27` Flutter tests passing; composition over `BonusResolver` with read-only `breakdown()` / `sourceCap()` / `clampSourceValue()`, zero calculation changes).
  - Server: `BonusBreakdownService` (composition over `BonusResolver`) + `GET /api/v1/city/bonuses`
    (`BonusController`), additive `base_seconds` / `build_base_seconds` fields on building & research payloads, and `BonusBreakdownTest` (including `401` auth + 2-player isolation + sum parity).
  - App: `bonus_breakdown_screen.dart` wired from `emir_forge_screen.dart`, original → boosted duration display in
    `slot_sheet.dart`, `research_sheet.dart`, and `army_sheet.dart`. Draft hero bios in `docs/HEROES-LORE-DRAFT.md`,
    Google Play listing/Data Safety in `docs/STORE-LISTING.md`, and guide in `docs/TESTING-milestone-15.md`.
- Milestone 15b (Pre-M16 Fair-Play, UGC Moderation, Anonymized Purchase Retention & Release HTTPS Gate): **done & merged into `main`** on 2026-12-22.
  - Server: replaced gold hero summoning (`gold_cost`, `monthly_gold_pulls`) with gameplay-only `summon_seal` (`basic = 1`, `advanced = 5`, starting `5`; earned from daily quests, 7-day sign-in, weekly race, Eid gifts, Daily Hunt shop, and Alliance shop with independent `weekly_cap = 2`); `game:progression` enforces zero direct/indirect hero or seal grants in `shop.php`/VIP and prints 30-day F2P summon simulation (`15` casual / `19` active / `24` max advanced pulls/month). Added Arabic/English UGC profanity filter (`config/game/moderation.php`, `ContentModerationService`), `POST /api/v1/reports` + `reports` table, and `php artisan game:moderate` CLI. Updated `purchases` (`user_id` nullable + `nullOnDelete`, `amount_cents`, `currency`, `order_id`) and `AccountDeletionService` to preserve anonymized billing records on account deletion; updated `docs/STORE-LISTING.md` and `/privacy` + `/account/delete` Blade views. Tests in `HeroTest` + `Milestone15bComplianceTest`.
  - App: `AppConfig.isApiBaseUrlAllowed()` + `InsecureApiConfigApp` in `main.dart` strictly refusing non-HTTPS `API_BASE_URL` in `kReleaseMode`; updated `HeroesScreen` and `city.dart` to use `summon_seals` / `seal_cost`; tests in `app_config_test.dart` & `city_model_test.dart`; guide in `docs/TESTING-milestone-15b.md`.
- Milestone 16 / 16b / 16c (Siege Engines — `siege` 4th troop type): **done & merged into `main`** on 2026-12-22 (smooth 0–50% siege curve peaking at 20–25% [54.0%–55.5%] and descending evenly at 30% [51.6%], 35% [48.2%], 40% [44.5%], 50% [37.2%] with max adjacent step 4.8 pts ≤ 6.0 pts; defending siege parked untouched in Barracks [0 dead/0 wounded]; power parity, proportional march slow, wood/stone repair, march dispatch siege-ratio indicator bar, 115 PHPUnit + 31 Flutter tests).
  - Server: `config/game/troops.php` (`siege` with 5 Andalusian tiers `battering_ram`..`siege_tower`, wood/stone/dinar cost, `repair_cost_base` wood+stone only with 0 wheat, `upkeep_mult = 0`, `load_mult = 1.8`, `march_slow_max = 0.28`, `requires_research: siege_engineering Lv1`); `config/game/battle.php` & `BattleSimulator` (outside 3-way counter triangle; untouched `counter_bonus`, `formation_beats`, `tier_stat_mult`; rounds 1–2 backline bombardment, `×1.5` exposed damage when frontline `< 50%` or collapsed, up to 75% `wall_bonus` reduction + Phase 2 `traps` hook, `spearhead` small advantage vs siege); `config/game/research.php` (`siege` branch with 4 techs), `config/game/gems.php` (`obsidian_siege`), `config/game/forge.php` (`siege_engineers` set); `TroopService`, `MarchService`, `CityResource`, `SimulateBattles`, and `SiegeEngineTest`; before/after `game:simulate` recorded in `docs/TESTING-milestone-16.md`.
  - App: `TroopTypeInfo` & `ArmyInfo.healingCost` updated for `siege` in `city.dart`; dedicated `ArmyTab.siege` tab (research-gated) and **«إصلاح»** (Repair) labels in `army_sheet.dart`; `siege` branch in `research_sheet.dart`; siege-ratio bar in `world_map_screen.dart`; full AR/EN strings in `app_strings.dart`; tests in `city_model_test.dart`.
- Milestone 17 (Hero Roster Expansion — `20` Army Heroes + `6` City Heroes): **done & merged into `main`** on 2026-12-22.
  - Server: expanded `config/game/heroes.php` to `26` heroes (`5` per troop type `1L/2R/2C` across Infantry, Cavalry, Archers, Siege + `6` City heroes with `abd_al_rahman_i` in `scope = city` and `yusuf_ibn_tashfin` on `infantry_defense`), with `0.0%` equal-rarity power/skill variance (`≤ ±3%`) and all 5 siege heroes scoped strictly to `siege_*` stats under the `35%` `BonusResolver` cap; added Smart Advanced Pity (guarantees missing army-type Legendary first); exposed `troop_type` and `legendary_universal_weekly_cap` (`10/week` kingdom TZ) in `CityResource`; tuned free gameplay shard sources only (`events.php` 60-pt daily chest `+1` `universal_shards`, `duplicate_shards` C `5→8`, R `10→14`) with zero shop/VIP/gold changes; F2P `★5` comparison (`+3.3%` C, `-6.7%` R, `+3.0%` L — all within `±15%` and `≤ +25%`) and parity check in `game:progression`; tests in `HeroTest` and guide in `docs/TESTING-milestone-17.md`.
  - App: `HeroInfo.troopType` in `city.dart`, troop-type/city filter bar & `HeroPortrait` fallback (troop icon + hero name when asset missing) in `heroes_screen.dart` (no draft lore displayed before owner review), full AR/EN names & skills for all 26 heroes in `app_strings.dart`, tests in `city_model_test.dart` & `hero_portrait_test.dart`.

### 19c. Next Milestones, Anti-Cheat Policy & Art Pipeline (خطة ما تبقى قبل الإطلاق)

#### Approved Build Order (Milestones 11–14)
1. **Milestone 11 — Pets & Daily Hunt (الحيوانات والصيد اليومي):**
   - Building `mews` (بيت الطيور / المربط) + Andalusian pets (levels 1–60, 1 active at a time).
   - Pet stat bonuses MUST flow through `BonusResolver::petBonuses()` under the `pets` cap (**10%**).
   - Daily Hunt uses **its own free daily arrows counter** (e.g. 10 arrows/day resetting at 00:00 in kingdom TZ) — **never Energy and never Stamina**.
   - **Hide `Stamina` (الحيوية) from the UI** until Phase 2 Campaign/Arena ships.
2. **Milestone 12 — Shop, VIP, Notifications, Crashlytics & Anti-Cheat:**
   - Shop (time/cosmetics/monthly subscription only — no pay-to-win power) + VIP + Google Play Billing with server receipt verification.
   - FCM push notifications (finished timers, incoming marches, daily gifts) + Firebase Crashlytics.
   - Google Play mandatory compliance: **Delete My Account** flow + Privacy Policy link + `php artisan game:progression` check.
   - **Anti-Cheat Policy (CRITICAL for Gaza / shared-internet players):**
     - **NEVER ban or limit account creation by IP address** (players in Gaza, refugee camps, cafes, universities, and mobile CGNAT share public IPs).
     - Enforce account limits strictly by **device identifier (`device_id` + Play Integrity)**.
     - Use IP **only as an audit/monitoring signal** (flag accounts sharing an IP that repeatedly loot/transfer resources between each other for manual review — never auto-ban).
     - Base auth rate limiting (`throttle`) on `device_id` / `email`, not IP alone.
3. **Milestone 13 — Guided New-Player Tutorial (الشرح التفاعلي للاعب الجديد):**
   - Built AFTER Milestones 11–12 so it targets the final UI screens: step-by-step guided first 5 minutes (build/upgrade → train → recruit hero → march on bandits).
4. **Milestone 14 — Realistic Art Overhaul (Gemini), Production Infra & Closed Beta:**
   - **Realistic Art Pipeline (`gemini-nano-banana-3` via Gemini Developer API):**
     - Key is stored locally in `server/.env` as `GEMINI_API_KEY` (gitignored — NEVER commit keys).
     - Unified **Andalusian realistic cinematic style** (warm Cordoba/Alhambra golden light, stone/marble/brass textures, no text).
     - Resize & compress generated outputs to mobile-friendly PNG/WebP (~80–150 KB each) in `app/assets/`.
     - **Batch 1 (7 remaining heroes):** `tariq_ibn_ziyad`, `al_mansur`, `yusuf_ibn_tashfin`, `abd_al_rahman_iii`, `ziryab`, `archer_captain`, `caravan_sheikh` (matching existing `abd_al_rahman_i`, `musa_ibn_nusayr`, `abbas_ibn_firnas`).
     - **Batch 2 (City buildings & ground):** all 16 buildings in consistent `isometric 3/4` view with transparent background (`--background transparent`) + realistic city ground map.
     - **Batch 3:** Emir portrait, pets, equipment/material/gem icons, world-map tiles, and Google Play Store Listing (final name, icon, screenshots, descriptions).
   - **Production Server:** VPS + MySQL (replacing dev SQLite) + Redis queues/cache + automated daily backups + error monitoring + load testing (especially `lockForUpdate` under concurrent marches/helps).
   - **Google Play Closed Testing:** mandatory **12 testers for 14 continuous days** before production release.

#### Approved Post-Merge Roadmap (Milestones 16–17 — after 11–15 are tested & merged into `main`)
1. **Milestone 16 — Siege Engines (`siege`, full 4th troop type):**
   - 5 tiers: `battering_ram`, `arrada`, `light_mangonel`, `heavy_mangonel`, `siege_tower`. Highest raw attack, lowest defense & HP, slows march speed by `25–30%` proportional to siege share, higher load & cost.
   - Stays **outside the 3-way counter triangle** (`infantry > cavalry > archers > infantry` remains untouched).
   - Backline bombardment in rounds `1–2`. Takes `×1.5` damage if frontline falls below config threshold or collapses; after frontline collapse any troop type hits siege directly. `spearhead` gets a small advantage against siege (average win rate strictly `≤ 65%`).
   - Against cities & citadels: reduces `wall_defense` up to a config cap. Traps stay Phase 2, but siege code is structured to read trap hooks cleanly.
   - Trained in Barracks via a dedicated tab unlocked by research; includes full research branch, dedicated gem, and Emir gear set matching the power of existing troop types.
   - **`game:simulate` mandatory gates (all Section 20 rules untouched + 4 new siege invariants):**
     - `90%` siege vs balanced army of equal power: loses `≥ 70%`.
     - Pure siege alone in field battle: loses `≥ 85%`.
     - `20–25%` siege vs equal-power army without siege in field battle: `50–60%` win rate.
     - Same army against a high-wall city: clearly higher win rate than without siege.
2. **Milestone 17 — Hero Roster Expansion (`20` Army Heroes + `6` City Heroes):**
   - `5` army heroes per troop type (`1` Legendary, `2` Rare, `2` Common):
     - **Infantry:** `tariq_ibn_ziyad` (L), `yusuf_ibn_tashfin` (R → `infantry_defense`), `al_samh_ibn_malik` (R), `standard_bearer` (C), `frontier_guard_sheikh` (C).
     - **Cavalry:** `al_mansur` (L), `abd_al_rahman_al_ghafiqi` (R), `ghalib_al_nasiri` (R), `tarif_ibn_malik` (C), `desert_rider` (C).
     - **Archers:** `yaqub_al_mansur_muwahhidi` (L), `granada_archer_captain` (R), `fleet_archer` (R), `archer_captain` (C), `mountain_hunter` (C).
     - **Siege:** `abd_al_mumin_ibn_ali` (L), `siege_master` (R), `mangonel_sheikh` (R), `ram_crew_chief` (C), `tower_builder` (C).
   - **City (`scope = city`, unchanged):** `abd_al_rahman_i`, `musa_ibn_nusayr`, `abd_al_rahman_iii`, `abbas_ibn_firnas`, `ziryab`, `caravan_sheikh`.
   - Equal-rarity army heroes across all 4 troop types stay within `±3%` power parity.
   - **F2P progression simulation gate:** time for a free player to reach `★5` on a hero must NOT increase by more than `25%` (if it does, tune free pull/shard sources — never paid packs). Pulls remain in-game currency only with visible odds. Draft bios in `docs/HEROES-LORE-DRAFT.md`.

---

## 20. Testing and balance

- Unit tests for every formula and for `BonusResolver` caps.
- Feature tests per Action (happy path, not enough resources, queue busy, race condition).
- `game:simulate` (battles), `game:progression` (days for a free player to reach palace 10/15/20/25,
  hero ★5, gold-quality gear set).
- Seed a test kingdom with 50 bot cities.

### 20.1 Combat Balance Targets (التوازن القتالي — مرجع `php artisan game:simulate`)
Any change to `server/config/game/battle.php` or `BattleSimulator` MUST be verified against `php artisan game:simulate --battles=1000` and satisfy all four targets:

1. **Mirror battles (المعركة المتطابقة — نفس الجيش ونفس التشكيلة، بدون سور ولا مكافآت):**
   - Attacker win rate: **45%–55%**; equal remaining power is recorded as **`draw`** (separate from defender win).
   - Any defender advantage in real battles MUST come strictly from the **Wall** (`wall_bonus`) and defense buildings/research — never from hidden tie-breaking.
2. **Unit counter triangle (مثلث الأنواع بقوة متساوية: مشاة ← فرسان ← رماة ← مشاة):**
   - Countering type wins **65%–75%** (never 100%).
3. **Formation triangle (مثلث التشكيلات):**
   - `spearhead` (رأس الحربة) beats `skirmish` (المناوشة), `skirmish` beats `shield_wall` (جدار المشاة), `shield_wall` beats `spearhead`.
   - `balanced` (المتوازن) stays near **~50%** against all formations.
   - No single formation exceeds **65%** average win rate against the other formations.
4. **Specialist viability (قابلية اللعب للتخصصات):**
   - `Archer-Heavy` (60% archers / 40% infantry) with its best formation stays **≥ 35%** against a `Balanced` army.
5. **Power scaling (تدرّج القوة — نفس التشكيلة والأنواع، سواء من العدد أو الإحصائيات):**
   - **+10% stronger** (whether +10% troop count OR +10% combat stats): **65%–80%** win rate (target ~70–75% for both).
   - **+20% stronger** (count or stats): **≥ 85%** win rate.
   - **+50% stronger** (count or stats): **≥ 98%** win rate.
   - **Displayed power parity:** Equal displayed power across tiers (`150 T2` vs `300 T1`, `150 T3` vs `300 T2`) fights near **~50%**, and a `+10%` troop lead does NOT override formation counters, unit counters, heroes, or Emir gear.
   - Mechanics in `battle.php`: low per-round jitter (`rng_variance = 0.05`) + battle momentum (`battle_rng_variance = 0.16`), relative battlefield frontage (`frontage_exponent = 0.10`), fractional damage carry-over between rounds, and survival-ratio victory when both sides survive round 6.

---

## 21. Open decisions (ask the owner)

- Final game name and logo; art style (2D top-down vs isometric) and art source.
- Google Play merchant/payout support for the owner's country (check in Play Console before building the shop).
- Server timezone (default Asia/Riyadh).
- Exact material and gem drop tables; dismantle return rate (default 50%).
- Number of kingdoms at launch and merge policy.
- Moderation rules for chat; privacy policy and terms.

---

## 22. Reference research

Public sources describe features, not formulas; all numbers here are our own.
The owner also supplied screenshots of Conquerors: Golden Age (Emir equipment, forge, sets, gems,
materials merge/split, achievements, titles, Emir skill tree); the structure in sections 9 and 15 is
inspired by them, with our own names, sets, numbers and art.

**Conquerors: Golden Age (IGG):** daily quest chests (up to 8); heroes from 10 relics, duplicate = 3 relics;
promotion with 5 equipment pieces; 3 construction slots (2 free); 4 troop types + traps;
troop grades at training-building levels 1/6/14/22/30; guild help ≥ 5 min per aid, up to 20 donations per
research; rebels (first kill per level gives a relic); shields 8 h/24 h/3 days; leader abilities
(Bumper Harvest 24 h cooldown, Safeguard, Battle Orders +5% troop limit 1 h, Demoralize);
gems for player equipment; Lord's Prestige Equipment system (v5.4.0); pets and a daily pet hunt;
modes: guild wars, territory battles, Palace Warfare, Sovereign Strife, Lost Lands;
monthly subscription +25% research and construction speed.

**Revenge of Sultans (ONEMT):** fair battlefields with instant recovery; 4 research fields;
drill ground = troops per march; first-aid tents keep defenders wounded, not dead; food upkeep;
upgrades under 5 minutes free; boxed resources can't be looted; 4-kingdom war and throne war;
battle simulation; relic exploration up to 8 h; heroes with exclusive weapons; lord equipment with
qualities and enhancement; Ramadan and Eid events.

Sources:
- https://apps.apple.com/app/id1149631667
- https://www.levelwinner.com/conquerors-golden-age-beginners-guide-tips-tricks-strategies/
- https://www.bluestacks.com/blog/game-guides/fetih-taht-savaslari/cgq-beginner-guide-en.html
- https://apps.apple.com/us/app/-/id1031150328
- http://revenge-sultans.blogspot.com/
- https://guidesultansrev.blogspot.com/

---

## 23. Legal and content rules

- Never use names, logos, art, UI layouts, set names, hero designs, text or number tables from
  Conquerors, Revenge of Sultans or any other game. Never decompile or extract data from their apps.
- Historical people are fine, shown respectfully. No religious figures as playable heroes.
- Loot-box odds visible. Follow Google Play policies for purchases and ads.
- Store only needed player data; hashed passwords; delete-my-account.
