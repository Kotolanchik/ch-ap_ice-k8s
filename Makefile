.PHONY: up down bootstrap smoke generate docs-check sql-list

up:
	docker compose -f compose/docker-compose.yml --env-file compose/.env.example up -d

down:
	docker compose -f compose/docker-compose.yml down -v

bootstrap:
	@bash scripts/bootstrap.sh || pwsh -File scripts/bootstrap.ps1

smoke:
	@bash scripts/smoke.sh || pwsh -File scripts/smoke.ps1

generate:
	python data/generators/run_all.py --count 100 --out data/seeds

docs-check:
	@echo "ClickHouse docs:" && ls docs/clickhouse/*.md | wc -l
	@echo "Iceberg docs:" && ls docs/iceberg/*.md | wc -l
	@echo "K8s docs:" && ls docs/kubernetes/*.md | wc -l

sql-list:
	@ls -1 clickhouse/sql/*.sql lakehouse/sql/iceberg/*.sql 2>/dev/null || dir /b clickhouse\sql\*.sql lakehouse\sql\iceberg\*.sql
