# syntax=docker/dockerfile:1
FROM mcr.microsoft.com/devcontainers/base:2-bookworm

LABEL org.opencontainers.image.source="https://github.com/techiro/devcontainer-template"
LABEL org.opencontainers.image.description="Flutter DevContainer for VS Code and Codespaces"
LABEL org.opencontainers.image.licenses="MIT"

# Chromium is available for both amd64 and arm64 on Debian. Ubuntu's Chromium
# package requires snap, which is unsuitable for a development container.
RUN apt-get update \
    && apt-get upgrade -y --with-new-pkgs \
    && apt-get install -y --no-install-recommends \
        ca-certificates chromium chromium-sandbox clang cmake ninja-build pkg-config libgtk-3-dev \
        libglu1-mesa libstdc++-12-dev unzip xz-utils zip \
    && dpkg --compare-versions "$(dpkg-query -W -f='${Version}' ca-certificates)" ge '20250419~deb12u2' \
    && rm -f /etc/sudoers.d/vscode \
    && test -z "$(apt-get -s upgrade | sed -n 's/^Inst //p')" \
    && rm -rf /var/lib/apt/lists/*

ENV FLUTTER_ROOT=/home/vscode/flutter \
    PUB_CACHE=/home/vscode/.pub-cache \
    CHROME_EXECUTABLE=/usr/local/bin/chromium-sandboxed
ENV PATH="${FLUTTER_ROOT}/bin:${PUB_CACHE}/bin:${PATH}"

# Flutter's Chrome test launcher injects --no-sandbox for headless runs. Strip
# that argument so tests and IDE launches both retain Chromium's sandbox.
RUN <<'SH'
cat > /usr/local/bin/chromium-sandboxed <<'BASH'
#!/bin/bash
set -euo pipefail
args=()
for arg in "$@"; do
    case "$arg" in
        --no-sandbox) continue ;;
        --no-sandbox=*|--disable-setuid-sandbox*|--disable-seccomp-filter-sandbox*)
            printf 'Refusing to disable Chromium sandbox: %s\n' "$arg" >&2
            exit 64 ;;
    esac
    args+=("$arg")
done
exec /usr/bin/chromium "${args[@]}"
BASH
chmod 0555 /usr/local/bin/chromium-sandboxed
SH

# On Linux the Dev Container CLI remaps the entire home when IDs differ.
# If the host supplied its IDs, align them while the home is still small.
# Leave existing users and groups alone, as the CLI does.
ARG HOST_UID
ARG HOST_GID
RUN <<'SH'
set -eu
if [ -n "${HOST_UID:-}" ] && [ -n "${HOST_GID:-}" ]; then
    if [ "$HOST_UID" != "$(id -u vscode)" ]; then
        getent passwd "$HOST_UID" >/dev/null && exit 0
        usermod --uid "$HOST_UID" vscode
    fi
    if ! getent group "$HOST_GID" >/dev/null; then
        groupmod --gid "$HOST_GID" vscode
        chown -R vscode:vscode /home/vscode
    fi
fi
SH

USER vscode
WORKDIR /home/vscode

# Install the upstream SDK directly as its owner. Android needs a separate SDK.
ARG FLUTTER_VERSION=3.50.3
RUN git clone --depth 1 --branch "${FLUTTER_VERSION}" https://github.com/flutter/flutter.git "${FLUTTER_ROOT}" \
    && mkdir -p "${PUB_CACHE}"

RUN flutter config --no-analytics --enable-web --enable-linux-desktop --no-enable-android \
    && dart --disable-analytics \
    && flutter precache --web --linux \
    && flutter --version

CMD ["/bin/bash"]
