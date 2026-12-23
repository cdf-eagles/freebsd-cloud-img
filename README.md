# FreeBSD Cloud-Image (bhyve)

[![pre-commit](https://img.shields.io/badge/pre--commit-enabled-brightgreen?logo=pre-commit)](https://github.com/pre-commit/pre-commit)
[![Build FreeBSD Cloud Images](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/generate_image.yml/badge.svg)](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/generate_image.yml)
[![Publish Web Artifacts](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/publish_web.yml/badge.svg)](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/publish_web.yml)
[![CI](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/ci.yml/badge.svg)](https://github.com/cdf-eagles/freebsd-cloud-img/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/cdf-eagles/freebsd-cloud-img)](LICENSE)

UNOFFICIAL FreeBSD images for bhyve, configured with cloud-init, and the script that builds them. They may also work with OpenStack and NoCloud.

The images follow FreeBSD's defaults on purpose; site-specific choices belong in the guest's configuration management.

## Documentation

- [Image](docs/image.md): what it contains and how it differs from FreeBSD's own
- [Publishing](docs/publishing.md): workflows, permissions, and secrets
- [Contributing](CONTRIBUTING.md) and [changelog](CHANGELOG.md)

## Download

New images are built on the 15th of every month and published at [freebsd-images.cybris.net](https://freebsd-images.cybris.net):

| Root file system | Image | Attestation |
| --- | --- | --- |
| ZFS | [freebsd-zfs.tar.gz](https://freebsd-images.cybris.net/artifacts/freebsd-zfs.tar.gz) | [Bundle](https://freebsd-images.cybris.net/artifacts/freebsd-zfs.tar.gz.sigstore.json) |
| Unix File System (UFS) | [freebsd-ufs.tar.gz](https://freebsd-images.cybris.net/artifacts/freebsd-ufs.tar.gz) | [Bundle](https://freebsd-images.cybris.net/artifacts/freebsd-ufs.tar.gz.sigstore.json) |

Check the download against [SHA256SUMS](https://freebsd-images.cybris.net/artifacts/SHA256SUMS). On FreeBSD, compare the output of `sha256 <file>` with its entry. With GNU coreutils:

```sh
sha256sum -c --ignore-missing SHA256SUMS
```

Check with the GitHub command-line tool that this repository's image workflow built it:

```sh
gh attestation verify freebsd-zfs.tar.gz \
  --bundle freebsd-zfs.tar.gz.sigstore.json \
  --repo cdf-eagles/freebsd-cloud-img \
  --signer-workflow cdf-eagles/freebsd-cloud-img/.github/workflows/generate_image.yml
```

Without `--bundle`, `gh` fetches the attestation from GitHub.

## Build

Build as root on amd64 FreeBSD of the same major release as the image. The build mounts the image on `/mnt`.

```sh
sudo sh scripts/build.sh -r 15.1 -f zfs
```

| Option | Variable | Default | Meaning |
| --- | --- | --- | --- |
| `-r` | `RELEASE` | `15.1` | FreeBSD release; the build stops if it is past its [end of life](https://www.freebsd.org/security/#sup) |
| `-f` | `ROOT_FS` | `zfs` | Root file system, `zfs` or `ufs` |
| `-d` | `DEBUG` | `0` | Debug output, **and a root password in the image**, which the build prints |
| `-v`, `-h` | | | Print the version, or the usage |

It writes `freebsd-<release>-<fs>-<date>.raw` and the [package list](docs/image.md#package-list) to the current directory.

## Licenses

The files in this repository are under the [BSD 3-Clause license](LICENSE). The first version of `scripts/build.sh` began from [Virt-Lightning's build script](https://github.com/virt-lightning/freebsd-cloud-images), which carries no license; none of its code remains.

The published images contain software under its own licenses:

- The FreeBSD base system: mostly BSD 2-Clause, with OpenZFS and DTrace under the Common Development and Distribution License (CDDL) 1.0, GNU diff3 under the GNU General Public License (GPL), and some parts under other licenses
- cloud-init: Apache 2.0 or GPL 3.0, at the recipient's choice
- qemu-guest-agent: GPL 2.0
- Python: Python Software Foundation License 2.0
- ca_root_nss: Mozilla Public License 2.0
- The dependencies of these packages

Every package and its licenses are in the published [ZFS](https://freebsd-images.cybris.net/artifacts/source/packages-zfs.txt) and [UFS](https://freebsd-images.cybris.net/artifacts/source/packages-ufs.txt) lists. In a guest:

```sh
pkg query '%n-%v %L'
```

Sources:

- Every package under the GPL or GNU Lesser General Public License (LGPL), dual-licensed ones included: [freebsd-image-source.tar](https://freebsd-images.cybris.net/artifacts/source/freebsd-image-source.tar) ([SHA256SUMS](https://freebsd-images.cybris.net/artifacts/source/SHA256SUMS)), replaced with the images at each build. Its `SOURCES.txt` maps files to packages.
- The base system: FreeBSD's [src repository](https://cgit.freebsd.org/src/), on the release's branch (`releng/15.1`); the archive above holds GNU diff3's source at its release tag, such as `release/15.1.0-p3`
- Every other package: the [ports repository](https://cgit.freebsd.org/ports/), on the quarterly branch the image installs from; each port's Makefile names its upstream source archives
