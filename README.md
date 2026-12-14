<div align="center">

# ☸️ kubernetes-infra

**A production-style Kubernetes platform you can run on a laptop with one command,
and a reusable Helm chart for shipping services onto it.**

[![ci](https://img.shields.io/github/actions/workflow/status/syed-usman/kubernetes-infra/ci.yaml?branch=main&style=flat-square&label=ci)](https://github.com/syed-usman/kubernetes-infra/actions/workflows/ci.yaml)
[![Website](https://img.shields.io/badge/website-live-326ce5?style=flat-square)](https://syed-usman.github.io/kubernetes-infra/)
[![Kubernetes](https://img.shields.io/badge/kind-Kubernetes-326ce5?style=flat-square&logo=kubernetes&logoColor=white)](https://kind.sigs.k8s.io)
[![Helm 4](https://img.shields.io/badge/Helm-4-0F1689?style=flat-square&logo=helm&logoColor=white)](https://helm.sh)
[![Gateway API](https://img.shields.io/badge/Gateway%20API-Traefik%20v3-24a1c1?style=flat-square&logo=traefikproxy&logoColor=white)](https://gateway-api.sigs.k8s.io)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)
[![Buy me a coffee](https://img.shields.io/badge/Buy%20me%20a%20coffee-ffdd00?style=flat-square&logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/syedusman)

[**Website**](https://syed-usman.github.io/kubernetes-infra/) · [**Quick start**](#requirements) · [**App chart**](#the-reusable-app-chart) · [**Adding an app**](docs/adding-an-app.md) · [**Production**](docs/production.md)

<br/>

<img src="docs/images/architecture.png" alt="Architecture: browser to Traefik on the Gateway API, HTTPRoutes to Grafana, Prometheus, Alertmanager and podinfo; Prometheus scrapes podinfo, Alloy ships pod logs to Loki, metrics-server feeds the HPA" width="900" />

</div>

---

```bash
make up      # kind cluster + gateway + metrics + logs + demo app, ~10 min on first run
make smoke   # end-to-end checks through the gateway
make load    # k6 load test -> watch the HPA scale out on the dashboard
```

| | |
|---|---|
| **Grafana** | http://grafana.localtest.me (admin / admin) |
| **Prometheus** | http://prometheus.localtest.me |
| **Alertmanager** | http://alertmanager.localtest.me |
| **Demo app** | http://podinfo.localtest.me |

`*.localtest.me` resolves to `127.0.0.1` through public DNS, so there's no `/etc/hosts` editing and no port-forwarding.

> The first `make up` is network-bound: each node pulls about 2 GB of images. If a release times out on a slow
> connection, run `make up` again. It is idempotent, and images already pulled stay on the nodes.

## What you get

```mermaid
flowchart LR
    user([Browser]) -->|":80 *.localtest.me"| gw

    subgraph cluster [kind cluster: 1 control plane + 2 workers]
        gw[Traefik<br/>Gateway API]
        gw -->|HTTPRoute| app[podinfo<br/>Deployment + HPA]
        gw -->|HTTPRoute| graf[Grafana]
        gw -->|HTTPRoute| prom[Prometheus]
        gw -->|HTTPRoute| am[Alertmanager]

        app -. "/metrics<br/>(ServiceMonitor)" .-> prom
        alloy[Alloy<br/>DaemonSet] -. pod logs .-> loki[Loki]
        app -. stdout .-> alloy
        prom -- alerts --> am
        graf --> prom
        graf --> loki
        ms[metrics-server] -. CPU/memory .-> hpa{{HPA}}
        hpa --> app
    end
```

| Concern | Component | Notes |
|---|---|---|
| Ingress | **Traefik v3** using the **Gateway API** (`Gateway` + `HTTPRoute`) | Uses Gateway API because ingress-nginx has been retired |
| Metrics | **kube-prometheus-stack**: Prometheus Operator, Prometheus, Alertmanager, Grafana, node-exporter, kube-state-metrics | Control-plane components (etcd, scheduler, controller-manager, kube-proxy) are scraped too |
| Logs | **Loki** (monolithic) + **Grafana Alloy** DaemonSet | Labelled by namespace / app / pod / container / level and queryable from Grafana |
| Autoscaling | **metrics-server** + `HorizontalPodAutoscaler` (autoscaling/v2) | |
| Delivery | **Helmfile** | Pinned chart versions, dependency ordering, per-environment values |
| Quality | GitHub Actions | yamllint, helm lint, helm-unittest, kubeconform (incl. CRDs), plus a full e2e run on kind |

## The reusable app chart

[`charts/app`](charts/app) packages what every stateless HTTP service needs. A new service only needs its image:

```yaml
# apps/my-service/values.yaml
image:
  repository: ghcr.io/me/my-service
  tag: "1.4.2"
containerPort: 8080

autoscaling: { enabled: true, maxReplicas: 6 }
route:       { enabled: true, hostnames: [my-service.localtest.me] }
metrics:     { enabled: true }   # ServiceMonitor -> Prometheus
alerts:      { enabled: true }   # error rate, p95 latency, target down
dashboard:   { enabled: true }   # generated Grafana dashboard (RED + saturation + logs)
networkPolicy: { enabled: true } # only gateway + monitoring may connect
```

Defaults you'd otherwise have to remember:

- **Security:** non-root, read-only root filesystem, all capabilities dropped, `RuntimeDefault` seccomp, no service-account token mounted
- **Availability:** zero-downtime rolling updates (`maxUnavailable: 0`), a PodDisruptionBudget, and replicas spread across nodes
- **Observability:** a ServiceMonitor, a PrometheusRule, and a Grafana dashboard per app (request rate, error ratio, p50/p95/p99, replicas vs. HPA target, CPU, memory, live logs)
- **Guard rails:** the chart refuses to render with no image, a route without hostnames, or alerts without metrics. These rules are covered by unit tests in [`charts/app/tests`](charts/app/tests).

See [docs/adding-an-app.md](docs/adding-an-app.md).

## Repository layout

```
cluster/kind.yaml              local cluster: 3 nodes, host ports 80/443, control-plane metrics exposed
helmfile.yaml.gotmpl           every release, pinned, in dependency order
environments/                  default (kind) and cloud (example) settings
platform/values/               values for each platform component
charts/app/                    reusable chart for services (+ unit tests)
apps/podinfo/                  example service and its k6 load test
scripts/smoke-test.sh          end-to-end checks used locally and in CI
.github/workflows/ci.yaml      lint -> validate -> e2e on kind
```

## Requirements

[Docker](https://docs.docker.com/get-docker/) (about 6 GB of memory for Docker), [kind](https://kind.sigs.k8s.io), [kubectl](https://kubernetes.io/docs/tasks/tools/), [Helm 4](https://helm.sh), [Helmfile](https://helmfile.readthedocs.io), `jq`.

```bash
brew install kind kubectl helm helmfile jq   # macOS
```

For `make lint` / `make validate` you also need `yamllint`, `kubeconform` and `helm plugin install https://github.com/helm-unittest/helm-unittest`.

## Day-2 commands

```bash
make status      # releases, routes, HPAs, pods
make diff        # preview changes (needs the helm-diff plugin)
make platform    # re-apply platform after changing platform/values/*
make apps        # re-apply apps after changing apps/*
make down        # delete the cluster
```

Try the alerting: edit `ERROR_RATE` in `apps/podinfo/loadtest.yaml` to `0.1` and run `make load`.
After about 5 minutes `AppHighErrorRate` fires in Alertmanager.

## Beyond the laptop

The same Helmfile targets a managed cluster through the `cloud` environment
(LoadBalancer gateway, longer retention, required Grafana password, no control-plane scraping):

```bash
GRAFANA_ADMIN_PASSWORD=... helmfile -e cloud apply
```

[docs/production.md](docs/production.md) lists what to change before relying on it: TLS, object storage for Loki, secrets, GitOps, HA.

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md): in short, run `make lint` and `make validate` before you push, and keep each change to one thing.

## Support

If this saved you a weekend of wiring Prometheus, Loki and a gateway together, a coffee keeps it going:

<a href="https://buymeacoffee.com/syedusman"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" height="44" alt="Buy me a coffee" /></a>

## License

[MIT](LICENSE) © Syed Usman Kaleem
