# Home Server — کیت یکپارچهٔ عملیاتی (گسترش‌یافته)

هدف: سرور خانگی Debian 13 روی سخت‌افزار محدود (حدود ۱۲ گیگ رم، SSD ~۲۴۰ گیگ) با **لبهٔ TLS**، **DNS خانگی**، **امنیت دفاع‌در‌عمق**، **اتوماسیون قابل‌تکرار** و **پنل عملیاتی حرفه‌ای**.

## معماری گسترش‌یافته

```
                         LAN / Tailscale only
                                  |
          +-----------------------+------------------------+
          | nftables INPUT        | DOCKER-USER            |
          | SSH 22, SMB 445,      | 80/443/53/8081         |
          | Syncthing, Cockpit9090| (published containers) |
          +-----------+-----------+-----------+------------+
                      |                       |
                      v                       v
                 Host services            Caddy :443
                 Samba / SSH /            TLS internal *.hs.lan
                 Tailscale /              bounded transport (timeouts
                 Cockpit / fail2ban       + request body caps)              |
                                          +------+------+
                                          |             |
                                     edge network   socket network
                                     (homeserver_   (internal only)
                                      edge)              |
                                          |         socket-proxy
                 +------------------------+              |
                 |        |        |                     v
            Homepage   Panel   UIs...              Portainer
            AdGuard    Vault   Files               (no raw sock)
            Kuma/Beszel/Dozzle/Diun
            Syncthing (host net)
```

### لایه‌ها

| لایه | اجزا | نقش |
|---|---|---|
| میزبان | Debian، nftables، fail2ban، sshd، Samba، Tailscale، Cockpit، restic | سیستم‌عامل و کنترل فیزیکی |
| لبه | Caddy + گواهی داخلی `*.hs.lan` | تنها ورودی HTTPS |
| پنل | `https://panel.hs.lan` (استاتیک حرفه‌ای) + Homepage + Cockpit + Portainer | مرکز عملیات |
| داده | Vaultwarden، FileBrowser، Syncthing، Samba | هویت و فایل |
| نظارت | Uptime Kuma، Beszel، Dozzle، Diun، health timer، **healthcheck همهٔ سرویس‌ها** (`up --wait` = واقعاً آماده، نه فقط اجرا) | دیده‌بانی و به‌روزرسانی آگاهانه |
| امنیت | socket-proxy (تنها دارندهٔ docker.sock به‌همراه beszel-agent)، no-new-privileges، DOCKER-USER اتمیک و fail-closed، SSH فقط-کلید اختیاری | کاهش سطح حمله |

## نصب

### Debian

Debian 13 (Trixie) netinst، بدون دسکتاپ، hostname=`homeserver`.

| پارتیشن | اندازه | Mount |
|---|---|---|
| EFI | 512MiB | `/boot/efi` |
| ریشه | 64GiB | `/` |
| داده | بقیه | `/srv` |

### اجرای کیت

```bash
unzip homeserver-unified-*.zip
cd homeserver-unified
sudo bash scripts/00-install.sh
```

ترتیب دستی: `01-base` → `02-docker` → `03-tailscale` → `tailscale up --hostname=homeserver --ssh=false --accept-dns=false` → `04-firewall` → `05-samba` → `06-deploy` → `10-backup.timer` → `25-health.timer` → `09-export-ca` → `07-check` → `15-security-audit`.

## پنل حرفه‌ای

پس از نصب CA:

| آدرس | کاربرد |
|---|---|
| `https://panel.hs.lan` | **Control Plane** — نمای معماری، لینک سرویس‌ها، امنیت، عملیات، Runbook |
| `https://home.hs.lan` | Homepage |
| `https://cockpit.hs.lan` | مدیریت میزبان (سرویس systemd) |
| `https://portainer.hs.lan` | کانتینرها از طریق **socket-proxy** |
| `https://status.hs.lan` | Uptime Kuma |
| `https://metrics.hs.lan` | Beszel |
| `https://logs.hs.lan` | Dozzle |
| `https://vault.hs.lan` | Vaultwarden |
| `https://files.hs.lan` | FileBrowser |
| `https://dns.hs.lan` | AdGuard |
| `https://sync.hs.lan` | Syncthing GUI |

## امنیت قوی‌تر

1. **شبکه:** هیچ پورت مدیریتی روی اینترنت؛ فقط LAN و Tailscale.
2. **فایروال دو لایه:** input زودهنگام در boot + `DOCKER-USER` اتمیک؛ اگر Docker بالا باشد ولی زنجیره وجود نداشته باشد، اعمال fail-closed شکست می‌خورد، نه اینکه بی‌صدا رد شود. پاسخ‌های DHCPv4/DHCPv6 کلاینت (این سرور خودش DHCP-client است) صریحاً مجاز است تا سرور در تجدید اجاره IP از دست ندهد.
3. **Docker socket:** تنها `socket-proxy` (و `beszel-agent` با پروفایل اختیاری) به docker.sock دسترسی دارد؛ Homepage و Dozzle و Diun از طریق همان proxy محدود می‌خوانند.
4. **پروکسی‌های Caddy به میزبان:** `sync.hs.lan` و `cockpit.hs.lan` از `host.docker.internal` می‌روند؛ رنج دقیق subnet لبه (`EDGE_SUBNET=172.30.0.0/24`، ثابت‌شده در `02-docker.sh` و pin شده در compose) در جدول input مجاز است — فقط برای پورت‌های 8384 و 9090.
5. **fail2ban:** SSH، SSH-ddos، Samba (`config/fail2ban-homeserver.conf`)؛ مسیر لاگ Samba با glob (fail2ban ماکروی `%m` سامبا را باز نمی‌کند) و `ignoreip` برای جلوگیری از بن خودکار اتوماسیون محلی.
6. **sshd:** hardening پیش‌فرض؛ مسیر امن فقط-کلید با `scripts/50-ssh-key-only.sh`.
7. **کانتینر:** `no-new-privileges`، سقف حافظه/CPU/PID، لاگ کران‌دار.
8. **به‌روزرسانی:** unattended-upgrades امنیتی (reboot در ۰۴:۱۵)؛ Diun فقط **اطلاع** از تگ جدید (اعمال دستی با `20-update-stack.sh`).
9. **ممیزی:** `scripts/15-security-audit.sh`.

## اتوماسیون و workflow

```bash
make help
make smoke          # بازرسی ساختاری + رگرسیون (هر ماشین)
make test           # معادل smoke
make syntax
make lint           # syntax + shellcheck (هشدار = خطا)
make inventory
make panel-check
sudo make audit     # روی سرور
sudo make update    # pull+up کنترل‌شده (با فهرست rollback)
sudo bash scripts/20-update-stack.sh --backup   # بکاپ قبل از به‌روزرسانی
```

| اسکریپت | کار |
|---|---|
| `00-install.sh` | نصب سر تا ته |
| `15-security-audit.sh` | گزارش امنیتی فقط-خواندنی |
| `20-update-stack.sh` | به‌روزرسانی استک با مهلت + فهرست ایمیج قبل/بعد برای rollback + گزینهٔ `--backup` |
| `21-health-report.sh` | گزارش سلامت در `/var/log/homeserver` |
| `25-health.timer.sh` | تایمر روزانه گزارش سلامت |
| `08-backup.sh` / `10-backup.timer.sh` | restic + flock + prune هفتگی + کپی CA با `docker cp` |
| `50-ssh-key-only.sh` | قطع رمز SSH با تأیید |
| `smoke.sh --self` | رگرسیون ساختاری (در CI هم اجرا می‌شود) |

## بعد از نصب (چک‌لیست)

1. DHCP: DNS = IP سرور؛ reservation برای MAC سرور.
2. `scripts/09-export-ca.sh` و نصب ریشه روی کلاینت‌ها.
3. باز کردن `https://panel.hs.lan`.
4. چرخاندن رمزهای `/opt/homeserver/initial-secrets.txt` و حذف فایل.
5. Vaultwarden: کاربر اول را بسازید؛ سپس `VAULTWARDEN_SIGNUPS_ALLOWED=false` در `/opt/homeserver/.env` و `docker compose up -d vaultwarden`.
6. کلید SSH را آزمایش کنید؛ سپس `50-ssh-key-only.sh`.
7. Beszel agent: KEY/TOKEN در `.env` و `docker compose --profile agent up -d`.
8. هیچ port-forward روی روتر.

## بکاپ

- تایمر ۰۲:۳۰ (بیرون از پنجرهٔ reboot ساعت ۰۴:۱۵)، قفل تک‌نمونه، Timeout ۶ ساعت.
- مجموعهٔ بکاپ: `/srv/appdata`، `/opt/homeserver`، `/etc/homeserver`، `/etc/homeserver.conf`، تنظیمات Samba و sshd، و کپی CA داخلی Caddy (با `docker cp` از کانتینر در حال اجرا — بدون pull ایمیج در دل بکاپ شبانه).
- مخزن پیش‌فرض روی همان SSD = **بکاپ واقعی نیست**؛ `RESTIC_REPOSITORY` را به دیسک دوم بدهید.
- راهنما: `docs/RESTORE_FA.md`.

## نسبت با نسل‌های قبلی

چهار بستهٔ قبلی در `reference/` نگه داشته شده‌اند. مانیفست: `docs/MANIFEST_FA.md`. این نسخه آن‌ها را حذف نمی‌کند؛ روی همان پایه، لبه، پنل، socket-proxy، Cockpit، Diun و اتوماسیون عملیات را گسترش می‌دهد.

## تغییرات بازبینی عمیق (این نسخه)

**باگ‌های رفع‌شده (خط‌به‌خط):**

1. **fail2ban زندان Samba هرگز کار نمی‌کرد:** مسیر لاگ `log.%m` بود ولی fail2ban ماکروی `%m` سامبا را باز نمی‌کند و هیچ فایلی match نمی‌شد → `log.*` + `ignoreip`.
2. **فایروال می‌توانست IP سرور را بگیرد:** پاسخ‌های DHCPv4/DHCPv6 کلاینت (udp 67→68 و 547→546) به conntrack گره خورده بود؛ با policy drop، سرور در بوت/تجدید اجاره ممکن بود IP از دست بدهد → قاعدهٔ صریح.
3. **مسابقهٔ SIGPIPE در `pipefail`:** `... | grep -q` در چند اسکریپت (از جمله بررسی timezone در `01-base.sh`) می‌توانست شرط درست را به‌اشتباه رد کند (کد ۱۴۱) → همه به here-string/process-substitution منتقل شد؛ smoke حالا این الگو را lint می‌کند.
4. **تلهٔ ERR بکاپ همیشه «exit code 0» چاپ می‌کرد:** `$?` بعد از `$(date)` در همان رشتهٔ trap بازنویسی می‌شد → capture صریح با تابع `on_err`.
5. **کپی CA در بکاپ شبانه با `docker run`:** در ساعت ۰۲:۳۰ ممکن بود ایمیج pull کند (بدون مهلت) و با knob بی‌استفادهٔ `CADDY_IMAGE` ناهماهنگ بود → `docker cp` از کانتینر در حال اجرا (همان روش `09-export-ca.sh`).
6. **بلوک تکراری EDGE_SUBNET در `02-docker.sh`** (کپی‌پیست دوباره) → حذف.
7. **شمارش نادرست سرویس‌ها در `22-inventory.sh`** (شبکه/volumeها را هم می‌شمارد: ۱۷ به‌جای ۱۳) → شمارش فقط زیر `services:`.
8. **ادعای نادرست پنل** (زندان fail2ban برای Caddy که وجود نداشت) → اصلاح.

**گسترش معماری:**

- **لایهٔ readiness واقعی:** healthcheck برای ۱۱ سرویس + `depends_on` شرطی؛ `docker compose up --wait` حالا یعنی «پاسخ می‌دهد»، نه فقط «در حال اجراست». لبهٔ Caddy از سلامت dashboardها مستقل است (`service_started`).
- **سقف بدنهٔ درخواست در لبه:** `request_body` per-site در Caddy (UIها ۳۲MB، Vault/Portainer/Cockpit ۱۲۸MB، FileBrowser ۲GB) + timeoutهای قبلی.
- **به‌روزرسانی قابل‌rollback:** `20-update-stack.sh` فهرست ایمیج/دایجست قبل و بعد را در `/var/log/homeserver/updates` ثبت می‌کند و گزینهٔ `--backup` (restic قبل از به‌روزرسانی) دارد.
- **`09-export-ca.sh`:** تلاش مجدد زمان‌دار (۱۰×۳s) تا PKI داخلی Caddy آماده شود.
- **CI:** `.github/workflows/ci.yml` — syntax + shellcheck (هشدار = خطا) + smoke + اعتبار YAML.
- **Makefile:** هدف‌های `lint` و `test`؛ `smoke` حالا چک‌های رگرسیون بالا را هم دارد.

## محدودیت آگاهانه

Nextcloud / Jellyfin / Prometheus+Grafana روی این رم توصیه نمی‌شود. AI محلی و چند VM همزمان خارج از محدوده است.
