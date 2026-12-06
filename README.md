[![pre-commit](https://img.shields.io/badge/pre--commit-enabled-brightgreen?logo=pre-commit)](https://github.com/pre-commit/pre-commit)
[![main](https://img.shields.io/badge/main-stable-green.svg?maxAge=2592000)](https://github.com/cdf-eagles/freebsd-cloud-img/tree/main)
[![Build FreeBSD Cloud Images](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/generate_image.yml/badge.svg)](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/generate_image.yml)
[![Publish Web Artifacts](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/publish_web.yml/badge.svg)](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/publish_web.yml)
[![CI](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/ci.yml/badge.svg)](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/ci.yml)

# FreeBSD Cloud-Image (bhyve)
This is a script/repository for generating an UNOFFICIAL FreeBSD cloud-init enabled image for use with bhyve. These images may also work with OpenStack and/or NoCloud environments.

The first version of `scripts/build.sh` began from [Virt-Lightning's build script](https://github.com/virt-lightning/freebsd-cloud-images), which carries no license. The lines that still matched it were rewritten from FreeBSD's manual pages on 2026-12-05, so the script no longer contains its code.

# Usage
```
Usage: build.sh [-d] [-v] [-r <FreeBSD Release>] [-f <root fstype>]
  -d,    Enable debug mode for script AND image (sets a root password in the image).    EnvVar:DEBUG
  -r,    FreeBSD Release to download. [Default: 15.1]                                   EnvVar:RELEASE
  -f,    Root filesystem type (zfs or ufs). [Default: zfs]                              EnvVar:ROOT_FS
  -v,    Script version information.
  -h,    Display usage.
```

A build stops with an explanatory error when [endoflife.date](https://endoflife.date/freebsd) reports that the selected release has passed its end-of-life date; if that lookup fails, the build prints a warning and continues. Pick a [supported release](https://www.freebsd.org/security/#sup) and, for the monthly workflow, update the `RELEASE` default in `scripts/build.sh` and the `release` of the build VM in `.github/workflows/generate_image.yml`.

Besides the image, the build writes `packages-<fs>.txt` in the current directory: every package the image holds, base system included, with its version, origin, flavor, and licenses, and for each package from the ports tree the ports commit it was built from (its `ports_top_git_hash` annotation).

The build must run on FreeBSD of the same major release as the image, because it copies the build host's `/usr/share/keys` into the image to verify the base system packages, as FreeBSD's packaged-base installer does.

# What the image contains
The image follows the defaults of FreeBSD's own VM images (`release/tools/vmimage.subr` and `release/tools/basic-cloudinit.conf` in the FreeBSD source tree) wherever this image does not need to differ:

* The base system is installed from packages (packaged base) out of FreeBSD's signed `FreeBSD-base` repository for the release (`base_release_<minor>`), not from distribution sets: `FreeBSD-set-base`, `FreeBSD-set-kernels`, `FreeBSD-set-lib32`, `FreeBSD-set-tests`, their `-dbg` sets, and `pkg`. pkg checks each package against the repository's signature.
* The base system is patched with pkg (`pkg upgrade -r FreeBSD-base`), not `freebsd-update`, which does not run on a packaged-base system. The image is built at the latest patch level the repository serves.
* pkg uses FreeBSD's own repository configuration: `/etc/pkg/FreeBSD.conf` from the release (ports on the `quarterly` branch) plus `FreeBSD-base: { enabled: yes }` in `/usr/local/etc/pkg/repos/FreeBSD.conf`. The packages the build adds come from the same `quarterly` branch.
* `firstboot-pkg-upgrade` installs the base system's security updates on the first boot (`firstboot_pkg_upgrade_repos="FreeBSD-base"`) and reboots when it installed any.
* The disk is 5 GB, as FreeBSD's cloud-init image is; ZFS images grow to the disk they are given.

Where it differs: it configures guests with cloud-init (`pyNNN-cloud-init`) instead of FreeBSD's `nuageinit`, adds `qemu-guest-agent`, sets a serial console, locks the root account, and enables its services in `/etc/rc.conf`. Site-specific choices, such as a smaller package set or another ports branch, belong in the configuration management that runs on the guest, not in the image.

# Examples
## Build a regular 15.1-RELEASE image with a ZFS root
`build.sh -r 15.1 -f zfs`

## Build a DEBUG-enabled (root password set) image with a UFS root
`build.sh -d -f ufs`

# Download Images
Images are generated on the 15th of every month via GitHub Actions. They can be downloaded from [freebsd-images.cybris.net](https://freebsd-images.cybris.net):
* [ZFS](https://freebsd-images.cybris.net/artifacts/freebsd-zfs.tar.gz)
* [UFS](https://freebsd-images.cybris.net/artifacts/freebsd-ufs.tar.gz)
* [SHA256SUMS](https://freebsd-images.cybris.net/artifacts/SHA256SUMS)
* [ZFS attestation](https://freebsd-images.cybris.net/artifacts/freebsd-zfs.tar.gz.sigstore.json)
* [UFS attestation](https://freebsd-images.cybris.net/artifacts/freebsd-ufs.tar.gz.sigstore.json)
* [GPL and LGPL sources](https://freebsd-images.cybris.net/artifacts/source/freebsd-image-source.tar), with the [ZFS](https://freebsd-images.cybris.net/artifacts/source/packages-zfs.txt) and [UFS](https://freebsd-images.cybris.net/artifacts/source/packages-ufs.txt) package lists and their [SHA256SUMS](https://freebsd-images.cybris.net/artifacts/source/SHA256SUMS) (see [Licenses](#licenses))

Verify a download with `sha256sum -c --ignore-missing SHA256SUMS` (GNU coreutils) or compare the output of `sha256 <file>` on FreeBSD with the entry in `SHA256SUMS`. The web page shows the checksum next to each download.

Each image has a GitHub build provenance attestation, published next to it as `<image>.sigstore.json`. Verify a download with the GitHub CLI and the bundle, so `gh` does not have to fetch the attestation from GitHub: `gh attestation verify freebsd-zfs.tar.gz --bundle freebsd-zfs.tar.gz.sigstore.json --repo cdf-eagles/freebsd-cloud-img`. Without `--bundle`, `gh` looks the attestation up in GitHub by the digest of the file. Add `--signer-workflow cdf-eagles/freebsd-cloud-img/.github/workflows/generate_image.yml` to require that this workflow built it.

# Continuous integration
`.github/workflows/ci.yml` runs on every pull request and push to `main`, weekly, and on demand. It scans the history of the checked-out commit with gitleaks (from a checksum-verified release, on a complete clone), then runs shellcheck, `scripts/check_cloudify.sh`, yamllint, and the pre-commit hooks, which include the workflow and Dependabot schemas, actionlint, ripsecrets, and `detect-private-key` (each tool runs once).

Every action is pinned to a commit, and every tool CI installs to an exact version. The runner image is pinned to Ubuntu 24.04, whose own packages are not, so the Python the tools run on is installed by `actions/setup-python` at the exact patch release in `PYTHON_VERSION`, which the weekly **Tool drift** job checks. Tool versions live where Dependabot updates them weekly: the Python tools in `ci/requirements.txt`, and actionlint and the schema checks in `.pre-commit-config.yaml`. gitleaks and the Snyk CLI are pinned with their checksums in the workflow, and the weekly run's **Tool drift** job opens an issue when either falls behind its latest release.

The `Snyk` job tests the Python tools pinned in `ci/requirements.txt` and fails on any high or critical dependency issue, a scan error, or a missing `SNYK_TOKEN` secret. The secret is set both as an Actions secret and as a Dependabot secret, because Dependabot's pull requests cannot read Actions secrets.

# Development
Gates before committing: `shellcheck scripts/*.sh`, `sh scripts/check_cloudify.sh`, `yamllint --strict .`, and `pre-commit run --all-files`. Run `pre-commit install` once per clone: it also installs a push hook that runs gitleaks over the commits being pushed, which needs `gitleaks` on the path.

# Publishing
A pull request that changes `scripts/build.sh`, `scripts/collect-sources.sh`, or `.github/workflows/generate_image.yml` builds both images and collects their sources without publishing them. A push to `main` that changes either script, the monthly schedule and a manual run build and publish the images, their attestation bundles and `SHA256SUMS` to the `artifacts/` prefix of the bucket, and the sources archive, package lists, and their `SHA256SUMS` to `artifacts/source/` before the images, after attesting the images (the publish job alone has `id-token: write` and `attestations: write`). `publish_web.yml` publishes `web/` to the bucket root on a push to `main` that changes it, which includes a merged pull request, and on a manual run.

The publish jobs hold no static AWS keys. Each one requests a GitHub OpenID Connect (OIDC) token (`id-token: write` on that job only) and assumes an IAM role with `aws-actions/configure-aws-credentials`. The role trusts the GitHub OIDC provider for this repository's `main` branch only, so a pull request or a manual run from another branch cannot publish; its subject condition lists both `repo:cdf-eagles/freebsd-cloud-img:ref:refs/heads/main` and the immutable form with the owner and repository IDs.

Repository Actions secrets: `AWS_ROLE_ARN` (`arn:aws:iam::<account id>:role/<role name>`), `AWS_REGION` and `AWS_BUCKET`.

The role needs `s3:PutObject` and `s3:AbortMultipartUpload` on `arn:aws:s3:::<bucket>/*` and `s3:ListBucket` on `arn:aws:s3:::<bucket>`, granted by its own IAM policy; the bucket policy only allows public `s3:GetObject`.

# Licenses

The files in this repository are under the [BSD 3-Clause license](LICENSE).

The published images contain software that keeps its own license: the FreeBSD base system (mostly BSD 2-Clause, with OpenZFS and DTrace under the Common Development and Distribution License (CDDL) 1.0 and some parts under other licenses) and the packages the build installs, with their dependencies, among them cloud-init (Apache 2.0 or GNU General Public License (GPL) 3.0, at the recipient's choice), qemu-guest-agent (GPL 2.0), Python (Python Software Foundation License 2.0), and ca_root_nss (Mozilla Public License 2.0). To list every package in a guest with its license:

```shell
pkg query '%n-%v %L'
```

Each image build publishes its package list with every package's licenses ([ZFS](https://freebsd-images.cybris.net/artifacts/source/packages-zfs.txt), [UFS](https://freebsd-images.cybris.net/artifacts/source/packages-ufs.txt)) and, in [freebsd-image-source.tar](https://freebsd-images.cybris.net/artifacts/source/freebsd-image-source.tar) beside the images, the source of every package under a GPL or LGPL license, dual-licensed ones included. For a package from the ports tree that is the upstream source archives and patches, the port directories, and the ports framework from the ports commit the package was built from; for a base system package under the GPL (GNU diff3) it is the directories of FreeBSD's src repository it is built from, at the release tag its version names (such as `release/15.1.0-p3`). `scripts/collect-sources.sh` gathers them, and stops the build's publishing when a GPL base package has no known src directories; `SOURCES.txt` in the archive lists which files belong to which package. The archive is replaced at each build, with the images. FreeBSD's distfile cache serves the archives over plain HTTP only, so the script checks each one against the SHA-256 and size in the port's `distinfo`, which it reads from the ports repository over HTTPS.

The source of the base system is in FreeBSD's [src repository](https://cgit.freebsd.org/src/) on the release's branch (`releng/15.1`), and the source of every package is in the [ports repository](https://cgit.freebsd.org/ports/) on the quarterly branch the image installs from, whose port Makefiles name each upstream source archive.
