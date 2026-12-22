# دليل الاختبار — المرحلة 15b (أختام الاستدعاء، إشراف المحتوى، تجهيل المشتريات، وإلزام HTTPS)

هذا الدليل يغطي فحص التعديلات الأمنية والاقتصادية والقانونية التي أُضيفت في `milestone-15b` قبل البدء بالمرحلة 16.

---

## 1. أوامر الاختبار الآلي

### الخادم (Laravel + PHPUnit + F2P Simulation)
```powershell
cd server
php artisan migrate:fresh --seed --force
php artisan test
php artisan game:progression
php artisan game:simulate --battles=1000
```

### التطبيق (Flutter Analyze + Tests)
```powershell
cd app
flutter analyze
flutter test
```

---

## 2. ما تم التحقق منه آلياً

1. **فصل استدعاء الأبطال عن الذهب نهائياً (`summon_seal` — أختام الاستدعاء):**
   - `config/game/heroes.php`: حذف `gold_cost` و`monthly_gold_pulls_cap`، واستبدالها بـ `seal_cost` (`basic = 1` ختم، `advanced = 5` أختام) و`starting_summon_seals = 5`.
   - `HeroService::pull()`: لا يقرأ ولا يخصم من `UserWallet::gold` إطلاقاً؛ يقبل السحب المجاني بالمؤقّت أو `summon_seals` فقط، ويرجع `not_enough_summon_seals` عند النقص.
   - مصادر `summon_seal` من اللعب فقط:
     - صندوق المهام اليومية (`100` نقطة): `+1` ختم.
     - التسجيل اليومي (`اليوم 7`): `+2` ختم.
     - سباق الأمراء الأسبوعي (`300` نقطة): `+1` ختم.
     - متجر الصيد اليومي (`summon_seal_pack` بـ `50` عملة صيد): `+1` ختم.
     - متجر التحالف (`summon_seal` بـ `400` نقطة شرف، بحد أسبوعي مستقل `2/أسبوع`): `+1` ختم.
     - هدايا العيد الموسمية: `+1` ختم/يوم.
   - اختبار `Milestone15bComplianceTest::test_no_shop_product_or_vip_grants_summon_seals_heroes_or_shards_directly_or_indirectly` يتأكد أن لا منتج في `shop.php` ولا مستوى VIP يمنح أختاماً أو بطاقات أو أبطالاً بشكل مباشر أو غير مباشر.
   - محاكاة F2P داخل `php artisan game:progression` (شهر `30` يوماً):
     - لاعب عادي (`50%`): `28` ختماً → `5` سحبات متقدمة بالأختام + `10` مجانية = **`15` سحبة متقدمة/شهر**.
     - لاعب نشيط (`80%`): `48` ختماً → `9` سحبات متقدمة بالأختام + `10` مجانية = **`19` سحبة متقدمة/شهر** (مقارب لمعدل اللاعب المجاني السابق ~16–18).
     - لاعب متفرغ (`100%`): `71` ختماً → `14` سحبة متقدمة بالأختام + `10` مجانية = **`24` سحبة متقدمة/شهر**.

2. **إشراف محتوى اللاعبين (`UGC Moderation`):**
   - فلتر كلمات عربي وإنجليزي في `server/config/game/moderation.php` عبر `ContentModerationService` (مع تطبيع التشكيل والتطويل والحروف العربية و`leetspeak` الإنجليزية) مطبّق على اسم اللاعب واسم المدينة واسم التحالف واختصاره ووصفه.
   - مسار الإبلاغ `POST /api/v1/reports` (حقل `target_type`: `player` أو `alliance`، مع منع الإبلاغ الذاتي وتكرار البلاغات المفتوحة) وجدول `reports`.
   - أمر المشرف `php artisan game:moderate`:
     - عرض البلاغات: `php artisan game:moderate` أو `--status=all`
     - تصفير الاسم: `php artisan game:moderate --reset-name=<id> --note="..."`
     - مسح الوصف: `php artisan game:moderate --reset-description=<id>`
     - تصفير الاسم والوصف معاً: `php artisan game:moderate --reset-all=<id>`
     - رفض البلاغ: `php artisan game:moderate --dismiss=<id>`

3. **تجهيل المشتريات عند حذف الحساب (`AccountDeletionService`):**
   - تعديل `purchases.user_id` إلى `nullable` مع `nullOnDelete()` وإضافة `amount_cents` و`currency` و`order_id`.
   - عند حذف الحساب عبر `DELETE /api/v1/account` يتم تصفير `user_id = null` و`payload = null` مع بقاء `product_id` و`amount_cents` و`currency` و`order_id` و`created_at` سليمة للالتزام المحاسبي ومنع الاحتيال.
   - تحديث `docs/STORE-LISTING.md` وصفحتي `/privacy` و`/account/delete`.

4. **إلزام `HTTPS` في نسخة الإنتاج (`Flutter Release`):**
   - في `app/lib/core/config.dart` و`app/lib/main.dart`: إذا كان التطبيق يعمل في `kReleaseMode` ولم يبدأ `API_BASE_URL` بـ `https://` يرفض التشغيل فوراً ويعرض شاشة خطأ واضحة (`InsecureApiConfigApp`) دون إجراء أي اتصال شبكي.

---

## 3. فحص يدوي سريع على المحاكي / الجهاز
1. افتح شاشة **دار الأبطال ← الاستدعاء**: تأكد من ظهور رصيد **أختام الاستدعاء** وتكلفة الأختام (`1 ختم` / `5 أختام`) واختفاء أي ذكر للذهب أو حد السحبات الشهري.
2. افتح **متجر التحالف** و**متجر الصيد اليومي**: تأكد من ظهور عنصر **ختم استدعاء أبطال**.
3. جرّب إنشاء تحالف بكلمة ممنوعة للتأكد من رفضه برسالة «النص يحتوي على كلمات غير مسموحة».
4. لتجربة حظر `HTTP` في `release` محلياً:
   ```powershell
   flutter build apk --release --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
   ```
   عند تشغيل الـ APK يجب أن تظهر شاشة الرفض الواضحة ولا يُرسل أي طلب للخادم.
