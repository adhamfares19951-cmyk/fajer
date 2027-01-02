#!/bin/sh
# Start-up for the phone trial on Railway (see Dockerfile.railway).
set -eu

DATA_DIR="${DATA_DIR:-/data}"

# Without a volume every deploy would silently wipe the players, so refuse to start.
if [ -n "${RAILWAY_ENVIRONMENT:-}" ] && [ -z "${RAILWAY_VOLUME_MOUNT_PATH:-}" ]; then
    echo "No volume: add one to this service with the mount path /data, then deploy again." >&2
    exit 1
fi
DATA_DIR="${RAILWAY_VOLUME_MOUNT_PATH:-$DATA_DIR}"
mkdir -p "$DATA_DIR"

if [ -z "${APP_KEY:-}" ]; then
    if [ ! -s "$DATA_DIR/app.key" ]; then
        (umask 077 && php -r 'echo "base64:".base64_encode(random_bytes(32));' > "$DATA_DIR/app.key")
    fi
    APP_KEY="$(cat "$DATA_DIR/app.key")"
    export APP_KEY
fi

if [ -n "${RAILWAY_PUBLIC_DOMAIN:-}" ]; then
    export APP_URL="https://$RAILWAY_PUBLIC_DOMAIN"
fi

export DB_DATABASE="$DATA_DIR/fajr.sqlite"
[ -e "$DB_DATABASE" ] || : > "$DB_DATABASE"

# The Railway console opens its own shell, so commands typed there read these from .env.
if [ ! -e .env ]; then
    (umask 077 && printf 'APP_KEY=%s\nDB_DATABASE=%s\n' "$APP_KEY" "$DB_DATABASE" > .env)
fi

php artisan migrate --force
php artisan db:seed --class=KingdomSeeder --force

# Finished timers, big camps and clean-up. Output stays in the service log.
php artisan schedule:work &

exec php artisan serve --no-reload --host=0.0.0.0 --port="${PORT:-8080}"
