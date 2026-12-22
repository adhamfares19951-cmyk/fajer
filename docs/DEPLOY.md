# دليل النشر على الإنتاج — فجر الأندلس (`Ubuntu VPS` + `Docker` + `HTTPS`)

هذا الدليل يغطي نشر خادم **فجر الأندلس** (`Laravel 13` + `MySQL 8` + `Redis`) على خادم `Ubuntu 24.04 LTS` مع `HTTPS` مجاني من `Let's Encrypt` وتحديث بدون توقف.

---

## 1. المتطلبات المبدئية
- خادم VPS بـ `Ubuntu 22.04` أو `24.04` (الحد الأدنى الموصى به للإطلاق: `2 vCPU`، `4 GB RAM`، `40 GB SSD`).
- اسم نطاق (Domain) يشير سجل `A` الخاص به إلى عنوان الـ IP العام للخادم (مثلاً `api.fajr-andalus.com`).

---

## 2. تجهيز الخادم وجدار الحماية (`UFW`)

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y git curl ufw nginx certbot python3-certbot-nginx

# تفعيل جدار الحماية (SSH + HTTP + HTTPS فقط)
sudo ufw allow OpenSSH
sudo ufw allow 'Nginx Full'
sudo ufw --force enable
```

### تثبيت Docker و Docker Compose Plugin

```bash
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker "$USER"
newgrp docker
docker --version && docker compose version
```

---

## 3. سحب المشروع وتجهيز ملف البيئة (`server/.env`)

```bash
sudo mkdir -p /opt/fajer
sudo chown -R "$USER":"$USER" /opt/fajer
git clone https://github.com/adhamfares19951-cmyk/fajer.git /opt/fajer
cd /opt/fajer

cp server/.env.production.example server/.env
nano server/.env
```

تأكد من تعديل القيم التالية في `server/.env`:
- `APP_URL=https://api.fajr-andalus.com`
- `DB_PASSWORD` بكلمة مرور قوية (وضع نفس القيمة في ملف `.env` بجوار `docker-compose.yml` لـ `DB_PASSWORD` و `DB_ROOT_PASSWORD`).
- `GAME_BILLING_MODE=google_play` (ملاحظة: وضع `fake` مرفوض تلقائياً عند `APP_ENV=production`).
- `LOG_CHANNEL=daily` و `LOG_DAILY_DAYS=14`.
- روابط الامتثال تُبنى تلقائياً من `APP_URL`؛ لا تضبط `GAME_PRIVACY_POLICY_URL` و `GAME_ACCOUNT_DELETE_URL` إلا إذا كانت الصفحات على نطاق آخر.

---

## 4. تشغيل الحاويات لأول مرة (`Docker Compose`)

```bash
cd /opt/fajer
docker compose up -d --build

# توليد مفتاح التطبيق وتشغيل الترحيل والبذور والكاش
docker compose exec app php artisan key:generate --force
docker compose exec app php artisan migrate --force
docker compose exec app php artisan db:seed --force
docker compose exec app php artisan config:cache
docker compose exec app php artisan route:cache
docker compose exec app php artisan view:cache
docker compose exec app php artisan game:progression
```

تحقق من صحة الخادم محلياً:
```bash
curl -fsS http://127.0.0.1:8080/api/v1/health
```
يجب أن يرجع `200 OK` وحالة `"status": "ok"` لقاعدة البيانات و `Redis` والطوابير.

---

## 5. إعداد الدومين و `HTTPS` عبر `Nginx` + `Let's Encrypt`

أنشئ ملف موقع Nginx على الخادم المستضيف `/etc/nginx/sites-available/fajer`:

```nginx
server {
    listen 80;
    server_name api.fajr-andalus.com;

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 60s;
    }
}
```

فعّل الموقع وأصدر شهادة `HTTPS`:

```bash
sudo ln -sf /etc/nginx/sites-available/fajer /etc/nginx/sites-enabled/fajer
sudo nginx -t && sudo systemctl reload nginx

sudo certbot --nginx -d api.fajr-andalus.com --non-interactive --agree-tos -m admin@fajr-andalus.com --redirect

# التأكد من التجديد التلقائي للشهادة
sudo certbot renew --dry-run
```

تحقق من الروابط العامة:
- `https://api.fajr-andalus.com/api/v1/health`
- `https://api.fajr-andalus.com/privacy`
- `https://api.fajr-andalus.com/account/delete`

---

## 6. النسخ الاحتياطي اليومي والمراقبة

- حاوية `scheduler` تشغّل `php artisan schedule:run` كل دقيقة تلقائياً، وتشمل:
  - `game:finish-actions` كل دقيقة.
  - `game:backup-db --keep=14` يومياً الساعة `03:00` (يُحفظ مضغوطاً في `storage/app/backups/` مع حذف الأقدم من `14` نسخة تلقائياً).
- لتجربة نسخة احتياطية يدوياً في أي وقت:
  ```bash
  docker compose exec app php artisan game:backup-db --keep=14
  docker compose exec app ls -lh storage/app/backups/
  ```
- السجلات اليومية (`daily`) تُحفظ في `storage/logs/laravel-YYYY-MM-DD.log` وتُحذف الأقدم من `14` يوماً تلقائياً.

---

## 7. التحديث بدون توقف (`Zero-Downtime Rolling Update`)

عند نشر تحديث جديد على الإنتاج:

```bash
cd /opt/fajer

# 1) خذ نسخة احتياطية قبل أي ترحيل
docker compose exec app php artisan game:backup-db --keep=14

# 2) اسحب الكود الجديد وابنِ الصورة الجديدة دون إيقاف الحاويات الحالية
git pull origin main
docker compose build app worker scheduler

# 3) طبّق الترحيلات المتوافقة للخلف (expand-and-contract) ثم جدّد الحاويات تباعاً
docker compose exec app php artisan migrate --force
docker compose up -d --no-deps --force-recreate app
docker compose exec app php artisan optimize
docker compose up -d --no-deps --force-recreate worker scheduler

# 4) تأكد من صحة الخدمة بعد التحديث
curl -fsS https://api.fajr-andalus.com/api/v1/health
```
