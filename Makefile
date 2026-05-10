ROOT := $(shell pwd)
SCRIPTS_DIR := ./platform

.PHONY: up down create destroy logs health simulate clean

# -------------------------
# START PLATFORM
# -------------------------
up:
	# Ensure logs and envs directories exist
	mkdir -p logs envs nginx/conf.d
	docker compose up -d
	# Start background processes
	nohup python3 monitor/poller.py > logs/monitor.log 2>&1 &
	nohup bash $(SCRIPTS_DIR)/cleanup_daemon.sh > logs/cleanup.log 2>&1 &
	@echo "✅ Platform started (API on :5000, Gateway on :80)"

# -------------------------
# STOP PLATFORM
# -------------------------
down:
	@echo "Stopping platform..."
	docker compose down || true
	# Kill background daemons
	pkill -f poller.py || true
	pkill -f cleanup_daemon.sh || true
	# Optional: cleanup any lingering env containers
	-docker rm -f $$(docker ps -aq --filter "label=sandbox.env") 2>/dev/null
	@echo "Platform stopped"

# -------------------------
# CREATE ENV
# -------------------------
create:
	@read -p "Env name: " name; \
	read -p "TTL (seconds): " ttl; \
	bash $(SCRIPTS_DIR)/create_env.sh "$$name" "$$ttl"

# -------------------------
# DESTROY ENV
# -------------------------
destroy:
	@if [ -z "$(ENV)" ]; then echo "❌ Usage: make destroy ENV=env-id"; exit 1; fi
	bash $(SCRIPTS_DIR)/destroy_env.sh $(ENV)

# -------------------------
# LOGS (Requirement #4)
# -------------------------
logs:
	@if [ -z "$(ENV)" ]; then echo "❌ Usage: make logs ENV=env-id"; exit 1; fi
	@if [ -f logs/$(ENV)/app.log ]; then \
		tail -n 100 -f logs/$(ENV)/app.log; \
	else \
		echo "No logs found for $(ENV)"; \
	fi

# -------------------------
# HEALTH STATUS (Requirement #8)
# -------------------------
health:
	@echo "----------------------------------------------------------------"
	@printf "%-12s | %-15s | %-10s | %-8s\n" "ID" "NAME" "STATUS" "LATENCY"
	@echo "----------------------------------------------------------------"
	@ls envs/*.json 2>/dev/null | xargs -I {} jq -r '.id + " | " + .name + " | " + .status + " | " + (.latency|tostring) + "s"' {} || echo "No active environments."

# -------------------------
# SIMULATE OUTAGE (Requirement #6)
# -------------------------
simulate:
	@if [ -z "$(ENV)" ] || [ -z "$(MODE)" ]; then \
		echo "❌ Usage: make simulate ENV=env-id MODE=crash|pause|network|recover|stress"; exit 1; \
	fi
	bash $(SCRIPTS_DIR)/simulate_outage.sh --env $(ENV) --mode $(MODE)

# -------------------------
# CLEAN SYSTEM
# -------------------------
clean:
	@echo "Wiping system..."
	-docker rm -f $$(docker ps -aq --filter "label=sandbox.env") 2>/dev/null
	rm -rf logs/* || true
	rm -rf envs/* || true
	rm -rf nginx/conf.d/*.conf || true
	docker network prune -f || true
	@echo "Clean complete"