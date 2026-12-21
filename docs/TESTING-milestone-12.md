# اختبار المرحلة 12 — المتجر وVIP والإشعارات والامتثال والحماية من الغش (`milestone-12`)

## 1. الأوامر بالترتيب (على الكمبيوتر)

```bash
# 1) سحب الفرع
git fetch origin
git checkout milestone-12

# 2) ترحيل قاعدة البيانات وتشغيل الاختبارات + فحص التوازن
cd server
php artisan migrate
php artisan test --filter=ShopVipComplianceTest
php artisan game:progression
php artisan test

# 3) فحص واختبار تطبيق Flutter
cd ../app
flutter pub get
flutter analyze
flutter test
```

## 2. حالة `Crashlytics` و `FCM` (مهم — شفافية كاملة)

- **الحالة الحالية:** كلاهما **هيكل جاهز فقط (`Scaffold`)** وليسا مربوطين فعلياً بـ Firebase بعد:
  - `CrashReporter` في `app/lib/core/telemetry/crash_reporter.dart` يلتقط جميع أخطاء Flutter/Platform في مكان واحد جاهز للربط.
  - `NotificationService` و `POST /api/v1/devices/fcm-token` يخزّنان رموز الأجهزة ويديران الإرسال كـ `no-op` آمن في بيئة التطوير (`FCM_ENABLED=false`).
- **ما ينقص لتفعيلهما فعلياً قبل الإطلاق:**
  1. إنشاء مشروع Firebase في Firebase Console وتفعيل Crashlytics و Cloud Messaging.
  2. تنزيل ملف `google-services.json` ووضعه في `app/android/app/google-services.json` وتفعيل إضافة Gradle (`com.google.gms.google-services`).
  3. إضافة الحزم `firebase_core` و `firebase_messaging` و `firebase_crashlytics` في `app/pubspec.yaml`، وتوجيه `CrashReporter.recordError` إلى `FirebaseCrashlytics.instance.recordError`.
  4. على الخادم: وضع ملف Firebase Service Account JSON وتفعيل المتغيرات في `server/.env`:
     - `FCM_ENABLED=true`
     - `FCM_PROJECT_ID=...`
     - `FCM_SERVICE_ACCOUNT_JSON=/path/to/firebase-sa.json`

## 3. قائمة التجربة اليدوية على `LDPlayer` والمتصفح

1. **صفحات الويب (`Blade HTML`) لسياسة الخصوصية وحذف الحساب:**
   - شغّل الخادم (`php artisan serve`) وافتح في المتصفح:
     - `http://127.0.0.1:8000/privacy` ← تأكد من ظهور صفحة HTML بالعربي والإنجليزي.
     - `http://127.0.0.1:8000/account/delete` ← تأكد من ظهور شرح ما يُحذف ومدة التنفيذ (`7 أيام`) ونموذج طلب الحذف بالإيميل واسم اللاعب، وجرّب إرسال طلب وتأكد من حفظه في جدول `account_deletion_requests`.
2. **فتح المتجر (`Shop & VIP`) والدفع التجريبي:**
   - اضغط على زر الذهب/المتجر في الشريط العلوي للمدينة.
   - تأكد من ظهور شريط **وضع تجربة الدفع (`fake`)** (وملاحظة: هذا الوضع مرفوض تلقائياً إذا كان `APP_ENV=production`).
   - اشترِ `صندوق ذهب (550 ذهب)` وتأكد من زيادة الذهب وارتفاع مستوى `VIP`.
   - اشترِ `إطار الحمراء الذهبي` مرتين وتأكد أن الثانية تُرفض (`monthly_cap_reached`).
3. **مزايا `VIP` للراحة والخانات والمظاهر فقط (صفر قوة، صفر أسهم إضافية):**
   - في تبويب **VIP والمظاهر**، تأكد من ظهور وقت الإنهاء المجاني وخانات الأطقم الإضافية فقط (ولا وجود لأي أسهم صيد إضافية أو إحصائيات قتالية).
   - اضغط **استلام نقاط VIP اليومية** وتأكد من عدم إمكانية تكراره في نفس اليوم.
4. **حذف الحساب من داخل التطبيق ونقل قيادة التحالف:**
   - على حساب تجريبي (ويُفضّل أن يكون قائد تحالف `R5` مع عضو آخر `R4`)، افتح تبويب **الحساب والخصوصية** ← اضغط **حذف حسابي نهائياً**.
   - تأكد من حذف الحساب والمدينة وإعادة التوجيه لشاشة الدخول، وانتقال قيادة التحالف تلقائياً للعضو `R4` وتجهيل بياناته في السجلات.
5. **تفعيل Google Play الحقيقي لاحقاً:**
   - عند جهوزية حساب Google Play، ضع ملف Service Account JSON على الخادم واضبط في `server/.env`:
     - `GAME_BILLING_MODE=google_play`
     - `GOOGLE_PLAY_BILLING_ENABLED=true`
     - `GOOGLE_PLAY_PACKAGE_NAME=com.fajrandalus.game`
     - `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON=/path/to/service-account.json`
