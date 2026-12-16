# Home server kit workflow helpers (run from kit root).
.PHONY: help smoke syntax lint test inventory update audit panel-check

help:
	@echo "Targets:"
	@echo "  make smoke       - structural self-check (regression suite)"
	@echo "  make test        - alias for smoke"
	@echo "  make syntax      - bash -n on all scripts"
	@echo "  make lint        - syntax + shellcheck (warnings are errors)"
	@echo "  make inventory   - kit inventory"
	@echo "  make panel-check - ensure control plane assets exist"
	@echo "  make audit       - host security audit (root, on server)"
	@echo "  make update      - controlled stack update (root, on server)"

smoke:
	bash scripts/smoke.sh --self

test: smoke

syntax:
	@for f in scripts/*.sh; do bash -n "$$f" && echo OK $$f; done

lint: syntax
	@if command -v shellcheck >/dev/null 2>&1; then \
		shellcheck -S warning scripts/*.sh && echo OK shellcheck; \
	else \
		echo "shellcheck not installed; skipped (CI runs it)"; \
	fi

inventory:
	bash scripts/22-inventory.sh

panel-check:
	test -f compose/panel/index.html
	test -f compose/panel/styles.css
	test -f compose/panel/app.js
	@echo OK panel assets

audit:
	bash scripts/15-security-audit.sh

update:
	bash scripts/20-update-stack.sh
