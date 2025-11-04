.PHONY: help build up down logs shell test validate clean all

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

build: ## Build receptor binary and container
	@echo "=== Building Receptor Binary ==="
	cd ../receptor && make receptor
	@echo ""
	@echo "=== Building Container Image ==="
	podman build --no-cache -t aap-execution-bindpath:latest -f Dockerfile.execution-node .

up: ## Start the execution node container
	@echo "=== Starting Execution Node with BindPath ==="
	podman-compose up -d --build --force-recreate
	@echo ""
	@echo "=== Waiting for systemd to initialize ==="
	sleep 5
	@echo ""
	@echo "=== Checking Receptor Service ==="
	podman exec aap-execution-bindpath-test systemctl status receptor.service || true

down: ## Stop and remove containers
	podman-compose down

logs: ## Show receptor logs
	podman exec aap-execution-bindpath-test journalctl -u receptor.service -f

shell: ## Open shell in execution node container
	podman exec -it aap-execution-bindpath-test /bin/bash

test: ## Submit a test job via receptor (tests bindpath)
	@echo "=== Submitting Test Job via Receptor ==="
	@echo "This submits work through receptor so BindPath applies to child processes"
	@echo ""
	@echo "Submitting via receptorctl (payload from stdin)..."
	podman exec -u awx aap-execution-bindpath-test bash -c \
		'echo "echo BindPath-Test > /tmp/bindpath-test-\$$(date +%s).txt && ls -la /tmp/bindpath-test-* && cat /tmp/bindpath-test-*" | \
		/usr/local/bin/receptorctl --socket /var/run/receptor/receptor.sock work submit local --payload -'
	@echo ""
	@echo "Waiting for job to complete (3 seconds)..."
	@sleep 3
	@echo ""
	@echo "Now run 'make validate' to check if files are in bindpath location (/awxjobs)"

validate: ## Validate that bindpath is working
	@echo "=== Validating BindPath ==="
	@echo ""
	@echo "1. Checking bindpath configuration in systemd:"
	@podman exec aap-execution-bindpath-test systemctl cat receptor.service | grep -A 2 "BindPaths="
	@echo ""
	@echo "2. Checking /awxjobs (real location - matches customer usage):"
	@podman exec aap-execution-bindpath-test find /awxjobs -type f -name "bindpath-test*" 2>/dev/null || echo "  (no test files yet)"
	@echo ""
	@echo "3. Checking receptor work units in /awxjobs:"
	@podman exec aap-execution-bindpath-test ls -lah /awxjobs/ 2>/dev/null || echo "  (empty)"
	@echo ""
	@echo "4. Checking /tmp view (what receptor sees - should match /awxjobs):"
	@podman exec aap-execution-bindpath-test ls -lah /tmp/ 2>/dev/null | head -10
	@echo ""
	@echo "5. Checking receptor work unit directories:"
	@podman exec aap-execution-bindpath-test find /awxjobs -type d -name "[a-zA-Z0-9]*" 2>/dev/null | head -5 || echo "  (no work units yet)"
	@echo ""
	@echo "6. Checking mount namespace (proof BindPath is active):"
	@podman exec aap-execution-bindpath-test cat /proc/self/mountinfo | grep "/tmp" | grep "awxjobs" || echo "  (BindPath mount not visible from this process)"
	@echo ""
	@echo "✅ KEY TEST: If files written to /tmp by receptor appear in /awxjobs, BindPath is working!"

clean: ## Remove all containers, volumes, and test files
	@echo "=== Cleaning Up ==="
	podman-compose down -v
	podman rmi aap-execution-bindpath:latest 2>/dev/null || true
	rm -f /tmp/test-job.sh /tmp/test-payload.yml
	@echo "✅ Cleanup complete"

all: build up test validate ## Build, start, test, and validate (full cycle)
	@echo ""
	@echo "============================================"
	@echo "✅ Full BindPath Test Cycle Complete!"
	@echo "============================================"
	@echo ""
	@echo "Next steps:"
	@echo "  - Run 'make logs' to watch receptor logs"
	@echo "  - Run 'make shell' to explore the container"
	@echo "  - Run 'make clean' when done"


