# server

کیت عملیاتی سرور خانگی (Debian 13) — TLS داخلی، DNS خانگی، دفاع‌در‌عمق، اتوماسیون تکرارپذیر و پنل عملیاتی.

## ساختار مخزن

| مسیر | توضیح |
|---|---|
| [`homeserver-unified/`](homeserver-unified/) | **درخت فعلی و نگهداری‌شدهٔ کیت** — اسکریپت‌ها، compose، کانفیگ‌ها، مستندات و `reference/` نسل‌های قبلی |
| `homeserver-final.zip` | بستهٔ اولیهٔ تحویل‌شده (آرشیو تاریخی؛ به‌روز نمی‌شود) |
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | CI: syntax + shellcheck + smoke + اعتبار YAML |

## شروع سریع

```bash
cd homeserver-unified
make lint           # syntax + shellcheck
make smoke          # مجموعهٔ رگرسیون ساختاری
sudo bash scripts/00-install.sh   # روی سرور Debian
```

مستندات فارسی: [`homeserver-unified/README.md`](homeserver-unified/README.md) · بازیابی: [`homeserver-unified/docs/RESTORE_FA.md`](homeserver-unified/docs/RESTORE_FA.md)
