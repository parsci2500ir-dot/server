# CHANGELOG

## 3.0.0

- Repository is now real source, not a zip-only drop.
- Added MIT license, SECURITY.md, .gitignore, and GitHub Actions syntax check.
- Removed the duplicated EDGE_SUBNET write in scripts/02-docker.sh.
- Operational kit (compose, config, scripts, panel) is on main.
- Historical generations remain archived in homeserver-final.zip (reference/ is required by smoke.sh --self and is inside that archive).
