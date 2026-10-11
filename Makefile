-include .env
export

CUR := $(shell cat .mode 2>/dev/null || echo before)
MODE ?= $(CUR)
export COMPOSE_FILE := compose.yml:compose.$(CUR).yml

.PHONY: certs keys up-before up-after seed reset backup summary test down

certs:
	@bash scripts/gen-certs.sh

keys:
	@bash scripts/gen-keys.sh

# Schema differs per mode (text vs bytea), so switching always starts from empty volumes.
up-before up-after: up-%:
	docker compose down -v --remove-orphans
	@echo $* > .mode
	COMPOSE_FILE=compose.yml:compose.$*.yml docker compose up -d --build
	@echo "waiting for api and keycloak..."
	@until curl -sfkL http://localhost:8080/healthz >/dev/null && curl -sf http://localhost:8081/realms/mediconnect >/dev/null; do sleep 2; done
	@$(MAKE) --no-print-directory seed

seed:
	@docker compose exec -T -e PGPASSWORD="$$PG_PASSWORD" api python /scripts/seed.py

reset:
	@$(MAKE) --no-print-directory up-$(CUR)

backup:
	docker compose exec -T db sh -c 'rm -rf /backups/base && pg_basebackup -U postgres -D /backups/base -X stream'

demo-%:
	@mkdir -p evidence
	@MODE=$(MODE) bash -c 'bash demo/$*_*.sh' 2>&1 | tee evidence/$*_$(MODE).txt

summary:
	@bash demo/summary.sh | tee evidence/summary.txt

test:
	docker compose exec -T api python tests/test_core.py

down:
	docker compose down
