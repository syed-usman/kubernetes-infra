# Security

This repository is a local development platform and a Helm chart that people may reuse in real clusters, so problems in the chart's defaults matter.

Please report a vulnerability privately through GitHub's [private vulnerability reporting](https://github.com/syed-usman/kubernetes-infra/security/advisories/new), not in a public issue. You'll get a reply within a week.

The local setup uses default credentials (Grafana `admin` / `admin`) on purpose. That is not a vulnerability, but anything that leaks into the `cloud` environment is.
