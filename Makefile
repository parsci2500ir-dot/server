# HomeServer Professional Kit v3 — workflow helpers
.PHONY: help smoke syntax inventory update audit panel-check version

help:
	@echo "HomeServer Professional Kit v3"
	@echo ""
	@echo "Targets:"
	@echo "  make smoke        - structural self-check"
	@echo "  make syntax       - bash -n on all scripts"
	@echo "  make inventory    - kit inventory"
	@echo "  make panel-check  - ensure control plane assets exist"
	@echo "  make audit        - host security audit (root, on server)"
	@echo "  make update       - controlled stack update (root, on server)"
	@echo "  make version      - show kit version"

version:
	@echo "HomeServer Professional Kit v3.0.0"

smoke:
	bash scripts/smoke.sh --self

syntax:
	@for f in scripts/*.sh; do bash -n "$$f" && echo OK $$f; done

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
