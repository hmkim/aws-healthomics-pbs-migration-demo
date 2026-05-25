# Container Pattern B — `multiqc` (single-stage, pip-installed)

Pattern: **single-stage build** on a clean base, install via the upstream
package manager (`pip`), no compilation step. This is the right choice for
pure-Python tools or any tool that ships as a single pip / npm / cargo
package without binary build steps.

A multi-stage build buys you nothing here because pip already deposits a
self-contained tree under `/usr/local/lib/python3.12/site-packages/` — there
are no intermediate compilers or sources to discard.

## Pinned versions

| Layer | Version | License | Source |
|---|---|---|---|
| MultiQC | 1.35 | GPL-3.0-or-later | <https://github.com/MultiQC/MultiQC> |
| Base | `python:3.12-slim` | various (Debian + Python) | <https://hub.docker.com/_/python> |

## Build, inspect, push

```bash
source config.env

docker build \
    --platform linux/amd64 \
    --build-arg MULTIQC_VERSION=$MULTIQC_VERSION \
    -t multiqc:local \
    containers/multiqc/

# Acceptance checks
docker run --rm multiqc:local multiqc --version       # multiqc, version 1.35
docker run --rm multiqc:local id                      # uid=1000(omics)
docker images multiqc:local --format '{{.Size}}'

# Lint
docker run --rm -i hadolint/hadolint < containers/multiqc/Dockerfile

# Push (handled by scripts/build-and-push.sh)
DST=$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/$ECR_PREFIX/multiqc:${MULTIQC_VERSION}
docker tag  multiqc:local $DST
docker push $DST
```

## Trade-offs of this pattern

| Pro | Con |
|---|---|
| Easiest path for pure-Python / pure-Node / pure-Cargo tools | Image size dominated by the Python interpreter, stdlib, and any heavy data-science deps (MultiQC 1.35 pulls in `kaleido`, `polars`, `pyarrow`, and `plotly`, totalling ~1.3 GB) |
| One layer for the install — easy to read and audit | Pip install is non-deterministic across runs unless you also pin every transitive dep (`pip install --require-hashes` if needed) |
| `pip install` errors are immediately visible in the build log | `--no-cache-dir` is a must to avoid an extra ~50 MB of pip wheel cache |

> **Note on size**: This image is large by container standards. That cost is
> paid once when HealthOmics pulls it on the first task; subsequent tasks of
> the same type reuse the cached layer. For demos and most production
> pipelines the trade-off is fine; if you need a lean image for a
> high-cardinality fan-out, consider trimming `kaleido` (only needed for
> static-image export), `polars` (only the data-frame backend), or the AI
> summary subsystem.
