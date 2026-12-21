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

## 2. قائمة التجربة اليدوية على `LDPlayer`

1. **فتح المتجر (`Shop & VIP`):**
   - اضغط على زر الذهب/المتجر في الشريط العلوي للمدينة.
   - تأكد من ظهور شريط **وضع تجربة الدفع (`fake`)** في تبويب **المتجر**.
2. **شراء تجريبي وارتفاع مستوى `VIP`:**
   - اشترِ `صندوق ذهب (550 ذهب)` بالضغط على **شراء تجريبي**.
   - تأكد من زيادة رصيد الذهب بمقدار `+550`، وارتفاع مستوى `VIP` في تبويب **VIP والمظاهر**.
   - اشترِ `إطار الحمراء الذهبي` مرة واحدة، ثم حاول شراءه ثانيةً ← يجب أن يرفضه الخادم (`monthly_cap_reached`).
3. **مزايا `VIP` للراحة فقط (بدون قوة قتالية):**
   - في تبويب **VIP والمظاهر**، اضغط **استلام نقاط VIP اليومية** وتأكد من تعطيل الزر بعد الاستلام.
   - تأكد أن المزايا المعروضة هي الراحة فقط (وقت الإنهاء المجاني + أسهم صيد إضافية + المظاهر).
4. **سياسة الخصوصية وحذف الحساب (متطلب Google Play):**
   - انتقل إلى تبويب **الحساب والخصوصية**، تأكد من ظهور رابط سياسة الخصوصية.
   - جرّب **حذف حسابي نهائياً** على حساب تجريبي بكلمة مرور خاطئة (يرفضها) ثم بكلمة المرور الصحيحة (يحذف الحساب ويعيدك لشاشة الدخول).
5. **تفعيل Google Play الحقيقي لاحقاً:**
   - عند جاهزية حساب Google Play، ضع ملف Service Account JSON على الخادم واضبط في `server/.env`:
     - `GAME_BILLING_MODE=google_play`
     - `GOOGLE_PLAY_BILLING_ENABLED=true`
     - `GOOGLE_PLAY_PACKAGE_NAME=com.fajrandalus.game`
     - `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON=/path/to/service-account.json`
