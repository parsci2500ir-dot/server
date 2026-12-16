# Home Server — کیت عملیاتی

برای همین سخت‌افزار طراحی شده است: i5-9400F، ۱۲ گیگ رم، SSD حدود ۲۴۰ گیگ، GT 440 فقط برای تصویر.

نسخهٔ قبلی همهٔ سرویس‌ها را با `network_mode: host` بالا می‌آورد، TLS نداشت، و پورت‌های منتشرشدهٔ Docker را از فایروال جدا نمی‌کرد. این کیت آن سه نقص را برمی‌دارد.

## معماری

```
LAN / Tailscale
      |
      |  nftables input: فقط SSH، SMB، Syncthing
      |  DOCKER-USER: فقط 80/443/53/8081 از LAN و tailscale0
      v
   Caddy :443  (گواهی داخلی *.hs.lan)
      |
      +-- home.hs.lan       Homepage
      +-- portainer.hs.lan  Portainer
      +-- status.hs.lan     Uptime Kuma
      +-- vault.hs.lan      Vaultwarden
      +-- files.hs.lan      FileBrowser
      +-- logs.hs.lan       Dozzle
      +-- metrics.hs.lan    Beszel
      +-- dns.hs.lan        AdGuard
      +-- sync.hs.lan       Syncthing GUI (میزبان)

AdGuard روی 53 (DNS) و 8081 (UI داخلی)
Syncthing روی شبکهٔ میزبان: 22000 و 21027
Samba روی میزبان: 445
```

سرویس‌های وب روی شبکهٔ Docker به‌نام `homeserver_edge` هستند و پورت میزبان ندارند. فقط Caddy و AdGuard پورت منتشر می‌کنند. پورت منتشرشده از قلاب input رد نمی‌شود؛ اسکریپت فایروال زنجیرهٔ `DOCKER-USER` را می‌بندد. جدول nftables سیاست forward ندارد، چون drop روی forward ترافیک Docker را قطع می‌کند.

سقف حافظهٔ کانتینرها حدود ۲ گیگ است. مصرف واقعی خیلی کمتر است. Nextcloud، Jellyfin و Prometheus در این رم جا نمی‌شوند و عمداً نیستند.

## نصب Debian

Debian 13 (Trixie)، netinst، بدون دسکتاپ. hostname برابر `homeserver`.

| پارتیشن | اندازه | نقطه |
|---|---|---|
| EFI (فقط UEFI) | 512MiB | `/boot/efi` |
| ریشه | 64GiB | `/` |
| داده | بقیه | `/srv` |

در Software selection فقط SSH server و standard system utilities. در حالت Legacy به‌جای EFI یک پارتیشن `bios_grub` یک مگابایتی بسازید. Swap پارتیشن نسازید؛ اسکریپت فایل ۴ گیگی می‌سازد.

## اجرا

از داخل همین پوشه، با root:

```bash
bash scripts/00-install.sh
```

یا به ترتیب: `01-base.sh`، `02-docker.sh`، `03-tailscale.sh`، سپس `tailscale up --hostname=homeserver --ssh=false --accept-dns=false`، بعد `04` تا `06`، سپس `10-backup.timer.sh` و `09-export-ca.sh`.

`01-base.sh` منطقهٔ زمانی و رابط LAN را می‌پرسد و در `/etc/homeserver.conf` ذخیره می‌کند. پورت ۵۳ اگر دست systemd-resolved باشد آزاد می‌شود.

## بعد از نصب

1. DHCP روتر: DNS کلاینت‌ها را بگذارید روی IP سرور. AdGuard برای `*.hs.lan` همان IP را برمی‌گرداند.
2. گواهی ریشه را نصب کنید: `scripts/09-export-ca.sh` فایل را در `/srv/data/shared/homeserver-root.crt` می‌گذارد. بدون این ریشه مرورگر به `https://home.hs.lan` خطا می‌دهد.
3. رمزها در `/opt/homeserver/initial-secrets.txt` است (حالت ۶۰۰). بعد از عوض کردن، فایل را پاک کنید.
4. Portainer و Uptime Kuma در اولین ورود حساب می‌خواهند.
5. Vaultwarden: بعد از ساختن کاربر خودتان در `.env` مقدار `SIGNUPS_ALLOWED` را `false` کنید و `docker compose up -d` بزنید. توکن ادمین خام است؛ برای تبدیل به argon2:

```bash
docker exec -it vaultwarden /vaultwarden hash --preset owasp
```

خروجی را در `.env` بگذارید. اگر در فایل compose (نه env) می‌چسبانید، هر `$` را `$$` کنید.

6. FileBrowser اگر دستور خودکار خطا داد، رمز داخل secrets را با CLI تنظیم کنید. تا آن لحظه فرض نکنید رمز پیش‌فرض عوض شده.
7. Beszel: از UI یک سیستم اضافه کنید، KEY و TOKEN را در `/opt/homeserver/.env` بگذارید، بعد:

```bash
cd /opt/homeserver && docker compose --profile agent up -d
```

8. هیچ port-forward برای ۲۲، ۵۳، ۸۰، ۴۴۳، ۴۴۵، ۸۰۸۱، ۸۳۸۴ نسازید. از بیرون فقط Tailscale.

## عملیات

```bash
cd /opt/homeserver
docker compose ps
docker compose logs -f --tail=100 caddy
docker compose pull && docker compose up -d
bash /path/to/scripts/07-check.sh
```

بکاپ هر روز ۰۳:۳۰ با restic. مخزن پیش‌فرض `/srv/backups/restic` روی همان SSD است و بکاپ واقعی نیست. رمز مخزن: `/etc/homeserver/restic-password`. برای دیسک دوم:

```bash
RESTIC_REPOSITORY=/mnt/backup/restic /usr/local/sbin/homeserver-backup
```

به‌روزرسانی امنیتی دبیان خودکار است و در صورت نیاز ساعت ۰۴:۱۵ reboot می‌کند. کاربر را به گروه docker اضافه نکنید.

SSH با رمز روشن می‌ماند تا کلید را در یک نشست جدا آزمایش کنید. بعد `PasswordAuthentication no` را در `/etc/ssh/sshd_config.d/20-homeserver.conf` بگذارید و `sshd -t && systemctl reload ssh`.

## تصاویر

تگ کانال رسمی است، نه شمارهٔ ساختگی: `caddy:2-alpine`، `portainer/portainer-ce:lts`، `louislam/uptime-kuma:2`، `vaultwarden/server:alpine`، و `latest` فقط جایی که سازنده کانال ثابتی منتشر نمی‌کند (AdGuard، Homepage، Beszel، Dozzle، linuxserver). قبل از pull در تولید، در صورت نیاز تگ را به digest پین کنید.

## منابع

- Docker و فایروال: https://docs.docker.com/engine/network/packet-filtering-firewalls/
- Caddy: https://caddyserver.com/docs/
- Vaultwarden: https://github.com/dani-garcia/vaultwarden/wiki/Enabling-admin-page
- AdGuard Home: https://github.com/AdguardTeam/AdGuardHome
- Beszel: https://beszel.dev/guide/hub-installation
- Tailscale: https://tailscale.com/docs/install/linux
- Homepage: https://gethomepage.dev/
