# Container Pattern A — `fastp` (mirror a public Docker Hub image)

This sub-folder demonstrates the **simplest container pattern**: take a
maintained public image from Docker Hub and re-publish it to your own private
ECR so AWS HealthOmics can pull it.

There is **no Dockerfile** in this folder by design — that is the whole point
of the pattern. All you do is `docker pull → docker tag → docker push`.

## Why mirror at all?

HealthOmics workflows can only pull container images from **private Amazon
ECR repositories in the same AWS account / region as the run**. Public
registries (Docker Hub, quay.io, GHCR, …) are not reachable from the
HealthOmics task runtime. Mirroring is therefore mandatory whenever you want
to reuse an off-the-shelf community image.

## Upstream image

| Field | Value |
|---|---|
| Image | `staphb/fastp:1.3.3` |
| Publisher | [StaPH-B](https://staphb.org/) — State Public Health Bioinformatics workgroup, well-known community publisher of bioinformatics tools |
| Source recipe | <https://github.com/StaPH-B/docker-builds/tree/master/build-files/fastp> |
| Tool version | fastp 1.3.3 (Apr 2026 release) |
| Tool source | <https://github.com/OpenGene/fastp> |
| Tool license | MIT |
| Pinned digest | see [`manifest.txt`](manifest.txt) |

The pinned digest in `manifest.txt` is the audit trail — anyone reproducing
the demo at a later date can pull the exact bytes that were originally tested,
even if the `:1.3.3` tag itself is later overwritten.

## Inspect the upstream image

```bash
# Pull and confirm fastp version
docker pull --platform linux/amd64 staphb/fastp:1.3.3
docker run  --rm --platform linux/amd64 staphb/fastp:1.3.3 fastp --version
# => fastp 1.3.3

# Show the layer history (mostly Debian + the fastp binary)
docker history staphb/fastp:1.3.3

# Verify the pinned digest matches the live registry
docker manifest inspect staphb/fastp:1.3.3 \
  | python3 -c 'import json,sys; m=json.load(sys.stdin); print(m.get("config",{}).get("digest",""))'
```

## Mirror to ECR

`scripts/build-and-push.sh fastp` performs the following with values pulled
from `config.env`:

```bash
SRC=staphb/fastp:1.3.3
DST=$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/$ECR_PREFIX/fastp:1.3.3

aws ecr get-login-password --region $REGION \
  | docker login --username AWS --password-stdin $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com

docker pull --platform linux/amd64 $SRC
docker tag  $SRC $DST
docker push $DST
```

After the push, the resulting URI is what `nextflow.config` references via
`process.withName: FASTP { container = '...' }`.

## Trade-offs of this pattern

| Pro | Con |
|---|---|
| Zero build effort, fastest path to working container | Trust transitively flows through the upstream maintainer |
| Upstream gets bug fixes / security patches for free | If the upstream tag is ever rewritten, your mirror lags |
| Excellent for well-known, community-maintained tools (fastp, FastQC, samtools/htslib via biocontainers, …) | Image size is whatever upstream chose (often debian-full, ~130 MB here) |

For tools where you want full control over base image, layer count, or
non-root user setup, see [Pattern B (single-stage)](../multiqc/) and
[Pattern C (multi-stage)](../bwa-mem2-samtools/).
