# Home Server Kit v2 — هسته تکمیلی و ایمن‌تر

این بسته یک **بازسازی/تکمیل مستقل بر پایه README ارسالی** است، نه وصلهٔ خط‌به‌خط به ZIP اصلی؛ فایل‌های اسکریپت و `compose.yaml` اصلی در دسترس نبودند. پیش از نصب روی سرور اصلی، ابتدا diff را بخوانید و تنظیمات شبکه/دیسک را با محیط خود تطبیق دهید.

## هدف و حدود

برای Debian 13، i5-9400F، RAM دوازده گیگابایت و SSD حدود 240GB؛ سرویس‌های سبک خانگی با دسترسی LAN و Tailscale. GT 440 برای این سرویس‌ها نقشی ندارد. این بسته سرور را «production-ready» اعلام نمی‌کند: آزمون روی سخت‌افزار واقعی، بازیابی بکاپ، اندازه‌گیری بار و بازبینی قواعد شبکه هنوز باید انجام شوند.

### تغییرات کلیدی نسبت به طرح قبلی

- انتقال داده Docker به `/srv/docker` با systemd mount dependency و محدودسازی log؛ اسکریپت قبل از انتقال، محتوای قبلی را به `/srv/docker` rsync می‌کند و اگر هر دو مسیر داده داشته باشند متوقف می‌شود.
- جایگزینی اتمیک جدول اختصاصی nftables: فایل ابتدا با `nft -c` اعتبارسنجی می‌شود و سپس یک batch شامل حذف/ساخت جدول اعمال می‌شود؛ از `flush ruleset` استفاده نمی‌شود.
- قواعد IPv4 و IPv6 با allow-list رابط LAN و `tailscale0`؛ تنظیم شبکه اجباری و صریح است، نه حدس خودکار.
- بکاپ رمزگذاری‌شده با Restic به **دیسک جداگانه mountشده**، زمان‌بندی systemd، نگهداری و قفل اجرای هم‌زمان. سرویس‌ها برای snapshot سازگار موقتاً متوقف می‌شوند.
- محدودیت CPU/RAM روی هر کانتینر و tagهای نسخه‌دار؛ نسخه‌ها در `.env` مشخص‌اند و قبل از ارتقا باید با یادداشت انتشار رسمی بازبینی شوند.
- ساختار تنظیمات، پیش‌بررسی، گزارش خطا، تست restore و راهنمای بازیابی.

## معماری پیشنهادی

```text
Hardware + BIOS (AC restore, AHCI, wired Ethernet)
└── Debian 13 minimal
    ├── OpenSSH + nftables + Tailscale + Samba (روی host)
    ├── /srv (mount جدا: data, appdata, docker, backups staging)
    └── Docker Compose (host networking; ورودی‌ها فقط با nftables محدود می‌شوند)
        ├── Syncthing
        ├── Uptime Kuma
        └── Portainer CE (Docker socket؛ دسترسی آن معادل دسترسی root است)

Backup: Restic → دیسک خارجی/مقصد جداگانه؛ خارج از همان SSD
```

Caddy و AdGuard عمداً در Compose پایه نیستند: Caddy فقط وقتی لازم است که وب‌سایت عمومی با دامنه/TLS واقعاً نیاز باشد؛ AdGuard Home نیازمند طراحی DNS/DHCP و مدیریت پورت 53 است. روشن‌کردن آن‌ها بدون نقشهٔ شبکه می‌تواند DNS خانه را مختل یا سطح حمله را زیاد کند. Nextcloud نیز به DB، فضای پایدار، به‌روزرسانی و بکاپ سازگار نیاز دارد؛ برای 12GB RAM/SSD کوچک مرحلهٔ بعدی و opt-in است.

## پیش‌نیازهای دستی

1. بکاپ از اطلاعات SSD؛ در نصاب Debian پارتیشن‌بندی را دستی انجام دهید. اسکریپت این بسته **دیسک را پارتیشن‌بندی یا فرمت نمی‌کند**.
2. `/srv` باید mount جداگانه باشد. پیش از اجرا: `findmnt /srv`, `df -h /srv`, `lsblk -f`.
3. نصب Debian 13 حداقلی و دسترسی root/sudo. ابتدا یک نشست SSH دوم باز نگه دارید.
4. Docker Engine و Compose plugin را از راهنمای رسمی Docker برای Debian نصب کنید؛ Tailscale را از راهنمای رسمی نصب و با حساب خود join کنید. هیچ auth key در فایل/اسکریپت قرار ندهید.
5. برای بکاپ، دیسک مستقل را مثلاً روی `/mnt/backup` با UUID در `/etc/fstab` mount کنید. بکاپ در همان SSD، بکاپ محسوب نمی‌شود.

## نصب فایل‌ها

از ریشهٔ این بسته:

```bash
sudo install -d -m 0750 /opt/homeserver
sudo cp compose.yaml /opt/homeserver/compose.yaml
sudo cp .env.example /opt/homeserver/.env
sudo chmod 0600 /opt/homeserver/.env
sudo install -d -m 0750 /etc/homeserver
sudo cp config/firewall.env.example /etc/homeserver/firewall.env
sudo chmod 0600 /etc/homeserver/firewall.env
sudo cp config/backup.env.example /etc/homeserver/backup.env
sudo chmod 0600 /etc/homeserver/backup.env
```

ویرایش‌های اجباری:

- `/etc/homeserver/firewall.env`: رابط LAN و subnetهای واقعی IPv4 و IPv6 (در صورت نبود IPv6 مقدار آن را خالی بگذارید). از `ip -br address`, `ip -4 route`, `ip -6 route` کمک بگیرید.
- `/opt/homeserver/.env`: مسیرهای واقعی، UID/GID کاربر داده و tagهای مورد تأیید.
- `/etc/homeserver/backup.env`: mount مقصد و مسیر فایل رمز Restic.

مقادیر نمونه را کورکورانه استفاده نکنید. سپس:

```bash
sudo bash scripts/00-prepare.sh
sudo bash scripts/05-docker-storage.sh  # انتقال Docker root و محدودسازی لاگ؛ پیش از deploy
# ابتدا از روی ip -br address و ip route، /etc/homeserver/firewall.env را دقیق تنظیم کنید.
sudo bash scripts/10-firewall-apply.sh
sudo bash scripts/15-samba.sh
sudo bash scripts/20-deploy.sh
# فایل رمز Restic را ابتدا بسازید (پس از نصب openssl):
sudo install -d -m 0700 /root/.config/restic
sudo sh -c 'umask 077; openssl rand -base64 48 > /root/.config/restic/homeserver.pass'
sudo bash scripts/30-backup-install.sh
sudo bash scripts/40-check.sh
```

اسکریپت firewall از `nft -c` استفاده می‌کند و جایگزینی جدول خودش را در یک تراکنش انجام می‌دهد. پیش از اجرای آن از کنسول محلی یا نشست دوم SSH مطمئن شوید. فایروال قبلی host یا قوانین تنظیم‌شده توسط ادمین را بررسی کنید؛ جدول اختصاصی ما ممکن است با base chainهای دیگر برهم‌کنش داشته باشد.

## سرویس‌ها

| سرویس | پورت | دسترسی پیشنهادی |
|---|---:|---|
| SSH | TCP 22 | LAN و Tailscale |
| Samba | TCP 445 | LAN و Tailscale؛ بدون انتشار اینترنت |
| Syncthing GUI | TCP 8384 | LAN و Tailscale |
| Syncthing transfer | TCP/UDP 22000 | LAN و Tailscale |
| Syncthing discovery | UDP 21027 | فقط LAN |
| Uptime Kuma | TCP 3001 | LAN و Tailscale |
| Portainer | TCP 9443 | فقط Tailscale به‌صورت پیش‌فرض؛ برای LAN باید آگاهانه `ALLOW_PORTAINER_LAN=1` شود |

Firewall قواعد IPv6 را نیز کنترل می‌کند. اگر دستگاه‌های LAN از IPv6 استفاده می‌کنند subnet IPv6 واقعی را تنظیم کنید؛ برای سرویس‌های Tailscale IPv6، اجازه بر اساس `tailscale0` است. UDP پورت 41641 (قابل تغییر با `TAILSCALE_UDP_PORT`) فقط ترافیک رمز‌شده WireGuard خود Tailscale است و برای اتصال مستقیم همتاها باز می‌ماند؛ این به‌تنهایی Port Forwarding روتر ایجاد نمی‌کند. هیچ Port Forwarding برای پورت‌های مدیریتی/سرویس‌ها نسازید.

## امن‌سازی SSH (اختیاری، پس از تست کلید)

این بسته ورود SSH با رمز را خودکار خاموش نمی‌کند تا کاربر از سرور قفل نشود. ابتدا روی کلاینت کلید بسازید، کلید عمومی را برای کاربر عادی به `~/.ssh/authorized_keys` اضافه کنید، سپس با یک نشست دوم واقعاً ورود را آزمایش کنید. فقط بعد از آن:

```bash
sudo bash scripts/50-ssh-key-only.sh
```

اسکریپت وجود کلید عمومی، تأیید صریح شما، `sshd -t` و تنظیمات مؤثر را بررسی می‌کند. هنگام اجرا نشست فعلی را باز نگه دارید.

## بکاپ و بازیابی

`backup.env` را طوری تنظیم کنید که `BACKUP_MOUNT` خود mountpoint دیسک جدا باشد. رمز Restic را با `install -m 0600 /dev/null /root/.config/restic/homeserver.pass` بسازید و مقدار تصادفی بلند در آن قرار دهید؛ رمز را کنار مخزن بکاپ نگه ندارید. مخزن هنگام نصب timer، اگر وجود نداشته باشد ساخته می‌شود.

```bash
sudo systemctl start homeserver-backup.service
sudo journalctl -u homeserver-backup.service -n 100 --no-pager
sudo restic -r /mnt/backup/restic-homeserver snapshots
sudo restic -r /mnt/backup/restic-homeserver check
```

آزمون دوره‌ای restore روی مسیر موقت الزامی است. مراحل جزئی در `docs/RESTORE_FA.md` آمده است. دیسک بکاپ باید رمز و دسترسی فیزیکی امن داشته باشد؛ ترجیحاً یک کپی دیگر خارج از خانه/خاموش نیز نگه دارید.

## عملیات روزمره

```bash
cd /opt/homeserver
sudo docker compose ps
sudo docker compose logs --tail=100
sudo docker compose config -q
sudo docker compose pull       # فقط پس از بازبینی tag/release notes
sudo docker compose up -d
sudo nft list table inet homeserver
sudo tailscale status
```

آپدیت خودکار خاموش است. قبل از به‌روزرسانی بکاپ بگیرید؛ یک‌بار فقط یک سرویس را ارتقا و smoke-test کنید. نگه‌داشتن tag نسخه‌دار به‌تنهایی به معنی image تغییرناپذیر نیست؛ برای تثبیت کامل digest را از registry رسمی، برای معماری `linux/amd64`، بررسی و pin کنید.

## اعتبارسنجی این بسته

در محیط ساخت فقط syntax اسکریپت‌های Bash و ساختار YAML بررسی می‌شود. Docker pull، اجرای سرویس، فایروال در شبکه واقعی، کیفیت بکاپ، بازیابی، سرعت SSD/شبکه و تست قطعی برق روی دستگاه شما انجام نشده است. ابتدا روی سیستم آزمایشی یا با کنسول فیزیکی اجرا کنید.

## منابع اصلی نسخه‌ها و رفتارها

- [Docker Compose resource limits](https://docs.docker.com/compose/how-tos/resource-constraints/)
- [nftables manual](https://www.netfilter.org/projects/nftables/manpage.html) — `destroy` اگر جدول وجود نداشته باشد خطا نمی‌دهد؛ اعمال فایل با `nft -f` تراکنشی است.
- [Syncthing LinuxServer image](https://docs.linuxserver.io/images/docker-syncthing/) و [releaseهای Syncthing](https://github.com/syncthing/syncthing/releases)
- [Uptime Kuma releaseها](https://github.com/louislam/uptime-kuma/releases)
- [Portainer releaseها](https://github.com/portainer/portainer/releases)
- [Restic documentation](https://restic.readthedocs.io/)
