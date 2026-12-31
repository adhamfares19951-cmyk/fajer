# متابعة شغل فرع `trial-home` (فوق `origin/trial-fixes` عند `e4fc6c8`)

> [!NOTE]
> هذا الملف مستقل عن `docs/HANDOFF.md` حتى لا يحدث تعارض مع شغل جهاز المكتب على فرع `trial-fixes`.
> لم يُلمَس `docs/HANDOFF.md` ولا `trial-fixes` ولا `main` ولا `rea/`، ولم تُلمَس البنود `[2]د` و`[2]هـ` و`[2]و` و`[2]ز`، ولم يُجرَ أي دمج أو تشغيل محاكي.

## 🧭 وين وصلنا (`trial-home` — آخر تحديث 2026-12-31)

**الخطوة الجاية بالزبط:** متوقّف بانتظار المراجعة وتوجيه صاحب المشروع قبل أي خطوة إضافية (أو دمج `trial-home` مع `trial-fixes` بعد انتهاء جهاز المكتب).

| البند | الوصف | الحالة | الـ Commit | ملاحظات |
| --- | --- | --- | --- | --- |
| `[2]ح` | تنبيه الهجوم (للاعب بحلف وبدون حلف، `incoming_attacks` في `CityResource`، ورقة تفاصيل لغير المنضم لحلف، علامة حمراء على زر قاعة الحرب) | خلص | `24ea87a` | CI أخضر (`53005959698`): Server Tests + App Checks (`flutter analyze` نظيف + 464 اختبار ناجح) |
| `[3]` | إضافة job MySQL 8.4 في `.github/workflows/ci.yml` (مع إبقاء SQLite) والتحقق من تشغيل الاختبارات على MySQL فعلاً وحل 5 أعطال توافق في الاختبارات | خلص | `d62def5` | CI أخضر بالكامل (`53009203551`): MySQL 8.4.13 (`289 passed`، 65 جدولاً في `fajer_test`) + SQLite (`289 passed` + `game:simulate` + `game:progression`) + Flutter (`No issues found` + `464 passed`) |

---

## تفاصيل البند `[2]ح` — تنبيه الهجوم

### السيرفر (`server/`)
- **`RallyService::presentIncomingAttacksForCity` و`presentIncomingAttacksForCities`:** دالة واحدة مشتركة تغذّي كلاً من `CityResource.incoming_attacks` (للمدينة نفسها فقط) و`GET /api/v1/alliance/war` (تبويب الدفاع لكل أعضاء الحلف)، بنفس الحقول بالضبط دون كشف أي معلومة إضافية عن المهاجم (لا جنود، لا تشكيلة، لا بطل).
- **`CityResource`:** إضافة `incoming_attacks` للمدينة نفسها (هجمات فردية `marching` غير منتهية + حشود عدو `gathering`/`marching` غير منتهية). الهجوم الذي رجع أو أُلغي أو وصل يختفي تلقائياً.
- **`AllianceService::waitingCounts` و`presentAlliance`:** إضافة عدّاد `alliance_incoming_attacks` ضمن `badges` الموجودة أصلاً في `CityResource` (و`incoming_attacks_count` في رد الحلف) — **بصفر طلبات شبكة إضافية**، لتغذية العلامة الحمراء على زر قاعة الحرب عند وجود هجوم على أي عضو بالحلف.
- **اختبارات السيرفر (`server/tests/Feature/IncomingAttackAlertTest.php`):**
  - لاعب بدون حلف (مع فحص عدم تسريب أي حقل إضافي عن المهاجم).
  - لاعب بحلف + هجوم على عضو آخر (لا يظهر الشريط للعضو الآخر وتظهر له العلامة الحمراء في `badges.alliance_incoming_attacks` وتفاصيل الهجوم في تبويب الدفاع مع اسم العضو والوقت).
  - حشد عدو وإلغاؤه.
  - هجوم فردي تم استرجاعه أو وصل.

### التطبيق (`app/`)
- **`City.incomingAttacks` + `City.hasDueTimer`:** قراءة `incoming_attacks` مباشرة من بيانات المدينة، وإدراجها في `hasDueTimer` حتى يتجدد حال المدينة فوراً عند لحظة الوصول `0:00`.
- **`IncomingAttackBanner`:** يقرأ من `city.incomingAttacks` مباشرة (أُلغي استطلاع `war/overview` كل 15 ثانية بالكامل).
  - لاعب بحلف: الضغط يفتح قاعة الحرب على تبويب الدفاع (`WarScreen(initialTab: 1)`).
  - لاعب بدون حلف: الضغط يفتح ورقة سفلية بسيطة (`showIncomingAttacksSheet`) تعرض نوع الهجوم والمهاجم والهدف والوقت الباقي حياً، ولا تفتح شاشة «لازم تنضم لحلف».
- **زر قاعة الحرب:** علامة حمراء من `city.badges['alliance_incoming_attacks']` (و`incoming_attacks_count`) على زر قاعة الحرب في شاشة الحلف (`alliance_screen.dart`) وزر الحشود/قاعة الحرب في خريطة العالم (`world_map_screen.dart`)، بدون أي طلب إضافي.
- **اختبارات التطبيق (`app/test/city/incoming_attack_banner_test.dart`):** لاعب بحلف (بدون استدعاء `war/overview` قبل الضغط)، لاعب بدون حلف (على `360×640` وخط `1.3` عربي وإنجليزي)، هجوم على عضو ثاني (لا يظهر شريطي وتظهر العلامة الحمراء على زر قاعة الحرب)، حشد عدو، وهجوم انلغى/رجع/وصل.

### تواتر تحديث بيانات المدينة وأقصى تأخير لظهور الشريط
- **سابقاً:** لم يكن في `CityCubit` أي تحديث دوري أثناء الخمول (كان التحديث يتم فقط عند فتح التطبيق، أو بعد أي إجراء، أو عند العودة من الخلفية، أو عند انتهاء مؤقت جارٍ).
- **الآن:** أضيف تحديث دوري هادئ لـ `GET /api/v1/city` كل **30 ثانية** أثناء الخمول (`CityCubit.periodicRefreshInterval = 30s`) مع إعادة ضبط العدّاد بعد كل إجراء أو تحديث، وتحديث فوري خلال **≤ 3 ثوانٍ** عند انتهاء أي مؤقت أو وصول هجوم (`0:00`)، وتحديث فوري عند العودة من الخلفية (`refreshOnReturn`).
- **أقصى تأخير لظهور الشريط الأحمر** (أو اختفاء هجوم أُلغي/رجع أثناء الخمول): **30 ثانية** (+ زمن استجابة الشبكة). وعند وصول الهجوم (`0:00`) يختفي محلياً في اللحظة نفسها ويتحدث من السيرفر خلال ≤ 3 ثوانٍ.

---

## تفاصيل البند `[3]` — اختبارات السيرفر على MySQL 8.4

- **`.github/workflows/ci.yml`:** أُضيف job جديد `server-mysql` (`Server Tests (PHP / MySQL 8.4)`) مع إبقاء job الـ SQLite (`server`) كما هو دون تعديل:
  - خدمة `mysql:8.4` بقاعدة مؤقتة `fajer_test` ومستخدم تجربة `fajer` (مطابق لـ `server/phpunit.mysql.xml`).
  - خطوة تحقق قبل الاختبارات تتأكد أن `DB::connection()->getDriverName() === 'mysql'` وأن `SELECT VERSION()` يبدأ بـ `8.4` (أثبت السجل: `Driver=mysql Version=8.4.13`).
  - تشغيل `php artisan test -c phpunit.mysql.xml` (مستقل تماماً عن `phpunit.xml` الذي يضبط SQLite).
  - خطوة تحقق بعد الاختبارات تتأكد من وجود الجداول المرحَّلة فعلاً داخل `fajer_test` في MySQL (أثبت السجل: `MySQL fajer_test table count=65`).
- **توافق `server/config/database.php` مع PHP 8.3/8.4:** استبدال استخدام `Pdo\Mysql::ATTR_*` المباشر بـ `class_exists(Mysql::class) ? Mysql::ATTR_* : PDO::MYSQL_ATTR_*` لأن `pdo_mysql` لم يكن مفعّلاً سابقاً على PHP 8.3 في job الـ SQLite، بينما `Pdo\Mysql` أضيف في PHP 8.4.
- **5 أعطال توافق كشفها MySQL 8.4 وحُلّت (كلها في الاختبارات فقط، بدون أي تغيير على بيانات اللاعبين أو الجداول):**
  1. `server/tests/Feature/CityPowerConsistencyTest.php`: استبدال عمود `slot` غير الموجود بـ `plot => 0` (كان SQLite يتجاهل `max("slot")` بصمت كـ string literal، بينما كشفه MySQL فوراً بخطأ `1054 Unknown column 'slot'`).
  2. `server/tests/Feature/Batch21TroopScaleTest.php`: مطابقة استعلام التحديث سواء باقتباس SQLite (`"timed_actions"`) أو MySQL (`` `timed_actions` ``) عند حقن خطأ التراجع `'boom'`.
  3. `server/tests/Feature/Batch20bFixesTest.php`: ترتيب مفاتيح JSON المتداخلة (`ksort` عودي) قبل `assertSame` لأن MySQL يعيد ترتيب مفاتيح أعمدة `JSON` معيارياً دون إضعاف فحص الأنواع أو القيم.
  4. `server/tests/Feature/Batch22aEconomyTest.php`: نفس ترتيب مفاتيح `JSON` (`ksort` قبل `assertSame`) على `paid_cost`.
  5. `server/tests/Feature/Batch24aGoldRewardTest.php`: نفس الترتيب العودي لمفاتيح `JSON` قبل `assertSame` عند مقارنة إعادة التشغيل (`idempotency_key`).

---

## نتائج GitHub Actions CI (التشغيل `53009203551` على `d62def5`)

| الـ Job | النتيجة | التفاصيل |
| --- | --- | --- |
| `Server Tests (PHP / MySQL 8.4)` | ✅ نجاح (5m 6s) | `Driver=mysql Version=8.4.13` · `289 passed (10165 assertions)` · `fajer_test table count=65` |
| `Server Tests (PHP)` (SQLite) | ✅ نجاح (1m 24s) | `289 passed (10193 assertions)` + `game:simulate` + `game:progression` |
| `App Checks (Flutter)` | ✅ نجاح (2m 21s) | `flutter analyze`: `No issues found!` · `flutter test`: `464 passed, 10 skipped` |

## قرارات مطلوبة من صاحب المشروع
- **لا توجد بنود «بدو قرار»:**
  - في `[2]ح`: علامة قاعة الحرب الحمراء نُفذت من حقل `badges.alliance_incoming_attacks` داخل استجابة `GET /api/v1/city` القائمة (بلا أي طلب إضافي).
  - في `[3]`: كل الأعطال الـ 5 كانت في ملفات الاختبار فقط، ولم يتطلب أي حل تغيير بيانات اللاعبين أو الجداول.

## ما انفحص وما لم يُفحص (بصراحة)
- **تم فحصه:** اختبارات السيرفر الكاملة على **MySQL 8.4.13** (`289 passed`) وعلى **SQLite** (`289 passed`)، وفحص توازن المعارك `game:simulate` وفحص الاقتصاد `game:progression`، و`flutter analyze` (`0 issues`) و`flutter test` كامل (`464 passed, 10 skipped` بما فيها اختبارات `360×640` بخط `1.3` عربي وإنجليزي).
- **لم يُفحص:** لم يُشغَّل التطبيق على محاكي أو هاتف حقيقي، ولم يُبنَ APK، ولم تُقارَن مخرجات `game:simulate` سطراً بسطر مع فرع `ui-6` (ذلك ضمن البند `[4]` لاحقاً).
