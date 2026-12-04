#!/usr/bin/env bash
# End-to-end checks through the gateway: every UI answers, Prometheus scrapes
# the app, and Loki has received its logs. Used by `make smoke` and CI.
set -euo pipefail

DOMAIN="${1:-localtest.me}"
PASS=0
FAIL=0

check() {
  local name="$1"; shift
  for _ in $(seq 1 30); do
    if "$@" >/dev/null 2>&1; then
      printf '  \033[32mok\033[0m    %s\n' "$name"; PASS=$((PASS + 1)); return 0
    fi
    sleep 5
  done
  printf '  \033[31mFAIL\033[0m  %s\n' "$name"; FAIL=$((FAIL + 1))
}

http_ok() { curl -fsS --max-time 5 -o /dev/null "$1"; }

prom_has() {
  curl -fsS --max-time 5 "http://prometheus.${DOMAIN}/api/v1/query" --data-urlencode "query=$1" \
    | jq -e '.data.result | length > 0'
}

# Queried through Grafana's Loki datasource, so the datasource wiring is tested too.
loki_has() {
  curl -fsS --max-time 10 -u "admin:${GRAFANA_ADMIN_PASSWORD:-admin}" \
    "http://grafana.${DOMAIN}/api/datasources/proxy/uid/loki/loki/api/v1/query_range" \
    --data-urlencode "query=$1" --data-urlencode "limit=1" -G \
    | jq -e '.data.result | length > 0'
}

echo "Gateway routes"
check "podinfo      http://podinfo.${DOMAIN}"      http_ok "http://podinfo.${DOMAIN}/healthz"
check "grafana      http://grafana.${DOMAIN}"      http_ok "http://grafana.${DOMAIN}/api/health"
check "prometheus   http://prometheus.${DOMAIN}"   http_ok "http://prometheus.${DOMAIN}/-/ready"
check "alertmanager http://alertmanager.${DOMAIN}" http_ok "http://alertmanager.${DOMAIN}/-/ready"

# Generate a little traffic so request metrics exist.
for _ in $(seq 1 20); do curl -fsS -o /dev/null "http://podinfo.${DOMAIN}/" || true; done

echo "Metrics"
check "podinfo is scraped"            prom_has 'up{namespace="demo",service="podinfo"} == 1'
check "request metrics are recorded"  prom_has 'http_request_duration_seconds_count{namespace="demo",service="podinfo"}'
check "app alert rules are loaded"    bash -c "curl -fsS 'http://prometheus.${DOMAIN}/api/v1/rules' | jq -e '[.data.groups[].rules[].name] | index(\"AppHighErrorRate\")'"
check "HPA has CPU metrics"           bash -c "kubectl -n demo get hpa podinfo -o json | jq -e '.status.currentMetrics[0].resource.current.averageUtilization != null'"

echo "Logs"
check "podinfo logs reach Loki"       loki_has '{namespace="demo", app="podinfo"}'

echo
echo "${PASS} passed, ${FAIL} failed"
[ "$FAIL" -eq 0 ]
