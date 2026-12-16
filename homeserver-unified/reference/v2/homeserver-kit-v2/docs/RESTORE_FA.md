# بازیابی بکاپ Restic — راهنمای فارسی

> پیش از بحران، این دستورالعمل را روی یک مسیر آزمایشی تمرین کنید. رمز Restic بدون آن، داده‌ها قابل بازیابی نیستند.

1. Debian/Docker را نصب کنید، `/srv` را mount کنید و دیسک بکاپ را به همان mountpoint وصل کنید.
2. رمز فایل `/root/.config/restic/homeserver.pass` را از محل امن بازیابی کنید؛ رمز را از روی خود مخزن حدس نزنید.
3. `RESTIC_REPOSITORY` و `RESTIC_PASSWORD_FILE` را در محیط root تعریف کنید یا از `/etc/homeserver/backup.env` استفاده کنید.
4. snapshotها را ببینید و یکی را انتخاب کنید:

```bash
restic snapshots
restic check
```

5. ابتدا به مسیر موقت restore کنید و محتوا را بررسی کنید:

```bash
mkdir -p /mnt/restore-test
restic restore latest --target /mnt/restore-test
```

6. پس از تأیید، تنظیمات `/opt/homeserver/.env`, `/etc/homeserver/`, Samba و داده‌ها را به مسیرهای اصلی برگردانید. مالکیت UID/GID را با `.env` هماهنگ کنید.
7. اگر داده‌های برنامه از نسخه جدیدتر آمده‌اند، image نسخه‌های سازگار را انتخاب کنید؛ سپس `docker compose up -d` و لاگ‌ها/سلامت هر سرویس را بررسی کنید.
8. یک فایل تست از backup باز کنید و از یک کلاینت، Syncthing/Samba را عملاً امتحان کنید.

Restore مستقیم روی مسیر اصلی بدون بررسی snapshot یا stop سرویس‌ها ممکن است داده جدید را overwrite کند؛ عجله نکنید.
