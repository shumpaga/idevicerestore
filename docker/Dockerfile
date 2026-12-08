# Hardened, multi-stage image for idevicerestore.
#
# Build from the repository root (docker/build.sh does this for you):
#   docker build -f docker/Dockerfile -t idevicerestore-docker .
# Requires BuildKit (the default builder since Docker 23.0).
#
# - The base image is pinned by digest, so the starting point cannot change
#   silently. Bump the digest to move to a newer Ubuntu 26.04 build.
# - Dependencies are fetched at pinned commits; idevicerestore itself is built
#   from this checkout, not from whatever upstream's master happens to be.
# - Everything is compiled without network access and with Ubuntu's full
#   hardening flag set.
# - The final image holds only idevicerestore, usbmuxd and the shared
#   libraries they load: no compiler, git, autotools, headers or extra tools.

FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS base


FROM base AS builder

ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
        autoconf \
        automake \
        build-essential \
        ca-certificates \
        git \
        libcurl4-openssl-dev \
        libssl-dev \
        libtool \
        libusb-1.0-0-dev \
        libzip-dev \
        pkg-config \
        zlib1g-dev \
 && rm -rf /var/lib/apt/lists/*

# Pinned dependency commits (upstream master as of 2026-12-08). To update one,
# replace its commit id here or pass --build-arg <NAME>=<full commit id>.
ARG LIBPLIST_COMMIT=102664b3328c41b0a839ec2455b8fefbc282a60c
ARG LIBIMOBILEDEVICE_GLUE_COMMIT=864943c7ad090ca1d90f49d1cd1321a84e9db617
ARG LIBUSBMUXD_COMMIT=9e277ffea2f43d95e1c39af5a181958547b88592
ARG LIBTATSU_COMMIT=5be0a015d293fe942833ea4bf5d14d98e539fd4f
ARG LIBIMOBILEDEVICE_COMMIT=a7c6a134fec64be56bf689032d0487f728e22d84
ARG LIBIRECOVERY_COMMIT=d767ca577ad4bc365570a7ef079c8d9a8ab03baa
ARG USBMUXD_COMMIT=78a75a31a6c016782a7aeb82cc14b331a7adbc83

WORKDIR /src

# The only step that talks to the network after package installation. Each
# repository is fetched at exactly the pinned commit, and the result is checked.
RUN <<'EOF'
set -eu
fetch() {
    git init -q "$1"
    git -C "$1" fetch -q --depth 1 "https://github.com/libimobiledevice/$1.git" "$2"
    git -C "$1" -c advice.detachedHead=false checkout -q FETCH_HEAD
    test "$(git -C "$1" rev-parse HEAD)" = "$2"
    echo "$1 @ $2"
}
fetch libplist              "$LIBPLIST_COMMIT"
fetch libimobiledevice-glue "$LIBIMOBILEDEVICE_GLUE_COMMIT"
fetch libusbmuxd            "$LIBUSBMUXD_COMMIT"
fetch libtatsu              "$LIBTATSU_COMMIT"
fetch libimobiledevice      "$LIBIMOBILEDEVICE_COMMIT"
fetch libirecovery          "$LIBIRECOVERY_COMMIT"
fetch usbmuxd               "$USBMUXD_COMMIT"
EOF

# idevicerestore sources from this checkout (see Dockerfile.dockerignore).
COPY autogen.sh configure.ac git-version-gen Makefile.am NEWS idevicerestore/
COPY docs idevicerestore/docs
COPY src idevicerestore/src

# Version string for idevicerestore; build.sh passes the git-derived one.
ARG IDEVICERESTORE_VERSION=""

# Compile everything offline, with the hardening flags Ubuntu uses for its own
# packages (fortify, stack protector, stack clash protection, control-flow
# protection, RELRO, immediate binding, PIE) plus zero-initialised locals.
# Optional extras (language bindings, command-line tools, udev rules, systemd
# units) are switched off: nothing in the container uses them.
RUN --network=none <<'EOF'
set -eu
eval "$(DEB_BUILD_MAINT_OPTIONS='hardening=+all optimize=-lto' \
        DEB_CFLAGS_APPEND='-ftrivial-auto-var-init=zero' \
        DEB_CXXFLAGS_APPEND='-ftrivial-auto-var-init=zero' \
        dpkg-buildflags --export=sh)"
build() {
    dir=$1; shift
    ( cd "$dir"
      ./autogen.sh --prefix=/usr/local --disable-static "$@"
      make -j"$(nproc)"
      make install-strip )
}
build libplist              --without-cython --without-tools --without-tests
build libimobiledevice-glue
build libusbmuxd
build libtatsu
build libimobiledevice      --without-cython --without-readline
build libirecovery          --without-tools --without-udev
build usbmuxd               --without-udev --without-systemd

version=${IDEVICERESTORE_VERSION:-$(sed -n 's/^Version //p' idevicerestore/NEWS | head -n 1)-docker}
RELEASE_VERSION=$version build idevicerestore

# Stage the runtime payload: the two programs and only the libraries from
# /usr/local that they actually load.
mkdir -p /out/usr/local/bin /out/usr/local/sbin /out/usr/local/lib
cp /usr/local/bin/idevicerestore /out/usr/local/bin/
cp /usr/local/sbin/usbmuxd /out/usr/local/sbin/
ldconfig
ldd /usr/local/bin/idevicerestore /usr/local/sbin/usbmuxd \
    | sed -n 's|.* => \(/usr/local/lib/[^ ]*\) .*|\1|p' | sort -u \
    | xargs cp -L -t /out/usr/local/lib/
EOF


FROM base

LABEL org.opencontainers.image.title="idevicerestore" \
      org.opencontainers.image.description="Restore firmware files to iOS devices" \
      org.opencontainers.image.source="https://github.com/libimobiledevice/idevicerestore" \
      org.opencontainers.image.licenses="LGPL-3.0-or-later"

# Apply pending security updates, install only the runtime libraries, and
# clear the setuid/setgid bits nothing here needs.
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get upgrade -y \
 && apt-get install -y --no-install-recommends \
        ca-certificates \
        libcurl4t64 \
        libssl3t64 \
        libusb-1.0-0 \
        libzip5 \
        zlib1g \
 && rm -rf /var/lib/apt/lists/* \
 && find / -xdev -type f -perm /6000 -exec chmod a-s {} +

COPY --from=builder /out/ /
COPY --chmod=0755 docker/idevicerestore.sh /usr/local/bin/idevicerestore.sh

# Fail the build if either program cannot start in the final image.
RUN ldconfig \
 && idevicerestore --version \
 && usbmuxd --version

# usbmuxd and idevicerestore need direct access to the USB device nodes, which
# are owned by root on the host, so the container runs as root (see run.sh).
WORKDIR /tmp
CMD ["idevicerestore.sh"]
