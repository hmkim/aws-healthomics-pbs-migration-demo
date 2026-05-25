# syntax=docker/dockerfile:1.7
# ---------------------------------------------------------------------------
# Container Pattern B: single-stage Dockerfile (simple, pip-installed tool)
#
# Tool : MultiQC v1.35
# Base : python:3.12-slim (matches the latest CPython supported when this
#        Dockerfile was written; pip-installable tools rarely benefit from
#        a multi-stage build because there is no compilation step)
# ---------------------------------------------------------------------------
ARG MULTIQC_VERSION=1.35

FROM python:3.12-slim
ARG MULTIQC_VERSION

LABEL org.opencontainers.image.title="MultiQC" \
      org.opencontainers.image.description="MultiQC ${MULTIQC_VERSION} on python:3.12-slim" \
      org.opencontainers.image.version="${MULTIQC_VERSION}" \
      org.opencontainers.image.licenses="GPL-3.0-or-later" \
      org.opencontainers.image.source="https://github.com/MultiQC/MultiQC"

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    LC_ALL=C.UTF-8 \
    LANG=C.UTF-8 \
    DEBIAN_FRONTEND=noninteractive

# git is needed by a small number of MultiQC modules that introspect commit
# metadata; ca-certificates lets pip use HTTPS reliably; procps provides the
# `ps` binary that Nextflow's task tracker invokes.
RUN apt-get update && apt-get install --no-install-recommends -y \
        ca-certificates \
        git \
        procps \
    && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir "multiqc==${MULTIQC_VERSION}"

# Non-root user (HealthOmics best practice; uid 1000 is conventional).
RUN groupadd --system --gid 1000 omics \
    && useradd  --system --uid 1000 --gid omics --create-home --shell /bin/bash omics

USER omics
WORKDIR /work

CMD ["multiqc", "--help"]
