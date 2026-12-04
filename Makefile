SHELL := /usr/bin/env bash
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := help

CLUSTER     ?= platform
ENV         ?= default
DOMAIN      ?= localtest.me
KUBE_VERSION ?= 1.37.0
HELMFILE    := helmfile -e $(ENV)

##@ Lifecycle

.PHONY: up
up: cluster platform apps urls ## Create the cluster and deploy everything

.PHONY: cluster
cluster: ## Create the local kind cluster (no-op if it exists)
	@kind get clusters 2>/dev/null | grep -qx $(CLUSTER) \
	  || kind create cluster --name $(CLUSTER) --config cluster/kind.yaml --wait 120s
	@kubectl config use-context kind-$(CLUSTER) >/dev/null

.PHONY: platform
platform: ## Deploy the platform (gateway, metrics, logs)
	$(HELMFILE) -l tier=platform sync

.PHONY: apps
apps: ## Deploy the apps
	$(HELMFILE) -l tier=apps sync

.PHONY: down
down: ## Delete the local cluster
	kind delete cluster --name $(CLUSTER)

##@ Day-2

.PHONY: diff
diff: ## Show what would change (needs the helm-diff plugin)
	$(HELMFILE) diff

.PHONY: status
status: ## Show releases, pods, routes and autoscalers
	@helm list -A
	@echo; kubectl get httproute -A
	@echo; kubectl get hpa -A
	@echo; kubectl get pods -A --field-selector=status.phase!=Succeeded

.PHONY: urls
urls: ## Print the URLs of the UIs
	@echo
	@echo "  Grafana       http://grafana.$(DOMAIN)        (admin / $${GRAFANA_ADMIN_PASSWORD:-admin})"
	@echo "  Prometheus    http://prometheus.$(DOMAIN)"
	@echo "  Alertmanager  http://alertmanager.$(DOMAIN)"
	@echo "  podinfo       http://podinfo.$(DOMAIN)"
	@echo

.PHONY: load
load: ## Run a 4-minute k6 load test against podinfo (watch: kubectl get hpa -n demo -w)
	-kubectl delete job -n demo podinfo-loadtest --ignore-not-found
	kubectl apply -f apps/podinfo/loadtest.yaml
	@echo "Load test started. Dashboard: Grafana > Apps > demo / podinfo"

.PHONY: smoke
smoke: ## Verify the deployment end to end through the gateway
	./scripts/smoke-test.sh $(DOMAIN)

##@ Quality

.PHONY: lint
lint: ## yamllint + helm lint + unit tests
	yamllint .
	helm lint charts/app -f apps/podinfo/values.yaml --set 'route.hostnames={podinfo.example.com}'
	helm unittest charts/app

.PHONY: validate
validate: ## Render everything and validate against Kubernetes + CRD schemas
	$(HELMFILE) template --skip-tests --quiet \
	  | kubeconform -strict -summary -kubernetes-version $(KUBE_VERSION) \
	      -schema-location default \
	      -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' \
	      -skip CustomResourceDefinition

.PHONY: help
help: ## Show this help
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage: make \033[36m<target>\033[0m\n"} \
	  /^[a-zA-Z_-]+:.*?##/ { printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2 } \
	  /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) }' $(MAKEFILE_LIST)
