# دليل اختبار المرحلة 17 — توسيع الأبطال (20 بطل جيش + 6 أبطال مدينة)

تغطي هذه المرحلة توسيع قائمة الأبطال الأندلسيين من `10` إلى **`26` بطلاً** (`20` بطل جيش + `6` أبطال مدينة)، مع ضمان توازن القوة (`±3%`) بين الأنواع الأربعة وعدم إبطاء وصول اللاعب المجاني إلى `★5` بأكثر من `25%` (CLAUDE.md §19c و`docs/HEROES-LORE-DRAFT.md`).

---

## 1. ملخص ما تم بناؤه
1. **قائمة الأبطال (`server/config/game/heroes.php` — 26 بطلاً):**
   - **أبطال الجيش (`scope = march`، 20 بطلاً — 5 لكل نوع: 1 أسطوري، 2 نادر، 2 عادي):**
     - **المشاة (`infantry`):** `tariq_ibn_ziyad` (L)، `yusuf_ibn_tashfin` (R → `infantry_defense`)، `al_samh_ibn_malik` (R)، `standard_bearer` (C)، `frontier_guard_sheikh` (C).
     - **الفرسان (`cavalry`):** `al_mansur` (L)، `abd_al_rahman_al_ghafiqi` (R)، `ghalib_al_nasiri` (R)، `tarif_ibn_malik` (C)، `desert_rider` (C).
     - **الرماة (`archer`):** `yaqub_al_mansur_muwahhidi` (L)، `granada_archer_captain` (R)، `fleet_archer` (R)، `archer_captain` (C)، `mountain_hunter` (C).
     - **آلات الحصار (`siege`):** `abd_al_mumin_ibn_ali` (L)، `siege_master` (R)، `mangonel_sheikh` (R)، `ram_crew_chief` (C)، `tower_builder` (C).
   - **أبطال المدينة (`scope = city`، 6 أبطال):** `abd_al_rahman_i` (L)، `musa_ibn_nusayr` (R)، `abd_al_rahman_iii` (R)، `abbas_ibn_firnas` (R)، `ziryab` (C)، `caravan_sheikh` (C).
   - أُضيف حقل `troop_type` (`infantry` / `cavalry` / `archer` / `siege` / `city`) في `CityResource` و`HeroInfo`.
2. **توازن القوة (`±3%` — Parity):**
   - مجموع أوزان الإحصائيات متطابق (`3.15` للأسطوري والنادر، `3.05` للعادي) ومجموع مهارات `★5` متطابق (`0.31` للأسطوري، `0.26` للنادر، `0.22` للعادي) عبر الأنواع الأربعة — انحراف فعلي **`0.0%`** (`≤ ±3%`).
3. **بوابة اللاعب المجاني F2P (`★5` ≤ `+25%`):**
   - بدون تعديل، كان توسّع المسبح من `10` إلى `26` سيزيد وقت `★5` للنادر `+46.5%` وللعادي `+67.6%`.
   - تم تعويضه **بمصادر مجانية فقط** (بدون أي لمس للمتجر أو VIP أو الذهب):
     - إضافة `+1` بطاقة شاملة (`universal_shards`) لصندوق المهام اليومية (60 نقطة) في `config/game/events.php` (إجمالي `62` بطاقة شاملة/شهر للاعب النشيط 80%).
     - رفع عائد التكرار `duplicate_shards` للعادي (`5 → 8`) والنادر (`10 → 14`) في `config/game/heroes.php`.
   - أُضيفت محاكاة `simulateF2pTimeToFiveStars()` وفحص `checkArmyHeroPowerParity()` إلى `php artisan game:progression`.
4. **تطبيق Flutter (`app/`):**
   - تحديث `HeroInfo` بـ `troopType`، وإضافة أسماء الأبطال الـ 16 الجدد والمهارات الـ 48 الجديدة بالعربية والإنجليزية في `app_strings.dart`.
   - إضافة شريط تصفية أفقي في `heroes_screen.dart` (`الكل`, `المشاة`, `الفرسان`, `الرماة`, `آلات الحصار`, `المدينة`) مع عدّاد لكل فئة وأيقونات التخصصات الجديدة.

---

## 2. ناتج محاكاة التقدم F2P (`php artisan game:progression`)
```text
Progression, VIP non-P2W, zero-paid-summons, caps, hero parity (±3%), F2P ★5 gate (<=+25%), and device-based anti-cheat checks passed.
+--------------+-------------+----------------+----------------+--------------------+---------------+
| F2P Tier     | Seals/Month | Seal Adv Pulls | Free Adv Pulls | Total Adv Pulls/Mo | Free Basic/Mo |
+--------------+-------------+----------------+----------------+--------------------+---------------+
| Casual (50%) | 28          | 5              | 10             | 15                 | 30            |
| Active (80%) | 48          | 9              | 10             | 19                 | 30            |
| Max (100%)   | 71          | 14             | 10             | 24                 | 30            |
+--------------+-------------+----------------+----------------+--------------------+---------------+

F2P Active (80%) Time-to-★5 Comparison (Pre-M17 10 Heroes vs Post-M17 26 Heroes):
+-----------+---------------------+----------------------+---------+-----------+---------------+
| Rarity    | Pre-M17 (10 Heroes) | Post-M17 (26 Heroes) | Delta % | Shards/Mo | Gate (<=+25%) |
+-----------+---------------------+----------------------+---------+-----------+---------------+
| Common    | 30.1 d              | 31.1 d               | +3.3%   | 86.84/mo  | PASS          |
| Rare      | 71.2 d              | 66.4 d               | -6.7%   | 81.28/mo  | PASS          |
| Legendary | 168 d               | 117.8 d              | -29.9%  | 68.79/mo  | PASS          |
+-----------+---------------------+----------------------+---------+-----------+---------------+
```

---

## 3. أوامر التحقق الآلي
```powershell
cd server
php artisan game:progression
php artisan test

cd ..\app
flutter analyze
flutter test
```

## 4. فحص يدوي على التطبيق (Flutter)
1. افتح **دار الأبطال** ← تبويب **الأبطال**:
   - تحقّق من ظهور شريط التصفية: `الكل (26)`، `المشاة (5)`، `الفرسان (5)`، `الرماة (5)`، `آلات الحصار (5)`، `المدينة (6)`.
2. اضغط على **عبد المؤمن بن علي** في فئة `آلات الحصار` وتحقّق من ظهور مهاراته الثلاثة (`حصار مراكش`، `آلات الموحدين`، `محطّم الأسوار`).
3. تحقّق من **يوسف بن تاشفين** في فئة `المشاة` بتخصص دفاع المشاة (`infantry_defense`)، و**عبد الرحمن الداخل** في فئة `المدينة`.
