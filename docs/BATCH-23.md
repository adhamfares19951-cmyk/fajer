# الدفعة 23 — المعسكرات الأربعة، الهدم، ترقية الجنود، وصفحة المعسكر

- **الفرع:** `batch-23` (متفرع من `origin/trial-home` عند `6814e8d`)
- **الحالة:** مكتملة التنفيذ ومرفوعة على `batch-23` و**كل الـ 3 jobs في GitHub Actions CI خضراء (Run `53041249057`)** — متوقف بدون دمج بانتظار المراجعة.
- **ممنوعات ملتزم بها:** لم يُلمس `main` أو `trial-fixes` أو `trial-home` أو `rea/` أو `docs/HANDOFF.md` أو `BattleSimulator` أو `tier_stat_mult` أو بنود الدفعة 23ب.

---

## 1) القرارات الخمسة المعتمدة وتطبيقها

| البند | القرار المعتمد | مكان التنفيذ |
|---|---|---|
| **1. كلفة ووقت المعسكرات الأربعة** | `40%` من الثكنة السابقة (`wheat: 100, wood: 100, stone: 20, base_time: 24s`) مع `base_power = 3+3+2+2 = 10` لعدم حدوث قفزة قوة عند الترحيل. | `server/config/game/buildings.php` |
| **2. زمن التدريب وسعة الدفعة** | معامل زمن التدريب `×2.2` (`2.6 / 4.8 / 8.8 / 15.8 / 28.6` ثانية للرتب 1..5). بقاء `batch_cap = 1000 + 400 × level`. | `server/config/game/troops.php`، `GameConfig.php` |
| **3. ميزة المعسكر لنوعه** | `+1%` سرعة تدريب لكل مستوى (حتى `+25%` عند مستوى 25) لنوعه فقط عبر `BonusResolver` وتحت سقف `caps.php` (`camp => 0.25`)، بدون أي بونص هجوم أو دفاع أو حيوية. | `BonusResolver.php`، `caps.php`، `TroopService.php` |
| **4. ترقية الجنود القدامى** | فرق السعر فقط `max(0, cost(to) - cost(from))`، والزمن `(seconds(to) - seconds(from)) × 1.0` (كان 0.70، وتغيّر بـ batch-23-fix لأن التدريب الواطي ثم الترقية كان أسرع من التدريب المباشر) مع تطبيق بونص سرعة التدريب (شاملاً ميزة المعسكر). (الترقية المجانية خارج النطاق.) | `TroopService::upgrade`، `POST /api/v1/city/troops/upgrade` |
| **5. هدم المباني** | مسموح لقطع الموارد `1–8` والمباني غير الأساسية. حماية: `palace`, `wall`, `warehouse`, `iron_mine`, `infantry_camp` + منع هدم آخر معسكر متبقٍ أو مبنى مشغول أو مطلوب للقصر. ينقّص مستوىً واحداً بكل مرة (حتى 0 فيُحذف)، زمن `50%` بحد أقصى `30 دقيقة (1800s)`، واسترداد `0%` لمباني الموارد و`10%` لغيرها. | `BuildingService::demolish`، `POST /api/v1/city/buildings/{building}/demolish` |

---

## 2) ملخص التعديلات

### السيرفر (`server/`)
- **الإعدادات:** `buildings.php` (استبدال `barracks` بالمعسكرات الأربعة `infantry_camp`, `archery_camp`, `cavalry_camp`, `siege_workshop`، شروط القصر `any_camp`، وإعدادات `demolish`)، `troops.php` (ربط كل نوع بمعسكره، `seconds ×2.2`، `training_queues = 4`، `camp_training_speed_per_level = 0.01`، `upgrade_time_factor = 1.0`)، `caps.php` (`camp => 0.25`)، و`GameConfig.php`.
- **الترحيل الآمن:** `database/migrations/2026_12_31_100000_split_barracks_into_four_camps.php`:
  - معرّف idempotent في `data_migrations` (`batch23_split_barracks_into_four_camps`) ومتوافق مع MySQL 8.4 (لا DDL داخل المعاملة).
  - يحسم أي ترقية ثكنة منتهية، ثم يحوّل `barracks` إلى `infantry_camp` في مكانه (يحفظ `id` ومؤقت الترقية الجاري)، وينشئ المعسكرات الثلاثة الأخرى بنفس المستوى `L`، دون المساس بالجنود أو مؤقتات التدريب الجارية، ومع قفزة قوة تساوي **0**.
- **الخدمات والمسارات والموارد:**
  - `BonusResolver.php`: مصدر `camp` يطبّق سرعة التدريب لنوع الجندي المستهدف فقط.
  - `BuildingService.php`: دعم `demolish` (فحص الحماية والانشغال ومتطلبات القصر، حساب المدة بسقف 30 دقيقة، استرداد 0%/10%، تنفيذ وإلغاء وتحديث `CityPowerService`) ودعم شرط `any_camp` في `upgrade`.
  - `TroopService.php`: 4 طوابير مستقلة بالتوازي (طابور لكل معسكر يشمل التدريب والترقية)، `upgrade()` بحجز جنود الرتبة الأدنى فوراً وإرجاعهم عند الإلغاء أو منح الرتبة الأعلى عند الاكتمال.
  - `BuildingController.php`, `TroopController.php`, `routes/api.php`, `CityResource.php`, `CheckProgression.php`.
- **الاختبارات:**
  - جديد: `server/tests/Feature/Batch23CampsDemolishUpgradeTest.php` (5 اختبارات شاملة للترحيل/ثبات القوة/idempotency، التوازي وسرعة المعسكر، شرط `any_camp`، ترقية الجنود، والهدم بجميع قيوده).
  - تحديث: `TroopTest.php`, `BuildingTest.php`, `CityTest.php`, `SiegeEngineTest.php`, `Batch21TroopScaleTest.php`, `Batch22aEconomyTest.php`, `Batch22bSecondBuilderTest.php`, `CityPowerConsistencyTest.php`.

### التطبيق (`app/`)
- **البيانات والحالة:** `city.dart` (`DemolishInfo`, `BuildAction.isDemolish`, `TroopAction.isUpgrade`, `ArmyInfo` للـ4 معسكرات، `unitStats`, `upgradeCost`, `upgradeSeconds`)، `city_repository.dart`، `city_cubit.dart` (`demolish`, `upgradeTroops`)، `city_badges.dart`، و`app_strings.dart` (عربي/إنجليزي كامل).
- **المدينة:** `city_iso_scene.dart`, `city_scene.dart`, `building_art.dart`, `city_page.dart`, `city_hud.dart` (تفعيل المعسكرات الأربعة، فتح كل معسكر على نوعه، إخفاء `prison` و`wish_house` فقط في `inactivePads`، إظهار مؤقتات التدريب والترقية).
- **صفحة المبنى والهدم (`slot_sheet.dart`):** إظهار ميزات المعسكر، فحص `any_camp`، زر الهدم مع نافذة تأكيد تعرض المدة والمسترد، وإخفاء الزر للمباني المحمية.
- **صفحة المعسكر (`army_sheet.dart`):** عنوان وخلفية ديناميكية لكل معسكر، شريط الميزات، صورة الجندي وبطاقة خصائصه (هجوم/دفاع/حيوية/حمولة) من السيرفر، دائرة الرتب مع القفل ومستوى المعسكر المطلوب، تبديل «تدريب / ترقية» مع عرض فرق السعر واختيار الرتبة الأدنى.
- **اختبارات Flutter:**
  - جديد: `app/test/city/batch23_camps_upgrade_demolish_test.dart`.
  - تحديث: `requirements_test.dart`, `batch_art_wiring_test.dart`, `city_badges_test.dart`, `batch_city_iso_test.dart`, `ui2_screens_test.dart`, `ui6_screens_test.dart`, `emulator_fixes_test.dart`, `ui_preview_render_test.dart`.

---

## 3) قياس الفجوة الحالية بين الرتب (قراءة فقط — دون تعديل المعارك)

أُجري القياس مباشرة عبر `BattleSimulator::run` بالقيم الحالية (`tier_stat_mult = 1.0 / 1.6 / 2.56 / 4.10 / 6.55`)، بتشكيلة متوازنة بدون أبطال أو أبحاث:

| المقارنة | نتيجة عدد متساوٍ (`10,000` ضد `10,000`) | عدد الرتبة الأدنى للتعادل (~50% فوز) ضد `10,000` | نسبة التفوق العددي المطلوبة |
|---|---:|---:|---:|
| T1 ضد T2 | فوز T2 بنسبة `100.0%` | ~`19,868` جندي T1 | `1.99×` |
| T2 ضد T3 | فوز T3 بنسبة `100.0%` | ~`19,868` جندي T2 | `1.99×` |
| T3 ضد T4 | فوز T4 بنسبة `100.0%` | ~`19,988` جندي T3 | `2.00×` |
| T4 ضد T5 | فوز T5 بنسبة `100.0%` | ~`19,749` جندي T4 | `1.97×` |
| T3 ضد T5 | فوز T5 بنسبة `100.0%` | ~`39,487` جندي T3 | `3.95×` |
| T2 ضد T5 | فوز T5 بنسبة `100.0%` | ~`78,726` جندي T2 | `7.87×` |
| T1 ضد T5 | فوز T5 بنسبة `100.0%` | ~`158,039` جندي T1 | `15.80×` |

> لم يُعدّل `tier_stat_mult` ولا `BattleSimulator`؛ هذه الأرقام مرجع فقط لأي قرار موازنة مستقبلي.

---

## 4) نتائج الفحوصات النهائية (GitHub Actions CI — Run `53041249057`)

- **آخر commit كود مفحوص:** `f94d787`
- **رابط التشغيل:** https://github.com/adhamfares19951-cmyk/fajer/actions/runs/53041249057

| الـ Job | النتيجة | التفاصيل المؤكدة |
|---|---|---|
| **Server Tests (PHP / SQLite)** (`164241009504`) | ✅ **نجاح** | `294 passed (11,105 assertions)` + `game:simulate` PASS + `game:progression` PASS (قصر 1→5 = `22 min`، قوة اليوم 3 = `1716 >= 1500`، قصر 25 بـ2 بنّاء = `260.6d` خام / `179.7d` F2P) |
| **Server Tests (PHP / MySQL 8.4)** (`164241009794`) | ✅ **نجاح** | التحقق من اتصال MySQL 8.4 + نجاح كل اختبارات PHPUnit + تأكيد ترحيل قاعدة بيانات MySQL بنجاح |
| **App Checks (Flutter)** (`164241009679`) | ✅ **نجاح** | `flutter analyze`: **No issues found!** (`8.1s`) · `flutter test`: **469 passed**, 10 skipped (صفر أخطاء) |

### سجل الإصلاحات أثناء الـ CI على `batch-23`:
1. `187b3f3` (Run `53038200267`): نجح السيرفر (SQLite + MySQL 8.4) وفشل `flutter analyze` على مفتاح مكرر `err_not_enough_troops` في `app_strings.dart`.
2. `af9ff34` (Run `53039547504`): نجح السيرفر و`flutter analyze` بصفر أخطاء، وفشلت 5 اختبارات Flutter فقط (مطابقة شارة `جاهز/Ready` مع `slot.type` في `city_iso_scene.dart`، ومقارنة `double` و`ensureVisible` و`CityIsoLayout.slots` في اختبارات الدفعة 23).
3. `f94d787` (Run `53041249057`): أُصلحت الحالات الخمس ونجحت **الـ 3 jobs كلها بنسبة 100%**.
