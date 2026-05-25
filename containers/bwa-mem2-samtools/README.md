# Container Pattern C — `bwa-mem2 + samtools` (multi-stage Dockerfile)

Pattern: **multi-stage build**, build-from-source where it makes sense, copy
only the required artifacts into a minimal runtime image, run as a non-root
user.

This is the production-grade pattern: no compilers, headers, or build caches
in the final image; only the libraries the binaries actually link against.

## Why two tools in one image?

The classic alignment pipe is

```
bwa-mem2 mem ... | samtools sort -
```

Putting both binaries in one container avoids two volume mounts and two
process boundaries inside the same task. HealthOmics charges per task instance
hour, not per binary, so the consolidation also reduces per-task overhead.

## Why the prebuilt bwa-mem2 binary?

The bwa-mem2 project ships prebuilt x86_64 binaries because the executable
detects the host CPU's AVX2 / AVX-512 support at runtime and dispatches into
the most optimal kernel. Building from source would lock the image into
whatever ISA the build host happened to expose — fine for a dev laptop, bad
for a portable container that has to run on whichever HealthOmics instance
type is allocated. Using the official tarball is the recommended path.

## Why source-build samtools?

samtools' upstream tarball is small (a few MB), the build is reproducible,
and it lets us pin `htslib` to the version that ships with samtools 1.23
without depending on the OS package's lag. The runtime stage drops every
build dependency, so the final size cost is negligible.

## Pinned versions

| Tool | Version | License | Source |
|---|---|---|---|
| bwa-mem2 | 2.2.1 | MIT | <https://github.com/bwa-mem2/bwa-mem2> |
| samtools | 1.23 | MIT/Expat | <https://github.com/samtools/samtools> |
| Base | `debian:bookworm-slim` | various (see Debian) | <https://hub.docker.com/_/debian> |

Version pins are inherited from `config.env` via `--build-arg`.

## Build, inspect, push

```bash
# From the repo root, with config.env sourced
source config.env

docker build \
    --platform linux/amd64 \
    --build-arg BWA_MEM2_VERSION=$BWA_MEM2_VERSION \
    --build-arg SAMTOOLS_VERSION=$SAMTOOLS_VERSION \
    -t bwa-mem2-samtools:local \
    containers/bwa-mem2-samtools/

# Acceptance checks
docker run --rm bwa-mem2-samtools:local bwa-mem2 version          # 2.2.1
docker run --rm bwa-mem2-samtools:local samtools --version | head -1   # samtools 1.23
docker run --rm bwa-mem2-samtools:local id                        # uid=1000(omics)
docker images bwa-mem2-samtools:local --format '{{.Size}}'        # < 100 MB

# Lint
docker run --rm -i hadolint/hadolint < containers/bwa-mem2-samtools/Dockerfile

# Push (handled by scripts/build-and-push.sh)
DST=$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/$ECR_PREFIX/bwa-mem2-samtools:${BWA_MEM2_VERSION}_${SAMTOOLS_VERSION}
docker tag  bwa-mem2-samtools:local $DST
docker push $DST
```

## Trade-offs of this pattern

| Pro | Con |
|---|---|
| Smallest possible runtime image (no compilers, no toolchains) | More moving parts (two stages, two source tarballs to keep current) |
| Full control over base image, layers, user, and labels | Longer cold-build time than a simple `pip install` |
| Clean, auditable provenance for every binary that ships | You own the security update treadmill for every dependency |
