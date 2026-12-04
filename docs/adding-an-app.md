# Adding an app

Every service is deployed with the same chart, [`charts/app`](../charts/app).
You give it values; you don't copy templates.

## 1. Write the values

```yaml
# apps/orders/values.yaml
image:
  repository: ghcr.io/acme/orders
  tag: "3.2.0"

containerPort: 8080

env:
  - name: LOG_FORMAT
    value: json          # JSON logs get a `level` label in Loki automatically

probes:
  liveness:  { httpGet: { path: /health/live,  port: http } }
  readiness: { httpGet: { path: /health/ready, port: http } }

resources:
  requests: { cpu: 100m, memory: 128Mi }
  limits:   { memory: 256Mi }

autoscaling:
  enabled: true
  maxReplicas: 10

route:
  enabled: true

metrics:
  enabled: true
  port: 9090             # omit if /metrics is served on the HTTP port

alerts:
  enabled: true
dashboard:
  enabled: true
networkPolicy:
  enabled: true
```

All options and their defaults are in [`charts/app/values.yaml`](../charts/app/values.yaml).

## 2. Register the release

Add a block to `helmfile.yaml.gotmpl`:

```yaml
  - name: orders
    namespace: orders
    chart: ./charts/app
    labels: { tier: apps }
    needs: [monitoring/kube-prometheus-stack, gateway/traefik]
    values:
      - apps/orders/values.yaml
      - route:
          hostnames: [orders.{{ .Values.domain }}]
```

The release name becomes the name of every resource (`orders`), and the
hostname follows the environment's domain.

## 3. Deploy

```bash
make apps
```

You get:

| Resource | Purpose |
|---|---|
| Deployment, Service, ServiceAccount | The workload, hardened by default |
| HorizontalPodAutoscaler | Scales on CPU (and memory if set) |
| PodDisruptionBudget | Keeps capacity during node drains |
| HTTPRoute | Serves `http://orders.localtest.me` through the shared gateway |
| ServiceMonitor | Prometheus scrapes `/metrics` |
| PrometheusRule | `AppTargetDown`, `AppHighErrorRate`, `AppHighLatency` |
| ConfigMap (dashboard) | Grafana → *Apps* → *orders / orders* |
| NetworkPolicy | Only the gateway, monitoring and same-namespace pods may connect |

## Metric conventions

The dashboard and alerts expect a Prometheus **histogram** of request durations
with a status-code label, which is what most client libraries produce by default:

```
http_request_duration_seconds_bucket{status="200", ...}
```

If your service names things differently, override:

```yaml
telemetry:
  requestDurationMetric: http_server_request_duration_seconds   # OpenTelemetry semconv
  statusLabel: http_response_status_code
```

## Testing chart changes

```bash
helm unittest charts/app     # unit tests in charts/app/tests
make validate                # render everything and schema-check it
```
