# syntax=docker/dockerfile:1.7
# ---------------------------------------------------------------------------
# Container Pattern C: multi-stage Dockerfile (production-grade slim runtime)
#
# Tools: bwa-mem2 v2.2.1  +  samtools v1.23 (htslib bundled)
# Base : debian:bookworm-slim (small, well-supported, glibc-compatible with
#        the prebuilt bwa-mem2 binary)
# ---------------------------------------------------------------------------
ARG BWA_MEM2_VERSION=2.2.1
ARG SAMTOOLS_VERSION=1.23

# --------------------------- Stage 1: builder ------------------------------
FROM debian:bookworm-slim AS builder
ARG BWA_MEM2_VERSION
ARG SAMTOOLS_VERSION

ENV DEBIAN_FRONTEND=noninteractive

# Build-time dependencies. The samtools build chain needs htslib's optional
# libs (curl, deflate, ssl) plus the usual zlib/bzip2/lzma trio. autoconf
# and automake are only needed when configure is regenerated; we keep them
# for safety.
RUN apt-get update && apt-get install --no-install-recommends -y \
        build-essential \
        ca-certificates \
        curl \
        autoconf \
        automake \
        libcurl4-openssl-dev \
        libssl-dev \
        libdeflate-dev \
        libncurses-dev \
        libbz2-dev \
        liblzma-dev \
        libz-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /tmp

# --- bwa-mem2: download the official prebuilt x86_64 tarball ---------------
# bwa-mem2 ships prebuilt binaries because the runtime detects the CPU's
# AVX2/AVX512 support and dispatches to the optimal variant. Building from
# source would lock the image to whatever ISA the build host had.
RUN curl -fsSL --retry 3 \
        "https://github.com/bwa-mem2/bwa-mem2/releases/download/v${BWA_MEM2_VERSION}/bwa-mem2-${BWA_MEM2_VERSION}_x64-linux.tar.bz2" \
      -o bwa-mem2.tar.bz2 \
    && tar -xjf bwa-mem2.tar.bz2 \
    && mkdir -p /opt/bwa-mem2/bin \
    && cp bwa-mem2-${BWA_MEM2_VERSION}_x64-linux/bwa-mem2*  /opt/bwa-mem2/bin/ \
    && chmod +x /opt/bwa-mem2/bin/bwa-mem2*

# --- samtools (bundles htslib): compile from upstream source tarball -------
RUN curl -fsSL --retry 3 \
        "https://github.com/samtools/samtools/releases/download/${SAMTOOLS_VERSION}/samtools-${SAMTOOLS_VERSION}.tar.bz2" \
      -o samtools.tar.bz2 \
    && tar -xjf samtools.tar.bz2 \
    && cd samtools-${SAMTOOLS_VERSION} \
    && ./configure --prefix=/opt/samtools \
    && make -j"$(nproc)" \
    && make install


# --------------------------- Stage 2: runtime ------------------------------
FROM debian:bookworm-slim
ARG BWA_MEM2_VERSION
ARG SAMTOOLS_VERSION

LABEL org.opencontainers.image.title="bwa-mem2 + samtools" \
      org.opencontainers.image.description="bwa-mem2 ${BWA_MEM2_VERSION} and samtools ${SAMTOOLS_VERSION} on debian:bookworm-slim" \
      org.opencontainers.image.version="${BWA_MEM2_VERSION}_${SAMTOOLS_VERSION}" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.source="https://github.com/bwa-mem2/bwa-mem2 https://github.com/samtools/samtools"

ENV DEBIAN_FRONTEND=noninteractive

# Runtime-only shared libs; nothing here pulls a compiler.
# `procps` provides /usr/bin/ps which Nextflow's task tracker calls.
RUN apt-get update && apt-get install --no-install-recommends -y \
        ca-certificates \
        libgomp1 \
        libdeflate0 \
        libcurl4 \
        zlib1g \
        libbz2-1.0 \
        liblzma5 \
        libncursesw6 \
        procps \
    && rm -rf /var/lib/apt/lists/*

# Copy the built artifacts from the builder.
COPY --from=builder /opt/bwa-mem2/bin/  /usr/local/bin/
COPY --from=builder /opt/samtools/      /usr/local/

# Non-root user (HealthOmics best practice; uid 1000 is conventional).
RUN groupadd --system --gid 1000 omics \
    && useradd  --system --uid 1000 --gid omics --create-home --shell /bin/bash omics

USER omics
WORKDIR /work

CMD ["bash"]
