# Linux image for golden tests (PLAN §17.1): goldens are made and compared on Linux only, because font
# rendering differs between systems. Used by tool/update_goldens.ps1; the "Update goldens" workflow
# makes the same images on GitHub's Ubuntu runner with the same Flutter release.
# Pinned: Ubuntu by digest, Flutter 3.50.1 by the SHA-256 Google publishes in releases_linux.json.
FROM ubuntu:24.04@sha256:168a88cc61bdd95c8f871e3903d4e0a525e340c2b28a70dadd6d1503ecc7c391

ARG FLUTTER_ARCHIVE=stable/linux/flutter_linux_3.50.1-stable.tar.xz
ARG FLUTTER_SHA256=4ad17fc8462fbcef2ba19ff4a78c0a16b7147fde1add8578e267ea62cdb92678

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
 && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL -o /tmp/flutter.tar.xz \
      "https://storage.googleapis.com/flutter_infra_release/releases/${FLUTTER_ARCHIVE}" \
 && echo "${FLUTTER_SHA256}  /tmp/flutter.tar.xz" | sha256sum -c - \
 && tar -xJf /tmp/flutter.tar.xz -C /opt \
 && rm /tmp/flutter.tar.xz \
 && git config --global --add safe.directory /opt/flutter \
 && git config --global --add safe.directory /work

ENV PATH="/opt/flutter/bin:${PATH}"
RUN flutter config --no-analytics \
 && dart --disable-analytics \
 && flutter --version

WORKDIR /work/mobile
