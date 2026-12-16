# HomeServer Professional Kit v3

**کیت حرفه‌ای سرور خانگی — نسخه ۳ (گسترش‌یافته و تولیدی)**

> هدف: سرور خانگی امن، قابل‌تکرار و قابل‌نگهداری روی Debian 13 با سخت‌افزار محدود (~۱۲GB RAM / ~۲۴۰GB SSD)  
> تمرکز: **امنیت دفاع‌در‌عمق** · **لبه TLS** · **DNS خانگی** · **اتوماسیون** · **پنل عملیاتی فارسی**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Debian](https://img.shields.io/badge/Debian-13%20Trixie-A81D33)](https://www.debian.org/)
[![Docker](https://img.shields.io/badge/Docker-Compose-2496ED)](https://docs.docker.com/compose/)

---

## معماری حرفه‌ای v3

```
                         LAN / Tailscale only
                                  |
          +-----------------------+------------------------+
          | nftables INPUT        | DOCKER-USER (fail-closed)
          | SSH 22, SMB 445,      | 80/443/53/8081         |
          | Syncthing, Cockpit    |                        |
          +-----------+-----------+-----------+------------+
                      |                       |
                      v                       v
                 Host services            Caddy :443
                 Samba / SSH /            TLS internal *.hs.lan
                 Tailscale /              + security headers
                 Cockpit / fail2ban              |
                                          +------+------+
                                          |             |
                                     edge network   socket network
                                     (homeserver_   (internal only)
                                      edge)              |
                                          |         socket-proxy
                 +------------------------+              |
                 |        |        |                     v
            Homepage   Panel   UIs...              Portainer
            AdGuard    Vault   Files               (constrained)
            Kuma / Beszel / Dozzle / Diun
            Syncthing (host net) · optional Authelia
```

### لایه‌های معماری

| لایه | اجزا | نقش |
|------|------|-----|
| **Host** | Debian 13, nftables, fail2ban, sshd (key-only optional), Samba, Tailscale, Cockpit, restic | پایه امن سیستم‌عامل |
| **Edge** | Caddy + internal CA `*.hs.lan` | تنها نقطه ورود HTTPS + هدرهای امنیتی |
| **Control Plane** | پنل استاتیک حرفه‌ای RTL + Homepage + Portainer (via proxy) + Cockpit | مرکز عملیات |
| **Identity & Data** | Vaultwarden (+ optional Authelia) · FileBrowser · Syncthing · Samba | هویت و فایل |
| **Observability** | Uptime Kuma · Beszel · Dozzle · Diun · health timers | دیده‌بانی و به‌روزرسانی آگاهانه |
| **Security Controls** | socket-proxy · no-new-privileges · resource limits · DOCKER-USER atomic · SSH key-only path | کاهش سطح حمله |

### ویژگی‌های جدید / بهبودیافته در v3

- ساختار ریپازیتوری استاندارد (بدون zip)
- `.gitignore` و `LICENSE` (MIT)
- پروفایل‌های Docker Compose برای ماژولار بودن
- هدرهای امنیتی قوی‌تر در Caddy
- مستندات دو زبانه + SECURITY.md
- GitHub Actions برای syntax و smoke
- بهبود مدیریت اسرار و چک‌لیست‌ها
- مسیر مقیاس‌پذیری مستندتر
- پنل عملیاتی بهبودیافته

---

## نصب سریع

### پیش‌نیاز

- Debian 13 (Trixie) netinst — بدون دسکتاپ
- hostname = `homeserver`
- پارتیشن پیشنهادی: EFI 512MiB · root 64GiB · باقی برای `/srv`

```bash
# کلون
git clone https://github.com/parsci2500ir-dot/server.git
cd server

# نصب کامل
sudo bash scripts/00-install.sh
```

بعد از نصب:
1. CA داخلی را روی کلاینت‌ها نصب کنید (`scripts/09-export-ca.sh`)
2. به `https://panel.hs.lan` بروید
3. رمزهای `initial-secrets.txt` را بچرخانید و فایل را حذف کنید
4. Vaultwarden: کاربر اول بسازید → `VAULTWARDEN_SIGNUPS_ALLOWED=false`
5. کلید SSH را تست کنید → `scripts/50-ssh-key-only.sh`

---

## دستورات مفید

```bash
make help
make smoke          # بازرسی ساختاری
make syntax
make inventory
make panel-check
sudo make audit     # ممیزی امنیتی روی سرور
sudo make update    # به‌روزرسانی کنترل‌شده استک
```

---

## ساختار پروژه

```
.
├── compose/                 # Docker Compose + Caddy + Panel + Homepage
├── config/                  # hardening configs (sshd, sysctl, smb, ...)
├── docs/                    # مستندات (RESTORE, MANIFEST, SCALING)
├── scripts/                 # نصب، فایروال، بکاپ، audit، update
├── .github/workflows/       # CI
├── Makefile
├── LICENSE
├── .gitignore
└── README.md
```

---

## امنیت (خلاصه)

- دسترسی خارجی فقط از طریق Tailscale
- هیچ port-forward روی روتر
- socket Docker فقط از طریق proxy محدود
- فایروال nftables با policy drop + اعمال اتمیک
- fail2ban برای SSH و Samba
- به‌روزرسانی امنیتی خودکار (unattended-upgrades)
- بکاپ restic با flock + timeout + prune هفتگی
- مسیر اختیاری SSH فقط‌کلید

---

## محدودیت‌های آگاهانه (هدف ۱۲GB RAM)

- Nextcloud / Jellyfin / Prometheus+Grafana توصیه نمی‌شود
- AI محلی و چند VM همزمان خارج از محدوده
- سرویس‌های سنگین فقط با ارتقای سخت‌افزار

---

## مشارکت و لایسنس

MIT License — آزاد برای استفاده شخصی و تجاری.

برای گزارش آسیب‌پذیری امنیتی به SECURITY.md مراجعه کنید.

---

**نسخه:** 3.0.0 · **پایه:** Debian 13 · **زبان پنل:** فارسی (RTL)
