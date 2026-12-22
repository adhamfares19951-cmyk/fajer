# قائمة التحقق خطوة بخطوة للنشر على VPS — فجر الأندلس (`Production Deploy Checklist`)

هذه القائمة التشغيلية تكمّل [docs/DEPLOY.md](DEPLOY.md) وتضمن جاهزية الخادم للإطلاق الحقيقي على `Ubuntu 24.04 LTS` + `Docker Compose` (`Nginx` + `PHP 8.4-FPM` + `MySQL 8` + `Redis 7` + `Queue Worker` + `Scheduler`).

---

## 1. تجهيز الخادم والأمان الأساسي (VPS Hardening)
- [ ] إنشاء VPS بحد أدنى: `2 vCPU`، `4 GB RAM`، `40 GB SSD` (`Ubuntu 24.04 LTS`).
- [ ] ربط سجل DNS من نوع `A` للنطاق `api.fajr-andalus.com` بـ IP الخادم والتحقق عبر `dig +short api.fajr-andalus.com`.
- [ ] إنشاء مستخدم غير `root` (مثلاً `deploy`) وتفعيل الدخول بمفاتيح SSH فقط وتعطيل دخول `root` وكلمات المرور في `/etc/ssh/sshd_config`.
- [ ] تفعيل جدار الحماية `UFW`:
  ```bash
  sudo ufw default deny incoming
  sudo ufw default allow outgoing
  sudo ufw allow OpenSSH
  sudo ufw allow 'Nginx Full'
  sudo ufw --force enable
  ```
- [ ] تثبيت `fail2ban` لحماية SSH (`sudo apt install -y fail2ban`).
- [ ] تثبيت `Docker` و`Docker Compose Plugin` وتفعيل `unattended-upgrades` للتحديثات الأمنية التلقائية.
- [ ] التأكد أن منفذ `8080` في `docker-compose.yml` مرتبط بـ `127.0.0.1:8080:80` فقط (غير مكشوف للإنترنت مباشرة)، ومنافذ `MySQL (3306)` و`Redis (6379)` غير مكشوفة خارج شبكة Docker الداخلية.

---

## 2. إعداد البيئة (`server/.env`) وقاعدة البيانات
- [ ] سحب المستودع إلى `/opt/fajer` ونسخ `server/.env.production.example` إلى `server/.env`.
- [ ] التحقق من القيم الإلزامية في `server/.env`:
  - `APP_ENV=production` و`APP_DEBUG=false`
  - `APP_URL=https://api.fajr-andalus.com`
  - `DB_CONNECTION=mysql` و`DB_PASSWORD` قوية (≥ 24 حرفاً عشوائياً) ومطابقة لملف `.env` بجوار `docker-compose.yml`.
  - `CACHE_STORE=redis` و`QUEUE_CONNECTION=redis` و`SESSION_DRIVER=redis`.
  - `GAME_BILLING_MODE=google_play` (ممنوع `fake` في الإنتاج؛ يرفضه `game:progression` تلقائياً).
  - `LOG_CHANNEL=daily` و`LOG_DAILY_DAYS=14`.
  - روابط الامتثال لـ Google Play تُبنى تلقائياً من `APP_URL` (`/privacy` و`/account/delete`). لا تضبط `GAME_PRIVACY_POLICY_URL` و`GAME_ACCOUNT_DELETE_URL` إلا إذا كانت الصفحات على نطاق آخر.
  - **مهم:** التأكد أن `anti_cheat.enforce_by_ip = false` (سياسة الإنترنت المشترك/غزة — الحد على `device_id` فقط).
- [ ] تشغيل الحاويات والترحيلات لأول مرة:
  ```bash
  docker compose up -d --build
  docker compose exec app php artisan key:generate --force
  docker compose exec app php artisan migrate --force
  docker compose exec app php artisan db:seed --force
  docker compose exec app php artisan optimize
  docker compose exec app php artisan game:progression
  ```

---

## 3. إعداد `HTTPS` (TLS 1.2/1.3 + Let's Encrypt)
- [ ] إنشاء موقع Nginx على المستضيف `/etc/nginx/sites-available/fajer` يوجّه الطلبات إلى `http://127.0.0.1:8080` مع ترويسات `X-Forwarded-Proto` و`X-Forwarded-For` و`X-Real-IP`.
- [ ] إصدار شهادة `Let's Encrypt` مع إعادة توجيه إجبارية من HTTP إلى HTTPS:
  ```bash
  sudo certbot --nginx -d api.fajr-andalus.com --non-interactive --agree-tos -m admin@fajr-andalus.com --redirect
  ```
- [ ] تفعيل ترويسات الأمان في Nginx: `Strict-Transport-Security` (`HSTS`), `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`.
- [ ] فحص التجديد التلقائي للشهادة:
  ```bash
  sudo certbot renew --dry-run
  sudo systemctl status certbot.timer
  ```
- [ ] التحقق من عمل الروابط عبر HTTPS (`200 OK`):
  - `https://api.fajr-andalus.com/api/v1/health`
  - `https://api.fajr-andalus.com/privacy`
  - `https://api.fajr-andalus.com/account/delete`
- [ ] تذكير بتطبيق Flutter: نسخة `release` ترفض العمل تلقائياً إذا لم يبدأ `API_BASE_URL` بـ `https://` (`AppConfig.isApiBaseUrlAllowed`).

---

## 4. المجدوِل (`Scheduler`) وطابور المهام (`Queue Worker`)
- [ ] التحقق أن حاوية `scheduler` تعمل بـ `restart: unless-stopped` وتنفّذ `php artisan schedule:run` كل دقيقة:
  ```bash
  docker compose ps scheduler
  docker compose logs --tail=30 scheduler
  ```
- [ ] التحقق من جدول المهام المفعّل في `routes/console.php`:
  - `game:finish-actions` كل دقيقة (إغلاق مؤقتات البناء/التدريب/العلاج/البحث/الحدادة/الحملات).
  - `game:backup-db --keep=14` يومياً الساعة `03:00`.
- [ ] التحقق أن حاوية `worker` تعمل بـ `restart: unless-stopped` وتعالج طابور `redis`:
  ```bash
  docker compose ps worker
  docker compose logs --tail=30 worker
  docker compose exec app php artisan queue:failed
  ```
- [ ] ضبط تنبيه عند تراكم `failed_jobs` (> 0) أو توقف حاوية `worker` أو `scheduler`.

---

## 5. النسخ الاحتياطي المحلي والخارجي (`Offsite Encrypted Backups`)
النسخ المحلي وحده داخل الخادم لا يحمي من تلف القرص أو تعطل مزوّد VPS؛ يجب نسخها يومياً لمخزن خارجي منفصل (مثل **Backblaze B2** أو **Cloudflare R2** أو **AWS S3**).

- [ ] اختبار أمر النسخ المحلي والتأكد من وجود الملفات المضغوطة:
  ```bash
  docker compose exec app php artisan game:backup-db --keep=14
  docker compose exec app ls -lh storage/app/backups/
  ```
- [ ] تثبيت `rclone` على الخادم المستضيف وربطه بحساب تخزين سحابي منفصل (`rclone config` باسم `offsite-b2` مع تفعيل `crypt` للتشفير قبل الرفع).
- [ ] إضافة مهمة `cron` يومية الساعة `03:30` (بعد `game:backup-db` بـ 30 دقيقة) لرفع النسخ للمخزن الخارجي والاحتفاظ بـ 30 يوماً:
  ```cron
  30 3 * * * /usr/bin/rclone sync /opt/fajer/server/storage/app/backups offsite-b2-crypt:fajer-db-backups --min-age 1m --log-file=/var/log/fajer-backup-sync.log
  ```
- [ ] **اختبار استعادة حقيقي (Restore Drill — إلزامي قبل الإطلاق):**
  1. نزّل أحدث ملف `.sql.gz` من المخزن الخارجي إلى قاعدة تجريبية مؤقتة.
  2. استعده عبر `gunzip -c backup.sql.gz | docker compose exec -T mysql mysql -u root -p"$DB_ROOT_PASSWORD" fajer_restore_test`.
  3. تحقّق من سلامة الجداول (`users`, `cities`, `purchases`, `player_heroes`) ثم احذف القاعدة التجريبية.

---

## 6. المراقبة والتنبيهات (`Monitoring & Alerting`)
- [ ] **فحص الجاهزية الخارجي (Uptime):** ربط `https://api.fajr-andalus.com/api/v1/health` على خدمة مراقبة خارجية (مثل UptimeRobot / Better Stack) بفحص كل `1–5` دقائق وتنبيه فوري (بريد/تليجرام) إذا لم يرجع `200 OK` أو `"status":"ok"`.
- [ ] **مراقبة موارد الخادم:** تنبيه عند تجاوز القرص `80%` (`df -h`)، أو الذاكرة `85%` (`free -h`)، أو الحمل `CPU > 85%` لمدة 5 دقائق.
- [ ] **تتبع أعطال الخادم:** مراجعة `storage/logs/laravel-*.log` (تدوير يومي 14 يوماً) وربط Sentry (اختياري وموصى به) لأخطاء `500` الفورية.
- [ ] **تتبع أعطال الجوال (Crashlytics):** التأكد من تفعيل Firebase Crashlytics في نسخة Android release وظهور حدث تجريبي في لوحة Firebase قبل فتح الاختبار المغلق.
- [ ] **اختبار ضغط قبل الفتح العام:** تشغيل `k6 run loadtest/fajer-500-users.js` على بيئة staging مماثلة للإنتاج والتحقق من زمن الاستجابة `p95 < 500ms` و`0%` أخطاء `5xx` و`lockForUpdate` بدون deadlocks.

---

## 7. فحص ما قبل الإطلاق الفوري (`Go-Live Smoke Test`)
- [ ] تسجيل حساب جديد من جهاز حقيقي عبر HTTPS، بناء مبنى، تدريب جند، استدعاء بطل، إرسال حملة.
- [ ] التحقق من وصول إشعار FCM واحد على الأقل عند انتهاء مؤقت.
- [ ] التحقق من عمل صفحة حذف الحساب `/account/delete` والاحتفاظ بسجل المشتريات مجهّلاً (`user_id = null`).
- [ ] الاحتفاظ بخطة تراجع سريعة (`Rollback`): وسم git للإصدار الحالي (`git tag v1.0.0-rc1`) + نسخة احتياطية قبل أي تحديث.
