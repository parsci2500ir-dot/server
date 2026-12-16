# مانیفست یکپارچه‌سازی — سرنوشت تک‌تک فایل‌های هر چهار نسل

محتوای کامل هر چهار بستهٔ ارسالی، دست‌نخورده، در `reference/` همین کیت نگهداری می‌شود (`reference/kit`، `reference/strengthened`، `reference/v2`، `reference/pro`). جداول زیر برای هر فایل می‌گویند در کیت یکپارچه با آن چه شد.

**قواعد نگهداری (بست توسط `smoke.sh --self`):** هر چهار نسل باید کامل در `reference/` بمانند. بستهٔ expanded به‌اشتباه `reference/v2`، `compose`/`config`/`README` نسل pro، `docs` نسل strengthened و دو اسکریپت pro را حذف کرده بود؛ همه عیناً از بستهٔ ممیزی‌شده (`homeserver-unified.zip`، SHA-256 منطبق با گزارش ممیزی) برگردانده شدند و smoke حالا نبودِ هر نسل را FAIL می‌گیرد.

**باگ بزرگ کشف‌شده در بازبینی:** در نسل pro، اسکریپت `08-backup.sh` با `source "$(dirname "$0")/lib.sh"` شروع می‌شود ولی `10-backup.timer.sh` آن را به‌عنوان `/usr/local/sbin/homeserver-backup` نصب می‌کرد؛ یعنی نسخهٔ نصب‌شده در همان خط سوم می‌مرد و **تایمر بکاپ شبانه هر شب، هر شب شکست می‌خورد و هرگز بکاپی گرفته نمی‌شد**. نسخهٔ v2 الگوی درستش را داشت (نصب lib.sh در `/usr/local/lib/homeserver` + fallback) و همین الگو به کیت یکپارچه منتقل شد (هم در `08-backup.sh` و هم در `10-backup.timer.sh`).

## نسل ۱ — kit (۱۴ فایل)

| فایل | سرنوشت در کیت یکپارچه |
|---|---|
| README_FA.md | محتوایش (جدول پارتیشن، نصب Debian، جریان اجرا) در README.md نهایی ادغام شد |
| compose.yaml (همهٔ سرویس‌ها host network) | منسوخ؛ جایگزین با compose/compose.yaml (پل edge + Caddy + فقط دو پورت منتشرشده) |
| config/daemon.json | منسوخ؛ نسخهٔ تکامل‌یافته در config/daemon.json (live-restore، userland-proxy، ulimit) |
| config/journald.conf | منسوخ؛ نسخهٔ سقف‌دار (SystemMaxUse=300M) در config/journald.conf |
| config/smb.conf | منسوخ؛ نسخهٔ pro (SMB3_02، veto files) در config/smb.conf |
| config/sshd-hardening.conf | منسوخ؛ نسخهٔ تقویت‌شده (ClientAlive) در config/sshd-hardening.conf |
| config/sysctl-hardening.conf | منسوخ؛ نسخهٔ تقویت‌شده (ptrace، protected_*, rp_filter) در config/sysctl-hardening.conf |
| scripts/01-base.sh تا 07-check.sh (۷ فایل) | منسوخ؛ هرکدام در خط تکاملی strengthened→pro→کیت نهایی ادامه یافت و نسخهٔ نهایی با اصلاحات مقیاس در scripts/ نهایی است |

## نسل ۲ — kit-strengthened (۱۸ فایل)

| فایل | سرنوشت |
|---|---|
| README_FA.md | بخش‌های پیش‌نیاز دستی (BIOS/AHCI/AC restore) و محدودیت‌ها در README.md نهایی ادغام شد |
| compose.yaml (پین نسخه + healthcheck + سقف منابع) | الگوی سقف منابع حفظ شد؛ پین نسخه به دکمه‌های `IMAGE_*` تبدیل شد؛ healthcheck منتقل نشد (در این محیط قابل راستی‌آزمایی نبود — مستند در گزارش) |
| config/20auto-upgrades و 50unattended-upgrades | عیناً حفظ شد در config/ |
| config/daemon.json، journald.conf، smb.conf، sshd-hardening.conf، sysctl-hardening.conf | عیناً از خط pro در config/ حفظ شد |
| scripts/00-install.sh | عیناً حفظ شد (scripts/00-install.sh) |
| scripts/01 تا 07 | منسوخ؛ نسخه‌های نهایی در scripts/ |
| scripts/08-backup.sh (tar با KEEP=7) | منسوخ؛ الگوی «نگهداشت کران‌دار» در بکاپ restic نهایی (keep-daily/weekly + prune هفتگی) زنده است |

## نسل ۳ — kit-v2 (۲۲ فایل)

| فایل | سرنوشت |
|---|---|
| .env.example | در compose/.env.example نهایی ادغام و گسترش شد (دکمه‌های IMAGE_*) |
| .gitignore | عیناً حفظ شد در ریشهٔ کیت (+ initial-secrets.txt) |
| README_FA.md | پیش‌نیازهای دستی و جدول سرویس‌ها در README.md نهایی ادغام شد |
| compose.yaml (۳ سرویس host-network) | منسوخ؛ انضباطش (پین تصویر، stop_grace_period) در compose نادی (۱۱ سرویس) ادغام شد |
| config/backup.env.example | منسوخ؛ store واحد پیکربندی `/etc/homeserver.conf` + مستندات در config/homeserver.conf.example |
| config/daemon.json.example | منسوخ؛ همان مقادیر عیناً در config/daemon.json نهایی |
| config/firewall.env.example | منسوخ؛ LAN_IF/LAN_NET از /etc/homeserver.conf (نصب تعاملی 01-base) می‌آید؛ ALLOW_PORTAINER_LAN موضوعیت نداشت (Portainer پشت Caddy است) |
| config/smb.conf | منسوخ؛ نسخهٔ pro مبناست؛ قابلیت‌های اضافی v2 (smb encrypt، acl_xattr) عمداً منتقل نشد و در اینجا ثبت می‌شود |
| docs/RESTORE_FA.md | سازگارشده با مسیرهای کیت نهایی در docs/RESTORE_FA.md |
| scripts/00-prepare.sh | اعتبارسنجی PUID/PGID آن در 06-deploy.sh نهایی موجود است |
| scripts/05-docker-storage.sh | **منتقل شد** به scripts/12-docker-storage.sh (منطق rollback عیناً، پیام‌ها انگلیسی) |
| scripts/10-firewall-apply.sh | الگوی تراکنش واحد (destroy + جدول در یک فایل) در 04-firewall.sh نهایی + ترتیب بوت زودهنگام |
| scripts/15-samba.sh | منسوخ؛ الگوی backup/rollback پیکربندی نکته‌اش در 50-ssh-key-only.sh نهایی زنده است |
| scripts/20-deploy.sh | منسوخ؛ 06-deploy.sh نهایی + مهلت pull و --wait که v2 نداشت |
| scripts/30-backup-install.sh | **ادغام شد** در 10-backup.timer.sh نهایی؛ از جمله نصب lib.sh در /usr/local/lib/homeserver (همان الگویی که باگ بزرگ pro را می‌بندد) |
| scripts/40-check.sh | منسوخ؛ 07-check.sh نهایی + حالت --ready |
| scripts/50-ssh-key-only.sh | **منتقل شد** به scripts/50-ssh-key-only.sh (همان عبارت تأیید، همان rollback و بررسی تنظیم مؤثر) |
| scripts/backup.sh | منسوخ؛ تمام الگوهایش در 08-backup.sh نهایی است: flock، TimeoutStartSec، trap، quiesce با restart، restic check 5٪، و fallback برای lib.sh |
| scripts/lib.sh | منسوخ؛ need_cmd آن به lib.sh نهایی اضافه شد |
| systemd/homeserver-backup.service | منسوخ؛ TimeoutStartSec=6h آن در یکان تولیدشده توسط 10-backup.timer.sh نهایی |
| systemd/homeserver-backup.timer | منسوخ؛ Persistent و RandomizedDelaySec در تایمر تولیدی حفظ شد |
| systemd/homeserver-firewall.service | منسوخ؛ الگوی DefaultDependencies=no و قبل-from-docker آن، مبنای یکان زودهنگام در 04-firewall.sh نهایی + یکان جدید homeserver-docker-user.service |

## نسل ۴ — pro (۲۷ فایل، پایهٔ کیت نهایی)

| فایل | سرنوشت |
|---|---|
| README.md | ادغام و گسترش یافت (بخش‌های جدید: quiesce، readiness، scaling notes، مانیفست) |
| compose/.env.example | گسترش یافت با ۱۱ دکمهٔ IMAGE_* |
| compose/caddy/Caddyfile | حفظ ساختار + قطعهٔ (up) با مهلت‌های آپ‌استریم برای هر ۹ سایت |
| compose/compose.yaml | حفظ ۱۱ سرویس + stop_grace_period (10s / syncthing 60s) + تصاویر به دکمهٔ env تبدیل شد |
| compose/homepage/* (۴ فایل) | عیناً حفظ شد |
| config/* (۷ فایل) | عیناً حفظ شد |
| scripts/00-install.sh، 01-base.sh، 02-docker.sh، 03-tailscale.sh، 05-samba.sh، 09-export-ca.sh | عیناً حفظ شد (بدون نیاز به تغییر) |
| scripts/lib.sh | حفظ + need_cmd |
| scripts/04-firewall.sh | اصلاح شد: اعمال اتمیک، لیمیتر ICMP، دو یکان با ترتیب بوت درست |
| scripts/06-deploy.sh | اصلاح شد: مهلت pull، up --wait، کش 32MB، ثبت مدت |
| scripts/07-check.sh | اصلاح شد: + حالت --ready |
| scripts/08-backup.sh | اصلاح شد: **رفع باگ بزرگ (fallback برای lib.sh)**، flock، prune هفتگی، trap، quiesce، check هفتگی، خروجی کران‌دار |
| scripts/10-backup.timer.sh | اصلاح شد: **نصب lib.sh در /usr/local/lib/homeserver (رفع باگ بزرگ)**، TimeoutStartSec=6h |

جمع‌بندی: ۸۱ فایل از چهار نسل → ۳ فایل منتقل‌شدنی عیناً/سازگارشده (12-docker-storage، 50-ssh-key-only، RESTORE_FA)، یک الگو به‌طور بحرانی ادغام‌شده (نصب lib.sh + fallback)، بقیه یا در خط تکاملی نهایی زنده‌اند یا محتوایشان در README/docs نهایی ادغام شده و اصلشان در `reference/` بی‌کم‌وکاست موجود است.
