# Publishing

Images and the download page go to an Amazon Web Services (AWS) Simple Storage
Service (S3) bucket behind CloudFront.

## Workflows

| Workflow | Runs on | Does |
| --- | --- | --- |
| `generate_image.yml` | Pull requests that change it, `scripts/build.sh`, or `scripts/collect-sources.sh` | Builds both images and collects their sources, without publishing |
| `generate_image.yml` | Pushes to `main` that change either script, the 15th of every month, and on demand | Builds, attests, and publishes |
| `publish_web.yml` | Pushes to `main` that change `web/`, and on demand | Publishes `web/` to the bucket root |

`generate_image.yml` uploads the source archive, the package lists, and their
`SHA256SUMS` to `artifacts/source/` first, then the images, attestation bundles,
and `SHA256SUMS` to `artifacts/`. Both workflows then invalidate CloudFront's
cache.

## Change the FreeBSD release

Pick a [supported release](https://www.freebsd.org/security/#sup) and update
both:

- `DEFAULT_RELEASE` in `scripts/build.sh`
- the `release` of the build virtual machine in
  `.github/workflows/generate_image.yml`, which the pinned
  `vmactions/freebsd-vm` version must offer

A build stops when [endoflife.date](https://endoflife.date/freebsd) reports the
release past its end of life. If that lookup fails, it prints a warning and
continues.

## Sources

`scripts/collect-sources.sh` gathers the source of every package under the GNU
General Public License (GPL) or GNU Lesser General Public License (LGPL); its
header describes the archive. It stops the publishing when a GPL base system
package is missing from its `base_src_dirs` function: add the package's source
directories there.

## Role

The publish jobs hold no static AWS keys. Each assumes an Identity and Access
Management (IAM) role with the run's OpenID Connect (OIDC) token
(`id-token: write` on that job only; the image job also has
`attestations: write`).

The role must trust GitHub's OIDC provider for the `main` branch only, so pull
requests and other branches cannot publish. List both forms of the subject:

- `repo:cdf-eagles/freebsd-cloud-img:ref:refs/heads/main`
- the immutable form, with the owner and repository IDs:
  `repo:cdf-eagles@<owner id>/freebsd-cloud-img@<repository id>:ref:refs/heads/main`

| Permission | Resource |
| --- | --- |
| `s3:PutObject` and `s3:AbortMultipartUpload` | `arn:aws:s3:::<bucket>/*` |
| `s3:ListBucket` | `arn:aws:s3:::<bucket>` |
| `cloudfront:CreateInvalidation` | `arn:aws:cloudfront::<account id>:distribution/<distribution id>` |

The bucket is private; its policy lets only CloudFront read it.

## Settings

| Actions secret | Value |
| --- | --- |
| `AWS_ROLE_ARN` | `arn:aws:iam::<account id>:role/<role name>` |
| `AWS_REGION` | The bucket's region |
| `AWS_BUCKET` | The bucket's name |

`CLOUDFRONT_DISTRIBUTION_ID` is set in both workflow files.
