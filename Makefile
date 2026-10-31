# ollama-hub Makefile
# Shared Ollama instance (Docker + NVIDIA GPU)

.PHONY: help up down build restart logs status tags ps pull models shell stop start clean firewall-status

COMPOSE ?= docker compose
SERVICE  = ollama

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

# ── lifecycle ──────────────────────────────────────────────────────────────

up: ## Build (if needed) and start in background
	$(COMPOSE) up -d --build

build: ## Build the image only
	$(COMPOSE) build

down: ## Stop and remove containers (keeps volume)
	$(COMPOSE) down

stop: ## Stop containers without removing
	$(COMPOSE) stop

start: ## Start existing containers
	$(COMPOSE) start

restart: ## Restart the ollama service (re-runs entrypoint / model pulls)
	$(COMPOSE) restart $(SERVICE)

# ── observability ──────────────────────────────────────────────────────────

logs: ## Follow ollama logs
	$(COMPOSE) logs -f $(SERVICE)

status: ## Show compose status
	$(COMPOSE) ps

tags: ## List models via API
	curl -s http://localhost:$${OLLAMA_PORT:-11434}/api/tags | jq .

ps: ## Show running models (PROCESSOR should be 100% GPU)
	docker exec $(SERVICE) ollama ps

# ── models ─────────────────────────────────────────────────────────────────

pull: ## Force re-pull / recreate models from models.txt (via restart)
	$(COMPOSE) restart $(SERVICE)

models: ## Show models.txt
	@cat models.txt

# ── convenience ────────────────────────────────────────────────────────────

shell: ## Shell into the running container
	docker exec -it $(SERVICE) bash

clean: ## Stop + remove containers, networks, and the ollama_data volume
	$(COMPOSE) down -v

firewall-status: ## Show DOCKER-USER rules (if you installed the firewall unit)
	sudo iptables -L DOCKER-USER -n -v --line-numbers
