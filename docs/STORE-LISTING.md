# دليل صفحة المتجر وامتثال Google Play — فجر الأندلس (`Fajr al-Andalus`)

> **ملاحظة:** بُني هذا الملف مباشرة من الكود الفعلي في الفرع `milestone-15` (بدون تخمين). كل بند يحتاج قراراً نهائياً أو خطوة قبل بناء الـ `AAB` مُعلَّم بوضوح بوسم **«بحاجة لتأكيد»**.

---

## 1. نصوص المتجر (`Store Listing`)

### العربية (`ar`)
- **اسم التطبيق:** `فجر الأندلس` *(الاسم المبدئي — بحاجة لتأكيد الاسم النهائي قبل النشر)*
- **الوصف القصير (`73` حرفاً — الحد الأقصى `80`):**
  `ابنِ مدينتك في الأندلس، جنّد الأبطال، قُد الجيوش وتعاون مع تحالفك بعدالة.`
- **الوصف الطويل:**
  ```text
  فجر الأندلس لعبة استراتيجية تاريخية تدور أحداثها في ربوع الأندلس، حيث تبدأ أميراً لمدينة ناشئة وتبني حضارتك خطوة بخطوة بذكاء وتخطيط.

  • ابنِ مدينتك ووسّع اقتصادها:
    طوّر القصر، المزارع، المناشر، المحاجر، الأسواق، والمخازن، وخطّط لإنتاجك ومواردك بتوازن مدروس.

  • أبحاث بيت الحكمة والحدادة:
    افتح التقنيات في أربعة فروع علمية وعسكرية، واجمع المواد والأحجار الكريمة لصناعة أطقم عتاد الأمير وتنسيقها في قوالب جاهزة.

  • أبطال وتشكيلات ومعارك عادلة:
    جنّد أبطالاً مستلهمين من تاريخ الأندلس، واختر بين أربع تشكيلات قتالية (المتوازن، جدار المشاة، رأس الحربة، المناوشة) حيث التخطيط ومثلث الأنواع هما مفتاح النصر.

  • خريطة العالم والتحالفات:
    استكشف أقاليم الأندلس، أرسل حملات الجمع ومطاردة اللصوص، وانضم إلى تحالف لتبادل المساعدات وتطوير تقنيات التحالف.

  • دار الصقور والصيد اليومي والفعاليات:
    درّب حيوانات أندلسية مرافقة، استمتع بجولات الصيد اليومي بأسهم مجانية تتجدد يومياً، وشارك في سباق الأمراء الأسبوعي وفعاليات المواسم.

  • التزام باللعب العادل:
    المشتريات الاختيارية داخل التطبيق مخصصة لتوفير الوقت والراحة والمظاهر فقط، ولا تمنح قوة قتالية لا يستطيع اللاعب المجاني الوصول إليها.
  ```

### الإنجليزية (`en`)
- **App Name:** `Fajr al-Andalus` *(working title — بحاجة لتأكيد)*
- **Short Description (`74` chars — max `80`):**
  `Build an Andalusian city, recruit heroes, command armies, and ally fairly.`
- **Full Description:**
  ```text
  Fajr al-Andalus is a historical mobile strategy game set in medieval al-Andalus. Start as the Emir of a growing city and expand your realm through planning, diplomacy, and tactical battles.

  • Build & Manage Your City:
    Upgrade your Palace, Farms, Sawmills, Quarries, Market, Warehouse, Barracks, Hospital, and House of Wisdom with clear timers and transparent bonuses.

  • Research & The Andalusian Forge:
    Advance across four research branches and craft Emir equipment sets from gathered materials and socketed gems, with saved loadouts for quick switching.

  • Heroes, Formations & Fair Battles:
    Recruit historical Andalusian heroes and choose between four tactical formations (Balanced, Shield Wall, Spearhead, Skirmish) where unit counters and planning decide the outcome.

  • World Map & Alliances:
    Gather resources, clear bandits, scout rivals, and team up with an alliance for timer help, shared technologies, and the honor-only Alliance Shop.

  • Mews, Daily Hunt & Seasonal Events:
    Raise Andalusian companion pets, play the Daily Hunt with free daily arrows, and join weekly races and seasonal calendars.

  • Fair-Play Commitment:
    Optional in-app purchases are strictly for time, comfort, and cosmetics—never combat power unreachable by free players.
  ```

---

## 2. استبيان سلامة البيانات (`Google Play Data Safety`) — مبني من الكود الفعلي

> **قاعدة التشفير بالنقل:** في الإنتاج يعمل الخادم عبر `HTTPS` (`docs/DEPLOY.md`). في نسخه `release` (`kReleaseMode`) يرفض تطبيق Flutter العمل نهائياً إذا لم يبدأ `API_BASE_URL` بـ `https://` (`app/lib/core/config.dart` و `app/lib/main.dart`). في التطوير (`debug`) فقط يُسمح بـ `http://10.0.2.2:8000/api/v1`.

| البيان | من يجمعه؟ | الملف والسطر الفعلي | هل يُشارك مع طرف ثالث؟ | مشفّر بالنقل؟ | هل يقدر اللاعب طلب حذفه؟ |
| --- | --- | --- | --- | --- | --- |
| **البريد الإلكتروني، اسم اللاعب، كلمة المرور (مشفّرة)** | خادم اللعبة (`Laravel API`) | `server/app/Http/Requests/Api/RegisterRequest.php:19-21` و `server/app/Http/Controllers/Api/V1/AuthController.php:34-37` | لا | نعم (`HTTPS` بالإنتاج — **بحاجة لتأكيد `API_BASE_URL`**) | نعم — فوراً من التطبيق (`AccountDeletionService.php:25-76`) أو خلال `7` أيام من `/account/delete` (`ComplianceController.php:34`) |
| **معرّف الجهاز (`device_id`) واسم الجهاز (`device_name`)** | خادم اللعبة (منع التلاعب وتعدد الحسابات على نفس الجهاز) | `server/app/Http/Requests/Api/RegisterRequest.php:23-24`، `AuthController.php:28,38,61`، `AntiCheatService.php:24-62` | لا حالياً *(عند تفعيل Play Integrity لاحقاً: Google Play — **بحاجة لتأكيد**)* | نعم (`HTTPS` بالإنتاج) | نعم — يُحذف سجل المستخدم وتُجهّل سجلات التدقيق (`AccountDeletionService.php:48-56`) |
| **عنوان الـ `IP` (`last_ip`, `ip_address`)** | خادم اللعبة (إشارة مراقبة وتدقيق سلبية فقط — بدون حظر) | `server/app/Http/Controllers/Api/V1/AuthController.php:39,61`، `AntiCheatService.php:58-59,90-112` | لا | نعم (`HTTPS` بالإنتاج) | نعم — يُصفّر `ip_address` في `anti_cheat_audit_logs` ويُحذف المستخدم (`AccountDeletionService.php:48-56`) |
| **سجل المشتريات ورمز الطلب (`product_id`, `amount_cents`, `currency`, `order_id`, `purchase_token`)** | خادم اللعبة + Google Play Billing | `server/app/Http/Controllers/Api/V1/ShopVipController.php:24-33`، `ShopVipService.php`، `GooglePlayReceiptVerifier.php:86-121` | **نعم** — Google Play Developer API (`androidpublisher`) عند تفعيل `GAME_BILLING_MODE=google_play` | نعم (`HTTPS`) | **يُجهّل تلقائياً عند حذف الحساب (الاحتفاظ المحاسبي/القانوني):** يُحذف الارتباط بالمستخدم (`user_id = null`) وتُمسح الحمولة الخام (`payload = null`) مع الإبقاء فقط على بيانات الفوترة المجهّلة (`product_id`، المبلغ، العملة، التاريخ، ورمز الطلب `order_id`) التزاماً بمتطلبات المحاسبة والضرائب ومنع تكرار الإيصالات (`AccountDeletionService.php`) |
| **توكن الإشعارات (`fcm_token`)** | خادم اللعبة (`device_tokens`) — **هيكل جاهز فقط حالياً** | `server/app/Http/Controllers/Api/V1/AccountComplianceController.php:36-48`، `NotificationService.php:18-48` | حالياً لا (`FCM_ENABLED=false` وتطبيق Flutter لا يرسله بعد). عند التفعيل: **Firebase Cloud Messaging (Google)** — **بحاجة لتأكيد عند الربط** | نعم (`HTTPS`) | نعم — يُحذف فوراً (`AccountDeletionService.php:67`) |
| **سجلات الأعطال (`Crash Logs`)** | `CrashReporter` — **هيكل محلي فقط حالياً** | `app/lib/core/telemetry/crash_reporter.dart:11-31` | **لا حالياً** (`debugPrint` محلي فقط). عند ربط `firebase_crashlytics` لاحقاً: **Firebase Crashlytics (Google)** — **بحاجة لتأكيد عند الربط** | غير مرسل حالياً (`HTTPS` عند الربط بـ Firebase) | **بحاجة لتأكيد** (تُدار وفق سياسة احتفاظ Firebase عند التفعيل) |
| **دردشة التحالف (`Alliance Chat`)** | خادم اللعبة (`alliance_messages`) — بين أعضاء التحالف الواحد فقط | `server/app/Http/Controllers/Api/V1/AllianceChatController.php`، `AllianceChatService.php`، `config/game/chat.php` | لا | نعم (`HTTPS` بالإنتاج) | نعم — تُحذف الرسائل تلقائياً بعد **`14` يوماً** (`game:prune-chat`)، وتُحذف جميع رسائل اللاعب نهائياً عند حذف الحساب (`cascadeOnDelete`)؛ وتبقى فقط نسخة الرسائل المُبلَّغ عنها داخل سجل البلاغ (`reports.target_snapshot`) لأغراض الإشراف والمراجعة |

- **ملاحظة حول بيانات اللعب العامة والمحتوى المنشأ من اللاعبين (UGC):** أسماء المدن، أسماء التحالفات وأوصافها (`alliances.description`)، وسجل التحالف (`alliance_events`) مخزّنة على الخادم وتخضع لفلتر كلمات عربي/إنجليزي (`config/game/moderation.php` + `ContentModerationService.php`) ونظام إبلاغ (`POST /api/v1/reports` + جدول `reports` وأمر المشرف `php artisan game:moderate`). عند حذف الحساب تُجهّل أسماء الفاعلين في `alliance_events` إلى `أمير محذوف` وتُفصل البلاغات والمشتريات عن `user_id` (`AccountDeletionService.php`).

---

## 3. تصنيف المحتوى (`IARC Content Rating`) — الإجابات المتوقعة

| السؤال في استبيان IARC | الإجابة المتوقعة | المبرّر من اللعبة |
| --- | --- | --- |
| **العنف (`Violence`)** | عنف خيالي/تاريخي خفيف (`Mild Fantasy / Historical Strategy Violence`) — بدون دماء أو مشاهد دموية | معارك استراتيجية بالأرقام والتقارير ورموز الجيوش بدون أي دماء (`gore`) |
| **مشتريات داخل التطبيق (`In-App Purchases`)** | **نعم** | باقات ذهب، بطاقة شهرية، ومظاهر تجميلية عبر Google Play Billing |
| **تفاعل بين اللاعبين (`Users Interact`)** | **نعم** | تحالفات، **دردشة تحالف خاضعة لفلتر كلمات عربي/إنجليزي وحظر وإبلاغ عن الرسائل**، مساعدات، هجمات `PvP` على الخريطة، وسباق الأمراء |
| **مشاركة الموقع الجغرافي (`Shares Location`)** | **لا** | لا يطلب التطبيق إذن GPS إطلاقاً |
| **صناديق الحظ (`Loot Boxes` / سحب الأبطال)** | **نعم** (بأختام اللعب فقط — لا شراء بالذهب أو المال) | نسب السحب معروضة بوضوح (`heroes.php`) مع ضمان أسطوري، وتُستخدم عملة `summon_seal` المكتسبة من اللعب فقط ولا تُباع في المتجر |
| **التصنيف العمري المتوقع** | `PEGI 7` أو `PEGI 12` / `Everyone 10+` | يعتمد على صياغة IARC النهائية لمشتريات اللعبة وتفاعل اللاعبين |

---

## 4. خطة لقطات الشاشة الـ `8` للمتجر (`Store Screenshots`)

*(دقة مقترحة: `1080×1920` عمودي، نص قصير واضح بأعلى اللقطة بالعربي ونسخة إنجليزية)*

| # | الشاشة المصوّرة | النص المقترح (عربي) | النص المقترح (إنجليزي) |
| --- | --- | --- | --- |
| 1 | **منظر المدينة الأندلسية الكامل** (`CityPage`) | ابنِ حاضرتك في فجر الأندلس | Build Your Andalusian Capital |
| 2 | **شاشة الأبطال** (`HeroesScreen`) | جنّد أبطال التاريخ الأندلسي | Recruit Historical Andalusian Heroes |
| 3 | **شاشة المعارك والتشكيلات** (`BattleScreen`) | التشكيلات والتكتيك تحسم المعركة | Tactics & Formations Decide Victory |
| 4 | **الخريطة العالمية والحملات** (`WorldMapScreen`) | استكشف أقاليم الأندلس وقُد حملاتك | Explore al-Andalus & Lead Marches |
| 5 | **بيت الحكمة وشجرة البحوث** (`ResearchSheet`) | طوّر علومك في بيت الحكمة | Advance Science in the House of Wisdom |
| 6 | **الأمير والحدادة والأحجار** (`EmirForgeScreen`) | اصنع عتاد الأمير ورصّعه بالأحجار | Forge Emir Gear & Socket Gems |
| 7 | **دار الصقور والصيد اليومي** (`PetsHuntScreen`) | درّب الصقور وخُض الصيد اليومي | Train Falcons & Play the Daily Hunt |
| 8 | **التحالف والفعاليات الموسمية** (`AllianceScreen` / `EventsScreen`) | تعاون مع تحالفك ونافس بالفعاليات | Unite in Alliances & Seasonal Events |

---

## 5. قائمة الروابط المطلوبة في Google Play Console

| الرابط | المسار الجاهز في الخادم | الحالة |
| --- | --- | --- |
| **سياسة الخصوصية (`Privacy Policy URL`)** | `https://<YOUR_DOMAIN>/privacy` (`ComplianceController::privacy`) | جاهز كصفحة `Blade HTML` بالعربي والإنجليزي — **بحاجة لتأكيد الدومين النهائي** |
| **طلب حذف الحساب (`Delete Account URL`)** | `https://<YOUR_DOMAIN>/account/delete` (`ComplianceController::deleteForm`) | جاهز كصفحة `Blade HTML` بنموذج ويب يعمل حتى بعد حذف التطبيق — **بحاجة لتأكيد الدومين النهائي** |
| **إيميل الدعم الفني (`Developer Support Email`)** | `support@<YOUR_DOMAIN>` *(مقترح)* | **بحاجة لتأكيد** الإيميل الفعلي وتفعيله قبل رفع التطبيق |
| **الموقع الرسمي (اختياري)** | `https://<YOUR_DOMAIN>` | **بحاجة لتأكيد** |
