# بسته راه‌اندازی Home Server (نسخه تقویت‌شده)

این بسته برای سخت‌افزار زیر طراحی و آزمایش شده است:

- CPU: Intel Core i5-9400F (۶ هسته)
- RAM: ۱۲ گیگابایت (۸+۴)
- SSD: ۲۴۰ گیگابایت
- GPU: NVIDIA GeForce GT 440 ۲ گیگ (فقط خروجی تصویر؛ شتاب‌دهی ترنسکد در نظر گرفته نشده)
- کاربرد: سرور همه‌کاره سبک خانگی، دسترسی LAN + دسترسی امن از بیرون بدون Port Forwarding

## معماری نهایی (هسته + مکمل)

```
┌─────────────────────────────────────────────────────────────┐
│  Debian 13 (Trixie)  –  نصب حداقلی، بدون Desktop            │
│  EFI + / (≈64GiB) + /srv (باقی‌مانده) + swapfile 4GiB       │
├─────────────────────────────────────────────────────────────┤
│  Host services                                              │
│  • nftables (جدول اختصاصی inet homeserver)                  │
│  • Samba (SMB2+، فقط 445)                                   │
│  • Tailscale (بدون بازکردن پورت روتر)                       │
│  • fail2ban (SSH) · unattended-upgrades · chrony · AppArmor │
├─────────────────────────────────────────────────────────────┤
│  Docker (data-root=/srv/docker)  –  network_mode: host      │
│  ┌──────────────┬──────────────┬──────────────────────────┐ │
│  │ Portainer    │ Uptime Kuma  │ Syncthing                │ │
│  │ :9443        │ :3001        │ :8384 / :22000           │ │
│  ├──────────────┼──────────────┼──────────────────────────┤ │
│  │ AdGuard Home │ Vaultwarden  │ FileBrowser              │ │
│  │ :53/:80/:443 │ :8000        │ :8080                    │ │
│  └──────────────┴──────────────┴──────────────────────────┘ │
│  محدودیت حافظه و CPU برای هر کانتینر اعمال شده است.          │
└─────────────────────────────────────────────────────────────┘
```

**اصول طراحی**
- هیچ پورت مدیریتی روی اینترنت عمومی باز نمی‌شود.
- فایروال فقط جدول خودش را مدیریت می‌کند و ruleset کلی Docker/Tailscale را flush نمی‌کند.
- داده‌ها و لایه‌های Docker روی `/srv` جدا از سیستم‌عامل قرار می‌گیرند.
- تصاویر Docker با تگ مشخص (نه latest) پین شده‌اند تا به‌روزرسانی کنترل‌شده باشد.
- سرویس‌های اضافی (AdGuard، Vaultwarden، FileBrowser) سبک و مکمل هسته هستند و با ۱۲ گیگ رم سازگارند.

## ۰. قبل از نصب

1. از اطلاعات SSD نسخه پشتیبان بگیر. نصب پیشنهادی تمام SSD انتخاب‌شده را پاک می‌کند.
2. کابل Ethernet را وصل کن؛ برای سرور ۲۴/۷ وای‌فای پیشنهاد نمی‌شود.
3. در BIOS حالت SATA را روی AHCI بگذار و در صورت وجود، روشن‌شدن خودکار پس از برگشت برق را فعال کن.
4. اگر GT 440 در حالت UEFI تصویر نمی‌دهد، نصب را با Legacy/CSM انجام بده و بعداً حالت بوت را تغییر نده.
5. VT-x اختیاری است؛ این طرح به ماشین مجازی نیاز ندارد.

## ۱. نصب Debian

از ایمیج رسمی **Debian 13 (Trixie) netinst amd64** استفاده کن.

- hostname: `homeserver`
- یک کاربر مدیریتی با رمز قوی بساز.
- پارتیشن‌بندی: Manual

### پارتیشن‌بندی پیشنهادی SSD ≈240GB

| پارتیشن | اندازه | نوع | Mount |
|---------|--------|-----|-------|
| EFI (فقط UEFI) | 512MiB | FAT32 | `/boot/efi` |
| ریشه | 64GiB | ext4 | `/` |
| داده + Docker | باقی‌مانده (~158GiB) | ext4 | `/srv` |
| Swap | نساز | — | بعداً فایل ۴ گیگابایتی ساخته می‌شود |

در حالت Legacy/CSM به‌جای EFI یک پارتیشن کوچک `bios_grub` (~1MiB) بساز.

در Software selection فقط `SSH server` و `standard system utilities` را انتخاب کن.

## ۲. اجرای اسکریپت‌ها

فایل ZIP را باز کن و وارد پوشه `homeserver-kit` شو. همه اسکریپت‌ها با دسترسی root اجرا می‌شوند.

**روش پیشنهادی (یک‌جا):**
```bash
bash scripts/00-install.sh
```

**یا مرحله‌به‌مرحله:**
```bash
bash scripts/01-base.sh
bash scripts/02-docker.sh
bash scripts/03-tailscale.sh
# سپس:
tailscale up --hostname=homeserver --accept-dns=false
# احراز هویت در مرورگر، سپس:
bash scripts/04-firewall.sh
bash scripts/05-samba.sh
bash scripts/06-deploy.sh
bash scripts/07-check.sh
```

برای بکاپ محلی دوره‌ای:
```bash
bash scripts/08-backup.sh
```

## ۳. آدرس سرویس‌ها

ابتدا IP محلی (`hostname -I`) و IP Tailscale (`tailscale ip -4`) را بگیر.

| سرویس | پورت | LAN / Tailscale |
|-------|------|-----------------|
| Portainer | 9443 | `https://IP:9443` |
| Uptime Kuma | 3001 | `http://IP:3001` |
| Syncthing UI | 8384 | `http://IP:8384` |
| AdGuard Home | 3000 → 80 | `http://IP:3000` (اولین ورود) |
| Vaultwarden | 8000 | `http://IP:8000` |
| FileBrowser | 8080 | `http://IP:8080` |
| Samba | 445 | `\\\\IP\\shared` |
| SSH | 22 | `ssh admin@IP` |
| DNS (AdGuard) | 53 | فقط از LAN/Tailscale |

**هیچ Port Forwarding برای این پورت‌ها در روتر ایجاد نکن.**

### کارهای فوری پس از استقرار
1. Portainer → رمز مدیر قوی بساز.
2. Uptime Kuma → حساب مدیر بساز.
3. Syncthing → Actions → Settings → GUI username/password.
4. AdGuard Home → ویزارد اولیه را کامل کن و در صورت تمایل DNS روتر/کلاینت‌ها را به IP سرور اشاره بده.
5. FileBrowser → بلافاصله رمز پیش‌فرض `admin` را عوض کن.
6. Vaultwarden → با توکن ادمین (نمایش‌داده‌شده در خروجی 06-deploy و ذخیره‌شده در `/opt/homeserver/.env`) وارد شو و ثبت‌نام را فقط برای دعوت‌ها باز بگذار.
7. SSH key اضافه کن و پس از آزمایش موفق، PasswordAuthentication را خاموش کن (نمونه در بخش ۴).

## ۴. تنظیمات روتر، ویندوز و SSH key

- برای MAC سرور در روتر DHCP reservation ثبت کن.
- از ویندوز: `\\\\LAN-IP\\shared` (کاربر Samba همان کاربر لینوکسی است).
- Tailscale را روی لپ‌تاپ/موبایل هم نصب و به همان tailnet وصل کن.

### خاموش‌کردن ورود با رمز SSH (پس از تأیید کلید)

محتوای پیشنهادی برای `/etc/ssh/sshd_config.d/20-homeserver.conf`:

```
PermitRootLogin no
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
X11Forwarding no
AllowTcpForwarding yes
MaxAuthTries 4
LoginGraceTime 30
ClientAliveInterval 300
ClientAliveCountMax 2
```

سپس:
```bash
sudo sshd -t && sudo systemctl reload ssh
```
قبل از بستن نشست فعلی، در ترمینال دیگری ورود با کلید را آزمایش کن.

## ۵. مدیریت و به‌روزرسانی

```bash
cd /opt/homeserver
docker compose ps
docker compose logs --tail=100 SERVICE_NAME
# به‌روزرسانی کنترل‌شده (ابتدا بکاپ بگیر)
docker compose pull && docker compose up -d

df -h
free -h
nft list table inet homeserver
tailscale status
bash scripts/07-check.sh
bash scripts/08-backup.sh
```

کاربر را به گروه docker اضافه نکن مگر آگاهانه بپذیری که عملاً دسترسی root می‌دهد.

## ۶. بکاپ و ارتقا سخت‌افزاری

- `/srv/backups` فقط بکاپ محلی است؛ یک دیسک جداگانه یا مقصد بیرونی برای آرشیو واقعی تهیه کن.
- اسکریپت `08-backup.sh` appdata + تنظیمات مهم را آرشیو می‌کند و نسخه‌های قدیمی را نگه می‌دارد.
- ارتقای منطقی بعدی: ۱۶ گیگ رم (ترجیحاً ۲×۸ گیگ سازگار) → هارد داده/بکاپ → SSD بزرگ‌تر.
- GPU در این طرح نقش اصلی ندارد.

## ۷. محدودیت‌های آگاهانه

- ۱۲ گیگ رم و SSD کوچک برای چند سرویس سبک تا متوسط مناسب است؛ نه Kubernetes، چند VM بزرگ، یا AI محلی سنگین.
- انتشار وب‌سایت عمومی با دامنه و HTTPS مرحله‌ای جدا و با لایه امنیتی مستقل است.
- Portainer به Docker socket دسترسی دارد؛ حساب قوی و دسترسی محدود ضروری است.
- AdGuard Home به‌عنوان DNS LAN/Tailscale طراحی شده؛ اگر `--accept-dns=false` در Tailscale استفاده کنی، تداخل DNS کمتر می‌شود.

## منابع رسمی و قوی

- Debian stable / Trixie: https://www.debian.org/releases/stable/
- راهنمای پارتیشن‌بندی: https://www.debian.org/releases/trixie/amd64/ch06s03.en.html
- Docker Engine on Debian: https://docs.docker.com/engine/install/debian/
- Docker + firewall behavior: https://docs.docker.com/engine/network/packet-filtering-firewalls/
- Tailscale Linux: https://tailscale.com/docs/install/linux
- Tailscale firewall ports: https://tailscale.com/docs/reference/faq/firewall-ports
- Syncthing (linuxserver): https://docs.linuxserver.io/images/docker-syncthing/
- Portainer CE: https://docs.portainer.io/start/install-ce/server/docker/linux
- Uptime Kuma: https://github.com/louislam/uptime-kuma
- AdGuard Home: https://github.com/AdguardTeam/AdGuardHome
- Vaultwarden: https://github.com/dani-garcia/vaultwarden
- FileBrowser: https://filebrowser.org/
- nftables wiki: https://wiki.nftables.org/
- fail2ban: https://github.com/fail2ban/fail2ban

---
نسخه بسته: تقویت‌شده (هسته پایدار + سرویس‌های مکمل سبک + محدودیت منابع + hardening گسترده‌تر + بکاپ محلی)
