SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
.RECIPEPREFIX := >
.PHONY: render validate deploy lock images dbt-parse platform-cnpg

# kubeconform installed: v0.8.0 
OVERLAY := deploy/overlays/lab
BUILDER ?= docker
IMAGE_PREFIX ?= ghcr.io/mattiasherrfurth
VERSION ?= 0.1.0
CNPG_CHART_VERSION := 0.29.1

render:
	> kubectl kustomize $(OVERLAY)

validate:
	> kubectl kustomize $(OVERLAY) | kubeconform -strict -ignore-missing-schemas -summary

deploy:
	> kubectl apply -k $(OVERLAY)

lock:
> uv pip compile services/processor/pyproject.toml --generate-hashes --python-version 3.12 -o services/processor/requirements.lock
> uv pip compile services/ha-connector/pyproject.toml --generate-hashes --python-version 3.12 -o services/ha-connector/requirements.lock
> uv pip compile dbt/requirements.in --generate-hashes --python-version 3.12 -o dbt/requirements.lock

images:
> $(BUILDER) build -t $(IMAGE_PREFIX)/ha-processor:$(VERSION) services/processor
> $(BUILDER) build -t $(IMAGE_PREFIX)/ha-connector:$(VERSION) services/ha-connector
> $(BUILDER) build -t $(IMAGE_PREFIX)/ha-dbt:$(VERSION) dbt

dbt-parse:
> cd dbt && DBT_PROFILES_DIR=../deploy/base/dbt PGHOST=ci PGPORT=5432 PGUSER=ci PGDATABASE=ci DBT_ENV_SECRET_PGPASSWORD=ci dbt parse --target lab

platform-cnpg:
> helm repo add cnpg https://cloudnative-pg.github.io/charts --force-update
> helm upgrade --install cnpg cnpg/cloudnative-pg -n cnpg-system --create-namespace --version $(CNPG_CHART_VERSION) -f deploy/platform/cnpg/values.yaml
