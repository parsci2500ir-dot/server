# بازیابی بکاپ Restic — راهنمای فارسی

> پیش از بحران، این دستورالعمل را روی یک مسیر آزمایشی تمرین کنید. بدون فایل رمز، snapshotها قابل بازیابی نیستند.

1. Debian 13 و Docker را نصب کنید، `/srv` را به‌عنوان mount جداگانه بسازید و کیت را تا `06-deploy.sh` اجرا کنید.
2. فایل رمز `/etc/homeserver/restic-password` را از محل امن (خارج از این سرور) بیاورید؛ رمز از روی خود مخزن قابل حدس نیست.
3. متغیرهای مخزن را تعریف کنید:

```bash
export RESTIC_REPOSITORY=/srv/backups/restic   # یا مخزن sftp:/s3:/rest: واقعی خود
export RESTIC_PASSWORD_FILE=/etc/homeserver/restic-password
```

4. snapshotها را ببینید و یکی را انتخاب کنید:

```bash
restic snapshots --tag homeserver
restic check
```

5. ابتدا به مسیر موقت restore کنید و محتوا را بررسی کنید:

```bash
mkdir -p /mnt/restore-test
restic restore latest --target /mnt/restore-test
```

6. پس از تأیید، محتوا را به مسیرهای اصلی برگردانید: `/srv/appdata/*`، `/opt/homeserver` (شامل `.env` و `compose.yaml`)، `/etc/homeserver`، `/etc/homeserver.conf`، و تنظیمات Samba و sshd. مالکیت فایل‌های appdata باید با `PUID`/`PGID` در `/opt/homeserver/.env` هم‌خوانی داشته باشد.
7. گواهی CA داخلی Caddy از snapshot با تگ `caddy-ca` (به‌طور پیش‌فرض زیر `/srv/backups/caddy-ca` آرشیو می‌شود) به volume `caddy_data` برگردانده می‌شود. اگر برنگشت، مشکل نیست: با `docker compose up -d caddy` گواهی‌های جدید صادر می‌شوند و کلاینت‌ها فقط باید ریشهٔ جدید (`scripts/09-export-ca.sh`) را نصب کنند.
8. `docker compose up -d --wait` را اجرا کنید و سلامت سرویس‌ها را با `scripts/07-check.sh --ready` بگیرید.
9. یک فایل واقعی (مثلاً یک attachment از Vaultwarden یا پایگاه‌دادهٔ Uptime Kuma) را از restore باز کنید و کارکرد را از یک کلاینت LAN امتحان کنید.

Restore مستقیم روی مسیر اصلی بدون بررسی snapshot ممکن است دادهٔ جدیدتر را overwrite کند؛ عجله نکنید. توجه: مجموعهٔ بکاپ شامل `/srv/appdata`، `/srv/data` (از جمله اشتراک Samba و داده‌های Syncthing)، تنظیمات `/opt/homeserver` و `/etc` و CA است. هنگام بازیابی، داده‌های `/srv/data` را نیز از snapshot بررسی و بازیابی کنید. اگر مقصد Restic روی همان دیسک سرور باشد، این نسخه فقط امکان بازیابی از خرابی منطقی را می‌دهد؛ برای حفاظت در برابر خرابی دیسک یا سرقت، مقصد بکاپ باید روی دیسک/میزبان/فضای ذخیره‌سازی جداگانه باشد.
