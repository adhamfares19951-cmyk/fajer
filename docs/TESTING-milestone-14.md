# اختبار المرحلة 14 — تجهيز السيرفر للإنتاج (`milestone-14`)

## 1. الأوامر بالترتيب (على الكمبيوتر)

```bash
# 1) سحب الفرع
git fetch origin
git checkout milestone-14

# 2) تشغيل الاختبارات على SQLite (الافتراضي السريع)
cd server
php artisan test --filter=ProductionReadinessTest
php artisan test

# 3) تشغيل الاختبارات على MySQL 8 (بعد تجهيز قاعدة fajer_test على MySQL محلياً أو عبر Docker)
php artisan test -c phpunit.mysql.xml

# 4) فحص Docker Compose محلياً
cd ..
cp server/.env.production.example server/.env
# (عدّل DB_PASSWORD و APP_KEY ثم شغّل:)
docker compose up -d --build
docker compose exec app php artisan migrate --force
docker compose exec app php artisan db:seed --force
curl -fsS http://127.0.0.1:8080/api/v1/health
docker compose exec app php artisan game:backup-db --keep=14
docker compose exec app ls -lh storage/app/backups/
```

## 2. تشغيل اختبار الضغط `k6` (`500` لاعب)

على بيئة `staging` أو `Docker` محلياً (لا تشغّله على الإنتاج الحقيقي):

```bash
k6 run -e BASE_URL=http://127.0.0.1:8080/api/v1 loadtest/fajer-500-users.js
```

## 3. قائمة التحقق اليدوية قبل الإطلاق

1. **`GET /api/v1/health`:**
   - تأكد أنه يرجع `200 OK` مع `checks.database.ok = true` و `checks.redis.ok = true` و `checks.queue.ok = true`.
   - أوقف حاوية `redis` مؤقتاً (`docker compose stop redis`) وتأكد أن `/api/v1/health` يرجع `503` وحالة `degraded`، ثم أعد تشغيلها (`docker compose start redis`).
2. **النسخ الاحتياطي والاحتفاظ بـ `14` نسخة:**
   - تأكد أن `php artisan game:backup-db --keep=14` ينشئ ملف `.sql.gz` داخل `storage/app/backups/` ويحذف أي نسخ أقدم من `14`.
3. **الجدولة والطوابير:**
   - راقب سجلات `worker` و `scheduler` عبر:
     ```bash
     docker compose logs -f worker scheduler
     ```
     وتأكد من تشغيل `game:finish-actions` كل دقيقة.
4. **اختبار `MySQL 8`:**
   - تأكد من نجاح جميع اختبارات `php artisan test -c phpunit.mysql.xml` بدون أخطاء فهارس أو استعلامات.
5. **دليل النشر:**
   - راجع [docs/DEPLOY.md](DEPLOY.md) قبل النشر الفعلي على الـ VPS.
