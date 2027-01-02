# Contributing

The images follow FreeBSD's defaults: propose a change only when a cloud image
needs it, not for one site.

## Checks

Install the tools in `ci/requirements.txt` with `pip`, in a virtual environment
outside the clone, then run:

```sh
shellcheck scripts/*.sh
sh scripts/check_cloudify.sh
yamllint --strict .
pre-commit run --all-files
```

`pre-commit install` adds a push hook that refuses commits holding a secret.

A pull request that changes the image build also
[builds both images](docs/publishing.md#workflows).

## Continuous integration

Jobs of the continuous integration (CI) workflow, `.github/workflows/ci.yml`,
which runs on pull requests, on pushes to `main`, weekly, and on demand:

| Job | Does |
| --- | --- |
| CI | gitleaks over the checked-out commit's history, then the checks above |
| Security scan | Scans the source code, the dependencies, and any Dockerfiles with open-source scanners. [Security scan](https://github.com/cdf-eagles/.github/blob/main/docs/security-scan.md) says what fails and how to accept a finding |
| Snyk | Weekly and by hand; fails on a high or critical issue in `ci/requirements.txt`, a scan error, or a missing `SNYK_TOKEN` |
| Weekly report | Weekly; opens an issue when the security scan or Snyk fails |
| Tool drift | Weekly; opens an issue when Python, gitleaks, or the Snyk command-line tool is behind its latest release |

### Tool versions

| Tools | Pinned in | Updated by |
| --- | --- | --- |
| Python tools | `ci/requirements.txt` | Dependabot |
| Hooks, among them arbitre and the schema checks | `.pre-commit-config.yaml` | Dependabot |
| Actions, by commit | `.github/workflows/` | Dependabot |
| Python, and gitleaks and the Snyk command-line tool with checksums | `.github/workflows/ci.yml` | Hand |

### Package cooldown

CI installs no Python package released less than seven days ago
(`PIP_UPLOADED_PRIOR_TO` in `ci.yml`), and Dependabot's version updates wait the
same seven days.

Its security updates do not wait, so CI fails on one for a Python package until
the release is seven days old. To merge it sooner, push a commit to its branch
that sets `PIP_UPLOADED_PRIOR_TO` to `P0D` in `ci.yml`, and restore `P7D` once the
release is seven days old.

### Secrets

`SNYK_TOKEN` is an Actions secret.
[Publishing](docs/publishing.md#settings) lists the others.
