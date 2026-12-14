# Contributing to kubernetes-infra

Thanks for helping. Bug reports, ideas and pull requests are all welcome.

## Reporting a problem

Open an [issue](https://github.com/syed-usman/kubernetes-infra/issues/new/choose). Include your OS, your Docker memory limit, the versions of kind, Helm and Helmfile, and the output of `make status`.

## Working on it

```bash
make up          # create the cluster and deploy everything
make lint        # yamllint + helm lint + helm-unittest
make validate    # render everything and validate with kubeconform (incl. CRDs)
make smoke       # end-to-end checks through the gateway
```

`make lint` and `make validate` need `yamllint`, `kubeconform` and the [helm-unittest](https://github.com/helm-unittest/helm-unittest) plugin.

- **Platform components** live in `helmfile.yaml.gotmpl` (pinned versions) and `platform/values/`.
- **The app chart** is `charts/app`. Every new guard rail or default needs a test in `charts/app/tests`.
- **The website** is `site/index.html`, deployed by `.github/workflows/pages.yaml`.

## Pull requests

- Keep each one to one change, and say how you tested it (`make up` + `make smoke`, or CI).
- Pin versions; don't use `latest`.
- Run `make lint` and `make validate` before pushing.

By contributing you agree that your work is released under the [MIT license](LICENSE) and that you follow the [code of conduct](CODE_OF_CONDUCT.md).
