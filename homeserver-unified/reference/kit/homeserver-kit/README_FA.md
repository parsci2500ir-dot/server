# بسته راه‌اندازی Home Server

این بسته برای سیستم زیر طراحی شده است:

- Intel Core i5-9400F (۶ هسته)
- RAM: 12GB (8GB + 4GB)
- SSD: 240GB
- GPU: NVIDIA GeForce GT 440 2GB (صرفاً برای خروجی تصویر؛ شتاب‌دهی/ترنسکدینگ در نظر گرفته نشده)
- کاربرد: سرور همه‌کاره، دسترسی LAN و دسترسی امن از بیرون خانه

## معماری نهایی

- سیستم‌عامل: Debian 13 (Trixie)، نصب حداقلی و بدون Desktop
- ذخیره‌سازی: EFI + `/` + `/srv`؛ فایل swap چهار گیگابایتی
- کانتینرها: Docker Engine + Compose
- سرویس‌ها: Syncthing، Uptime Kuma، Portainer CE
- سرویس فایل: Samba روی خود Debian
- دسترسی بیرونی: Tailscale روی خود Debian (بدون Port Forwarding روتر)
- فایروال: یک سرویس nftables مستقل روی میزبان؛ فقط جدول اختصاصی خودش را مدیریت می‌کند و ruleset کلی Docker/Tailscale را flush نمی‌کند

همه سرویس‌های کانتینری در `network_mode: host` اجرا می‌شوند. در این حالت Docker برای این کانتینرها پورت publish نمی‌کند و فایروال میزبان ترافیک ورودی را کنترل می‌کند. هیچ پورت مدیریتی نباید روی اینترنت عمومی باز شود.

## ۰. قبل از نصب

1. از اطلاعات SSD نسخه پشتیبان بگیر. نصب پیشنهادی تمام SSD انتخاب‌شده را پاک می‌کند.
2. کابل Ethernet را وصل کن؛ برای سرور ۲۴/۷ وای‌فای پیشنهاد نمی‌شود.
3. در BIOS حالت SATA را روی AHCI بگذار و در صورت وجود گزینه، پس از برگشت برق، روشن‌شدن خودکار سیستم را فعال کن.
4. اگر کارت GT 440 در حالت UEFI تصویر نمی‌دهد، نصب را با Legacy/CSM انجام بده. حالت بوتی که با آن نصب می‌کنی را بعداً تغییر نده.
5. در صورت تمایل VT-x را فعال کن، اما این طرح به ماشین مجازی نیاز ندارد.

## ۱. نصب Debian

از ایمیج رسمی **Debian 13.8 netinst amd64** یا هر point release جدیدتر از شاخه stable استفاده کن. در تاریخ تهیه این بسته، Debian 13.8 آخرین به‌روزرسانی نقطه‌ای stable است.

در نصب‌کننده:

- زبان و منطقه زمانی: مطابق محل زندگی؛ پس از نصب، اسکریپت منطقه زمانی را روی `Europe/Berlin` می‌گذارد.
- hostname: `homeserver`
- یک کاربر مدیریتی بساز و برای آن رمز قوی تعیین کن.
- روش پارتیشن‌بندی: `Manual`
- دیسک درست را با توجه به ظرفیت و مدل انتخاب کن؛ انتخاب اشتباه تمام اطلاعات آن دیسک را پاک می‌کند.

### پارتیشن‌بندی پیشنهادی SSD 240GB

ظرفیت نمایش‌داده‌شده در ابزارها ممکن است حدود 223GiB باشد؛ اندازه‌ها را با واحد GiB در نظر بگیر.

| پارتیشن | اندازه | نوع فایل‌سیستم | Mount point / نوع |
|---|---:|---|---|
| EFI System Partition (فقط UEFI) | 512MiB | FAT32 | `/boot/efi`، نوع ESP |
| ریشه | 64GiB | ext4 | `/` |
| داده و Docker | باقی‌مانده، حدود 158GiB | ext4 | `/srv` |
| Swap | جداگانه نساز | — | پس از نصب فایل swap چهار گیگابایتی ساخته می‌شود |

اگر نصب را در حالت Legacy/CSM انجام می‌دهی، پارتیشن EFI نساز؛ جدول GPT به یک پارتیشن کوچک `bios_grub` حدود 1MiB نیاز دارد. فضای باقی‌مانده را مانند بالا برای `/` و `/srv` تقسیم کن.

پارتیشن `/srv` را جدا می‌کنیم تا داده‌ها، AppData و لایه‌های Docker از سیستم‌عامل جدا باشند. فایل‌های Docker در `/srv/docker` قرار می‌گیرند و سرویس Docker وابستگی mount به `/srv` خواهد داشت.

### انتخاب نرم‌افزار در نصاب

در صفحه Software selection:

- انتخاب کن: `SSH server` و `standard system utilities`
- انتخاب نکن: Desktop Environment، GNOME، Web server، Print server و سایر نقش‌هایی که نیاز نداری.

نصب را کامل و سیستم را reboot کن. سپس به حساب root وارد شو یا با `su -` به root برو. اسکریپت‌ها را از یک USB یا مسیر کپی‌شده اجرا کن.

## ۲. اجرای اسکریپت‌ها

ابتدا فایل ZIP را باز کن و وارد پوشه `homeserver-kit` شو. تمام اسکریپت‌های زیر را با دسترسی root اجرا کن. ترتیب مهم است:

```bash
bash scripts/01-base.sh
bash scripts/02-docker.sh
bash scripts/03-tailscale.sh
```

پس از اسکریپت Tailscale، آن را به tailnet خود متصل کن:

```bash
tailscale up --hostname=homeserver
```

نشانی ورود را در مرورگر باز و با حساب خود احراز هویت کن. سپس وضعیت را ببین:

```bash
tailscale status
tailscale ip -4
```

حالا فایروال را بساز:

```bash
bash scripts/04-firewall.sh
```

اسکریپت رابط شبکه و subnet را از تو می‌پرسد. برای دیدن مقدار درست، این دستورها را اجرا کن:

```bash
ip -4 route show default
ip -4 route
ip -4 -br address
```

مثال: اگر route متصل `192.168.1.0/24` و رابط `enp3s0` بود، همان‌ها را وارد کن. از مثال استفاده نکن مگر اینکه با شبکه واقعی تو مطابقت داشته باشد. به‌صورت پیش‌فرض اسکریپت دسترسی TCP به پورت‌های SSH (22)، SMB (445)، Uptime Kuma (3001)، Syncthing GUI (8384)، Portainer HTTPS (9443) و Syncthing transport (22000) را فقط از LAN و Tailscale مجاز می‌کند. این اسکریپت فقط جدول `inet homeserver` را مدیریت می‌کند و از `flush ruleset` استفاده نمی‌کند تا قواعد Docker و Tailscale پاک نشوند.

سپس:

```bash
bash scripts/05-samba.sh
bash scripts/06-deploy.sh
bash scripts/07-check.sh
```

## ۳. آدرس سرویس‌ها

ابتدا IP محلی سرور را با `hostname -I` و IP شبکه خصوصی Tailscale را با `tailscale ip -4` بگیر.

| سرویس | LAN | از بیرون خانه با Tailscale |
|---|---|---|
| Portainer | `https://LAN-IP:9443` | `https://TAILSCALE-IP:9443` |
| Uptime Kuma | `http://LAN-IP:3001` | `http://TAILSCALE-IP:3001` |
| Syncthing UI | `http://LAN-IP:8384` | `http://TAILSCALE-IP:8384` |
| Samba | `\\LAN-IP\shared` | `\\TAILSCALE-IP\shared` |
| SSH | `ssh admin@LAN-IP` | `ssh admin@TAILSCALE-IP` |

در اولین ورود به Portainer رمز مدیر قوی بساز. در Syncthing از بخش Actions → Settings برای Web GUI نام کاربری و رمز تعیین کن. برای Uptime Kuma نیز حساب مدیر ایجاد کن.

**هیچ Port Forwarding برای 22، 445، 3001، 8384 یا 9443 در روتر ایجاد نکن.** Tailscale معمولاً بدون بازکردن پورت ورودی روی روتر از NAT traversal و در صورت نیاز relay استفاده می‌کند.

## ۴. تنظیمات روتر و ویندوز

- در روتر برای MAC سرور یک DHCP reservation ثبت کن؛ IP را هم‌زمان در لینوکس و روتر به‌صورت متناقض ثابت نکن.
- از ویندوز در File Explorer این مسیر را وارد کن: `\\LAN-IP\shared`
- نام کاربری Samba همان کاربر لینوکسی است که اسکریپت 05 برایش رمز Samba ایجاد می‌کند.
- برای دسترسی بیرونی، Tailscale را روی لپ‌تاپ/موبایل هم نصب کن و با همان tailnet وارد شو. سپس از IP صدتایی نمایش‌داده‌شده در `tailscale ip -4` استفاده کن.

### فعال‌سازی SSH key و خاموش‌کردن رمز SSH

ابتدا روی کلاینت (مثلاً ویندوز با OpenSSH) کلید بساز و کلید عمومی را به `~/.ssh/authorized_keys` کاربر مدیریتی روی سرور اضافه کن. پس از اینکه ورود با کلید را در یک نشست جداگانه با موفقیت آزمایش کردی، روی سرور:

```bash
sudo tee /etc/ssh/sshd_config.d/20-homeserver.conf >/dev/null <<'EOF'
PermitRootLogin no
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
X11Forwarding no
AllowTcpForwarding yes
MaxAuthTries 4
LoginGraceTime 30
EOF
sudo sshd -t && sudo systemctl reload ssh
```

قبل از بستن نشست فعلی، در ترمینال دیگری ورود با کلید را دوباره آزمایش کن تا از قفل‌شدن بیرون سیستم جلوگیری شود.

## ۵. مدیریت و به‌روزرسانی

```bash
# وضعیت کانتینرها
cd /opt/homeserver && docker compose ps

# لاگ یک سرویس
cd /opt/homeserver && docker compose logs --tail=100 syncthing

# به‌روزرسانی کنترل‌شده؛ قبل از آن از داده‌ها بکاپ بگیر
cd /opt/homeserver && docker compose pull && docker compose up -d

# وضعیت دیسک و RAM
df -h
free -h
lsblk -f

# وضعیت شبکه و فایروال
nft list ruleset
tailscale status
```

به Docker group کاربر اضافه نکن مگر اینکه آگاهانه پذیرفته باشی عضویت در آن عملاً دسترسی root می‌دهد. دستورات مدیریتی Docker را با `sudo` یا از root اجرا کن.

## ۶. بکاپ و ارتقا

SSD 240GB برای سیستم‌عامل، چند سرویس و آزمایش مناسب است؛ برای آرشیو و بکاپ کافی نیست. یک HDD/SSD جداگانه برای `/srv/data` و یک مقصد بکاپ مستقل تهیه کن. نگهداری نسخه روی همان SSD به‌تنهایی بکاپ نیست.

قبل از ارتقای RAM، ترکیب فعلی 8GB+4GB را با Memtest86+ بررسی کن. ارتقای منطقی بعدی 16GB (ترجیحاً 2×8GB سازگار) است. پس از آن هارد داده/بکاپ و در نهایت SSD بزرگ‌تر. GPU برای سرویس‌های این طرح عامل اصلی نیست؛ GT 440 تنها برای خروجی تصویر باقی می‌ماند.

## ۷. محدودیت‌های آگاهانه طرح

- این سیستم، به دلیل 12GB RAM و SSD کوچک، برای Docker و چند سرویس سبک تا متوسط طراحی شده؛ نه Kubernetes، چند VM بزرگ، تحلیل لاگ سنگین یا AI محلی.
- سرویس‌ها فعلاً روی شبکه خصوصی‌اند؛ انتشار وب‌سایت عمومی با دامنه و HTTPS مرحله‌ای جداگانه و با تنظیم امنیتی مستقل است.
- Tailscale سرویس شخص ثالث برای کنترل/هماهنگی اتصال است؛ ارتباط داده‌ای بین دستگاه‌ها رمزنگاری‌شده است. برای مدیریت سیاست دسترسی، دستگاه‌های مورد اعتماد را در tailnet نگه دار.
- Portainer به Docker socket دسترسی دارد؛ هر مدیر Portainer عملاً توانایی کنترل سطح بالای میزبان را دارد. حساب قوی و دسترسی محدود ضروری است.

## منابع رسمی

- Debian stable و خبر انتشار 13.8: https://www.debian.org/releases/stable/ و https://www.debian.org/News/2026/20261121.en.html
- راهنمای پارتیشن‌بندی Debian: https://www.debian.org/releases/trixie/amd64/ch06s03.en.html
- Docker Engine روی Debian: https://docs.docker.com/engine/install/debian/
- رفتار Docker و فایروال: https://docs.docker.com/engine/network/packet-filtering-firewalls/
- Tailscale Linux install: https://tailscale.com/docs/install/linux
- Tailscale firewall ports: https://tailscale.com/docs/reference/faq/firewall-ports
- Syncthing LinuxServer image: https://docs.linuxserver.io/images/docker-syncthing/
- Portainer CE: https://docs.portainer.io/start/install-ce/server/docker/linux
- Uptime Kuma: https://github.com/louislam/uptime-kuma
