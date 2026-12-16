# PHASE 0 — خط پایهٔ مقیاس‌پذیری (baseline)

فرض‌ها (فرض، نه اندازه‌گیری): تله‌متری تولیدی در دسترس نیست؛ QPS، تعداد فایل‌ها و اندازهٔ مخزن بکاپ ناشناخته است. «۱۰ برابر» یعنی: ۱۰ برابر حجم `/srv` (فایل‌های Samba/Syncthing و appdata)، ۱۰ برابر تعداد کلاینت‌های LAN/Tailscale، و اجرای هم‌زمان دستی + تایمر اسکریپت‌ها. ابزارهای قابل اجرا در محیط توسعه: `bash -n`، `caddy validate`، `systemd-analyze`، `flock`؛ `docker`/`nft`/`iptables`/`restic` موجود نیستند و موارد مربوط ثبت شده است.

## نقشهٔ مسیرها

| مسیر | نوع | State | تماس بیرونی | قید/مهلت فعلی |
|---|---|---|---|---|
| `06-deploy.sh` → compose up | عملیاتی (اپراتور) | `/opt/homeserver/.env`، appdata | رجیستری Docker (`docker compose pull`) | بدون timeout |
| `08-backup.sh` (تایمر روزانه ۰۳:۳۰) | job | مخزن restic، قفل داخل مخزن | مخزن محلی/راه دور | واحد oneshot بدون `TimeoutStartSec`؛ بدون flock |
| `07-check.sh` | عملیاتی | — | — | ارزان (liveness)؛ readiness ندارد |
| `04-firewall.sh` → `homeserver-firewall-apply` + `homeserver-docker-user` | بوت/اعمال مجدد | `/etc/homeserver/nftables.nft`، زنجیرهٔ DOCKER-USER | — | دو مرحله‌ای (حذف جدول، بعد اعمال)؛ flush + append |
| Caddy (۹ سایت) | درخواست زنده | — | آپ‌استریم‌های داخلی | بدون timeout آپ‌استریم |
| AdGuard :53 | درخواست زنده (DNS) | `AdGuardHome.yaml` | DoH quad9 + 1.1.1.1 | `cache_size: 4194304` (۴MB)، `upstream_mode: parallel` |

اسکریپت‌ها یک‌بارَمصرف‌اند؛ state درون‌فرایندی ندارند (خوب). هم‌زمانی بین فرایندها فقط با قفل خود restic مهار می‌شود.

## پرتگاه‌های رتبه‌بندی‌شده (۱ تا ۷)

1. **job بکاپ روزانه** — `scripts/08-backup.sh` + یکان سرویس در `scripts/10-backup.timer.sh`. سرویس `Type=oneshot` بدون `TimeoutStartSec` است ⇒ در دبیان پیش‌فرض ۹۰ ثانیه است و کلِ `restic backup + forget --prune` را وسط کار می‌کُشد. نسخهٔ خواهر (kit-v2) روی همین سرویس `TimeoutStartSec=6h` گذاشته؛ اینجا غایب است. `--prune` روزانه هزینه‌اش ابرخطی با اندازهٔ مخزن رشد می‌کند؛ `restic snapshots` فهرستی بی‌کران چاپ می‌کند؛ flock ندارد (اجرای دستی + تایمر روی قفل انحصاری restic می‌خوابند). در ۱۰ برابر داده: بکاپ هر روز کُل می‌شود، قفل کهنه می‌ماند و بکاپ‌ها ساکت قطع می‌شوند.
2. **اعمال فایروال دو مرحله‌ای** — `nft delete table inet homeserver` بعد `nft -c` بعد `nft -f` در `homeserver-firewall-apply`. بین حذف و اعمال، جدولِ با policy drop وجود ندارد (host باز). اگر فایل خراب باشد: حذف انجام شده، اعمال شکست می‌خورد ⇒ فایروال تا مداخلهٔ دستی خاموش می‌ماند.
3. **جایگزینی DOCKER-USER با flush/append** — `iptables -F DOCKER-USER` سپس append تک‌به‌تک. در وسط کار زنجیره خالی است (پورت‌های منتشرشدهٔ ۸۰/۴۴۳/۵۳/۸۰۸۱ بی‌قید) و قواعد دیگران (از جمله Docker خودش) نابود می‌شوند. با هر deploy یک‌بار اجرا می‌شود.
4. **لیمیتر ICMP مرده** — در قالب nft: `icmp type echo-request limit rate 5/second accept` و بلافاصله `ip protocol icmp accept`؛ قاعدهٔ دوم همهٔ ICMP از جمله echo-requestهای خارج از لیمیت را می‌پذیرد ⇒ محدودیت هرگز اعمال نمی‌شود. در ۱۰ برابر، سیل ICMP بی‌مهلت به host می‌رسد.
5. **Caddy بدون timeout آپ‌استریم** — ۹ × `reverse_proxy` بدون `transport`؛ پیش‌فرض Caddy مهلت پاسخ آپ‌استریم ندارد. آپ‌استریم گیرکرده (FileBrowser روی ۱۰ برابر فایل) اتصال‌ها را بی‌نهایت نگه می‌دارد و همهٔ سایت‌ها را می‌پوساند.
6. **`docker compose pull` بی‌مهلت در مسیر deploy** — `06-deploy.sh:107`؛ سریالی، بدون timeout؛ با ۱۰ برابر تصویر یا رجیستری کند، deploy تا ابد می‌خوابد (قاعده: هر تماس خروجی مهلت داشته باشد).
7. **کش DNS چهار مگابایتی AdGuard + upstream موازی** — قالب تولیدشده در `06-deploy.sh` (`cache_size: 4194304`). در ۱۰ برابر کلاینت، کش تلیله می‌شود و هر miss به هر دو upstream فرستاده می‌شود (بار دو برابر). DNS سرِ هر اتصال LAN است.

## صریحاً گلوگاه نیست

Samba (یک smbd به‌ازای اتصال، در RAM ۱۲GB جا می‌شود)، journald (`SystemMaxUse=300M`)، لاگ Docker (`local` driver با `max-size`/`max-file`)، محدودیت‌های mem/cpus هر کانتینر (از قبل هستند)، سه خوانندهٔ docker.sock (Homepage/Portainer/Dozzle)، `chown -R /srv/appdata/homepage` (پوشهٔ پیکربندی، چند فایل)، swap فایل ۴ گیگ.

## عمداً دست نخورد (گزارش نهایی §7)

دادهٔ واقعی کاربر (`/srv/data`) در مجموعهٔ بکاپ نیست (رفتار هم‌نسخه‌ها؛ تصمیم محصولی و بزرگ)، تگ‌های `latest`، رمز FileBrowser روی خط فرمان `docker exec`.

## ضمیمهٔ یکپارچه‌سازی (چهار نسخه → یک کیت)

خط تکاملی: `kit` → `kit-strengthened` → `pro` (یک زنجیره) و `kit-v2` بازسازی مستقل. کیت نهایی بر پایهٔ pro است و از هر نسخه این‌ها آورده شد:

| منبع | آنچه آمد | کجای کیت نهایی |
|---|---|---|
| kit / strengthened | نصب مرحله‌ای، hardening میزبان (sshd/sysctl/unattended/journald)، جدول پارتیشن، محدودیت منابع | `config/*`، `01-base.sh` |
| kit-v2 | بکاپ با flock + `TimeoutStartSec` + trap، quiesce با restart در EXIT، تراکنش اتمیک nft (`destroy` در همان فایل)، اسکریپت SSH فقط-کلید با تأیید و rollback، راهنمای restore، pin کردن تصویر با env | `08-backup.sh`، `10-backup.timer.sh`، `04-firewall.sh`، `50-ssh-key-only.sh`، `docs/RESTORE_FA.md`، `compose/.env.example` |
| pro | معماری لبه (Caddy + TLS داخلی + AdGuard)، DOCKER-USER برای پورت‌های منتشرشده، installer با پرسش، smoke و readiness | بدنهٔ کیت |
| اصلاحات مقیاس (این سند) | هفت گلوگاه + مرتب‌سازی boot فایروال (واحد جدا برای DOCKER-USER بعد از docker) | `04-firewall.sh`، `06-deploy.sh`، `compose/caddy/Caddyfile` |

عمداً منتقل نشد: اسکریپت انتقال data-root موجود (`05-docker-storage` نسخهٔ v2) — سناریوی ارتقای سرورِ dockerدار است و جریان نصب تازهٔ این کیت آن را لازم ندارد؛ healthcheck داخل compose — ابزار داخل هر image در این محیط قابل راستی‌آزمایی نبود (docker موجود نیست) و healthcheck غلط از `up --wait` خطای کاذب می‌سازد.

## باگ بزرگ (کشف‌شده در گذر نهایی بازبینی)

`10-backup.timer.sh` در نسل pro، `08-backup.sh` را به‌عنوان `/usr/local/sbin/homeserver-backup` نصب می‌کرد؛ اما 08 با `source "$(dirname "$0")/lib.sh"` شروع می‌شود و lib.sh کنار نسخهٔ نصب‌شده وجود ندارد ⇒ اسکریپت در همان خط سوم می‌میرد و **تایمر بکاپ شبانه هر شب، هر شب fail می‌شود؛ هیچ بکاپی هرگز گرفته نمی‌شود**. نسخهٔ v2 الگوی درست را داشت (نصب lib.sh در `/usr/local/lib/homeserver` + fallback مسیر). رفع در کیت یکپارچه: 08-backup.sh fallback `/usr/local/lib/homeserver/lib.sh` دارد و 10-backup.timer.sh همان‌جا lib.sh را نصب می‌کند. بازرسی رگرسیونی این باگ در `smoke.sh --self` اضافه شد (روی کد pro اصلی fail می‌گیرد).
