# Taking it to production

The local setup favours fast feedback over durability. This list covers what
to change before running real workloads, roughly in order of importance.
Most of these items are values changes in `environments/cloud.yaml.gotmpl`
or `platform/values/`.

## TLS

- Install [cert-manager](https://cert-manager.io) with a Let's Encrypt `ClusterIssuer`.
- Add an HTTPS listener to the gateway (`platform/values/traefik.yaml.gotmpl` → `gateway.listeners.websecure`)
  with `certificateRefs`, and redirect HTTP to HTTPS.

## Secrets

Never commit plaintext secrets. Two common options:

- **External Secrets Operator:** secrets live in AWS Secrets Manager, GCP Secret Manager, Vault, etc.
  An `ExternalSecret` in the repo points at them. This is the best fit for most teams.
- **SOPS + age/KMS:** encrypted files are committed; Helmfile decrypts them at deploy time via
  [helm-secrets](https://github.com/jkroepke/helm-secrets). Simple, and needs no extra in-cluster component.

Grafana's admin password is already read from `GRAFANA_ADMIN_PASSWORD` and is
required in the `cloud` environment. Better still, put Grafana behind SSO (`grafana.ini` → `auth.generic_oauth`).

## Logs storage

Loki runs in monolithic mode on a PersistentVolume. For production:

- Switch `loki.storage.type` to `s3` / `gcs` / `azure` and give it a bucket (use workload identity, not static keys).
- Monolithic mode handles a few tens of GB/day. Beyond that, use the `Distributed` deployment mode.

## Metrics durability and HA

- Run Prometheus with 2 replicas and Alertmanager with 3 (`prometheus.prometheusSpec.replicas`, `alertmanager.alertmanagerSpec.replicas`).
- For long-term retention or multiple clusters, `remote_write` to Mimir, Thanos, or a managed service.
- Configure real Alertmanager receivers (Slack, PagerDuty, e-mail) in `alertmanager.config`.

## Delivery

Helmfile is run from a laptop or CI here. For multiple people or clusters, move
to **GitOps**: [Argo CD](https://argo-cd.readthedocs.io) or [Flux](https://fluxcd.io)
reconcile this repository continuously, and changes go through pull requests.
Argo CD can render Helmfile via a config management plugin, or the releases
can be translated into `Application` / `HelmRelease` objects one-to-one.

## Cluster

- Use a managed control plane (EKS, GKE, AKS). The `cloud` environment already
  disables scraping of control-plane components those providers hide.
- Use a CNI that enforces NetworkPolicy (Cilium, Calico, or the provider's).
- Add [Pod Security Admission](https://kubernetes.io/docs/concepts/security/pod-security-admission/)
  labels (`restricted`) to app namespaces. The app chart already complies.
- Add policy-as-code (Kyverno or Gatekeeper) if several teams deploy here.
